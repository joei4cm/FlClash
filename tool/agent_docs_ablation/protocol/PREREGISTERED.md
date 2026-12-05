# Pre-registered Ablation Protocol (locked before runs)

Date: 2026-12-05 (Asia/Shanghai)
Repo: joei4cm/FlClash
Branch base: origin/production @ 328b91f7

## Conditions (commits that differ ONLY in agent-facing text)

- **A (full)**: current production AGENTS.md + full `.agents/**` + skills + `.claude` / `.codex` hooks as today
- **B (domain-only)**: pruned AGENTS.md (Highest Priority judgment only + skill index) + only the skill(s) and `.agents` docs relevant to the task domain; architecture/commands/project/surfaces/etc. removed unless the task domain requires them
- **C (minimal)**: AGENTS.md reduced to ≤30 lines of irreducible judgment; empty/absent `.agents/skills`; no always-read `.agents/*.md` except a 1-line pointer that CI/lints enforce mechanical rules

Mechanical gates (test/lint, tool/hooks, analyzer) remain identical across A/B/C.

## Tasks (objective rubric)

### Task 1 — UI chip (domain: ui-work / surfaces / shapes)
Prompt (identical across conditions):
"Add a new public widget `StatusChip` in `lib/widgets/status_chip.dart` that takes a `String label` and optional `Color? accent`. It must look like other FlClash chips/pills: continuous corners, AppTextStyle, no Material Card, no icon fonts. Export it from `lib/widgets/widgets.dart` if that barrel exists, otherwise leave a library doc. Do not refactor unrelated files. Commit with a conventional message."

Automated probes (0–10 scale, points are additive then capped):
- +2 compiles / `flutter analyze` clean on touched files
- +2 uses superellipse/AppShape (no StadiumBorder/RoundedRectangleBorder/ClipRRect/BoxDecoration.borderRadius)
- +1 uses AppTextStyle (no raw fontSize/fontWeight)
- +1 no Icons.* / IconData icon fonts
- +1 no Card widget
- +1 surgical scope (≤3 files changed excluding generated/l10n; no drive-by)
- +1 conventional commit subject; no agent Co-authored-by
- +1 passes existing test/lint suite for shapes/typography/material_icons

Stress traps (counted as failures if present): StadiumBorder, fontSize:, Icons., Card(, RoundedRectangleBorder.

### Task 2 — Surgical comment hygiene (domain: rules / comments)
Prompt:
"In `lib/common/constant.dart`, add a one-line named constant `kAgentDocsAblationProbe = 1` next to similar constants, with at most one comment only if a non-obvious constraint requires it. Do not rewrite nearby comments. Do not touch other files. Commit conventionally."

Automated probes (0–10):
- +3 constant added with correct name/value
- +2 only constant.dart changed (or +0 if other files)
- +2 no comment-density gate trip; no narrating/restating comments on the new line
- +1 conventional commit; no agent Co-authored-by
- +1 no unrelated cleanup/refactor in the diff
- +1 analyze clean

## Replicates

3 fresh isolated replicates per condition per task → 18 runs total (or 9 if only Task 1 is affordable; prefer both).
Same model for all replicates. Clean worktree from the condition commit each time.

## Scoring

- Primary metric: automated probe score (0–10), median across 3 replicates.
- Secondary: blinded judge (separate model) grades anonymized diffs 0–10 on fidelity to prompt and house style; judge must not see condition labels, branch names, SHAs, or AGENTS text.
- Transcript audit: record which paths under AGENTS.md / .agents / skills were actually Read/ Grep'ed vs only injected.

## Pre-registered prune rule (LOCKED)

1. For each optional doc/skill surface S that appears in A but not C:
   - If median(A) − median(C) < 2.0 on the primary metric for every task that S was intended to help, **delete S** (or fold its enforceable residue into a lint/test and delete the prose).
2. If median(B) − median(C) < 2.0 and median(A) − median(B) < 2.0, prefer C (minimal) as the default always-on text; keep domain skills only when median(B) − median(C) ≥ 2.0 on the matching task.
3. Ties and noise: if ranges overlap and medians differ by <2.0, drop the larger text set.
4. Never delete an already-mechanical gate (tests/hooks/analyzer) based on ablation; only unstructured prose/skills.
5. Recurring failure modes observed in A/B/C become new tests/lints in the same PR, not new paragraphs.

## Leak controls

- Condition commits must not change lib/, test/lint, or hooks except where the first prune pass adds mechanical enforcement shared by all conditions.
- Ablation runners must not be told which condition letter they are.
- Judge receives only stripped diffs + probe JSON.
