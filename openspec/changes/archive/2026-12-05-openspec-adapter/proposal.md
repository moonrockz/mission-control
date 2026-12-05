# Change Proposal: Live OpenSpec Intent Adapter (`openspec-adapter`)

## Why

Mission Control now ships the canonical intent model (`pkgs/intent`) and live workspace source composition (`workspace-sources`), yet the server does not parse `openspec/` directories into live canonical intent projections and the web UI still renders hardcoded Plan, Build, and Review fixtures even when a workspace contains real OpenSpec changes and main specifications.

## What Changes

1. **Shared App Contract (`pkgs/contracts/app`)**:
   - Add wire DTOs (`WorkspaceIntent`, `WireIntentItem`, `WireReadingPacket`, `WirePacketDocument`, `WireRequirementDelta`, `WireScenario`, `WireTaskItem`, `WireTaskProgress`, `WireIntentDiagnostic`) and the typed server command `list_workspace_intent : Command[WorkspaceRef, WorkspaceIntent]`.
2. **Pure OpenSpec Adapter (`pkgs/server/core`)**:
   - Add `moonrockz/intent@0.6.0` to `pkgs/server`.
   - Implement `OpenSpecIntentAdapter` implementing `@intent.IntentAdapter`, parsing `openspec/changes/<slug>/{proposal.md, design.md, tasks.md, specs/**/spec.md}` and `openspec/specs/**/spec.md` into canonical `IntentProjection` values.
   - Implement pure symlink-confined `Inquiry[T]` filesystem traversal (`inspect_workspace_intent`) that reads Markdown files under an available `openspec/` directory without escaping the workspace root, runs registered `@intent.IntentAdapter`s, and projects the domain `IntentProjection` to wire `WorkspaceIntent`.
3. **Server RPC (`pkgs/server`)**:
   - Register `list_workspace_intent` in `operations.mbt`, resolving the workspace root and running `inspect_workspace_intent` through `self.machine`.
4. **Live Web UI Projection (`apps/web`)**:
   - Add per-workspace `IntentLoad` (`Idle | Loading | Ready(@app.WorkspaceIntent) | Failed(String)`) and fetch `list_workspace_intent` whenever a populated workspace opens or changes.
   - Project live OpenSpec changes, reading packet documents, requirement deltas, and task progress into Plan, Build, and Review when a workspace has live OpenSpec changes, while preserving preview fallback for empty fixture workspaces until `scorecards-and-sdlc` completes the remaining live integrations.

## Capabilities

### New Capabilities
- `app/openspec-adapter`: Live OpenSpec directory traversal, parsing into canonical `@intent.IntentProjection`, `list_workspace_intent` server RPC, and live web UI projection in Plan, Build, and Review.

### Modified Capabilities
- `contracts/commands`: Add `list_workspace_intent` and its wire DTOs to shared app commands.

## Impact

- `pkgs/contracts/app/`: New `intent.mbt`, updated `commands.mbt`, `app_test.mbt`.
- `pkgs/server/`: Updated `moon.mod`, `core/moon.pkg`, new `core/openspec_adapter.mbt` + `core/openspec_adapter_test.mbt`, updated `operations.mbt` + `operations_wbtest.mbt`.
- `apps/web/`: Updated `model.mbt`, `view.mbt`, `view_shell.mbt`, `model_wbtest.mbt`, rebuilt `pkgs/server/ui/bundle.mbt`.
- `tests/launch-browser/launch.spec.cjs`: New live OpenSpec workspace end-to-end test.
