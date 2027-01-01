# Tasks

Beads issue: `moonbase-mjo`.

## 1. Prove and report a pull request pass

- [x] 1.1 Add the typed facts, the reasons for a missing proof and the pure decision to `scripts/ci-scope.mbtx`. Verify with scenarios for an identical tree, a concurrent merge, a second pull request with the same head, a run with a different tree, a rebase merge of one commit, a fork, a failed `ci-ok`, a light run, a missing browser job, a missing `referenced_workflows` field, a direct failure and a direct push.
- [x] 1.2 Add the complete set of Linux jobs, and a test that compares it with the jobs of `ci.yml`. Verify that the test fails when a fixture workflow has one more Linux job.
- [x] 1.3 Read the facts with `gh api`, with a time limit for each call. Verify with a fake `gh` that an error, a bad answer and a timeout each select every job, and that the lint job does not fail.
- [x] 1.4 Connect the decision to the outputs, the log and the run summary, with the mode `report`, and give the lint job `actions: read`. Verify the outputs of a proven pass in the two modes, and that `ci-ok` accepts the short run and refuses an unexpected skip.
- [x] 1.5 Run the lookup on the 30 pushes of the measurement with real data. Verify that it proves 19 of them, and record each difference in the issue.

## 2. Run the Linux jobs each night

- [x] 2.1 Add the `schedule` trigger and the lookup of a complete direct pass. Verify the decisions for a new head, a head with a pass, a failed night and an API error. Verify `ci-runner-budget` and the coverage table of `ci:local`.
- [x] 2.2 Accept `schedule` as a direct event in the release plan and in `fast-track.yml`. Verify with the release command fixtures and the fast-track tests, with a pass and with a failure.

## 3. Let the consumers use the proof

- [x] 3.1 Add the call `--pull-request-pass <commit>`. Verify its output and exit code in the two modes, for a proven pass, a missing proof and text that is not a commit.
- [x] 3.2 Use the call in the lookups of the release plan when no direct run qualifies. Verify that the audit record names the run, that a release preparation has no proof, that a proven pass with a failed scheduled run gives `validate` and `test-browser` the value `run`, and that the results in the mode `report` do not change.
- [x] 3.3 Use the call in the job `plan` of `fast-track.yml`, with `pull-requests: read` and `GH_TOKEN`, and give the run ID to the job `check-ci`. Verify the permission and the token in the workflow. Verify the release page and the remaining checks for a proven pass and for no proof, and the status `failed` for a nightly failure.

## 4. Explain the new behavior

- [x] 4.1 Update `SOFTWARE_FACTORY.md`, `AGENTS.md` and `docs/guides/release-process.md` with the modes, the proof, the nightly run and the way back. Verify with `mise run validate` and the tests that read the guides.
- [x] 4.2 Create an issue for the change of the mode, with the conditions of MODE-2. Verify that it names the 10 merges, the comparison of the trees and the owner decision.

## Workflow follow-up

- After the merge, check the summary of the first run on `main` and the first nightly run.
- The change of the mode to `reuse` is a separate pull request.
- Follow `AGENTS.md` for the review, the archive and the closure of the issue.
