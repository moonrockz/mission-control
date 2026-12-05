# Design: Live OpenSpec Intent Adapter (`openspec-adapter`)

## Architecture

```mermaid
flowchart LR
  FS["Workspace openspec/"] --> INQ["inspect_workspace_intent\n(pure Inquiry tree, RealPath-confined)"]
  INQ --> DOCS["ReadOnlyArray[(DocumentPath, String)]"]
  DOCS --> OSA["OpenSpecIntentAdapter\n(impl @intent.IntentAdapter)"]
  OSA --> PROJ["@intent.IntentProjection"]
  PROJ --> WIRE["to_wire() -> @app.WorkspaceIntent"]
  WIRE --> RPC["list_workspace_intent RPC"]
  RPC --> WEB["apps/web Plan / Build / Review"]
```

## Key Design Decisions

1. **Pure Core + Wire Boundary**:
   - `pkgs/intent` stays pure and free of JSON/wire traits.
   - `pkgs/contracts/app/intent.mbt` owns JSON wire DTOs (`WorkspaceIntent`, `WireIntentItem`, etc.) with `ToJson`/`FromJson` round-trip tests.
   - `pkgs/server/core/openspec_adapter.mbt` owns both `OpenSpecIntentAdapter` (implementing `@intent.IntentAdapter`) and `intent_projection_to_wire(workspace, projection)` so wire conversion stays explicit at the boundary.

2. **Symlink-Confined Pure `Inquiry[T]` Discovery**:
   - `inspect_workspace_intent(workspace_id, workspace_root, adapters)` resolves `RealPath(workspace_root)` once, then traverses `openspec/changes/` (excluding `archive/`) and `openspec/specs/` recursively with a bounded depth and file cap (`max_openspec_files = 256`).
   - Every directory and `.md` file undergoes `RealPath` containment against `real_root`; entries escaping the workspace root are skipped and recorded as a diagnostic rather than read.

3. **OpenSpec Markdown Extraction**:
   - `openspec/changes/<slug>/proposal.md` -> `ArtifactRole::Proposal`
   - `openspec/changes/<slug>/design.md` -> `ArtifactRole::Design`
   - `openspec/changes/<slug>/specs/**/spec.md` -> `ArtifactRole::SpecDelta`
   - `openspec/changes/<slug>/tasks.md` -> `ArtifactRole::Tasks`
   - `openspec/specs/**/spec.md` -> `ArtifactRole::MainSpec` (collected in `IntentProjection::specs`)
   - Headings (`# Title`) provide `IntentTitle` (falling back to humanized slug/path); first non-heading paragraph provides summary.
   - Spec delta sections (`## ADDED|MODIFIED|REMOVED|RENAMED Requirements`), `### Requirement: <name>`, and `#### Scenario: <name>` with `WHEN`/`THEN` bullets parse into `@intent.RequirementDelta` and `@intent.ScenarioEntry`.
   - Markdown checkboxes (`- [x]` / `- [ ]`) in `tasks.md` parse into `@intent.TaskItem` and compute `TaskProgress`.
   - Stage inference:
     - All tasks completed (`total > 0 && completed == total`) -> `StageId::verify()` with `IntentStatus::ReadyToVerify`
     - Some tasks completed or tasks exist with design/spec -> `StageId::implement()` with `IntentStatus::Active`
     - Proposal + design or spec delta exist without tasks -> `StageId::propose()` with `IntentStatus::Active`
     - Otherwise -> `StageId::explore()` with `IntentStatus::Active`

4. **Web UI Live Projection**:
   - `Model` stores `intents : ReadOnlyArray[(@app.WorkspaceId, IntentLoad)]` alongside `sources`.
   - Opening a project/workspace or receiving `Populated` workspaces fires `ListWorkspaceIntent(project, workspace)` alongside `ListWorkspaceSources`.
   - When `active_intent_load()` is `Ready(intent)` and `intent.items` is non-empty, Plan (Board & List), Build, and Review render the live OpenSpec items, reading packet documents, requirement deltas, and tasks directly from the server reply.
   - Workspaces with no `openspec/changes/` cleanly preserve preview fallback until `scorecards-and-sdlc` removes the preview mockup mode.
