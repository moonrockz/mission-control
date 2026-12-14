# Tasks

## 1. Deliver one change through the standard workflow

- [x] 1.1 Bind a run to the change and branch. Record its pinned workflow, candidate, target and the checks required to land. Demonstrate that verification evidence alone cannot mark a missing PR or failed CI as landed.
- [x] 1.2 Update the delivery guide, AGENTS instructions, test-director and review guidance, language and local profiles and workflow packs consistently. Exercise the embedded workflow tests, validate all packs, check distributed factory bundle freshness and compare a new run with the pinned trial run.

## 2. Make local verification proportional

- [x] 2.1 Add an explicit merge-ready check using the fetched target. Exercise an unchanged base, several intervening commits, a second advance, a failed fetch and a draft push in disposable repositories. Check the pushed head again before marking a draft ready, including release refresh with a stale remote head and an up-to-date local branch. Verify the campaign merge keeps both histories.
- [x] 2.2 Record check selection, evidence provenance and retries on this change. Test stale inputs, changed dependencies, a missing CI counterpart, failure followed by an isolated pass and an explicit full local request. Preserve hooks and avoid a redundant full local pass.

## 3. Separate program evidence from documentation

- [x] 3.1 Extend the CI scope script and its executable examples with audited prose, mixed edits, moves, generated inputs, changes to the check itself, incomplete history and fork cases. Compare first-run, mixed and already-tested PRs. Reconcile the CI specification purpose with these rules when syncing.
- [x] 3.2 Connect site checks, versioned per-slice records and required outcomes to the CI workflow and `ci-ok`. Verify stale evidence, newly requested platforms, partial successes and cancelled jobs. Check the existing runner budget and release workflow.

## 4. Rehearse release preparation

- [x] 4.1 Reproduce the application version transformation against a trusted base and check affected artifacts. Test a real release-shaped diff and counterexamples including mixed source changes, modified snapshots, dependencies, tutorial commands and generated guests. Run the version, scope and release script suites.
- [x] 4.2 Compare the selected jobs for preparation, a later changelog correction and publication. Document the differences in the release guide. Verify that preparation alone cannot create a full pass or waive release gates.

## 5. Measure the trial

- [ ] 5.1 Record elapsed local time, selected suites, retries and deferred checks for the factory change. Compare with the old plan for the same inputs and report limitations. Verify the final merge-base check and required CI outcome in the PR record.

## Workflow follow-up

- Follow the current repository rules for review, task completion, archive and release approval. Keep proposal validation distinct from implementation and CI results.
