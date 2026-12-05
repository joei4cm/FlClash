import 'dart:io';

import 'package:test/test.dart';

import 'sources.dart';

final _asyncDispose = RegExp(
  r'Future\s*<\s*void\s*>\s*dispose\s*\(\s*\)\s*async\b',
);

void main() {
  test('lib dispose methods are synchronous and call super before awaiting', () {
    final offenders = <String>[];
    for (final entity in sourceEntities()) {
      if (entity is! File ||
          !entity.path.endsWith('.dart') ||
          entity.path.contains('/generated/')) {
        continue;
      }
      final source = entity.readAsStringSync();
      for (final match in _asyncDispose.allMatches(source)) {
        final line =
            '\n'.allMatches(source.substring(0, match.start)).length + 1;
        offenders.add(
          '${entity.path}:$line — dispose must not be async',
        );
      }
      // Only flag await-before-super inside a dispose method body.
      for (final disposeMatch in RegExp(
        r'(?:void|Future\s*<\s*void\s*>)\s+dispose\s*\([^)]*\)\s*(?:async\s*)?\{',
      ).allMatches(source)) {
        final open = disposeMatch.end - 1;
        var depth = 0;
        var end = open;
        for (var i = open; i < source.length; i++) {
          switch (source[i]) {
            case '{':
              depth++;
            case '}':
              depth--;
              if (depth == 0) {
                end = i;
                i = source.length;
              }
          }
        }
        final body = source.substring(open, end + 1);
        final superIndex = body.indexOf('super.dispose');
        if (superIndex < 0) {
          continue;
        }
        final before = body.substring(0, superIndex);
        if (RegExp(r'\bawait\b').hasMatch(before)) {
          final line =
              '\n'.allMatches(source.substring(0, disposeMatch.start)).length +
              1;
          offenders.add(
            '${entity.path}:$line — await before super.dispose()',
          );
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
