# Agent-rule enforcement map

Inventory of which rules in `AGENTS.md` (Highest Priority) and `.agents/rules.md`
are already gated by mechanical checks, and which remain prose-only.

**Sources checked**

| Mechanism | Paths |
| --- | --- |
| Lint suite | `test/lint/*.dart` (run by CI via `dart run tool/test.dart`, which bundles all of `test/`) |
| Git hooks | `tool/hooks/comment_density.sh`, `tool/hooks/commit_msg.sh`; wired in `.pre-commit-config.yaml`; hook behavior tested by `tool/hooks/*_test.sh` (CI: `bash tool/hooks/test.sh`) |
| Analyzer | `lint_options.yaml` ← included by root + plugin `analysis_options.yaml`; CI: `flutter analyze --no-fatal-infos` |
| Format | CI + pre-commit: `dart format --output=none --set-exit-if-changed lib test tool plugins` |
| Other CI (`.github/workflows/build.yaml`) | coverage (`tool/check_coverage.dart`), Go core (`gofmt`/`go test`/`go vet` + Android vet), plugins (`tool/check_plugins.sh`), Rust (`cargo fmt`/`cargo test`), changelog verify on `main`/tags, desktop/Android build jobs |
| Not in CI (doc drift) | `make strip-check` / `tool/strip_check.sh` — claimed in rules.md as CI-run; only local/Makefile today. Forms are still gated by `test/lint/rs_feature_forms_test.dart`. |

**Legend**

- **ENFORCED** — a gate fails the commit/CI/test when the rule is broken (path listed).
- **PARTIAL** — some of the rule is gated; judgment, process, or named sub-bullets are not.
- **UNENFORCED** — no mechanical gate; agents/reviewers must follow prose.

Behavioral unit/widget tests that pin *current* behavior (e.g. `test/core/desktop/lifecycle_test.dart`) are noted under PARTIAL where they reduce drift, but they do not structurally ban the antipattern the rule warns about.

---

## AGENTS.md — Highest Priority Rules

### 1. Implement scoped low-risk changes directly; no brainstorming/plans/confirmation theatre

**UNENFORCED**

Process guidance for agents. No test, hook, analyzer rule, or CI check can detect “asked for confirmation unnecessarily.”

### 2. Request sets the scope; surgical edits; no scratch in repo; tests only when asked/neighbouring

**PARTIAL**

| Covered | Not covered |
| --- | --- |
| Scratch / coordination marks in tracked files: `test/lint/internal_marks_test.dart` | Unrequested refactors, “drive-by” cleanups, committing scratch checks that do not match internal-mark patterns |
| Comment-density discourages narrative dump diffs: `tool/hooks/comment_density.sh` | Whether a change was in-scope for the request |

### 3. Comments earn their keep; comment-density ≤5% standalone on added lines

**PARTIAL**

| Covered | Not covered |
| --- | --- |
| Frequency ceiling: `tool/hooks/comment_density.sh` (pre-commit `comment-density`; also PostToolUse in `.claude/settings.json` / `.codex/config.toml`); pinned by `tool/hooks/comment_density_test.sh` → CI `tool/hooks/test.sh` | Usefulness judgment (no restating, no narration, no commented-out code, prefer structure) — review-only, as rules.md states |

AGENTS.md one-liner can keep pointing at the hook; the density half is ENFORCED.

### 4. Start FlClash only as safe-mode; kill only recorded pids; never kill by name

**PARTIAL**

| Covered | Not covered |
| --- | --- |
| `make run` only emits a safe-mode define: `test/tool/makefile_test.dart` (`run starts only a safe mode build`) | Agent shell habit (`pkill`/`killall`/path patterns); recording pids; verifying `ps` before kill |

### 5. Use `flutter test` not `dart test`; codegen after model/provider/schema changes; never edit generated

**PARTIAL**

