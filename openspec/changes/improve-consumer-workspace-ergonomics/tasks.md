# Tasks

Tracking: GitHub issue [#148](https://github.com/moonrockz/mission-control/issues/148) (standard flow).

## 1. Uniform CLI group help

- [ ] 1.1 Add typed `HelpTarget` and pure `Command::parse_help` in `pkgs/contracts/contract.mbt` covering `<group> help`, `<group> --help`, `<group> -h`, `help <group>`, and `help <command>` across all command groups while preserving `MissingVerb` for bare groups and `UnknownCommand` for unknown targets; verify with unit tests in `pkgs/contracts/contract_wbtest.mbt` on `wasm` and `native`.
- [ ] 1.2 Wire `Command::parse_help` in `apps/cli/command/execute.mbt` and `apps/cli/command/usage.mbt` so explicit help forms print to stdout and exit `0` while bare groups exit `2` on stderr; verify with tests in `apps/cli/command/command_test.mbt` on `wasm` and `native`.

## 2. Automatic `openspec/` discovery in `kb validate`

- [ ] 2.1 Update `roots_of` and rule-plan assembly in `apps/cli/command/validate.mbt` so `mission-control kb validate` discovers an `openspec/` tree at, above, or directly under a directory target and activates the built-in `openspec` profile for it without requiring `--use openspec`; verify with tests in `apps/cli/command/validate_test.mbt` covering `kb validate openspec`, `kb validate .`, single OpenSpec files, mixed OKF + OpenSpec workspaces, and empty repositories on `wasm` and `native`.

## 3. Clean `Problems` on non-OKF consumer workspaces

- [ ] 3.1 Update `check_missing_description` in `pkgs/okf/rules.mbt` to inspect only concepts with written frontmatter (`doc.written_metadata() is Some(_)`) and verify with unit/acceptance tests in `pkgs/okf/` and `tests/okf-acceptance/` that written concepts without `description` still warn while profile-derived OpenSpec documents emit zero `concept-missing-description` findings on `wasm` and `native`.
- [ ] 3.2 Extend `should_skip_walk_dir` in `pkgs/server/scorecards.mbt` with `.agents`, `.claude`, `.codex`, `.cursor`, `.gemini`, `.grok`, `.opencode`, `.github`, `.beads`, `.bsp`, `.bloop`, and `.metals`, and gate `markdown_paths_outside_bundles` in `pkgs/server/problems.mbt` / `pkgs/server/analysis_executor.mbt` on having at least one OKF bundle; verify with tests in `pkgs/server/operations_wbtest.mbt` and `pkgs/server/analysis_cache_wbtest.mbt` on `wasm` and `native`.

## 4. Direct problem-link navigation in the web UI

- [ ] 4.1 Fix async source-line scrolling and destination preloading in `apps/web/state/model.mbt`, `apps/web/state/scoring.mbt`, and `apps/web/state/problems.mbt` so `DocumentTextReplied` replays `ScrollToSourceLine` for `focused_source_line`, and opening or populating `Problems` ensures `intent`, `knowledge`, and `products` loads start; verify with pure state tests in `apps/web/state/` on `js`.
- [ ] 4.2 Add direct editor and structured-view destinations in `apps/web/state/problems.mbt`, `apps/web/state/rules.mbt`, `apps/web/state/model.mbt`, and `apps/web/browser/code_editor.mbt`: route `Configuration` problems to `ConfigEditorSurface(scope)` with CodeMirror cursor/scroll/highlight at `problem.line`, route `RulePlan`/`PolicyFile` problems to `Knowledge -> Rules` selecting the matching policy or rule, route `.mission-control/dictionary/` problems to `Knowledge -> Data Dictionary`, and route no-line declared Product document problems to `Products`; verify with pure state tests in `apps/web/state/` on `js`.
- [ ] 4.3 Rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` and add end-to-end Playwright browser tests in `tests/launch-browser/launch.spec.cjs` covering cold-cache document line jump, configuration editor line jump, rule selection, and Problems navigation from `Products`; verify `mise run test:browser` passes.

## 5. Integration verification and live consumer trial

- [ ] 5.1 Run the full `Strict` verification gate (`mise run lint`, `mise run validate`, `mise run test`, `mise run test:browser`, `mise run test:launch`) and re-run the isolated `MISSION_CONTROL_HOME` trial on `moonrockz/eventing-scala` confirming `kb help`, `kb validate .`, zero false-positive `stray-markdown` / `concept-missing-description` warnings, and direct problem-link jumps.

## Workflow follow-up

- Run adversarial review on the planning artifacts before starting task 1.1.
- Run code review (`code-review` skill) and `delivery-manager` checkpoints before opening the pull request.
- Archive `improve-consumer-workspace-ergonomics` and record verification results on issue `#148` before merging.
