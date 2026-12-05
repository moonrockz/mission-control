# Design: Live Document Scorecards, Rego Gates & SDLC Workflow (`scorecards-and-sdlc`)

## Architecture

```mermaid
flowchart LR
  INTENT["WorkspaceIntent"] --> SCORE["DocumentScorer trait\n(Structural, EARS, DictHygiene)"]
  DICT["WorkspaceDictionary"] --> SCORE
  WCFG[".mission-control/workflow.toml"] --> REGO["moonrockz/rego v1 Policy VM\npackage mc.gates"]
  SCORE --> REGO
  REGO --> RPC["evaluate_workspace_sdlc\nsave_workspace_workflow"]
  RPC --> WEB["apps/web Plan / Build / Review / Settings\n(Mockup chip removed)"]
```

## Key Design Decisions

1. **Open-Closed `DocumentScorer` Trait**:
   - `pub(open) trait DocumentScorer` lets additional scorers plug in cleanly without editing core orchestration.
   - Built-in scorers start each document at 100 and emit typed `WireScoreFinding` deductions, clamping the final score to `0..100` and mapping deterministically to `A` (>=90), `B` (>=80), `C` (>=70), `D` (>=60), or `F` (<60).

2. **Real `moonrockz/rego` Policy Evaluation**:
   - The server compiles and evaluates a Rego v1 policy module (`package mc.gates`) against a JSON input document carrying `{ score, min_scorecard, stage, artifact_count, tasks_completed, tasks_total, audit_findings, require_security_gate }`.
   - Individual rules (`score_floor_ok`, `artifacts_ok`, `dictionary_clean`, `tasks_ok`, `allow`) produce typed `WireGateCheck` items so the UI displays real Rego pass/fail verdicts and explanations.

3. **Persistent `.mission-control/workflow.toml`**:
   - `save_workspace_workflow` validates `preset` (`openspec-sdlc-v1`, `regulated-bpmn-v1`, `lightweight-rfc-v1`, `custom-file`) and `min_scorecard` (`0..100`), verifies workspace symlink containment, writes `.mission-control/workflow.toml`, and returns the freshly evaluated `WorkspaceSdlc`.

4. **Mockup Chip Removal**:
   - Remove the hardcoded `Mockup` badge from the status bar in `apps/web/view.mbt` now that all live platform services (`workspace-sources`, `openspec-adapter`, `data-dictionary`, `scorecards-and-sdlc`) are wired through real RPCs.