| Covered | Not covered |
| --- | --- |
| Generated trees excluded from analyzer: `analysis_options.yaml` (`lib/l10n/**`, `lib/**/generated/**`) | No gate that fails a hand-edit of generated output |
| Root test entry is Flutter: CI/`Makefile` use `tool/test.dart` → `flutter test` | An agent running bare `dart test` at repo root is not blocked |
| Plugin `setup_hooks` deliberately uses `dart test` (documented exception) | Regenerating after model/provider/schema edits is process-only |

### 6. Desktop Core ownership in `lib/core/desktop/`; Android arbitration in `ServiceState`; latest-intent-safe

**PARTIAL**

| Covered | Not covered |
| --- | --- |
| Behavioral pin of `DesktopCoreLifecycle` / leases: `test/core/desktop/lifecycle_test.dart` (+ related core/manager/provider tests) | Structural ban on starting/killing Core from providers/widgets/managers |
| UI must not reach `coreController` / `globalState.container`: `test/lint/ui_layer_singleton_test.dart` | Android `ServiceState` / `RunState` / BroadcastReceiver invariants as static scans |
| | “Latest-intent-safe” coalescing as a lint |

### 7. Conventional Commits; no agent `Co-authored-by`; follow-ups as regular commits

**ENFORCED** (format + agent trailer) / **PARTIAL** (fixup policy)

| Covered | Not covered |
| --- | --- |
| Subject shape, length, lower-case start, no trailing period: `tool/hooks/commit_msg.sh` (commit-msg stage) | “Write what the change does” quality of wording |
| Agent `Co-authored-by` rejected: same hook | Fixup-only-when-asked; stable-tag closes fixups — process |
| Changelog trailer shape (`Changelog-Type`, ban locale trailers, `BREAKING CHANGE` with `!`): same hook; CI `tool/changelog.dart verify` on `main`/tags | Soft note (non-blocking) when `feat`/`fix`/`perf` omit `Changelog:` |

### 8. Never write machine-local identifiers into the repository

**UNENFORCED**

No scan for home dirs, absolute checkouts, hostnames, or personal emails in tracked files. (Internal coordination marks are a different gate: `test/lint/internal_marks_test.dart`.)

### 9. Round every corner with a superellipse (`prism_ui` / `AppShape`)

**ENFORCED** — `test/lint/superellipse_corners_test.dart`  
(bans `RoundedRectangleBorder`, `StadiumBorder`, `ClipRRect`, `drawRRect`, `BoxDecoration`/`InkWell` `borderRadius:`, etc. under `lib/`)

### 10. UI frame budget (≤1 missed vsync at start; none while moving; ~8 ms @ 120 Hz)

**PARTIAL** (rules.md itself: “No gate checks this section”)

| Covered | Not covered |
| --- | --- |
| Lazy lists must use prism list APIs: `test/lint/prism_list_test.dart` | Frame timing, rebuild/repaint discipline, ArrivalHold, isolate offload, blur/opacity costs, measurement bar |
| Adjacent UI lints that help frames indirectly: `test/lint/scaffold_bottom_inset_test.dart`, `sheet_scroll_controller_test.dart`, `reorder_proxy_decorator_test.dart` | `scheduleTask(..., Priority.idle)` ban, `ListView(children:)` for growing data, etc. |

### 11. Follow `lint_options.yaml` (quotes, trailing commas, `child:` last, no `print`, const/final, return types, …)

**ENFORCED** — `lint_options.yaml` + CI `flutter analyze --no-fatal-infos` (+ pre-push hook).  
Also: `dart format` gate in CI/pre-commit.

### 12. Before reporting done: `flutter pub get`, `flutter analyze --no-fatal-infos`, covering `flutter test`; say when Go/cargo skipped

**PARTIAL**

| Covered | Not covered |
| --- | --- |
| Same commands in CI for landed changes | Agent “done” checklist on a local session |
| | Explicit “skipped toolchain X” reporting |

---

## `.agents/rules.md` — major sections

### Dart and Flutter Style

**PARTIAL** overall.

