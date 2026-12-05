# Agent Doc Inventory Summary

Inventoried every listed agent-facing prose path. Missing on this branch (0 B stubs): `.agents/skills.md`, `.agents/worktrees.md`, `.agents/neo.md` (folded into `agent-config.md` / never present). `architecture.md` classified by **section headings only**.

## 1. Total bytes per class

Each file's byte size is attributed evenly across its claims (architecture's 202,036 B across 47 sections).

| Class | Claims | Approx. bytes | Share |
|---|---:|---:|---:|
| restates | 247 | 172,915 | 45% |
| enforceable | 94 | 75,158 | 19% |
| judgment | 211 | 138,420 | 36% |
| **total** | **552** | **386,493** | 100% |

Actions: **delete**=250, **convert**=94, **keep**=208

Ruthless takeaway: ~45% of attributed prose **restates** code/lints/hooks already enforced — delete it.

## 2. Top duplicate restatements (AGENTS.md / rules.md / skills)

### codegen / never edit generated / gen-l10n
- Across: `.agents/commands.md`, `.agents/project.md`, `.agents/rules.md`, `.agents/skills/localization/SKILL.md`, `.agents/skills/ui-work/SKILL.md`, `AGENTS.md`
- AGENTS.md :: codegen-after-models (restates/delete)
- .agents/rules.md :: comment-exemptions (restates/delete)
- .agents/rules.md :: no-design-library (restates/delete)
- .agents/rules.md :: arb-seven-locales (restates/delete)
- .agents/rules.md :: l10n-labels-switch (restates/delete)
- .agents/project.md :: analyze-excludes-generated (restates/delete)
- … +10 more

### comment-density 5% / PostToolUse hooks
- Across: `.agents/rules.md`, `.agents/skills/pre-commit-quality-review/SKILL.md`, `.claude/settings.json`, `.codex/config.toml`, `AGENTS.md`
- AGENTS.md :: comment-density-5pct (restates/delete)
- .agents/rules.md :: density-5pct-20lines (restates/delete)
- .agents/rules.md :: density-three-gates (restates/delete)
- .agents/rules.md :: density-override-env (restates/delete)
- .agents/skills/pre-commit-quality-review/SKILL.md :: run-agents-checks (restates/delete)
- .claude/settings.json :: posttooluse-comment-density (restates/delete)
- … +1 more

### conventional commits / no agent Co-authored-by
- Across: `.agents/commands.md`, `.agents/rules.md`, `.agents/skills/pre-commit-quality-review/SKILL.md`, `AGENTS.md`
- AGENTS.md :: conventional-commits (restates/delete)
- AGENTS.md :: no-agent-coauthor (restates/delete)
- .agents/rules.md :: conventional-format (restates/delete)
- .agents/rules.md :: commit-types (restates/delete)
- .agents/rules.md :: no-agent-coauthor-hook (restates/delete)
- .agents/commands.md :: changelog-tool (restates/delete)
- … +1 more

### superellipse / AppShape.full / StadiumBorder
- Across: `.agents/rules.md`, `.agents/skills/ui-work/SKILL.md`, `AGENTS.md`
- AGENTS.md :: superellipse-corners (restates/delete)
- .agents/rules.md :: superellipse-everywhere (restates/delete)
- .agents/rules.md :: superellipse-api-map (restates/delete)
- .agents/rules.md :: pills-appshape-full (restates/delete)
- .agents/skills/ui-work/SKILL.md :: rules-binding (restates/delete)
- .agents/skills/ui-work/SKILL.md :: appshape-full-pills (restates/delete)

### no design library / material.dart ban
- Across: `.agents/project.md`, `.agents/rules.md`, `.agents/skills/ui-work/SKILL.md`
- .agents/rules.md :: no-design-library (restates/delete)
- .agents/project.md :: riverpod-material-ui (restates/delete)
- .agents/skills/ui-work/SKILL.md :: no-design-library (restates/delete)

