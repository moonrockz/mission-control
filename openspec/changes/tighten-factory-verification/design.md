# Design

## Context

See [the proposal](proposal.md) for the two faults. `scripts/check.mbtx` already runs the full local gate. Provider wrappers already route to the shared skills. The `tooling/software-factory` requirements belong to the separate, unimplemented metrics change; no rule of its delivery flows changes here.

## Goals / Non-Goals

Keep the correction in the authoritative review skills and testing references. Use an ordinary review record in the change, issue, or pull request; no database, evidence cache, or new file format is needed. Do not claim that static checks prove how a future agent will follow guidance.

## Decisions

### VER-1. Match evidence to the finding

Suppose a review shows that a parser accepts invalid input. Validating the revised proposal establishes its structure, but the parser finding stays unresolved. Its closure condition names the input and the required result. A regression test uses the requirement or counterexample for its expectation and, where practical, fails before the fix and passes after it. If a test is not practical, the author records the limit and direct evidence that meets the same condition, or leaves the finding open.

The adversarial review skill owns this closure method. The code review skill links to it for finding closure, while keeping its own standards checklist. This avoids two copies of the method. The alternative, a new general verification skill, adds routing and context cost for a small rule.

### VER-2. Keep review history without repeating review

The author records each review's kind, reviewer, revision or diff, findings, closure condition, and evidence in the change, issue, or pull request. A fresh context reads that record. One adversarial review tests the design; one code review tests the diff against standards. The owner must request any further round of the same work. Added work outside the recorded scope needs its first applicable review, limited to that addition and its effects on reviewed work. A correction that meets a recorded closure condition does not by itself start a new review.

The parser finding remains a blocker even when the review is complete. A proposal can carry a blocking implementation task when executable evidence needs implementation. That task does not close the finding, and work that depends on an unproved design assumption cannot proceed as though it holds. A generic validator or another review is not a replacement for evidence.

### VER-3. Use the existing full gate once

Delete the separate lint and validate step from `strict-mode.md` and renumber the remaining steps. The next step, `mise run check`, already includes both. Replace the copied gate commands in the Focused and Rapid Prototyping graduation checklists with a link to this shared gate. Keep their mode-specific requirements and reporting, formatting, bundle refresh, conditional checks, hooks, and CI rules. Do not add skip flags or cached receipts. Changes to relevant inputs invalidate the affected evidence; this change does not relax the requirement to pass the full gate.

### VER-4. Select compiler contracts and proofs by the fault they can find

The owner added this scope after the initial code review. Use `declare` when an agreed API should exist before its implementation or when a separate contract file improves independent implementation and testing. The compiler checks that the implementation matches the declared signature. Tests or proof contracts state behavior; a declaration alone does not prove it.

For pure algorithmic invariants, bounds relationships, and state transitions with a precise specification, consider a proof when checking all modeled inputs adds value beyond sampled tests. A short decision should name the obligation and its expected benefit, or explain why an existing check is enough. Do not require declarations for every existing API or proofs for documentation and I/O behavior.

Put the selection rule in `CODING_STANDARDS.md` and the procedure in a new on-demand testing reference, `contracts-and-proofs.md`. Route it from the testing skill and review checklist. The procedure uses `moon check --deny-warn --warn-list '+68'` for declarations and `moon prove <package>` for obligations in a proof-enabled package. Warning 68 must be enabled so a manifest suppression cannot hide a missing implementation. Record the source revision, proof scope, toolchain, Why3 and solver versions and configuration, assumptions, and goal results. A timeout, unknown result, skipped obligation, or assumed contract cannot count as a proved obligation. Check that preconditions admit the required valid inputs so an impossible precondition cannot establish behavioral closure.

The current proof model uses unbounded integers. Keep runtime boundary, overflow, integration, and target-specific tests. A package-only proof assumes dependencies; prove affected repository dependency contracts and record the external contracts that remain trusted. Changes that introduce production proofs must pin and run their proof toolchain in repository tasks and CI before relying on the result. This guidance change does not install a solver or add a global proof gate to a repository with no proof-enabled packages.

The alternative, making `moon prove` mandatory for the whole workspace now, adds a gate without any production obligations. Blanket `declare` stubs likewise duplicate APIs without finding a new fault. The chosen rule targets checks with a concrete purpose.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Clearer guidance does not guarantee agent compliance | Describe this as guidance, not runtime enforcement. Defer live agent trials and grade actual artifacts and tool events when a later change adds them. |
| A record is mistaken for fresh evidence | Name the checked revision or diff and relevant environment; rerun affected checks after source, dependency, configuration, toolchain, or target changes. |
| Hooks still repeat some local checks | Keep them. This change removes only the duplicate manual instructions and makes no elapsed-time claim. |
| A successful proof is mistaken for unrestricted runtime correctness | Record the model, assumptions, and discharged goals; retain tests for behavior outside that model. |

## Verification

Run one independent adversarial review before implementation and one code review after the edit. Keep their findings and closure evidence in the verification evidence section of `tasks.md`. Compare the resulting command sequence with `scripts/check.mbtx` and the unchanged hooks and CI configuration. Run the full Strict gate and record its result, including the OpenSpec structural check and requirement acceptance tests that it invokes. No new test will assert the exact wording of a prompt. Static inspection verifies the guidance change; it cannot prove future agent compliance or token savings.

The added proof scope gets its first applicable reviews without repeating the completed reviews of the original scope. Use small local compiler and prover probes for the outside-tool claims. The observed probe results and their limitations belong in `tasks.md`; the local fixtures stay in `.dev/out/`.

## Migration Plan

The guidance takes effect with the normal pull request. No runtime migration is needed. Reverting these guidance and requirement files rolls back the change.
