import 'dart:io';

import 'package:test/test.dart';

import 'sources.dart';

/// `scheduleTask(..., Priority.idle)` defers work past the frame budget the UI
/// Frame Budget rule requires for motion. Ban it in `lib/`; use a vsync-tied
/// callback or an isolate instead.
final _idleSchedule = RegExp(
  r'scheduleTask\s*\([\s\S]{0,200}?Priority\.idle',
  multiLine: true,
);

void main() {
  test('lib does not schedule UI work at Priority.idle', () {
    final offenders = <String>[];
    for (final entity in sourceEntities()) {
      if (entity is! File ||
          !entity.path.endsWith('.dart') ||
          entity.path.contains('/generated/')) {
        continue;
      }
      final source = entity.readAsStringSync();
      for (final match in _idleSchedule.allMatches(source)) {
        final line =
            '\n'.allMatches(source.substring(0, match.start)).length + 1;
        offenders.add('${entity.path}:$line');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Priority.idle work is not tied to vsync and breaks the UI frame '
          'budget for anything that moves:\n${offenders.join('\n')}',
    );
  });
}
