# Spec Delta

## MODIFIED Requirements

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
