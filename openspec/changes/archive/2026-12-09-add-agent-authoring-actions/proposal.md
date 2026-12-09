# Proposal

## Why

After Wave A (`add-agent-runtime-core` and `add-cli-agent-providers`), users can run general interactive sessions with Claude Code and Codex, yet every user still has to copy Mission Control's document structure, EARS wording rules, data dictionary vocabulary conventions, Rego v1 rule-pack schemas, and rubric findings into prompts by hand—and manually re-validate the agent's output afterwards. Mission Control already holds the unified resource read model (`Outline`, `Part`, `Subject`, `Fact`, `Finding` with ranges, decimal `Rubric` scores), RDF data dictionary, and Rego rule packs delivered by the classification and scoring campaign.

Example: a user opens a specification document with two scored parts (`90` and `95`, document mean `92.5`), invokes `ResolveFindings` in `ReadOnly` mode targeting a `2.5`-point EARS finding on the first part, receives a structured single-file draft proposal validated automatically against a coherent workspace overlay (`92.5 -> 93.75`, exact delta `+1.25`), and applies that verified proposal atomically under a workspace lockfile and pre-turn raw-byte fingerprint check—or runs in `WorkspaceWrite`/`IsolatedWorktree` mode and inspects the observed pre/post-turn manifest diff and live verification report.

## What Changes

- Implement four concrete `AgentAction` providers in `pkgs/server/core` (pure context packing, proposal parsing, and overlay verification) and `pkgs/server` (pre-turn snapshot freezing, physical path/scope containment, workspace lockfile coordination, and proposal application), registered alongside `GeneralAction`:
  - `AuthorDocument`: targets a writable workspace document `Subject`/`Part` (never mounted external documents or `.git/` control files); packs outline, frontmatter, OKF profile rules, EARS grammar rules, and current rubric/findings; verifies via the coherent workspace overlay pipeline (`okf` + `ears` + rubric scorer).
  - `AuthorDataDictionary`: targets an editable workspace data dictionary file or named graph; packs existing SKOS/SHACL vocabulary terms, prefixes, and audit findings; verifies Turtle/JSON-LD parsing, `pkgs/rdf` vocabulary/constraint projection diagnostics, and workspace dictionary prose audit (explicitly marking full SHACL data-graph conformance as `Unsupported` / not evaluated in v1 rather than claiming conformance).
  - `AuthorRegoRule`: targets an editable workspace rule pack or Rego policy file (never built-in rule sets or read-only gates); packs active rule-plan layers, fact/classifier vocabulary, and Rego v1 rule-pack schema; verifies via the shared Wave B/C `pkgs/okf/packs` + `add-rule-views` bounded fixture/suite loader, preserving `NoTests`, `SkippedOnly`, `SuiteError`, `BudgetTruncated`, and `PlanRefusal` outcomes verbatim.
  - `ResolveFindings`: targets one or more server-resolvable `FindingRef` items (`workspace_id`, `document_path`, `document_fingerprint`, `rule_id`, `part_id_or_ordinal`, `occurrence_index`) on a writable `Subject`; packs the exact failing ranges, rubric weights, and surrounding outline; computes before/after finding diff (matching moved ranges by stable rule/subject/quote identity) and exact `@numerics.Decimal` `ScoreDelta`.
- Enforce strict deterministic context byte budgets (`ContextBudgetExceeded` refusal if the required bound target alone exceeds the UTF-8 serialized budget; deterministic omission notices when only optional surrounding context is truncated).
- Support both `MutationPolicy` artifact return paths with clear, honest guarantees:
  - **`ReadOnly` (default, single-file atomic apply in v1):** freezes pre-turn raw-byte `base_fingerprint` (requiring lossless UTF-8) before launch; extracts structured proposals from `TurnOutcome.structured_output` (or defensive bounded JSON fallback with size/depth caps); verifies coherently by overlaying the proposal on the pre-turn workspace snapshot; transitions `ProposalAdmissionState` to `Eligible` only when verification passes without errors; applies atomically via workspace lockfile + final raw-byte fingerprint re-check + `ProposalApplyStarted` -> atomic rename -> `ProposalApplied` idempotent crash recovery, returning typed `ApplyAgentProposalReply` (`Applied`, `StaleConflict`, `BlockedByVerification`, `AlreadyApplied`, `NotFound`, `OutOfScope`).
  - **`WorkspaceWrite` / `IsolatedWorktree`:** captures a pre-turn file manifest (tracked + untracked digests) on the turn's verified `effective_working_dir`, diffs post-turn (including untracked files, edits, deletions, and renames while ignoring pre-existing dirty files untouched by the turn, labeling shared-checkout diffs as observed changes), and runs the action's pure verifier against the effective checkout.
