import 'dart:ffi';
import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import 'build_cache.dart';
import 'error.dart';
import 'fingerprint.dart';
import 'target.dart';
import 'util.dart';

final _log = Logger('tui_builder');

/// Compiles the desktop `flclash-tui` AOT binary for publish into libclash/.
class TuiBuilder {
  TuiBuilder({required this.rootDir, required this.cache});

  final String rootDir;
  final BuildCache cache;

  static const binaryName = 'flclash-tui';

  /// Desktop only: Android/iOS artifact sets must not ship a host AOT binary.
  static bool supports(Target target) =>
      target.os == OS.linux || target.os == OS.windows || target.os == OS.macOS;

  /// `dart compile exe` follows the host unless these name the packaged slice.
  static List<String> compileArguments(Target target, String output) => [
    'compile',
    'exe',
    '--target-os',
    _dartTargetOs(target.os),
    '--target-arch',
    _dartTargetArch(target.architecture),
    'tool/tui.dart',
    '-o',
    output,
  ];

  /// Dart publishes no macOS-to-macOS AOT tools, so an Intel TUI on Apple
  /// Silicon is compiled by the x64 SDK under Rosetta.
  static bool needsMacosX64Sdk(Target target, Architecture host) =>
      target.os == OS.macOS &&
      target.architecture == Architecture.x64 &&
      host == Architecture.arm64;

  static String dartSdkVersion(String platformVersion) {
    final version = platformVersion.split(' ').first;
    if (!platformVersion.contains('(stable)')) {
      throw BuildException(
        'The macOS x64 Dart SDK download expects a stable Dart, got $platformVersion',
      );
    }
    return version;
  }

  static String macosX64SdkZipUrl(String version) =>
      'https://storage.googleapis.com/dart-archive/channels/stable/release/'
      '$version/sdk/dartsdk-macos-x64-release.zip';

  Future<({String path, List<String> inputs})> build(Target target) async {
    final outDir = p.join(
      rootDir,
      '.dart_tool',
      'setup_build_cache',
      'tui',
      '${target.os.name}-${target.architecture.name}',
    );
    ensureDir(outDir);
    final outFile = p.join(outDir, '$binaryName${target.executableExtension}');
    final host = Architecture.fromAbi(Abi.current());
    final crossMacosX64 = needsMacosX64Sdk(target, host);
    if (target.os == OS.macOS &&
        target.architecture != host &&
        !crossMacosX64) {
      throw BuildException(
        'Dart cannot cross-compile a ${target.architecture.name} macOS TUI '
        'on ${host.name}',
      );
    }

    final inputs = await cache.run(
      key: '${target.os.name}-${target.architecture.name}-tui',
      fingerprint: () async =>
          _fingerprint(target, crossMacosX64: crossMacosX64),
      primaryOutput: outFile,
      build: () async {
        final stagingDir = Directory(p.join(outDir, '.staging-tui-$pid'));
        final staged = p.join(
          stagingDir.path,
          '$binaryName${target.executableExtension}',
        );
        try {
          ensureDir(stagingDir.path);
          _log.info('Compiling desktop TUI: $target');
          if (crossMacosX64) {
            final dart = await _macosX64Dart();
            runCommand('arch', ['-x86_64', '/usr/bin/true']);
            await runCommandStream('arch', [
              '-x86_64',
              dart,
              ...compileArguments(target, staged),
            ], workingDirectory: rootDir);
          } else {
            await runCommandStream(
              'dart',
              compileArguments(target, staged),
              workingDirectory: rootDir,
            );
          }
          _replaceFile(staged, outFile);
          if (!Platform.isWindows) {
            runCommand('chmod', ['+x', outFile]);
          }
          _log.info('Built: $outFile');
        } finally {
          if (stagingDir.existsSync()) {
            stagingDir.deleteSync(recursive: true);
          }
        }
      },
    );
    return (path: outFile, inputs: inputs);
  }