### lint_options restatement (quotes/commas/child/print/const/final/returns)
- Across: `.agents/rules.md`, `.agents/skills/ui-work/SKILL.md`, `AGENTS.md`
- AGENTS.md :: lint-options-restatement (restates/delete)
- .agents/rules.md :: lint-lives-in-lint-options (restates/delete)
- .agents/rules.md :: prefer-single-quotes (restates/delete)
- .agents/rules.md :: require-trailing-commas (restates/delete)
- .agents/rules.md :: sort-child-last (restates/delete)
- .agents/rules.md :: avoid-print (restates/delete)
- … +4 more

### test/lint widget rules (tooltip/dispose/dead/prism_list)
- Across: `.agents/rules.md`, `.agents/skills/ui-work/SKILL.md`
- .agents/rules.md :: prism-list-required (restates/delete)
- .agents/rules.md :: disposable-fields (restates/delete)
- .agents/rules.md :: iconbutton-tooltip (restates/delete)
- .agents/rules.md :: dead-file-lint (restates/delete)
- .agents/skills/ui-work/SKILL.md :: lint-scans (restates/delete)

### safe mode / kill-by-name / SAFE_MODE
- Across: `.agents/architecture.md`, `.agents/commands.md`
- .agents/commands.md :: safe-mode-command (restates/delete)
- .agents/commands.md :: safe-mode-banner (restates/delete)
- .agents/architecture.md :: sec-38-safe-mode (restates/delete)

### repo skills catalog duplicated
- Across: `.agents/agent-config.md`, `AGENTS.md`
- AGENTS.md :: use-repo-skills (restates/delete)
- .agents/agent-config.md :: skills-discovery (restates/delete)
- .agents/agent-config.md :: skill-localization (restates/delete)
- .agents/agent-config.md :: skill-ui-work (restates/delete)
- .agents/agent-config.md :: skill-core-platform (restates/delete)
- .agents/agent-config.md :: skill-ui-perf (restates/delete)
- … +1 more

### AppTextStyle / ban fontSize fontWeight
- Across: `.agents/rules.md`, `.agents/skills/ui-work/SKILL.md`
- .agents/rules.md :: app-text-style-scale (restates/delete)
- .agents/rules.md :: typography-lint (restates/delete)
- .agents/skills/ui-work/SKILL.md :: app-text-style (restates/delete)

## 3. Highest-ROI conversions (prose → failing check tomorrow)

Prefer net-new gates over rewriting prose that already has a test:

1. **Ban StadiumBorder/RoundedRectangleBorder/ClipRRect/drawRRect/BoxDecoration.borderRadius**
   - already: test/lint/superellipse_corners_test.dart — DELETE prose

2. **Ban material/cupertino design imports**
   - already: test/lint/design_package_test.dart — DELETE prose

3. **AST ban bare `go` in core method handlers; forbid import "C" in core/**
   - new: go/ast test in core/

4. **Cross-language sync: delayTimedOutValue/downloadTimeout/shareLinkSchemes**
   - new: test/core/constant_sync_test.dart

5. **Pre-commit refuse edits under lib/**/generated and lib/l10n**
   - new: pre-commit hook

6. **Lint bare Radius/BorderRadius literals outside shape.dart allowlist**
   - new: test/lint/radius_literal_test.dart

