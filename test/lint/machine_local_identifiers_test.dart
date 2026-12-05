import 'dart:io';

import 'package:test/test.dart';

/// Absolute home / checkout paths in tracked non-test sources leak the
/// author's machine into the repository. Fixtures under test/ may use fake
/// paths; everything else must use `$HOME`, a repo-relative path, or a
/// placeholder.
/// `/home/user` is the placeholder the Linux proxy tests use for a fake home.
final _machineLocal = RegExp(
  r'(?:/Users/[A-Za-z0-9._-]+|'
  r'/home/(?!runner\b|ubuntu\b|responses\b|user\b)[A-Za-z0-9._-]+|'
  r'C:\\Users\\[A-Za-z0-9._-]+)',
);

const _roots = [
  'lib',
  'tool',
  'plugins',
  'core',
  'android',
  'ios',
  'macos',
  'linux',
  'windows',
  'AGENTS.md',
  '.agents',
];

const _skipSuffixes = {
  '.png',
  '.jpg',
  '.jpeg',
  '.gif',
  '.webp',
  '.ico',
  '.metadb',
  '.mmdb',
  '.dat',
  '.so',
  '.dylib',
  '.a',
  '.o',
  '.jar',
  '.aar',
  '.apk',
  '.exe',
  '.dll',
};

bool _shouldScan(String path) {
  if (path.contains('/generated/') ||
      path.contains('/Clash.Meta/') ||
      path.contains('/.dart_tool/') ||
      path.contains('/build/')) {
    return false;
  }
  // Test fixtures intentionally use fake absolute paths.
  if (path.startsWith('test/') || path.contains('/test/')) {
    return false;
  }
  final lower = path.toLowerCase();
  for (final suffix in _skipSuffixes) {
    if (lower.endsWith(suffix)) {
      return false;
    }
  }
  return true;
}

Iterable<File> _files() sync* {
  for (final root in _roots) {
    final entity = FileSystemEntity.typeSync(root);
    if (entity == FileSystemEntityType.notFound) {
      continue;
    }
    if (entity == FileSystemEntityType.file) {
      final file = File(root);
      if (_shouldScan(file.path)) {
        yield file;
      }
      continue;
    }
    for (final entry in Directory(root).listSync(recursive: true)) {
      if (entry is! File || !_shouldScan(entry.path)) {
        continue;
      }
      yield entry;
    }
  }
}

void main() {
  test('tracked sources do not embed machine-local absolute paths', () {
    final offenders = <String>[];
    for (final file in _files()) {
      late final String text;
      try {
        text = file.readAsStringSync();
      } on Object {
        continue;
      }
      final lines = text.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final match = _machineLocal.firstMatch(lines[i]);
        if (match == null) {
          continue;
        }
        offenders.add('${file.path}:${i + 1} — ${match[0]}');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Machine-local identifiers belong outside the repository. Use '
          '\$HOME, a repository-relative path, or a placeholder:\n'
          '${offenders.join('\n')}',
    );
  });
}
