# Spec Delta

## ADDED Requirements

### Requirement: Extended Rego decision policy with replay evidence
WHEN evaluating workspace or CLI transition decisions, the system SHALL preserve all five default `mc.gates` checks and SHALL evaluate `mc.decisions` over an extended canonical Rego input containing scorecard, `reviews`, and advisory `dry` facts, recording canonical `input_digest` and `policy_digest`. A required error or unsatisfied mandatory review SHALL hold `allow = false` regardless of a high DRY or scorecard score, while advisory DRY notices SHALL NOT block `allow` by themselves.

#### Scenario: High DRY score cannot satisfy a missing approval
- **WHEN** `mc.decisions` evaluates a workspace with `dry.change_score = 100`, `score = 100`, zero error findings, and `reviews.pending_count = 1` (`approvals_complete = false`)
- **THEN** `approvals_ok` is `false`, `allow` is `false`, `blocking_reasons` names the missing approval, and `input_digest` and `policy_digest` are recorded deterministically

#### Scenario: Advisory DRY notice does not block when mandatory checks pass
- **WHEN** `mc.decisions` evaluates a workspace with all mandatory gates and approvals satisfied (`approvals_ok = true`, `error_findings_ok = true`) alongside an advisory DRY finding (`match_confidence = 98`, `reuse_confidence = 92`)
- **THEN** `allow` is `true` and `advisory_reasons` surfaces the DRY reuse decision notice without blocking delivery

#### Scenario: Identical replay in CLI and server detects tampering
- **WHEN** the server produces `WorkspaceDecisionReport.replay` and a caller pipes that evidence to `mission-control decision replay`
- **THEN** the CLI reproduces identical `input_digest`, `policy_digest`, `allow`, mandatory checks, and advisory checks with exit code `0`, and exits `1` if the recorded verdict or digest is altered

### Requirement: Delivery Review Finding, Compare source, and Scoring rules views
WHEN a user opens **Decision & DRY** inside **Delivery -> Review**, the UI SHALL load `read_workspace_decision` guarded by a per-workspace epoch and SHALL provide keyboard-accessible `Finding`, `Compare source`, and `Scoring rules` sub-tabs displaying DRY findings, side-by-side source excerpts, five-dimension rubric breakdown, live Rego replay status, unconfigured fallback, and 390 px responsive layout.

#### Scenario: Navigate from Finding to Compare source and Scoring rules
- **WHEN** a user opens Delivery -> Review on a workspace with a configured DRY snapshot and a missing approval, selects `Compare source`, and then selects `Explain the score`
- **THEN** `Finding` shows the candidate/target paths and confidence bars, `Compare source` shows side-by-side code excerpts, and `Scoring rules` shows the five-dimension rubric and the Rego replay verdict held by the missing approval

#### Scenario: Keyboard roving focus and narrow viewport without overflow
- **WHEN** a user moves across `Finding`, `Compare source`, and `Scoring rules` using Left/Right arrow keys at a 390 px viewport width
- **THEN** focus moves across the sub-tabs cleanly and all panels stack without horizontal overflow
