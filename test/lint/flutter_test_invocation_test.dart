import 'dart:io';

import 'package:test/test.dart';

/// App and widget tests pull in Flutter types; CI and docs must invoke them
/// with `flutter test`. `dart test` remains fine for pure packages that never
/// import Flutter (for example some plugin unit suites), so this gate only
/// forbids the wrong command where the FlClash app suite is meant.
final _dartTestApp = RegExp(
  r'''(?<!not )(?<!not `)(?:^|[^\w`-])dart\s+test(?:\s+(?:test(?:/|\s)|test$)|$)''',
  multiLine: true,
);

const _docAndCiPaths = [
  'AGENTS.md',
  'Makefile',
  '.agents/commands.md',
  '.agents/rules.md',
  '.github/workflows/build.yaml',
];

void main() {
  test('app test docs and Makefile prefer flutter test over dart test', () {
    final offenders = <String>[];
    for (final path in _docAndCiPaths) {
      final file = File(path);
      if (!file.existsSync()) {
        continue;
      }
      final text = file.readAsStringSync();
      // CI may run `dart test` inside a plugin working directory; only flag
      // root-level invocations that target the app `test/` tree or bare
      // `dart test` with no package cwd change in Makefile/AGENTS docs.
      if (path.endsWith('.yaml')) {
        continue;
      }
      for (final match in _dartTestApp.allMatches(text)) {
        final line =
            '\n'.allMatches(text.substring(0, match.start)).length + 1;
        offenders.add('$path:$line');
      }
    }

    final makefile = File('Makefile');
    if (makefile.existsSync()) {
      final text = makefile.readAsStringSync();
      if (RegExp(r'^\s*dart\s+test\b', multiLine: true).hasMatch(text) &&
          !text.contains('flutter test')) {
        offenders.add('Makefile: missing flutter test for the app suite');
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Use `flutter test` for the FlClash app suite (models pull in '
          'Flutter types):\n${offenders.join('\n')}',
    );
  });
}
