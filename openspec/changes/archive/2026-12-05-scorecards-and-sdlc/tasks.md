# Tasks: Live Document Scorecards, Rego Gates & SDLC Workflow (`scorecards-and-sdlc`)

## 1. Shared App Contract
- [x] 1.1 Add `pkgs/contracts/app/sdlc.mbt` defining `WireScoreFinding`, `WireDocumentScorecard`, `WireGateCheck`, `WireItemEvaluation`, `WireWorkflowConfig`, `WorkspaceSdlc`, and `SaveWorkspaceWorkflow`
- [x] 1.2 Add `evaluate_workspace_sdlc` and `save_workspace_workflow` to `pkgs/contracts/app/commands.mbt` and `server_commands`, with round-trip tests in `pkgs/contracts/app/app_test.mbt`

## 2. Pure Scorer Trait, Rego Gate Engine & Workflow Config
- [x] 2.1 Add `"moonrockz/rego@0.6.0"` to `pkgs/server/moon.mod`, `pkgs/server/core/moon.pkg`, and `"../../pkgs/rego"` to `apps/desktop-host/moon.work`
- [x] 2.2 Implement `DocumentScorer` trait, built-in scorers, Rego v1 policy evaluation, and `.mission-control/workflow.toml` load/serialize in `pkgs/server/core/scorecards.mbt`
- [x] 2.3 Add 4-target unit tests in `pkgs/server/core/scorecards_test.mbt`

## 3. Server RPCs
- [x] 3.1 Register `evaluate_workspace_sdlc` and `save_workspace_workflow` in `pkgs/server/operations.mbt` and test them in `pkgs/server/operations_wbtest.mbt`

## 4. Web UI Integration, Mockup Chip Removal & Verification
- [x] 4.1 Wire `SdlcLoad`, live scorecards & Rego gate badges, persistent workflow saving, and remove the `Mockup` status bar chip in `apps/web/`
- [x] 4.2 Rebuild `pkgs/server/ui/bundle.mbt` (`mise run web:bundle`) and update/add browser assertions in `tests/launch-browser/launch.spec.cjs`
- [x] 4.3 Run `moon info`, `mise run format`, `mise run lint`, `mise run validate`, `moon test`, and `mise run test:browser`
