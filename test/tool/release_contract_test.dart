import 'dart:io';

import 'package:fl_clash/common/release_asset.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/package.dart' as package;
import '../../tool/src/package/context.dart';
import '../../tool/src/package/manifest.dart';
import '../../tool/src/package/release_contract.dart';
import '../../tool/src/package/steps.dart';

const _version = '0.9.5';

String _read(String relative) =>
    File(p.join(Directory.current.path, relative)).readAsStringSync();

/// Packages every row of the release matrix in build.yaml the way CI does,
/// with each file holding its own name, and merges them into [directory].
///
/// macOS amd64/arm64 ship from out-of-matrix jobs
/// (`build-macos-amd64*` / `build-macos-arm64*`) so a capacity cancel cannot
/// cancel the whole release upload; still include those DMGs here.
Future<void> _writeRelease(String directory) async {
  final workflow = loadYaml(_read('.github/workflows/build.yaml')) as YamlMap;
  final rows =
      (((workflow['jobs'] as YamlMap)['build'] as YamlMap)['strategy']
              as YamlMap)['matrix']['include']
          as YamlList;
  final platforms = <({ReleaseOs os, ReleaseArch? arch})>[
    for (final row in rows.cast<YamlMap>())
      (
        os: ReleaseOs.values.byName(row['platform'] as String),
        arch: row['arch'] == null
            ? null
            : ReleaseArch.values.byName(row['arch'] as String),
      ),
    (os: ReleaseOs.macos, arch: ReleaseArch.amd64),
    (os: ReleaseOs.macos, arch: ReleaseArch.arm64),
  ];
  final entries = <ManifestEntry>[];
  for (final platform in platforms) {
    final os = platform.os;
    final context = PackageContext(
      root: Directory.current.path,
      os: os,
      arch: os == ReleaseOs.android ? ReleaseArch.universal : platform.arch!,
      line: ReleaseLine.dev,
      version: _version,
      channel: 'stable',
      commit: 'c' * 40,
      pubspecVersion: '$_version+1',
      description: '',
      outputDirectory: directory,
    );
    for (final target in package.defaultTargets[os]!) {
      final plan = package.planTarget(
        context,
        target,
        androidArches: const [
          ReleaseArch.arm64,
          ReleaseArch.armv7,
          ReleaseArch.amd64,
        ],
      );
      for (final artifact in plan.artifacts) {
        File(
          context.outputPath(artifact.name),
        ).writeAsStringSync(artifact.name);
        entries.add(await describeArtifact(context, artifact));
      }
    }
  }
  writeManifest(directory, entries);
}