| Sub-rule | Status | Path |
| --- | --- | --- |
| Non-default analyzer rules listed in section | **ENFORCED** | `lint_options.yaml` → analyze |
| `MessageException` for user-facing throws | **PARTIAL** | `only_throw_errors` bans bare `String` throws; choosing `MessageException` vs other `Exception` is convention/tests, not a lint |
| Corner Radius / superellipse | **ENFORCED** | `test/lint/superellipse_corners_test.dart` |
| Typography (`AppTextStyle`; ban `textTheme` / raw `fontSize`/`fontWeight`) | **PARTIAL** | `test/lint/typography_test.dart` covers tokens; app-bar placement / leading-edge rules are prose |
| Text Field Suggestions | **ENFORCED** | `test/lint/text_field_suggestions_test.dart` |
| Text Selection Menu | **UNENFORCED** | No lint for `TextSelectionMenu` / toolbar choice |
| Length Units (dp not px in `lib/`/`test/`) | **ENFORCED** | `test/lint/length_unit_test.dart` |
| Format before analyze | **ENFORCED** | CI + pre-commit `dart format` |
| Analyzer excludes (`build/**`, `lib/l10n/**`, generated, plugins, platform runners) | **ENFORCED** | `analysis_options.yaml` (config itself) |

**Also present in lint suite, documented more in architecture / project docs than this section:**  
`design_package_test.dart`, `material_icons_test.dart`, `filled_button_glyphs_test.dart`, `circular_progress_test.dart`, `ui_layering_test.dart`, `platform_layering_test.dart`, `ui_layer_singleton_test.dart`.

### Comments

**PARTIAL** — same split as AGENTS #3.

| Sub-rule | Status | Path |
| --- | --- | --- |
| Density ≤5% / min 20 added lines | **ENFORCED** | `tool/hooks/comment_density.sh` (+ tests; CI hooks job) |
| What a comment must earn / where knowledge belongs | **UNENFORCED** | Review / agent judgment |

### Core API Safety

**PARTIAL** (thin mechanical surface; most bullets are design rationale).

| Sub-rule | Status | Path / note |
| --- | --- | --- |
| Prefer FlClash-side fixes over mihomo submodule patches | **UNENFORCED** | Review |
| No direct FS deletion via Core/helper IPC | **UNENFORCED** | No API-shape scan |
| IPC peer uid / Windows PID checks | **PARTIAL** | Covered by Rust/Dart tests & reviews, not a “rule lint” |
| Shared `CoreMethodCall`/`Response` envelope | **PARTIAL** | `test/core/protocol_contract_test.dart` (+ related) |
| Event queue tiers / `enqueueState` / `logDeliveryError` / handler goroutine rules / dialer hooks / `AllProxies` / `selectMu` / delay-test timeouts / geo update guards / applyConfig rollback / Android `init` | **UNENFORCED** as static policy; some behavior in `core/` Go tests + Dart contract tests | CI: `CGO_ENABLED=0 go test .`, `go vet`, Android `go vet` |
| “No cgo in `core/`” | **PARTIAL / doc drift** | `core/timezone/timezone_android.go` already `import "C"`. CI still runs `CGO_ENABLED=0` vet/test, which constrains *new* cgo that breaks that path, but there is no allowlist gate |

### Lifecycle Rules

**PARTIAL**

| Sub-rule | Status | Path / note |
| --- | --- | --- |
| `BootGuard` / graded recovery | **PARTIAL** | Behavior tests exist; platform-gating is code + tests, not a lint |
| Desktop process ownership (`DesktopCoreLifecycle` / `CoreProcessLease`) | **PARTIAL** | `test/core/desktop/lifecycle_test.dart`; no call-site ban outside `lib/core/desktop/` |
| Android MethodChannel optimistic + `ServiceState` arbitration / `RunState` / receivers | **UNENFORCED** as static scan | Native/Android unit tests in CI job |
| `RoutedProbe` / presentation smoothing / safe mode ownership | **PARTIAL** | Provider/widget tests; `safeModeProvider` overrides in tests |
| Tray idempotency / ordering / capabilities | **PARTIAL** | `test/common/tray_*`, fake tray host |
| SSID opt-in / permission / off-platform-thread | **PARTIAL** | Manager/plugin tests; no “second consumer must widen gate” lint |
| Android DNS `NetworkObserver` / undeduped `onLosing` | **UNENFORCED** | Prose + native tests if any |

