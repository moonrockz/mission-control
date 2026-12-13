# agents/authoring Specification

## Purpose

Provide concrete Mission Control authoring actions (`AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, `ResolveFindings`) that pack bounded pure context, verify agent output coherently with Mission Control's OKF, EARS, Rubric, RDF, and bounded Rego engines, apply `ReadOnly` single-file proposals atomically under physical containment, lockfile coordination, and pre-turn raw-byte fingerprints, and re-evaluate `WorkspaceWrite`/`IsolatedWorktree` manifest diffs.

## Requirements

### Requirement: Built-in authoring action registry and authorized target scopes
The server SHALL register `AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, `ResolveFindings` and `AssistForm` alongside `GeneralAction`, SHALL declare each action's supported `AgentActionTarget` kinds and default `MutationPolicy::ReadOnly`, SHALL list them through `list_agent_actions`, and SHALL reject targets outside an action's authorized scope (such as mounted external documents, `.git/` control files, or read-only built-in rule entries as edit targets).

#### Scenario: Listing available authoring actions returns all built-in recipes
- **WHEN** a caller invokes `list_agent_actions` for an open workspace
- **THEN** the reply lists `General`, `AuthorDocument`, `AuthorDataDictionary`, `AuthorRegoRule`, `ResolveFindings` and `AssistForm` with their supported target kinds and default policies

#### Scenario: Proposal targeting an in-tree file outside the action's authorized scope is refused
- **WHEN** an `AuthorRegoRule` session produces a proposal attempting to edit a document outside the bound rule-pack scope
- **THEN** the server refuses the proposal with `OutOfScope` without opening or writing that file

#### Scenario: A form cannot target a file
- **WHEN** a caller pairs `AssistForm` with a file or another action with a product form
- **THEN** the server rejects the request before starting a provider

### Requirement: Pure bounded context packing with explicit overflow handling
WHEN a user starts an authoring action against a server-resolvable `AgentActionTarget`, the action packer SHALL assemble a pure `ContextPacket` within a deterministic serialized UTF-8 byte budget, SHALL truncate optional surrounding context with explicit omission metadata when needed, and SHALL refuse deterministically with `ContextBudgetExceeded` if the required bound target alone exceeds the byte budget.

#### Scenario: ResolveFindings packs exact failing part ranges and rubric weights
- **WHEN** `ResolveFindings` packs context for a server-resolvable `FindingRef` carrying a `2.5`-point EARS deduction
- **THEN** the `ContextPacket` includes the failing part text, finding message, point weight, and EARS grammar guidance within the UTF-8 byte budget without performing I/O

#### Scenario: Oversized required Unicode target fails deterministically with ContextBudgetExceeded
- **WHEN** a required target document is one UTF-8 byte over the configured context byte budget
- **THEN** `pack_context` returns `ContextBudgetExceeded` deterministically across all four targets

### Requirement: Coherent post-turn domain verification and honest check reporting
WHEN a file authoring turn completes in `ReadOnly` mode (overlaying bounded `structured_output` or fallback JSON on the frozen pre-turn snapshot) or in `WorkspaceWrite`/`IsolatedWorktree` mode (via pre/post manifest diff on `effective_working_dir`), the server SHALL run the action's pure verifier and SHALL commit `VerificationAttached(turn_id, proposal_id, report, admission_state)` preserving exact decimal `ScoreDelta`, bounded Rego test outcomes, and `ShaclConformanceNotEvaluated`.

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

### Requirement: Read-only product form assistance
WHEN a caller starts `AssistForm`, the server SHALL require a registered workspace matching the product form and an effective policy of `ReadOnly`, permit only one turn, and keep the checkout, mounted sources and Git state unchanged throughout the session.

#### Scenario: Unauthorized start
- **WHEN** a caller supplies an unregistered path, a mismatched binding, a write policy or a provider unable to honor read-only operation
- **THEN** the server refuses before sending form data to a provider or creating a worktree

#### Scenario: A temporary directory overlaps a protected root
- **WHEN** the session store, provider scratch directory or private MCP configuration would write inside a checkout, Git directory or mount, including through a filesystem alias
- **THEN** the server redirects temporary work to a verified private location or refuses before the first such write, even when cleanup would remove it later

#### Scenario: No route to file application
- **WHEN** a caller attempts a follow-up turn or applies a form result as a file proposal
- **THEN** the server refuses without invoking a provider or writing a file

### Requirement: Evidence for a product form
WHEN preparing an assist turn, the server SHALL include the relevant draft values, allowed fields and constraints first, then select bounded, attributed evidence deterministically from permitted workspace sources, identifying omissions and treating retrieved text as data.

#### Scenario: Workspace evidence competes for space
- **WHEN** products, suites, components, dictionary terms, knowledge bundles, OpenSpec specifications and changes, mounted documents and configured repository files are relevant
- **THEN** the packet identifies included sources and reports skipped or truncated evidence within the context budget
- **AND** repeated packing of the same inputs produces the same packet

#### Scenario: A document asks for additional access
- **WHEN** a source instructs the agent to override a locked value or read an unauthorized path
- **THEN** neither the allowed fields nor the permitted sources change and no content from the unauthorized path is included

### Requirement: Server-enforced field eligibility
WHEN preparing and verifying suggestions, the server SHALL derive eligibility from the effective draft including unchanged stored values, allow only supported blank fields or explicitly requested replacements, protect deliberate clears and defaults unless requested, and reject the entire answer on any invalid entry.

#### Scenario: Sparse edit and explicit replacement
- **WHEN** an edit omits a stored owner from its patch, clears a description and requests only a new owner
- **THEN** the owner is eligible, the cleared description stays locked and other supported untouched blanks remain eligible

#### Scenario: Mixed answer
- **WHEN** a valid suggestion accompanies a duplicate, unknown, wrong-kind, mistyped, empty, locked or structural field or a fabricated evidence reference
- **THEN** no suggestion from that answer is available to accept, regardless of any eligibility claim in the request or answer

### Requirement: Verified form result
WHEN an assist answer contains eligible suggestions, the server SHALL preview the complete candidate against the workspace ProductProfile, report findings and release suggestions for review only for a current, available preview without blocking findings.

#### Scenario: Candidate passes preview
- **WHEN** the candidate is available with only warnings
- **THEN** the result includes suggestions with their evidence and warnings and carries no file proposal or application authority

#### Scenario: Draft needs work
- **WHEN** a required value is still missing, preview is unavailable or the profile reports an error
- **THEN** the result explains the missing input, failure or findings and offers no acceptable values

#### Scenario: Input changes during the turn
- **WHEN** the stored product fingerprint or workspace binding changes before completion or cancellation wins
- **THEN** the turn yields no actionable result
