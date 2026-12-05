import 'dart:io';

import 'package:test/test.dart';

/// App and widget tests pull in Flutter types; docs must not tell agents to
/// run the root suite with `dart test`. Pure plugin packages (for example
/// `plugins/setup/setup_hooks`) may keep `dart test`.
final _forbiddenDocLine = RegExp(
  r'''(?:^|[^\w`-])dart\s+test(?:\s+test(?:/|\b)|\s*$|$)''',
  multiLine: true,
);

const _docPaths = ['AGENTS.md', '.agents/commands.md', '.agents/rules.md'];

bool _isNegated(String text, int start) {
  final prefix = text
      .substring(start > 20 ? start - 20 : 0, start)
      .toLowerCase();
  return prefix.contains('not ') ||
      prefix.contains('not `') ||
      prefix.contains('never ');
}

void main() {
  test('agent docs prefer flutter test for the app suite', () {
    final offenders = <String>[];
    for (final path in _docPaths) {
      final file = File(path);
      if (!file.existsSync()) {
        continue;
      }
      final text = file.readAsStringSync();
      for (final match in _forbiddenDocLine.allMatches(text)) {
        if (_isNegated(text, match.start)) {
          continue;
        }
        final line = '\n'.allMatches(text.substring(0, match.start)).length + 1;
        offenders.add('$path:$line');
      }
    }

    final makefile = File('Makefile');
    if (makefile.existsSync()) {
      final text = makefile.readAsStringSync();
      // Root app coverage must still go through flutter test / tool/test.dart.
      final hasAppFlutterTest =
          text.contains('flutter test') || text.contains('tool/test.dart');
      if (!hasAppFlutterTest) {
        offenders.add(
          'Makefile: missing flutter test / tool/test.dart for app',
        );
      }
      // Flag a bare recipe `dart test` that is not clearly scoped via `cd`.
      for (final match in RegExp(
        r'^[^\n#]*\bdart\s+test\b',
        multiLine: true,
      ).allMatches(text)) {
        final line = text.substring(match.start, match.end);
        if (line.contains('cd ')) {
          continue;
        }
        final lineNo =
            '\n'.allMatches(text.substring(0, match.start)).length + 1;
        offenders.add('Makefile:$lineNo — unscoped dart test');
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Use `flutter test` for the FlClash app suite (models pull in '
          'Flutter types). Plugin-only packages may keep `cd … && dart test`:\n'
          '${offenders.join('\n')}',
    );
  });
}
