import 'dart:io';

import 'models.dart';

final _tagPattern = RegExp(
  r'^v(\d+)\.(\d+)\.(\d+)(?:-(pre|rs)\.(\d+)(?:\+\d+)?)?$',
);

const _fieldSeparator = '\u001f';
const _recordSeparator = '\u001e';

/// A release tag that matches `vMAJOR.MINOR.PATCH[-(pre|rs).N[+M]]`.
///
/// Every other tag in the repository is ignored on purpose: `backup-pre-squash-*`
/// and similar bookkeeping tags would otherwise show up in the generated
/// changelog as fake version sections.
class VersionTag implements Comparable<VersionTag> {
  const VersionTag({
    required this.name,
    required this.major,
    required this.minor,
    required this.patch,
    this.channel,
    this.pre,
  });

  final String name;
  final int major;
  final int minor;
  final int patch;
  final String? channel;
  final int? pre;

  bool get isPrerelease => pre != null;

  String get version => '$major.$minor.$patch';

  static VersionTag? tryParse(String name) {
    final match = _tagPattern.firstMatch(name.trim());
    if (match == null) {
      return null;
    }
    return VersionTag(
      name: name.trim(),
      major: int.parse(match.group(1)!),
      minor: int.parse(match.group(2)!),
      patch: int.parse(match.group(3)!),
      channel: match.group(4),
      pre: match.group(5) == null ? null : int.parse(match.group(5)!),
    );
  }

  @override
  int compareTo(VersionTag other) {
    final byMajor = major.compareTo(other.major);
    if (byMajor != 0) {
      return byMajor;
    }
    final byMinor = minor.compareTo(other.minor);
    if (byMinor != 0) {
      return byMinor;
    }
    final byPatch = patch.compareTo(other.patch);
    if (byPatch != 0) {
      return byPatch;
    }
    if (pre == null && other.pre == null) {
      return 0;
    }
    if (pre == null) {
      return 1;
    }
    if (other.pre == null) {
      return -1;
    }
    final byChannel = (channel ?? '').compareTo(other.channel ?? '');
    if (byChannel != 0) {
      return byChannel;
    }
    return pre!.compareTo(other.pre!);
  }

  @override
  String toString() => name;
}

class GitException implements Exception {
  GitException(this.message);

  final String message;

  @override
  String toString() => message;
}

class Git {
  Git({this.workingDirectory});

  final String? workingDirectory;

  List<VersionTag> versionTags({String revision = 'HEAD'}) {
    final output = _run(['tag', '--merged', revision]);
    final tags = output
        .split('\n')
        .map(VersionTag.tryParse)
        .whereType<VersionTag>()
        .toList();
    tags.sort((a, b) => b.compareTo(a));
    return tags;
  }

  List<VersionTag> stableTags({String revision = 'HEAD'}) => versionTags(
    revision: revision,
  ).where((tag) => !tag.isPrerelease).toList();

  bool tagExists(String name) =>
      _run(['tag', '--list', name]).trim().isNotEmpty;

  /// Whether [name] is one of the tags [versionTags] would return.
  ///
  /// [tagExists] answers a different question — a tag on another branch exists
  /// but is not derivable here — so callers comparing against a built changelog
  /// want this one.
  bool tagIsReachable(String name, {String revision = 'HEAD'}) =>
      _run(['tag', '--merged', revision, '--list', name]).trim().isNotEmpty;

  String tagDate(String name) =>
      _run(['log', '-1', '--format=%cs', name]).trim();

  String head() => _run(['rev-parse', 'HEAD']).trim();

  List<RawCommit> commits({String? from, required String to}) {
    final range = from == null ? to : '$from..$to';
    final output = _run([
      'log',
      '--no-merges',
      '--format=%H$_fieldSeparator%s$_fieldSeparator%b$_recordSeparator',
      range,
    ]);
    return output
        .split(_recordSeparator)
        .map((record) => record.trim())
        .where((record) => record.isNotEmpty)
        .map((record) {
          final fields = record.split(_fieldSeparator);
          return RawCommit(
            hash: fields[0].trim(),
            subject: fields.length > 1 ? fields[1] : '',
            body: fields.length > 2 ? fields[2] : '',
          );
        })
        .toList();
  }

  String _run(List<String> arguments) {
    final result = Process.runSync(
      'git',
      arguments,
      workingDirectory: workingDirectory,
    );
    if (result.exitCode != 0) {
      throw GitException('git ${arguments.join(' ')} failed: ${result.stderr}');
    }
    return result.stdout as String;
  }
}