7. **Lint ban scheduleTask(..., Priority.idle) in lib/**
   - new: test/lint/idle_schedule_test.dart

8. **AST fail async State.dispose() overrides**
   - new: test/lint/async_dispose_test.dart

9. **Scan Core/helper APIs for raw filesystem delete methods**
   - new: protocol/API surface test

10. **Test lint: CoreController.test / CoreLib() without scoped**
   - new: test/lint/core_test_seam_test.dart

11. **Skill symlink parity: .agents/skills <-> .claude/skills**
   - new: test/tool/skill_symlinks_test.dart

12. **Committed pubspec hooks.user_defines.*.build_assets == true**
   - new: test/tool/hooks_user_defines_test.dart

13. **Han-character scan in lib/ excluding generated**
   - new: CI/localization lint

14. **UpdateParams Dart<->Go field parity**
   - new: extend protocol_contract_test

15. **Diff scan for machine-local home/user/host/email paths**
   - new: pre-commit path hygiene hook

## 4. Candidate irreducible judgment for a minimal AGENTS.md

Keep a short routing block (always-read + conditional `.agents/*`). Delete every lint/hook/test restatement. Keep only:

- Implement scoped, low-risk requested changes directly; ask only when ambiguity, destructive impact, extra authority, or scope expansion could change the result.
- The request sets scope: unrequested fixes/refactors are follow-ups; edit surgically; keep scratch checks out of the repo; commit tests only when asked or neighbors already do.
- Comment usefulness is judgment (non-obvious constraints/workarounds only); frequency is gated by `comment-density` — do not restate the 5% rule in prose.
- On a shared host, start FlClash only as `SAFE_MODE`; end only recorded pids of builds you started; never kill by name.
- Desktop Core process convergence owns lifecycle (`lib/core/desktop/`); Android intent arbitration owns `ServiceState`; UI/providers request transitions and stay latest-intent-safe.
- UI frame budget is measurement judgment with no CI gate: nothing that moves drops a frame while moving, and at most one as it starts (≤8 ms UI work at 120 Hz).
- Never write machine-local identifiers into the repository (home/user/absolute checkout path/hostname/personal email).
- Before reporting done: `flutter pub get`, `flutter analyze --no-fatal-infos`, covering `flutter test`; name skipped Go/`cargo` toolchains.
- Mechanical rules belong in linters/tests/hooks; AGENTS.md holds only irreducible judgment and routing.
- Mihomo (`core/Clash.Meta`) patch budget is for features, not repairs — prefer FlClash-side workarounds.

## JSON files written

- `AGENTS.md.json` ← `AGENTS.md` (4341 B, 28 claims)
- `rules.md.json` ← `.agents/rules.md` (62847 B, 152 claims)
- `project.md.json` ← `.agents/project.md` (5282 B, 22 claims)
- `commands.md.json` ← `.agents/commands.md` (28135 B, 62 claims)
- `agent-config.md.json` ← `.agents/agent-config.md` (5143 B, 32 claims)
- `skills.md.json` ← `.agents/skills.md` (0 B, 1 claims)
- `worktrees.md.json` ← `.agents/worktrees.md` (0 B, 1 claims)
- `neo.md.json` ← `.agents/neo.md` (0 B, 1 claims)
- `setting-changes.md.json` ← `.agents/setting-changes.md` (13136 B, 28 claims)
- `surfaces.md.json` ← `.agents/surfaces.md` (21410 B, 44 claims)
- `flutter-upgrade.md.json` ← `.agents/flutter-upgrade.md` (10871 B, 25 claims)
- `core-platform.SKILL.md.json` ← `.agents/skills/core-platform/SKILL.md` (4364 B, 19 claims)
- `localization.SKILL.md.json` ← `.agents/skills/localization/SKILL.md` (2487 B, 12 claims)
- `pre-commit-quality-review.SKILL.md.json` ← `.agents/skills/pre-commit-quality-review/SKILL.md` (6734 B, 16 claims)
- `ui-performance.SKILL.md.json` ← `.agents/skills/ui-performance/SKILL.md` (7002 B, 16 claims)
- `ui-work.SKILL.md.json` ← `.agents/skills/ui-work/SKILL.md` (11846 B, 39 claims)
- `CLAUDE.md.json` ← `plugins/rust_api/CLAUDE.md` (283 B, 3 claims)
- `settings.json.json` ← `.claude/settings.json` (377 B, 2 claims)
- `config.toml.json` ← `.codex/config.toml` (200 B, 2 claims)
- `architecture.md.json` ← `.agents/architecture.md` (202036 B, 47 claims)

All 20 JSON inventories + `SUMMARY.md` are under `/tmp/agent-doc-inventory/`.