### UI Frame Budget (+ UI Isolate Work)

**PARTIAL** — section explicitly says no overall gate.

| Sub-rule | Status | Path |
| --- | --- | --- |
| Lazy lists via `prism_ui` list APIs | **ENFORCED** | `test/lint/prism_list_test.dart` |
| Rebuild/repaint/ArrivalHold/isolate/Rust rope/etc. | **UNENFORCED** | Skill + measurement; some widget repaint tests exist but do not gate the policy |
| Ban `scheduleTask(..., Priority.idle)` | **UNENFORCED** | Easy lint candidate |
| Growing-data work off UI isolate | **UNENFORCED** | Judgment |

### Testing Rules

**PARTIAL** — several bullets already have dedicated lints; many remain convention.

| Sub-rule | Status | Path |
| --- | --- | --- |
| No coverage accounting for `core/` | **ENFORCED** (by exclusion) | `tool/check_coverage.dart` group floors + analyzer/coverage setup |
| Go wrapper still tested/vetted | **ENFORCED** | CI Go core job |
| Coverage floors + every measured group needs a floor | **ENFORCED** | CI `dart run tool/check_coverage.dart … 75` |
| Prefer `CoreController.scoped` over `.test` | **UNENFORCED** | Convention |
| Shared isolate / `useAppPaths` / `mockPreferences` / `CoreLib.scoped` / autolaunch seams | **UNENFORCED** as lint | Documented; helpers exist |
| Disposable fields released | **ENFORCED** | `test/lint/disposable_field_test.dart` |
| `IconButton` / `CommonIconButton` tooltip | **ENFORCED** | `test/lint/icon_button_tooltip_test.dart` |
| Dead top-level files | **ENFORCED** | `test/lint/dead_file_test.dart` |
| Scaffold `bottomInset` / no bare `BottomInsetScope.of` outside prism | **ENFORCED** | `test/lint/scaffold_bottom_inset_test.dart` |
| Reorder proxy decorator | **ENFORCED** | `test/lint/reorder_proxy_decorator_test.dart` |
| Sheet scroll controllers hand drags to sheet | **ENFORCED** | `test/lint/sheet_scroll_controller_test.dart` |
| No `await` before `super.dispose()` / no `async dispose` | **UNENFORCED** | Easy lint candidate |
| `pumpAndSettle` vs `EditorView`; freezed `any()`; json round-trip; etc. | **UNENFORCED** | Convention |
| Platform layout seams (`isDesktop` params, `AppTray.forPlatform`, …) | **PARTIAL** | Tests like `window_header_test.dart`; not a repo-wide lint |

### Running the App Locally

**PARTIAL** — same as AGENTS #4 (`makefile_test` for `make run` safe mode only).

### Commit Messages

**ENFORCED** for mechanical parts — `tool/hooks/commit_msg.sh` + `tool/hooks/commit_msg_test.sh` (CI hooks job); changelog verify on `main`/tags.

**UNENFORCED:** fixup policy, “write what the change does” prose quality, soft Changelog reminder (warn-only).

### Migrations

**UNENFORCED**

“Upgrade from last release tag”, single DB step per release, `_upgrades` in `migration.dart` — process + careful tests when someone writes a migration; no gate that a new legacy reader checked `git tag --contains`.

### rsFeature

**PARTIAL**

| Sub-rule | Status | Path |
| --- | --- | --- |
| Only three stripable forms | **ENFORCED** | `test/lint/rs_feature_forms_test.dart` (+ `test/tool/strip_rs_feature_test.dart`) |
| Scratch strip + analyze (`make strip-check`) | **UNENFORCED in CI** | `tool/strip_check.sh` / Makefile only — **doc drift** vs “which CI runs” |

