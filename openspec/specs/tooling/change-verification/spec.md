# tooling/change-verification Specification

## Purpose

Give authors evidence that answers review findings and a clear local verification gate. Keep completed reviews useful across agent contexts without treating structural validation as proof of behavior.

## Requirements

### Requirement: Finding closure condition
WHEN a reviewer reports a finding, the review guidance SHALL require a concrete closure condition and evidence that can test it. WHEN an author closes a finding, the review guidance SHALL require evidence that meets that condition.

#### Scenario: Behavioral defect after document validation
- **WHEN** a finding reports that a parser accepts invalid input, and only the proposal and lint checks pass after a correction
- **THEN** the finding remains unresolved until evidence tests the parser behavior

#### Scenario: Regression expectation
- **WHEN** an author adds a regression test to close a behavioral finding
- **THEN** the expected result comes from a requirement, counterexample, or independent oracle, and the author checks failure before the fix and success after it where practical

### Requirement: Evidence scope
WHEN an author reports verification, the review guidance SHALL distinguish a proposal that is structurally validated, behavior that is verified, and an unresolved finding. The review guidance SHALL require the checked revision or diff, command or inspected location, result, and relevant target or environment for the evidence.

#### Scenario: Changed inputs
- **WHEN** source, dependencies, configuration, toolchain, or targets relevant to recorded evidence change
- **THEN** that evidence no longer closes the affected finding until the affected checks run again

### Requirement: Review record and limit
WHEN a change needs an adversarial review and a code review, the review guidance SHALL retain their separate purposes and require one of each. WHEN a review is complete, the review guidance SHALL require a persistent record of its kind, reviewer, scope, findings, and closure evidence. The review guidance SHALL permit a further round of the same review only on the owner's request.

#### Scenario: New context after a correction
- **WHEN** another agent continues the same work after its review and correction
- **THEN** the agent reads the review record and verifies the correction with the relevant checks without starting another review

#### Scenario: Added work outside reviewed scope
- **WHEN** an author adds work outside the recorded review scope
- **THEN** that work receives its first applicable review, including its effects on reviewed work, without restarting review of unchanged work

### Requirement: Unresolved blocker
WHEN a known blocker has no closure evidence, the review guidance SHALL keep it unresolved and SHALL prohibit declaring the affected work complete or landing it. The review guidance SHALL NOT treat the review limit or a new task as closure evidence.

#### Scenario: Implementation needed to test a proposal finding
- **WHEN** a proposal is structurally valid but a P1 behavioral finding needs implementation to test it
- **THEN** the author records a blocking implementation task with the closure condition, and the finding stays unresolved until the condition is met

### Requirement: Single full local gate
WHEN an author follows the Strict pre-push and pre-PR gate, the testing guidance (`.agents/skills/test-director/references/strict-mode.md` with `.agents/factory/profile.md` and `.agents/factory/local.md`) SHALL require the repository's single full-check command (`mise run check` in Mission Control) without separate preliminary lint and validate runs in the same uninterrupted gate. The testing guidance SHALL retain conditional checks, existing hooks, and the `ci-ok` merge gate.

#### Scenario: Complete Strict sequence
- **WHEN** the author runs the Strict gate in Mission Control with no intervening edits
- **THEN** `mise run check` runs lint, validate, tests on all four targets, launch tests, Rego SDK tests, and build, and the author runs any applicable conditional checks

#### Scenario: Graduation to Strict
- **WHEN** the author graduates from Focused or Rapid Prototyping mode
- **THEN** the graduation checklist routes to the shared Strict gate without a second copy of its commands and retains mode-specific test and reporting requirements

#### Scenario: Failed or invalidated check
- **WHEN** a check fails or its relevant inputs change
- **THEN** the author corrects the fault and obtains passing evidence for the affected checks before completion, without claiming the earlier run passed the gate

### Requirement: Compiler contracts and formal proofs
WHEN a change defines an API contract or pure invariant, the verification guidance (`contracts-and-proofs.md` and `.agents/factory/profile.md`) SHALL require considering compiler-checked declarations and formal proofs (MoonBit `declare` and `moon prove` in `moonbit`) when they add material value, and SHALL distinguish a declared interface, a matching implementation, and a discharged proof.

#### Scenario: Separate interface contract
- **WHEN** an agreed interface is declared before its implementation
- **THEN** compiler checks with warnings denied and the unimplemented-declaration warning explicitly enabled reject a missing or mismatched implementation, and behavioral tests or proofs check the required result

#### Scenario: Pure invariant with useful proof coverage
- **WHEN** an algorithm has a precise invariant whose modeled input space is useful to verify beyond sampled tests
- **THEN** the author identifies its proof obligation and runs the prover, or records the limitation and the alternative check

