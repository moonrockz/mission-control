# Change Proposal: Live Document Scorecards, Rego Gates & SDLC Workflow (`scorecards-and-sdlc`)

## Why

Mission Control now loads live workspace sources, live OpenSpec intent, and live RDF Data Dictionary concepts with Prose Term Audit, yet quality scoring, policy transition gates, and Workflow Studio configuration remain local preview state and the status bar still displays a `Mockup` chip.

## What Changes

1. **Shared App Contract (`pkgs/contracts/app`)**:
   - Add `sdlc.mbt` defining wire DTOs (`WireScoreFinding`, `WireDocumentScorecard`, `WireGateCheck`, `WireItemEvaluation`, `WireWorkflowConfig`, `WorkspaceSdlc`, `SaveWorkspaceWorkflow`).
   - Add typed server commands `evaluate_workspace_sdlc : Command[WorkspaceRef, WorkspaceSdlc]` and `save_workspace_workflow : Command[SaveWorkspaceWorkflow, WorkspaceSdlc]`.
2. **Pure Scorer Trait, Rego Gate Engine & Workflow Config (`pkgs/server/core`)**:
   - Add `moonrockz/rego@0.6.0` to `pkgs/server` and `apps/desktop-host/moon.work`.
   - Define open-closed `pub(open) trait DocumentScorer` with built-in deterministic scorers (`StructuralCompletenessScorer`, `EarsConformanceScorer`, `DictionaryHygieneScorer`).
   - Evaluate transition gates through real `moonrockz/rego` Rego v1 policy evaluation over item score, scorecard floor, required artifacts, task progress, and open dictionary audit findings.
   - Read and persist workspace workflow configuration (`preset`, `min_scorecard`, `require_security_gate`) in `.mission-control/workflow.toml`.
3. **Server RPCs (`pkgs/server`)**:
   - Register `evaluate_workspace_sdlc` and `save_workspace_workflow` in `pkgs/server/operations.mbt` with workspace-confined writes.
4. **Web UI Live Scorecards, Persistent Workflow & Mockup Chip Removal (`apps/web`)**:
   - Load `evaluate_workspace_sdlc` per active workspace and display live document scores, rollup grades, and Rego gate statuses in Plan, Build, Review, and top bar.
   - Persist workflow preset, scorecard floor, and Security Gate changes via `save_workspace_workflow`.
   - Remove the `Mockup` status bar chip from the adaptive workspace shell.

## Capabilities

### New Capabilities
- `app/scorecards-and-sdlc`: Open-closed `DocumentScorer` trait, live Rego v1 gate evaluation, persistent `.mission-control/workflow.toml` workflow settings, and live web UI scorecards/gates.

### Modified Capabilities
- `contracts/commands`: Add `evaluate_workspace_sdlc` and `save_workspace_workflow` to shared app commands.
- `app/workspace-shell`: Remove the `Mockup` status bar chip now that live workspace sources, intent, dictionary, scorecards, and Rego gates are wired end to end.

## Impact

- `pkgs/contracts/app/`: New `sdlc.mbt`, updated `commands.mbt`, `app_test.mbt`.
- `pkgs/server/`: Updated `moon.mod`, `core/moon.pkg`, new `core/scorecards.mbt` + `core/scorecards_test.mbt`, updated `operations.mbt` + `operations_wbtest.mbt`.
- `apps/desktop-host/moon.work`: Add `../../pkgs/rego`.
- `apps/web/`: Updated `model.mbt`, `view.mbt`, `view_shell.mbt`, `view_intent.mbt`, `model_wbtest.mbt`, rebuilt `pkgs/server/ui/bundle.mbt`.
- `tests/launch-browser/launch.spec.cjs`: Update status bar check (no `Mockup` chip) and add live scorecard, Rego gate, and workflow persistence browser test.