void main() {
  test('reads the names the site asks for from its script', () {
    expect(siteAssetNames(_read(siteScript), _version), [
      'FlClash-0.9.5-android-arm64.apk',
      'FlClash-0.9.5-android-armv7.apk',
      'FlClash-0.9.5-android-amd64.apk',
      'FlClash-0.9.5-windows-amd64-setup.exe',
      'FlClash-0.9.5-windows-arm64-setup.exe',
      'FlClash-0.9.5-windows-amd64-portable.zip',
      'FlClash-0.9.5-windows-arm64-portable.zip',
      'FlClash-0.9.5-macos-arm64.dmg',
      'FlClash-0.9.5-macos-amd64.dmg',
      'FlClash-0.9.5-linux-amd64.deb',
      'FlClash-0.9.5-linux-arm64.deb',
      'FlClash-0.9.5-linux-amd64.rpm',
      'FlClash-0.9.5-linux-arm64.rpm',
      'FlClash-0.9.5-linux-amd64.AppImage',
      'FlClash-0.9.5-linux-arm64.AppImage',
      'FlClash-0.9.5-SHA256SUMS',
    ]);
  });

  test('reads every link of the release notes template', () {
    final names = releaseNotesAssetNames(_read(releaseNotesTemplate), _version);

    expect(names, hasLength(15));
    expect(names.toSet(), hasLength(15));
    expect(
      names,
      containsAll([
        'FlClash-0.9.5-windows-arm64-setup.exe',
        'FlClash-0.9.5-windows-arm64-portable.zip',
        'FlClash-0.9.5-linux-arm64.AppImage',
        'FlClash-0.9.5-linux-arm64.deb',
        'FlClash-0.9.5-linux-arm64.rpm',
      ]),
    );
  });

  test('reads both disk images of the Homebrew cask', () {
    expect(homebrewAssetNames(_read(homebrewCaskTemplate), _version), [
      'FlClash-0.9.5-macos-arm64.dmg',
      'FlClash-0.9.5-macos-amd64.dmg',
    ]);
  });

  test('lists each installer the updater downloads', () {
    expect(
      updaterAssetNames(_version),
      unorderedEquals([
        'FlClash-0.9.5-android-arm64.apk',
        'FlClash-0.9.5-android-armv7.apk',
        'FlClash-0.9.5-android-amd64.apk',
        'FlClash-0.9.5-windows-amd64-setup.exe',
        'FlClash-0.9.5-windows-arm64-setup.exe',
        'FlClash-0.9.5-macos-arm64.dmg',
        'FlClash-0.9.5-macos-amd64.dmg',
      ]),
    );
  });

  test('refuses a source that still holds a placeholder', () {
    expect(
      () => siteAssetNames(
        _read(siteScript).replaceFirst('macos-arm64.dmg', r'macos-${arch}.dmg'),
        _version,
      ),
      throwsA(isA<PackageError>()),
    );
    expect(
      () => homebrewAssetNames(
        _read(homebrewCaskTemplate).replaceFirst('FlClash-', 'FlClash-LINE-'),
        _version,
      ),
      throwsA(isA<PackageError>()),
    );
  });

  group('a release built by the CI matrix', () {
    late Directory temp;

    setUp(() => temp = Directory.systemTemp.createTempSync('release_contract'));
    tearDown(() => temp.deleteSync(recursive: true));

    test('serves every name it is looked up by', () async {
      await _writeRelease(temp.path);

      expect(releaseContractFailures(Directory.current.path, temp.path), []);
    });

    test('names each reader of a missing file', () async {
      await _writeRelease(temp.path);
      File(
        p.join(temp.path, 'FlClash-0.9.5-windows-arm64-setup.exe'),
      ).deleteSync();

      const missing = 'FlClash-0.9.5-windows-arm64-setup.exe, which is missing';
      expect(releaseContractFailures(Directory.current.path, temp.path), [
        '$siteScript looks for $missing',
        '$releaseNotesTemplate looks for $missing',
        'in-app updater looks for $missing',
      ]);
    });

    test('catches a checksum file that misstates an installer', () async {
      await _writeRelease(temp.path);
      final sums = File(p.join(temp.path, 'FlClash-0.9.5-SHA256SUMS'));
      sums.writeAsStringSync(
        sums
            .readAsLinesSync()
            .map((line) {
              return line.endsWith('android-arm64.apk')
                  ? line.replaceRange(0, 64, '0' * 64)
                  : line;
            })
            .join('\n'),
      );

      const failure =
          'in-app updater finds no matching sha256 for '
          'FlClash-0.9.5-android-arm64.apk in FlClash-0.9.5-SHA256SUMS';
      expect(releaseContractFailures(Directory.current.path, temp.path), [
        failure,
      ]);
    });

    test('can soft-fail missing macOS DMGs for late attach', () async {
      await _writeRelease(temp.path);
      File(p.join(temp.path, 'FlClash-0.9.5-macos-amd64.dmg')).deleteSync();

      expect(
        releaseContractFailures(Directory.current.path, temp.path),
        isNotEmpty,
      );
      expect(
        releaseContractFailures(
          Directory.current.path,
          temp.path,
          allowLateAttachMacos: true,
        ),
        isEmpty,
      );
      expect(
        lateAttachMacosWarnings(Directory.current.path, temp.path),
        everyElement(contains('macos-amd64.dmg')),
      );
    });
  });

  group('release workflow artifacts', () {
    test('never use merge-multiple: true on download-artifact', () {
      final workflowDir = Directory(
        p.join(Directory.current.path, '.github', 'workflows'),
      );
      final workflows = workflowDir.listSync().whereType<File>().where(
        (file) => file.path.endsWith('.yaml') || file.path.endsWith('.yml'),
      );

      for (final file in workflows) {
        final workflow = loadYaml(file.readAsStringSync()) as YamlMap;
        final jobs = workflow['jobs'];
        if (jobs is! YamlMap) continue;
        for (final MapEntry(key: jobName, value: job) in jobs.entries) {
          if (job is! YamlMap) continue;
          final steps = job['steps'];
          if (steps is! YamlList) continue;
          for (final step in steps) {
            if (step is! YamlMap) continue;
            final uses = step['uses']?.toString() ?? '';
            if (!uses.startsWith('actions/download-artifact')) continue;
            final withMap = step['with'];
            final mergeMultiple = withMap is YamlMap
                ? withMap['merge-multiple']
                : null;
            expect(
              mergeMultiple,
              isNot(isTrue),
              reason:
                  '${p.basename(file.path)} job $jobName must not use '
                  'merge-multiple: true (concurrent extraction corrupts '
                  'duplicate-runner macOS DMGs)',
            );
          }
        }
      }
    });

    test('macos-arm64-attach stays aligned with build.yaml', () {
      final build = loadYaml(_read('.github/workflows/build.yaml')) as YamlMap;
      final attachText = _read('.github/workflows/macos-arm64-attach.yaml');
      final attach = loadYaml(attachText) as YamlMap;

      expect(
        (attach['env'] as YamlMap)['FLUTTER_VERSION'],
        (build['env'] as YamlMap)['FLUTTER_VERSION'],
      );
      expect(attachText, contains('dart tool/package.dart macos'));
      expect(attachText, isNot(contains('dart setup.dart')));
      expect(attachText, contains("FLUTTER_MACOS_ARM64_ONLY: 'true'"));
    });

    test('tag upload waits on first macOS builds and allows late attach', () {
      final build = loadYaml(_read('.github/workflows/build.yaml')) as YamlMap;
      final upload = (build['jobs'] as YamlMap)['upload'] as YamlMap;
      final needs = (upload['needs'] as YamlList).map((e) => '$e').toSet();
      expect(needs, containsAll(['build-macos-amd64', 'build-macos-arm64']));
      expect(
        _read('.github/workflows/build.yaml'),
        contains('check dist --allow-late-macos'),
      );
      final ifExpr = '${upload['if']}';
      expect(ifExpr, isNot(contains('needs.build-macos-amd64.result')));
      expect(ifExpr, isNot(contains('needs.build-macos-arm64.result')));
    });

    test('stage_artifacts.py unit tests pass', () {
      final probe = Process.runSync('python3', ['--version']);
      if (probe.exitCode != 0) return;

      final script = p.join(
        Directory.current.path,
        '.github',
        'scripts',
        'stage_artifacts_test.py',
      );
      final result = Process.runSync('python3', [script]);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    });
  });
}
