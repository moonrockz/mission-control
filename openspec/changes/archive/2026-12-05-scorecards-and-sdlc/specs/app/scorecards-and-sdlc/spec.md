# app/scorecards-and-sdlc Specification

## Purpose
Score workspace intent documents with an open-closed `DocumentScorer` pipeline, evaluate SDLC transition gates via `moonrockz/rego`, persist workspace workflow settings, and display live scorecards and gates in the web UI.

## ADDED Requirements

### Requirement: Open-closed DocumentScorer pipeline
The server SHALL provide an open-closed `DocumentScorer` trait with built-in deterministic scorers for structural completeness, EARS conformance, and dictionary hygiene that compute 0 to 100 document scores, A to F letter grades, and typed findings.

#### Scenario: Document with dictionary audit finding loses points
- **WHEN** the server scores an OpenSpec document that has a Prose Term Audit finding
- **THEN** the document scorecard records a dictionary hygiene finding and reduces the score below 100

### Requirement: Live Rego policy gate evaluation
WHEN a client invokes `evaluate_workspace_sdlc` for a workspace, the server SHALL evaluate each live intent item against a Rego v1 policy via `moonrockz/rego` using the workspace's configured scorecard floor and SHALL return typed gate checks and overall rollup score and grade.

#### Scenario: Item below scorecard floor fails Rego gate
- **WHEN** a workspace configures `min_scorecard = 95` and an intent item scores 80
- **THEN** `evaluate_workspace_sdlc` reports `gates_passed = false` with the Rego scorecard floor gate failing

### Requirement: Persistent workspace workflow configuration
WHEN a client invokes `save_workspace_workflow` with a valid preset, scorecard floor (0 to 100), and security gate flag, the server SHALL persist `.mission-control/workflow.toml` inside the workspace root and SHALL return the re-evaluated `WorkspaceSdlc`.

#### Scenario: Out-of-range scorecard floor refused
- **WHEN** a client invokes `save_workspace_workflow` with `min_scorecard = 150`
- **THEN** the server refuses the request without modifying `.mission-control/workflow.toml`

### Requirement: Live scorecards and workflow persistence in web UI
WHEN a workspace returns live SDLC evaluations from `evaluate_workspace_sdlc`, the UI SHALL display live scores, grades, and Rego gate statuses across Plan, Build, Review, and the top bar, and SHALL persist Settings workflow changes via `save_workspace_workflow`.

#### Scenario: Workflow floor change persists across page reload
- **WHEN** a user updates the Verify Gate minimum scorecard in Settings for a live workspace and reloads the page
- **THEN** the saved `.mission-control/workflow.toml` floor remains active and re-evaluates the Rego gates
