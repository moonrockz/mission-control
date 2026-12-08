# Spec delta

## Purpose

Give authors evidence that answers review findings and a clear local verification gate. Keep completed reviews useful across agent contexts without treating structural validation as proof of behavior.

## ADDED Requirements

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
WHEN an author follows the Strict pre-push and pre-PR gate, the testing guidance SHALL require `mise run check` without separate preliminary lint and validate runs in the same uninterrupted gate. The testing guidance SHALL retain conditional checks, existing hooks, and the `ci-ok` merge gate.

#### Scenario: Complete Strict sequence
- **WHEN** the author runs the Strict gate with no intervening edits
- **THEN** `mise run check` runs lint, validate, tests on all four targets, launch tests, Rego SDK tests, and build, and the author runs any applicable conditional checks

#### Scenario: Graduation to Strict
- **WHEN** the author graduates from Focused or Rapid Prototyping mode
- **THEN** the graduation checklist routes to the shared Strict gate without a second copy of its commands and retains mode-specific test and reporting requirements

#### Scenario: Failed or invalidated check
- **WHEN** a check fails or its relevant inputs change
- **THEN** the author corrects the fault and obtains passing evidence for the affected checks before completion, without claiming the earlier run passed the gate

### Requirement: Compiler contracts and formal proofs
WHEN a change defines an API contract or a pure invariant, the verification guidance SHALL require the author to consider MoonBit declarations and formal proofs and select them when they add material verification value. The guidance SHALL distinguish a declared interface, a matching implementation, and a discharged behavioral proof.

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