### Generated Code

**PARTIAL**

| Sub-rule | Status | Path |
| --- | --- | --- |
| Do not hand-edit generated trees | **UNENFORCED** | No dirty/regen gate |
| Ban Material/Cupertino design packages | **ENFORCED** | `test/lint/design_package_test.dart` |
| ARB key parity / no `Intl.message(` / placeholder order | **ENFORCED** | `test/lint/dynamic_message_key_test.dart` |
| Regenerate after schema/model/provider changes | **UNENFORCED** | Process |

---

## Quick matrix: AGENTS Highest Priority

| # | Rule (short) | Status | Primary gate |
| --- | --- | --- | --- |
| 1 | Scoped change / no process theatre | UNENFORCED | — |
| 2 | Request sets scope / no scratch | PARTIAL | `internal_marks_test.dart`, density hook |
| 3 | Comments / density | PARTIAL | `comment_density.sh` |
| 4 | Safe mode / pid-only kill | PARTIAL | `makefile_test.dart` (safe mode only) |
| 5 | `flutter test` / codegen / no edit generated | PARTIAL | analyze excludes; CI test runner |
| 6 | Lifecycle ownership | PARTIAL | lifecycle tests + `ui_layer_singleton_test.dart` |
| 7 | Commits / no agent co-author | ENFORCED* | `commit_msg.sh` (*fixup policy UNENFORCED) |
| 8 | Machine-local identifiers | UNENFORCED | — |
| 9 | Superellipse corners | ENFORCED | `superellipse_corners_test.dart` |
| 10 | UI frame budget | PARTIAL | `prism_list_test.dart` (+ related UI lints) |
| 11 | `lint_options.yaml` | ENFORCED | analyze + format |
| 12 | Done checklist | PARTIAL | CI only |

---

## Existing `test/lint/` inventory (for cross-ref)

| File | Enforces |
| --- | --- |
| `superellipse_corners_test.dart` | No circular corner APIs in `lib/` |
| `typography_test.dart` | `AppTextStyle`; no `textTheme` / raw size/weight |
| `text_field_suggestions_test.dart` | No `enableSuggestions: false` / `visiblePassword` outside secrets |
| `length_unit_test.dart` | No `N px` in `lib/`/`test/` |
| `prism_list_test.dart` | No Flutter/super_list lazy lists outside allowlist |
| `disposable_field_test.dart` | Owned controllers/notifiers disposed |
| `icon_button_tooltip_test.dart` | `CommonIconButton` has tooltip |
| `dead_file_test.dart` | No orphan top-level lib files |
| `scaffold_bottom_inset_test.dart` | Bottom inset / scope rules |
| `reorder_proxy_decorator_test.dart` | `commonProxyDecorator` on reorderables |
| `sheet_scroll_controller_test.dart` | No plain `ScrollController` / `primary: false` that steal sheet drags |
| `rs_feature_forms_test.dart` | `rsFeature` only in stripable forms |
| `dynamic_message_key_test.dart` | ARB parity; no dynamic `Intl.message` |
| `design_package_test.dart` | No material/cupertino design imports |
| `material_icons_test.dart` | No `Icons.*` / `AnimatedIcons.*` |
| `filled_button_glyphs_test.dart` | Filled buttons use filled glyphs |
| `circular_progress_test.dart` | Use `ActivityIndicator` not `CircularProgressIndicator` |
| `ui_layering_test.dart` | `lib/ui` stays UI-layer |
| `ui_layer_singleton_test.dart` | UI never touches `coreController` / `globalState.container` |
| `platform_layering_test.dart` | common barrel / platform import boundaries |
| `internal_marks_test.dart` | No internal coordination marks in tracked tree |

---

## Smallest set of NEW mechanical checks (max prose deleted)

Prefer few gates that match existing style (`test/lint/*_test.dart` scanners or `tool/hooks/*.sh` + `*_test.sh`). Ordered by prose removable ÷ implementation cost.