- Extend `pkgs/contracts` and `apps/cli` with `agent actions` and `agent apply` CLI paths, backward-compatible optional `action`/`target` fields on `StartAgentSessionRequest` (defaulting to `General`), `list_agent_actions`, `apply_agent_proposal`, typed `ApplyAgentProposalReply`, and `(turn_id, proposal_id)`-scoped `VerificationAttached` / `ProposalApplyStarted` / `ProposalApplied` event DTOs.

Out of scope:

- Multi-file transactional proposal apply (v1 `ReadOnly` proposals target one authorized workspace file per apply for clean atomic rename + idempotent recovery; multi-file apply is deferred to a future change).
- Full SHACL data-graph conformance evaluation (v1 reports Turtle/JSON-LD parse, `pkgs/rdf` vocabulary projection, and prose audit checks plus an explicit `ShaclConformanceNotEvaluated` notice).
- Rabbita Web and Desktop UI views, contextual "Enlist agent" buttons, and visual proposal review panels (covered by `add-agent-web-ui`).
- Automatic silent application of `ReadOnly` proposals without explicit user confirmation.
- Multi-agent fan-out pipelines over `moonbitlang/workflow`.

## Capabilities

### New Capabilities

- `agents/authoring`: Concrete Mission Control authoring actions (`AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, `ResolveFindings`) with bounded pure context packing, coherent overlay post-turn verification (OKF/EARS/Rubric, RDF parse/projection/audit, bounded Rego/rule-pack suites), workspace-contained single-file atomic `ReadOnly` apply with lockfile and crash recovery, and manifest-diffed `WorkspaceWrite`/`IsolatedWorktree` re-evaluation.

### Modified Capabilities

- `contracts/commands`: Add `agent actions` and `agent apply` CLI paths, backward-compatible authoring `StartAgentSessionRequest` fields, `list_agent_actions` and `apply_agent_proposal` commands, typed `ApplyAgentProposalReply`, and `(turn_id, proposal_id)`-scoped proposal/verification wire events and DTOs.

## Tracking

- Campaign epic: `moonbase-wfh` (campaign flow approved; Wave B, change 3 of 4). Change issue: `moonbase-wfh.3` (depends on `moonbase-wfh.2`).
- Depends on Wave A (`add-agent-runtime-core`, `add-cli-agent-providers`) and on Wave B/C of the classification and scoring campaign (`score-resources-from-facts`, `add-rego-classifier-tier`, `add-rule-views`).
- Adversarial review recorded: Codex `gpt-6.2-sol` (`reasoningEffort: high`) against base `9e70b894c61c`; all 13 findings reconciled in this revision, with runtime/behavioral closure checks tracked as blocking tasks in `tasks.md`.

## Impact

- `moonrockz/mission-control-contracts`: `agent actions` / `agent apply` CLI paths, optional `StartAgentSessionRequest` authoring fields, `list_agent_actions`, `apply_agent_proposal`, `ApplyAgentProposalReply`, and proposal/verification DTOs in `pkgs/contracts/app/agents.mbt` (four-target).
- `moonrockz/mission-control-server`: pure context packers, bounded proposal parser, and coherent overlay verifiers in `pkgs/server/core/agent_actions.mbt` and `pkgs/server/core/agent_verify.mbt`, plus pre-turn snapshot freezing, physical path/scope containment, workspace lockfile coordination, and idempotent `apply_agent_proposal` in `pkgs/server/agents.mbt`.
- `moonrockz/mission-control-cli`: `--action` / `--target` options on `mission-control agent start`, `mission-control agent actions`, and `mission-control agent apply`.
- `moonrockz/mission-control-tests`: property laws (context byte-budget boundary, exact decimal score-delta formula, Wave A backward-compat decode, case-alias/path rejection), overlay-vs-disk parity tests, two-instance lockfile apply tests, fault-injection crash-recovery tests, and cross-platform filesystem smoke cases.
- Dependencies between changes: archives first in Wave B (after Wave A and after `add-rule-views`), before `add-agent-web-ui`.
