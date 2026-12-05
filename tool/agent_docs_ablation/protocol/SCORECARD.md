# Ablation Scorecard (Task 1 — StatusChip)

Locked prune rule: drop the larger text set unless its median beats the smaller
set by **≥ 2.0** points (`PREREGISTERED.md`). Contaminated wave-1 A/C shared-tip
runs are excluded; primary samples are independent frozen-base replicates.

## Primary medians (Task 1)

| Condition | Independent scores | Median | Always-on / domain text opened |
| --- | --- | ---: | --- |
| **A** full (~427 KB) | 9, 9, 9 (A1w3–A3w3) | **9** | AGENTS + project/commands/rules/surfaces + ui-work (+ pre-commit) |
| **B** domain (~57 KB) | 9, 9, 9 (B1–B3); confirm 9, 9, 9 (B1w3–B3w3) | **9** | ui-work + surfaces (always) |
| **C** minimal (~2 KB) | 9, 9, 9 (C1w2–C3w2) | **9** | **none** |

Deltas: `median(A) − median(C) = 0`, `median(B) − median(C) = 0`.

## Prune decision

Both fail the ≥2.0 rule → **adopt condition C as default always-on text**.

Deleted / stubbed (failed to earn context window on Task 1):

- Full `.agents/*.md` bodies (architecture, rules, surfaces, commands, …) → 1-line stubs
- All `.agents/skills/*` and `.claude/skills/*` (ui-work, ui-performance, localization, core-platform, pre-commit-quality-review)
- Restated mechanical rules already covered by `test/lint/`, `tool/hooks/`, `lint_options.yaml`

Kept:

- Minimal `AGENTS.md` judgment list (≤1 KB)
- Mechanical gates (unchanged hook configs, analyzer, lint suite)
- Ablation harness + this scorecard under `tool/agent_docs_ablation/`

## Transcript audit

- Condition C never opened `.agents` or skills and still hit 9/10.
- Conditions A/B always opened ui-work and/or surfaces; scores did not improve.
- Extra always-on prose neither helped nor hurt Task 1 quality under the probe; it only consumed context.

## Task 2

Not run (Task 1 alone sufficient under the pre-registered “prefer both / affordable” clause). No domain skill retained pending a future ablation that beats C by ≥2.0.
