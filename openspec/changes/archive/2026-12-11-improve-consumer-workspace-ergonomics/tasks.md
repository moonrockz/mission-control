# Tasks

Tracking: GitHub issue [#148](https://github.com/moonrockz/mission-control/issues/148) (standard flow).

## 1. Uniform CLI group help

- [x] 1.1 Add typed `HelpTarget` (`TopLevel`, `Group(Noun)`, `CommandHelp(Command)`) and pure `Command::parse_help` in `pkgs/contracts/contract.mbt` covering `<group> help`, `<group> --help`, `<group> -h`, `help <group>`, and `help <command>` (while preserving `desktop <folder>`, `MissingVerb` for bare nouns, and `UnknownCommand` for `help <unknown>`); verify with unit tests in `pkgs/contracts/contract_wbtest.mbt` on `wasm` and `native`.
- [x] 1.2 Wire `Command::parse_help` in `apps/cli/command/execute.mbt` and `apps/cli/command/usage.mbt` so explicit help forms print to stdout and exit `0` while bare groups and unknown help targets exit `2` on stderr; verify with tests in `apps/cli/command/command_test.mbt` on `wasm` and `native`.

## 2. Automatic `openspec/` discovery in `kb validate`

- [x] 2.1 Update `is_openspec_root` (`apps/cli/command/paths.mbt`) to require directory name `openspec` with `specs/`, `changes/`, or `config.yaml`, update `roots_of` (`apps/cli/command/validate.mbt`) to check direct child `dir/openspec` before any ancestor walk, and automatically activate the built-in `openspec` profile on the policy root layer when an OpenSpec tree is discovered (preserving the existing `no OKF bundle is at or above` error text when none is found); update `apps/cli/command/validate_test.mbt:222-237` and add tests for `kb validate openspec`, `kb validate .`, decoy non-`openspec` ancestor, single OpenSpec file without `--use`, and mixed OKF + OpenSpec parity on `wasm` and `native`.

## 3. Clean `Problems` on non-OKF consumer workspaces

- [x] 3.1 Update `check_missing_description` in `pkgs/okf/rules.mbt` to inspect only concepts with written frontmatter (`doc.written_metadata() is Some(_)`) and verify with unit/acceptance tests in `pkgs/okf/` and `tests/okf-acceptance/` that written concepts without `description` still warn while profile-derived OpenSpec documents emit zero `concept-missing-description` findings on `wasm` and `native`.
- [x] 3.2 Extend `should_skip_walk_dir` in `pkgs/server/scorecards.mbt` with `.agents`, `.claude`, `.codex`, `.cursor`, `.gemini`, `.grok`, `.opencode`, `.github`, `.beads`, `.bsp`, `.bloop`, and `.metals`, and gate `markdown_paths_outside_bundles` in `pkgs/server/problems.mbt` / `pkgs/server/analysis_executor.mbt` on having at least one OKF bundle; verify with tests in `pkgs/server/operations_wbtest.mbt` and `pkgs/server/analysis_cache_wbtest.mbt` covering OpenSpec-only workspaces, skipped hidden tooling dirs, and OKF-bundle stray reporting on `wasm` and `native`.

## 4. Direct problem-link navigation in the web UI

- [x] 4.1 Fix async source-line scrolling and drawer-open destination loading in `apps/web/state/model.mbt`, `apps/web/state/scoring.mbt`, and `apps/web/state/problems.mbt` so `DocumentTextRead` replays `ScrollToSourceLine` for `focused_source_line`, and opening/viewing the `Problems` drawer calls `ensure_intent`, `ensure_knowledge`, and `ensure_products` only while the drawer is open; verify with pure state tests in `apps/web/state/problems_wbtest.mbt` on `js`.
- [x] 4.2 Add direct editor and structured-view destinations in `apps/web/state/problems.mbt`, `apps/web/state/rules.mbt`, `apps/web/state/shortcuts.mbt`, `apps/web/state/model.mbt`, and `apps/web/browser/code_editor.mbt`:
  - Map `Configuration(path)` and `Other` configuration labels (`User configuration`, `System configuration`, `Workspace configuration`) via `config_scope_for_subject` (checking committed filenames, local/user predicates, and resolved editor target agreement) to `ConfigEditorTarget(scope)`, move CodeMirror cursor/scroll/highlight when `line` is `Some(n)`, and allow `F8`/`Shift+F8` on `ConfigEditorSurface` while `diagnostics.shows_problems()` is true.
  - Route `RulePlan` and `PolicyFile` problems to `RulesView(policy_path~, rule_name~)` selecting the matching policy (and rule when `WireProblemSource::Rule(rule)` is present) immediately or on `RulePlanRead`.
  - Route no-line problems on active declared products (`DeclaredProduct` matched via `bundle_label` + `document_path`) to `ProductItem(bundle_label~, document_path~)` in `Products`.
  - Verify with pure state tests in `apps/web/state/problems_wbtest.mbt` (including a full `config_scope_for_subject` table test, `F8` stepping past a config problem, and `ADV-5` closed-drawer guard) on `js`.
- [x] 4.3 Rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, update the `problems-demo` fixture in `tests/launch-browser/launch.spec.cjs:2270-2279` to include `kb/index.md`, and add Playwright browser tests covering cold-cache document line jump, configuration problem opening the CodeMirror config editor, `F8` stepping past a configuration problem, rule-plan policy selection, and activating a spec problem from `Products`; verify `mise run test:browser` passes.

## 5. Integration verification and live consumer trial

- [x] 5.1 Run the full `Strict` verification gate (`mise run lint`, `mise run validate`, `mise run test`, `mise run test:browser`, `mise run test:launch`) and re-run the isolated `MISSION_CONTROL_HOME` trial on `moonrockz/eventing-scala` confirming `kb help`, `kb validate .`, zero false-positive `stray-markdown` / `concept-missing-description` warnings, and direct problem-link jumps.

## Workflow follow-up

- Run code review (`code-review` skill) and `delivery-manager` checkpoints before opening the pull request.
- Archive `improve-consumer-workspace-ergonomics` and record verification results on issue `#148` before merging.
