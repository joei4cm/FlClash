import 'dart:io';

import 'package:test/test.dart';

/// Root always-on agent text must stay small: mechanical rules live in
/// `test/lint`, `tool/hooks`, and `lint_options.yaml`, not in AGENTS.md.
/// Ablation Task-1 medians tied at 9/10 for A/B/C; keep the always-on file near
/// condition C (~1 KB) so mechanical gates stay the source of truth.
const _maxAgentsBytes = 2000;

const _forbiddenRestatements = [
  'prefer_single_quotes',
  'require_trailing_commas',
  'sort_child_properties_last',
  'avoid_print',
  'prefer_const_constructors',
  'always_declare_return_types',
];

void main() {
  test('AGENTS.md stays within the always-on byte budget', () {
    final file = File('AGENTS.md');
    expect(file.existsSync(), isTrue);
    final bytes = file.lengthSync();
    expect(
      bytes,
      lessThanOrEqualTo(_maxAgentsBytes),
      reason:
          'AGENTS.md is $bytes bytes; keep it ≤$_maxAgentsBytes and put '
          'detail in on-demand `.agents/` docs or in executable checks.',
    );
  });

  test('AGENTS.md does not restate lint_options.yaml rule ids', () {
    final text = File('AGENTS.md').readAsStringSync();
    final hits = [
      for (final id in _forbiddenRestatements)
        if (text.contains(id)) id,
    ];
    expect(
      hits,
      isEmpty,
      reason:
          'Name `lint_options.yaml` once if needed; do not list analyzer '
          'rule ids in AGENTS.md. Offending ids: ${hits.join(', ')}',
    );
  });
}