  Future<Fingerprint> _fingerprint(
    Target target, {
    required bool crossMacosX64,
  }) async {
    final dartFiles = collectFiles(
      p.join(rootDir, 'tool', 'tui'),
    ).where((path) => path.endsWith('.dart')).toList();
    final builder = FingerprintBuilder(rootDir: rootDir)
      ..addValue('kind', 'flclash-tui')
      ..addValue('os', target.os.name)
      ..addValue('arch', target.architecture.name)
      ..addValue('target-os', _dartTargetOs(target.os))
      ..addValue('target-arch', _dartTargetArch(target.architecture))
      ..addValue('dart', Platform.version)
      ..addValue('macos-x64-sdk', crossMacosX64 ? 'rosetta' : 'host')
      ..addFiles(dartFiles)
      ..addFile(p.join(rootDir, 'tool', 'tui.dart'));
    return builder.finishWithInputs();
  }

  Future<String> _macosX64Dart() async {
    final version = dartSdkVersion(Platform.version);
    final cacheDir = p.join(
      rootDir,
      '.dart_tool',
      'setup_build_cache',
      'dart-sdk',
      'macos-x64-$version',
    );
    final dart = p.join(cacheDir, 'dart-sdk', 'bin', 'dart');
    if (File(dart).existsSync()) return dart;

    final zipUrl = macosX64SdkZipUrl(version);
    final staging = Directory('$cacheDir.staging-$pid');
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    ensureDir(staging.path);
    try {
      final zip = File(p.join(staging.path, 'dartsdk.zip'));
      _log.info('Downloading $zipUrl');
      await _download(Uri.parse(zipUrl), zip);
      final expected = (await _downloadText(
        Uri.parse('$zipUrl.sha256sum'),
      )).trim().split(RegExp(r'\s+')).first;
      final actual = sha256.convert(zip.readAsBytesSync()).toString();
      if (actual != expected) {
        throw BuildException(
          'macOS x64 Dart SDK checksum $actual does not match $expected',
        );
      }
      runCommand('unzip', ['-q', zip.path, '-d', staging.path]);
      final stagedDart = p.join(staging.path, 'dart-sdk', 'bin', 'dart');
      if (!File(stagedDart).existsSync()) {
        throw BuildException('$zipUrl did not contain dart-sdk/bin/dart');
      }
      final published = Directory(cacheDir);
      if (published.existsSync()) published.deleteSync(recursive: true);
      ensureDir(p.dirname(cacheDir));
      staging.renameSync(cacheDir);
      return dart;
    } finally {
      if (staging.existsSync()) staging.deleteSync(recursive: true);
    }
  }
}

String _dartTargetOs(OS os) => switch (os) {
  OS.linux => 'linux',
  OS.macOS => 'macos',
  OS.windows => 'windows',
  final other => throw StateError('No Dart target OS for $other'),
};

String _dartTargetArch(Architecture architecture) => switch (architecture) {
  Architecture.arm => 'arm',
  Architecture.arm64 => 'arm64',
  Architecture.ia32 => 'ia32',
  Architecture.x64 => 'x64',
  final other => throw StateError('No Dart target arch for $other'),
};

Future<void> _download(Uri uri, File destination) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw BuildException('GET $uri failed: ${response.statusCode}');
    }
    await response.pipe(destination.openWrite());
  } finally {
    client.close();
  }
}

Future<String> _downloadText(Uri uri) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw BuildException('GET $uri failed: ${response.statusCode}');
    }
    return await response.transform(const SystemEncoding().decoder).join();
  } finally {
    client.close();
  }
}

void _replaceFile(String source, String destination) {
  final dest = File(destination);
  ensureDir(dest.parent.path);
  final from = File(source);
  try {
    from.renameSync(destination);
  } on FileSystemException {
    if (dest.existsSync()) dest.deleteSync();
    from.renameSync(destination);
  }
}
