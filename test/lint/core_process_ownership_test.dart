import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Desktop Core process convergence belongs to `lib/core/desktop/` (and the
/// thin `CoreService` adapter). Providers, widgets, and managers may request a
/// transition; they must not construct or drive `DesktopCoreLifecycle`.
const _allowed = {
  'lib/core/desktop/lifecycle.dart',
  'lib/core/desktop/launcher.dart',
  'lib/core/service.dart',
};

final _lifecycleCtor = RegExp(r'\bDesktopCoreLifecycle\s*\(');
final _processStart = RegExp(r'\bProcess\.start\s*\(');

Iterable<File> _libDartFiles() sync* {
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is File &&
        entity.path.endsWith('.dart') &&
        !entity.path.contains('/generated/') &&
        !entity.path.contains('/l10n/')) {
      yield entity;
    }
  }
}

void main() {
  test('DesktopCoreLifecycle is constructed only in the desktop owner', () {
    final offenders = <String>[];
    for (final file in _libDartFiles()) {
      final relative = p.relative(file.path);
      if (_allowed.contains(relative)) {
        continue;
      }
      final source = file.readAsStringSync();
      for (final match in _lifecycleCtor.allMatches(source)) {
        final line =
            '\n'.allMatches(source.substring(0, match.start)).length + 1;
        offenders.add('$relative:$line');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Construct DesktopCoreLifecycle only under lib/core/desktop/ (or '
          'CoreService). UI/providers request transitions; they do not own '
          'the process:\n${offenders.join('\n')}',
    );
  });

  test('Process.start for Core stays inside the desktop launcher', () {
    final offenders = <String>[];
    for (final file in _libDartFiles()) {
      final relative = p.relative(file.path);
      if (relative.startsWith('lib/core/desktop/')) {
        continue;
      }
      final source = file.readAsStringSync();
      if (!_processStart.hasMatch(source)) {
        continue;
      }
      // Only flag when the same file also mentions the Core binary path helper
      // or FlClashCore, to avoid banning unrelated Process.start use.
      if (!source.contains('FlClashCore') &&
          !source.contains('corePath') &&
          !source.contains('executableDirPath')) {
        continue;
      }
      for (final match in _processStart.allMatches(source)) {
        final line =
            '\n'.allMatches(source.substring(0, match.start)).length + 1;
        offenders.add('$relative:$line');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Spawning FlClashCore belongs to lib/core/desktop/launcher.dart:\n'
          '${offenders.join('\n')}',
    );
  });
}
