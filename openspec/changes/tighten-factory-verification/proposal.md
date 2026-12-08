# Proposal

## Why

The adversarial review skill tells authors to close findings with generic validators, even when a finding concerns behavior that those validators cannot test. The Strict gate also runs lint and validation twice, because it lists both commands before `mise run check`, which runs them again.

## What Changes

- Require a closure condition for each review finding and evidence that tests that condition. Distinguish a structurally validated proposal, verified behavior, and an unresolved finding.
- Record completed reviews and finding status so a new context does not restart the review. Keep one adversarial review and one code review for their separate purposes. Further rounds of the same scope need the owner's request; added work still needs its first applicable review. The review limit cannot waive a blocker.
- Remove the separate lint and validate commands from the Strict gate and route both graduation checklists to that gate. Keep `mise run check`, conditional checks, hooks, and `ci-ok`.
- Use MoonBit `declare` interfaces and formal proofs where they add useful checks. Route authors to a small verification reference, distinguish compiler checks from discharged proof obligations, and retain runtime tests for behavior outside the proof model.

Out of scope: evidence caches, new runners or agents, live agent evaluations, token and CI metrics, campaign changes, inner-loop mode policy, and automatic changes to review budgets. These are deferred ideas, not tasks of this change. The `add-factory-metrics` change and the document scoring campaign remain independent.

## Capabilities

### New Capabilities

- `tooling/change-verification`: Review finding closure, review records, and the local Strict gate.

### Modified Capabilities

None. `tooling/ci` keeps the same merge gate. The proposed `tooling/software-factory` capability in `add-factory-metrics` keeps the same delivery flows.

## Tracking

The task groups use the independent Beads issue recorded in `tasks.md`.

## Impact

- No published module, API, dependency, script, workflow, or hook changes. This change adds guidance for selecting proofs; it does not add a production proof package or a solver installation.
- The authoritative review and testing skills and the coding standards change. Provider wrappers continue to point to those files. Proof and declaration detail loads through the testing skill only when needed.
- Use the standard flow: one branch and one pull request. This work does not authorize a merge or deployment.
- The command sequence removes one manual lint run and one manual validate run per uninterrupted Strict gate. Elapsed time and token savings are not measured by this change.
