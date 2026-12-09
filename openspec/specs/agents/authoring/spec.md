# agents/authoring Specification

## Purpose

Provide concrete Mission Control authoring actions (`AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, `ResolveFindings`) that pack bounded pure context, verify agent output coherently with Mission Control's OKF, EARS, Rubric, RDF, and bounded Rego engines, apply `ReadOnly` single-file proposals atomically under physical containment, lockfile coordination, and pre-turn raw-byte fingerprints, and re-evaluate `WorkspaceWrite`/`IsolatedWorktree` manifest diffs.

## Requirements

### Requirement: Built-in authoring action registry and authorized target scopes
The server SHALL register `AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, and `ResolveFindings` alongside `GeneralAction`, SHALL declare each action's supported writable `AgentActionTarget` kinds and default `MutationPolicy::ReadOnly`, SHALL list them through `list_agent_actions`, and SHALL reject targets outside an action's editable workspace scope (such as mounted external documents, `.git/` control files, or read-only built-in rule entries).

#### Scenario: Listing available authoring actions returns all built-in recipes
- **WHEN** a caller invokes `list_agent_actions` for an open workspace
- **THEN** the reply lists `General`, `AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, and `ResolveFindings` with their supported target kinds and default policies

#### Scenario: Proposal targeting an in-tree file outside the action's authorized scope is refused
- **WHEN** an `AuthorRegoRule` session produces a proposal attempting to edit a document outside the bound rule-pack scope
- **THEN** the server refuses the proposal with `OutOfScope` without opening or writing that file

### Requirement: Pure bounded context packing with explicit overflow handling
WHEN a user starts an authoring action against a server-resolvable `AgentActionTarget`, the action packer SHALL assemble a pure `ContextPacket` within a deterministic serialized UTF-8 byte budget, SHALL truncate optional surrounding context with explicit omission metadata when needed, and SHALL refuse deterministically with `ContextBudgetExceeded` if the required bound target alone exceeds the byte budget.

#### Scenario: ResolveFindings packs exact failing part ranges and rubric weights
- **WHEN** `ResolveFindings` packs context for a server-resolvable `FindingRef` carrying a `2.5`-point EARS deduction
- **THEN** the `ContextPacket` includes the failing part text, finding message, point weight, and EARS grammar guidance within the UTF-8 byte budget without performing I/O

#### Scenario: Oversized required Unicode target fails deterministically with ContextBudgetExceeded
- **WHEN** a required target document is one UTF-8 byte over the configured context byte budget
- **THEN** `pack_context` returns `ContextBudgetExceeded` deterministically across all four targets

### Requirement: Coherent post-turn domain verification and honest check reporting
WHEN an authoring turn completes in `ReadOnly` mode (overlaying bounded `structured_output` or fallback JSON on the frozen pre-turn snapshot) or in `WorkspaceWrite`/`IsolatedWorktree` mode (via pre/post manifest diff on `effective_working_dir`), the server SHALL run the action's pure verifier and SHALL commit `VerificationAttached(turn_id, proposal_id, report, admission_state)` preserving exact decimal `ScoreDelta`, bounded Rego test outcomes, and `ShaclConformanceNotEvaluated`.

#### Scenario: ResolveFindings computes exact decimal before/after score delta from the document mean formula
- **WHEN** a `ResolveFindings` turn proposes an edit on a two-part specification whose parts score `90` and `95` (document mean `92.5`) that clears a `2.5`-point finding on the first part (raising Part 1 to `92.5`)
- **THEN** the `VerificationReport` records `before = 92.5`, `after = 93.75`, `delta = 1.25`, and `resolved_findings = 1`

#### Scenario: AuthorRegoRule blocks invalid Rego and distinguishes NoTests or BudgetTruncated
- **WHEN** an `AuthorRegoRule` turn proposes a policy with a syntax error, a failing sibling test, a skipped-only suite, or an admission-limit breach
- **THEN** the verifier attaches the exact diagnostic status (`Failed`, `NoTests`, `SkippedOnly`, `BudgetTruncated`, or `PlanRefusal`) and never marks an unverified or failing suite as a verified pass

#### Scenario: AuthorDataDictionary reports honest projection/audit scope without claiming SHACL conformance
- **WHEN** an `AuthorDataDictionary` turn proposes valid Turtle declaring a SHACL shape that a data triple violates
- **THEN** the verifier reports Turtle parse, `pkgs/rdf` vocabulary projection, and prose audit outcomes alongside an explicit `ShaclConformanceNotEvaluated` notice

#### Scenario: WorkspaceWrite and IsolatedWorktree isolate turn changes via pre/post manifest
- **WHEN** a `WorkspaceWrite` or `IsolatedWorktree` turn runs in a checkout that already has a pre-existing dirty file and creates one new untracked file in `effective_working_dir`
- **THEN** the post-turn verification diff excludes the untouched pre-existing dirty file and includes the newly created untracked file in `effective_working_dir`

### Requirement: Verification-gated, physically contained, single-file atomic proposal application
WHEN a user invokes `apply_agent_proposal`, the server SHALL require `ProposalAdmissionState == Eligible`, SHALL enforce physical `real_path` containment within the workspace and authorized action scope, SHALL acquire the cross-instance workspace lockfile, SHALL confirm pre-turn lossless-UTF-8 raw-byte fingerprints, and SHALL execute `ProposalApplyStarted` -> atomic sibling rename -> `ProposalApplied` with idempotent recovery, returning typed `ApplyAgentProposalReply`.

#### Scenario: Eligible proposal applies atomically and invalidates workspace and Rules caches
- **WHEN** a user invokes `apply_agent_proposal` for an `Eligible` proposal whose target file matches its pre-turn raw-byte fingerprint
- **THEN** the server atomically writes the file under the workspace lockfile, commits `ProposalApplyStarted` and `ProposalApplied`, triggers workspace, dictionary, scorecard, and Rules cache refresh, and returns `ApplyAgentProposalReply::Applied`

#### Scenario: Pending or failed verification proposal is refused before any write
- **WHEN** a caller invokes `apply_agent_proposal` before verification finishes or after a `Failed` verification report
- **THEN** the server returns `ApplyAgentProposalReply::BlockedByVerification` and leaves all workspace files untouched

#### Scenario: Pre-turn edit during turn or non-UTF-8 target returns StaleConflict
- **WHEN** a user modifies the target file while a `ReadOnly` turn is running and then invokes `apply_agent_proposal`
- **THEN** the server returns `ApplyAgentProposalReply::StaleConflict` without modifying any file

#### Scenario: Crash between atomic rename and ProposalApplied recovers idempotently
- **WHEN** the server stops after renaming the staged file and before committing `ProposalApplied`, and restarts or receives a retry
- **THEN** recovery observes the matching file digest, finalizes `ProposalApplied` once, and preserves at most one logical application
