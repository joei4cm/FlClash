# AGENTS.md

Mechanical conventions are enforced by `lint_options.yaml`, `test/lint/`, and
`tool/hooks/`. Do not restate them.

## Judgment

- Implement scoped, low-risk requested changes directly; ask only when ambiguity,
  destructive impact, authority, or scope expansion could change the result.
- The request sets the scope. Unrequested cleanups are follow-ups. Edit surgically.
- Comments carry only what the code cannot say; never restate or narrate. Density
  is gated by `tool/hooks/comment_density.sh`.
- Start FlClash only via safe-mode (`make run`); kill only recorded pids, never by name.
- Desktop Core ownership is `lib/core/desktop/`; Android arbitration is `ServiceState`.
- Moving UI may drop at most one frame at start and none while moving (~8 ms @ 120 Hz).
- Before reporting done: `flutter pub get`, `flutter analyze --no-fatal-infos`, covering
  `flutter test`. Say which toolchain check was skipped.

## Domain skills

When the task is UI, load `.agents/skills/ui-work/SKILL.md` and `.agents/surfaces.md`.
When performance, load `.agents/skills/ui-performance/SKILL.md`. Mechanical shape/type
gates remain in `test/lint/`.