### Requirement: Proof evidence boundary
WHEN an author relies on a formal proof, the verification guidance SHALL require the checked source, obligations, assumptions, model limits, tool versions and configuration, and proof results. The guidance SHALL reject unproved obligations as closure evidence and SHALL retain checks for behavior outside the proof model.

#### Scenario: Proof cannot establish the obligation
- **WHEN** a required obligation times out, remains unknown, is skipped, or is assumed without proof
- **THEN** the author leaves that obligation unresolved and does not report it as proved

#### Scenario: Vacuous precondition
- **WHEN** a proof succeeds but its precondition excludes required valid inputs
- **THEN** the result does not establish closure for the required behavior

#### Scenario: Production proof integration
- **WHEN** a production change introduces proof obligations
- **THEN** the change pins and runs its required proof toolchain through repository tasks and CI, proves affected repository dependency contracts, records trusted external contracts, and keeps runtime boundary and target tests

### Requirement: Draft and baseline factory checks
The factory SHALL keep executable checks and their fixtures under `checks/drafts/<id>/` and `checks/baseline/<id>/`, with task entrypoints under `scripts/`. WHEN validation selects baseline checks, the factory SHALL run only baseline checks. WHEN an author explicitly selects a draft ID, the factory SHALL trial that draft without changing the baseline.

#### Scenario: Incomplete draft beside an active baseline
- **WHEN** a draft is incomplete or fails, and baseline validation runs
- **THEN** the draft is not loaded or executed and does not change the baseline result

#### Scenario: Draft of an existing check
- **WHEN** a draft has the same ID as a baseline check
- **THEN** default validation runs the baseline version and an explicit trial runs the draft version

### Requirement: Check promotion and replacement
WHEN an author promotes or replaces a baseline check, the factory guidance SHALL require a reviewed Git change with passing and failing fixture evidence and a repository trial for the candidate. The guidance SHALL retain the check ID for replacement and SHALL require the normal landing gates before accepting the baseline change on main.

#### Scenario: Candidate ready for baseline
- **WHEN** the candidate accepts its valid fixtures, rejects its defect fixtures, and passes its repository trial and required reviews
- **THEN** the author can propose its move into the baseline in the normal pull request, with the evidence recorded

#### Scenario: Failed candidate
- **WHEN** the candidate misses a defect fixture or rejects a valid fixture
- **THEN** it remains a draft and the existing baseline continues to run

### Requirement: Factory check execution
WHEN the factory runs selected checks, the runner SHALL check their required files and shared exit-code convention, validate formatting, and run their tests before executing them in sorted ID order. The runner SHALL report a failure for every selected check that fails and exit nonzero on any failure. The runner SHALL reject invalid IDs, missing stage directories, and malformed selected check packages.

#### Scenario: Test failure before execution
- **WHEN** a selected check's tests fail
- **THEN** that check's main function is not run, other independent selected checks are checked, and the overall result fails

#### Scenario: Invalid baseline entry beside a valid check
- **WHEN** a baseline entry has an invalid ID and another entry is valid
- **THEN** the runner reports the invalid entry, runs the valid check, and returns failure overall

#### Scenario: Empty baseline
- **WHEN** the baseline directory exists and contains no check packages
- **THEN** the runner reports zero baseline checks without claiming that any draft was checked

#### Scenario: Empty stage after checkout
- **WHEN** a clean checkout contains an empty check stage
- **THEN** a tracked marker preserves the directory and discovery ignores that marker, while a missing stage still fails

### Requirement: Registered agent routes
WHEN the agent-routing check runs, the agent-routing check SHALL derive routes from the routing tables in `AGENTS.md`, require their files to exist with exact path spelling, and require each wrapper's instruction content to reference its table's canonical skill. The check SHALL reject malformed or empty route maps and report source locations for failures.

#### Scenario: Wrong canonical route
- **WHEN** a wrapper references a different skill from the one registered in its routing table
- **THEN** the check fails with the wrapper path, expected canonical path, and originating AGENTS line

#### Scenario: Metadata-only reference
- **WHEN** a wrapper's metadata names the correct skill but its instruction content does not
- **THEN** the check fails for the missing instruction reference

#### Scenario: Wrong skill-only invocation
- **WHEN** a registered skill-only invocation names a different ID from its table's canonical skill
- **THEN** the check fails with the originating AGENTS line and expected skill ID

#### Scenario: Portable Markdown formatting
- **WHEN** a route table omits an outer pipe or a wrapper uses CRLF line endings
- **THEN** the check still examines all registered rows and distinguishes instruction content from frontmatter

#### Scenario: Missing or mis-cased file
- **WHEN** a registered wrapper or canonical skill file is missing or differs in path spelling
- **THEN** the check fails on each platform without accepting a case-insensitive filesystem match