### 1. `test/lint/ui_frame_antipatterns_test.dart` (or extend `prism_list_test.dart`)

**Ban (regex, `lib/`):**

- `scheduleTask(` … `Priority.idle` (rules already name this exact defect)
- Optionally: `ListView(` with a `children:` argument outside a small allowlist (eager growing lists)

**Deletes / collapses:** several UI Frame Budget bullets (~15–40 lines) into “see lint”; AGENTS #10 stays a one-liner pointing at the suite.

### 2. `test/lint/core_process_ownership_test.dart`

**Ban outside allowlist** (`lib/core/desktop/**`, maybe `lib/core/service.dart`):

- `DesktopCoreLifecycle(`
- `Process.start` aimed at Core / `FlClashCore` path construction used to spawn

**Deletes / collapses:** AGENTS #6 ownership sentence + Lifecycle “do not start/kill from providers/widgets…” bullet into a pointer. Complements existing behavioral tests.

### 3. `test/lint/machine_local_paths_test.dart` (or `tool/hooks/machine_local.sh` on pre-commit)

**Fail tracked text files** matching:

- `/Users/`, `/home/<name>/` (allow `/home/runner`, `/home/responses` fixtures, documented placeholders)
- Absolute checkout roots if detectable
- Personal `user@` emails outside `AUTHORS`/license allowlists

**Deletes:** AGENTS #8 body (keep one line + path). High priority visibility, tiny test.

### 4. Generated-tree integrity — `tool/hooks/generated_paths.sh` or CI step

**Minimal version:** pre-commit / CI fails if staged/changed paths under `lib/l10n/`, `lib/**/generated/` appear without a paired change to sources (`arb/`, models, providers, schema) *or* without `GENERATED` marker — simpler still: **`make gen-check`** that runs codegen in a temp tree and `git diff --exit-code` on generated outputs (expensive; maybe CI-only weekly or on those paths).

**Deletes:** Generated Code “do not manually edit” + AGENTS #5 generated clause → pointer. Largest *Generated* prose win.

### 5. `test/lint/async_dispose_test.dart`

**Ban in `lib/`:** `Future<void> dispose() async`, or `await` before `super.dispose()` inside `dispose()`.

**Deletes:** the Testing Rules dispose paragraph (~6 lines). Trivial scanner, high bug value.

### 6. Wire existing `make strip-check` into CI (one step in `build.yaml` Dart job)

Not a new checker — closes doc drift. Then rsFeature section can say “forms lint + CI strip-check” and drop hedging.

**Optional 7 (smaller):** `test/lint/core_controller_seam_test.dart` — fail new `CoreController.test(` in `test/` (allowlist old call sites). Shrinks one Testing Rules paragraph.

---

### What *not* to automate first

- **Core API Safety** narrative (queues, `selectMu`, delay deadlines, …): needs targeted Go/Dart regression tests per incident, not a style lint; a mega-scanner would duplicate mihomo knowledge and rot.
- **Comment usefulness**, **scoped-change process**, **kill-by-pid agent habit**, **Migrations from last release**: judgment/process; density + internal_marks already cover the automatable edges.
- **Full UI frame budget timing**: requires device measurement; keep skill + “no gate” honesty unless adding Impeller/integration benchmarks (large, not a lint).

---

## Suggested doc trim once the small set lands

After (1)–(6):

| Doc location | Trim to |
| --- | --- |
| AGENTS #8 machine-local | One line → `test/lint/machine_local_paths_test.dart` |
| AGENTS #6 ownership | One line → ownership lint + `lib/core/desktop/` |
| AGENTS #10 / rules UI Frame Budget list | Keep measurement bar; replace antipattern bullets with lint pointers |
| rules Testing `dispose` | Delete paragraph; link lint |
| rules Generated “do not edit” | Point at gen-check / hook |
| rules rsFeature “CI runs strip-check” | True once CI wired |

Keep long Core API / Lifecycle *rationale* where it teaches *why*; only delete bullets that become redundant with a failing test message.
