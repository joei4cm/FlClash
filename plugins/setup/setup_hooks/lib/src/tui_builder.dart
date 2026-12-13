import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import 'build_cache.dart';
import 'fingerprint.dart';
import 'target.dart';
import 'util.dart';

final _log = Logger('tui_builder');

/// Compiles the desktop `flclash-tui` AOT binary for publish into libclash/.
class TuiBuilder {
  TuiBuilder({
    required this.rootDir,
    required this.cache,
  });

  final String rootDir;
  final BuildCache cache;

  static const binaryName = 'flclash-tui';

  /// Desktop only: Android/iOS artifact sets must not ship a host AOT binary.
  static bool supports(Target target) =>
      target.os == OS.linux ||
      target.os == OS.windows ||
      target.os == OS.macOS;

  Future<({String path, List<String> inputs})> build(Target target) async {
    final outDir = p.join(
      rootDir,
      '.dart_tool',
      'setup_build_cache',
      'tui',
      target.key,
    );
    ensureDir(outDir);
    final outFile = p.join(outDir, '$binaryName${target.executableExtension}');

    final inputs = await cache.run(
      key: '${target.key}-tui',
      fingerprint: () async => _fingerprint(target),
      primaryOutput: outFile,
      build: () async {
        final stagingDir = Directory(
          p.join(outDir, '.staging-tui-$pid'),
        );
        final staged = p.join(
          stagingDir.path,
          '$binaryName${target.executableExtension}',
        );
        try {
          ensureDir(stagingDir.path);
          _log.info('Compiling desktop TUI: $target');
          await runCommandStream('dart', [
            'compile',
            'exe',
            'tool/tui.dart',
            '-o',
            staged,
          ], workingDirectory: rootDir);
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

  Future<Fingerprint> _fingerprint(Target target) async {
    final dartFiles = collectFiles(p.join(rootDir, 'tool', 'tui'))
        .where((path) => path.endsWith('.dart'))
        .toList();
    final builder = FingerprintBuilder(rootDir: rootDir)
      ..addValue('kind', 'flclash-tui')
      ..addValue('os', target.os.name)
      ..addValue('arch', target.architecture.name)
      ..addValue('dart', Platform.version)
      ..addFiles(dartFiles)
      ..addFile(p.join(rootDir, 'tool', 'tui.dart'));
    return builder.finishWithInputs();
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
