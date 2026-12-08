# Proposal

## Why

The adversarial review skill tells authors to close findings with generic validators, even when a finding concerns behavior that those validators cannot test. The Strict gate also runs lint and validation twice, because it lists both commands before `mise run check`, which runs them again.

Factory checks also need a place for candidates that does not change the active
baseline. The first executable pilot checks agent routing, where file existence
and declared canonical references can be tested without another inference review.

## What Changes

- Require a closure condition for each review finding and evidence that tests that condition. Distinguish a structurally validated proposal, verified behavior, and an unresolved finding.
- Record completed reviews and finding status so a new context does not restart the review. Keep one adversarial review and one code review for their separate purposes. Further rounds of the same scope need the owner's request; added work still needs its first applicable review. The review limit cannot waive a blocker.
- Remove the separate lint and validate commands from the Strict gate and route both graduation checklists to that gate. Keep `mise run check`, conditional checks, hooks, and `ci-ok`.
- Use MoonBit `declare` interfaces and formal proofs where they add useful checks. Route authors to a small verification reference, distinguish compiler checks from discharged proof obligations, and retain runtime tests for behavior outside the proof model.
- Add `checks/drafts/` and `checks/baseline/` for executable factory checks and their fixtures. Draft checks run only by explicit selection; baseline checks run through validation. Promotion and replacement use a reviewed Git change with recorded pass/fail fixture evidence.
- Pilot the lifecycle with an agent-routing check derived from the tables in `AGENTS.md`. It catches missing files and wrappers that do not reference the expected canonical skill in their instruction content.
- Unblock delivery by extracting JSON-LD context preparation from the recursive processing frame. Preserve the existing depth limit and errors, and verify the reproduced wasm failure and the supported boundary. This is a prerequisite correction, not a new RDF capability.
- Make the two server-replacement fixtures hold the instance lock continuously while the record changes. This models their existing no-free-lock scenario without an unreliable close-and-reacquire step.
- Isolate workspace test processes from Git's inherited repository selection. A pre-push hook must not redirect temporary Git fixture commands into the author's repository.

Out of scope: evidence caches, new agent orchestration or agents, live agent evaluations, token and CI metrics, campaign changes, inner-loop mode policy, and automatic changes to review budgets. These are deferred ideas, not tasks of this change. The `add-factory-metrics` change and the document scoring campaign remain independent.

## Capabilities

### New Capabilities

- `tooling/change-verification`: Review finding closure, review records, the local Strict gate, and the lifecycle and execution of factory checks.

### Modified Capabilities

None. `tooling/ci` keeps the same merge gate. The proposed `tooling/software-factory` capability in `add-factory-metrics` keeps the same delivery flows.

## Tracking

The task groups use the independent Beads issue recorded in `tasks.md`.

## Impact

- No product API, workflow, or hook changes. The delivery prerequisite refactors private RDF context processing to preserve its existing boundary contract on wasm. This change adds guidance for selecting proofs; it does not add a production proof package or a solver installation.
- `checks/` owns standalone MoonBit check implementations and fixtures. `scripts/checks.mbtx` is the mise entrypoint. `mise run validate` includes the baseline checks. Script dependencies are pinned; no workspace module or publish list changes.
- The coding standards permit standalone factory checks under `checks/` while keeping task entrypoints under `scripts/`. `SOFTWARE_FACTORY.md` owns the draft-to-baseline process, and `checks/README.md` explains the commands.
- The authoritative review and testing skills and the coding standards change. Provider wrappers continue to point to those files. Proof and declaration detail loads through the testing skill only when needed.
- Use the standard flow: one branch and one pull request. The owner authorized merge on 2026-12-08 after the required checks pass. Deployment is outside this request.
- The command sequence removes one manual lint run and one manual validate run per uninterrupted Strict gate. Elapsed time and token savings are not measured by this change.
