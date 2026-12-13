# Spec Delta

## ADDED Requirements

### Requirement: Extended Rego decision policy with actor-independent replay evidence
WHEN evaluating per-item or workspace decisions, the system SHALL preserve all five default `mc.gates` checks and SHALL evaluate `mc.decisions` over the `mc.gates` facts plus actor-independent review and advisory DRY facts, recording `policy_digest`, `input_digest`, and canonical input JSON. The system SHALL hold `allow = false` for unreadable review config, required errors, or pending mandatory reviews, and SHALL NOT block `allow` on advisory DRY notices.

#### Scenario: High DRY score cannot satisfy a missing approval regardless of viewing actor
- **WHEN** ADR-08 has an approved `Responsible` assignment (Kim) and a pending `Accountable` assignment (Ada), `dry.change_score = 100`, `score = 100`, and an `Informed`-only actor queries `read_workspace_decision`
- **THEN** `approvals_ok` is `false`, `allow` is `false`, `reviews` facts match Ada's and Kim's views identically, `blocking_reasons` names the missing Accountable approval, and `input_digest` and `policy_digest` are recorded deterministically

#### Scenario: Unreadable review configuration fails closed
- **WHEN** `[reviews] reviews_fixture` names a missing, malformed, oversized, or workspace-escaping file and zero review requests load
- **THEN** `input.reviews.problem_count > 0`, `approvals_ok` is `false`, and `allow` is `false`

#### Scenario: Two intent items receive independent decisions
- **WHEN** a workspace has intent item A (with an item-scoped pending review on `openspec/changes/item-a/proposal.md`) and intent item B (passing all five `mc.gates` checks with no applicable pending reviews)
- **THEN** item A reports `allow = false` held by its pending review while item B reports `allow = true`, and each item's embedded Rego input matches the exact facts used by `mc.gates`

#### Scenario: Advisory DRY notice fires on default rubric match without blocking or penalizing parity
- **WHEN** `mc.decisions` evaluates a workspace with all mandatory gates and approvals satisfied alongside a DRY `copy` finding (`match_confidence = 80`, `reuse_confidence = 92`, `debit = 10`) versus an intentional parity finding (`action = "preserve intentional parity"`, `debit = 0`)
- **THEN** `allow` is `true` in both cases, `advisory_reasons` surfaces the reuse decision notice for the `copy` finding, and no reuse notice is emitted for intentional parity

#### Scenario: Identical replay in CLI and server detects drift and policy version changes
- **WHEN** the server produces `DecisionReplayEvidence` and a caller pipes that evidence to `mission-control decision replay`
- **THEN** the CLI reproduces identical `input_digest`, `policy_digest`, `allow`, mandatory checks, and advisory checks with exit code `0`, reports `VerdictDrift` or `InputDigestMismatch` (exit `1`) if altered, and reports `PolicyVersionMismatch` distinctly when replayed against a different policy version

### Requirement: Delivery Review Finding, Compare source, and Scoring rules views
WHEN a user opens **Decision & DRY** inside **Delivery -> Review**, the UI SHALL load `read_workspace_decision` guarded by a per-workspace epoch and SHALL provide keyboard-accessible `Finding`, `Compare source`, and `Scoring rules` sub-tabs displaying DRY findings, snapshot-based code-point source excerpts, real analyzer rubric contributions (marking unassessed dimensions explicitly), live Rego replay status, unconfigured fallback, and 390 px responsive layout.

#### Scenario: Navigate from Finding to Compare source and Scoring rules
- **WHEN** a user opens Delivery -> Review on a workspace with a configured DRY snapshot (including non-ASCII comments and CRLF endings) and a missing approval, selects `Compare source`, and then selects `Explain the score`
- **THEN** `Finding` shows the candidate/target paths and confidence bars (`80` / `92`), `Compare source` shows exact snapshot code-point excerpts even if disk files changed, and `Scoring rules` shows real analyzer contributions, unassessed dimensions, and the Rego replay verdict held by the missing approval

#### Scenario: Keyboard roving focus and narrow viewport without overflow
- **WHEN** a user moves across `Finding`, `Compare source`, and `Scoring rules` using Left/Right arrow keys at a 390 px viewport width
- **THEN** focus moves across the sub-tabs cleanly and all panels stack without horizontal overflow
