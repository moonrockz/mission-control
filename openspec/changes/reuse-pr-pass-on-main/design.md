# Design

## Context

See [proposal.md](proposal.md) for the motivation.

`ci.yml` runs for a pull request on `refs/pull/<N>/merge` and for a push to `main` on the new commit. `ci-ok` saves slice records in the GitHub cache of the pull request. GitHub does not let a run on `main` read that cache. So the run on `main` starts again without evidence.

Three programs read the runs of `ci.yml` for a commit: `scripts/release.mbtx`, and the jobs `plan` and `check-ci` of `fast-track.yml`. All three accept only direct runs (`push`, `merge_group`, `workflow_dispatch`), because the `head_sha` of a `pull_request` run is the head of the branch and not the commit that the run tested.

The API gives the tested commit in a different field. `ci.yml` calls three workflows of this repository, and `referenced_workflows` of the run has the path, the `ref` and the `sha` of each. For a pull request run, the `ref` is `refs/pull/<N>/merge` and the `sha` is the merge commit that the run checked out. The job log of run `53058767983` (#322) shows the same commit.

### Measurement

The rule of [PROOF-1](#proof-1-compare-the-tested-tree) was applied to the last 30 pushes to `main` before 2027-01-01. The first is from 2026-12-18.

| Result | Pushes |
| --- | --- |
| Identical tree and a complete Linux pass | 19 |
| Identical tree, but the last pull request run was light (#312, #313) | 2 |
| Identical tree, but `ci-ok` of the pull request failed (#291, #296) | 2 |
| Different tree | 7 |

The 19 repeat runs used about 2,280 runner minutes, with about 35 minutes for each run until `main` was green. Five of the 19 failed at first: the browser job in #301, #307, #308 and #316, and the native tests in #305 and #316. #301 passed on a retry. The cause of each failure is not known. All 30 merges were squash merges.

There were merges on 9 of the 14 days. A complete Linux run uses about 110 minutes, so a nightly run on those days would use about 990 minutes. The net saving is thus about 1,290 minutes in 14 days. This is an estimate. The larger effects are a result for `main` in about 3 minutes and fewer false failures on `main`.

## Goals / Non-Goals

**Goals:**

- One program decides if a pull request pass is proven. Each consumer asks it.
- A doubt gives a complete run. It never gives a failed lint job and never gives a skip.
- One small change turns reuse on, and the same change turns it off.

**Non-Goals:**

- A general store for check results, or signed evidence.
- More reuse for a pull request whose last run was light. The report counts these cases.

## Decisions

### PROOF-1. Compare the tested tree

Example: pull request #322 has the head `H`, and its squash merge made the commit `C` on `main`. CI accepts the pass when these facts are all true:

1. The merged pull request `N` has `C` as its `merge_commit_sha`, the base `main`, and a head in this repository.
2. A `pull_request` run of `ci.yml` for `H`, in this repository, has the conclusion `success`, and its jobs are a [complete Linux pass](#proof-2-require-the-complete-set-of-jobs).
3. Each entry of `referenced_workflows` of that run has a path in this repository, the `ref` `refs/pull/N/merge`, and the same `sha`.
4. The tree of that `sha` is the tree of `C`.

Fact 4 compares what the run tested with what is on `main`. It needs no assumption about the history of `main` or the type of the merge. Fact 3 refuses the run of a different pull request with the same head. A missing or empty field is a missing proof. A retry of a run uses the same commit, so the field stays correct.

On the 30 pushes, this rule proves the same 19, and the 7 other merges have a different tree. For #306 the missing browser job refuses the proof first. These 19 are the decisions of the first attempt. The run on `main` then failed for 5 of them (#301, #305, #307, #308 and #316), so a later lookup gives no proof for these 5 (PROOF-3).

Alternatives:

- Prove the tree from the history: the head has the tree of `C` and contains the first parent of `C`. The adversarial review refused this. A second pull request from the same branch, or a forced change of `main`, can give a run that tested a different tree. The rules of the repository do not refuse a forced change.
- The pull request run uploads its tree as an artifact. It adds a format, an upload and a retention time, and the API already has the fact.
- Save the cache records in the scope of `main`. GitHub does not permit this for a pull request run.

#### Decision for a push to main

```mermaid
flowchart TD
  A[Push to main selects the Linux jobs] --> B{Merged pull request of this repository made the commit?}
  B -- no or error --> F[Run every selected job]
  B -- yes --> C{Complete Linux pass for its head?}
  C -- no or error --> F
  C -- yes --> D{That run tested the tree of the commit?}
  D -- no or error --> F
  D -- yes --> R{An attempt of a direct run of the commit failed?}
  R -- yes or error --> F
  R -- no --> E{Mode}
  E -- report --> G[Write the decision and run every selected job]
  E -- reuse --> H[Write the link and skip the Linux jobs]
```

### PROOF-2. Require the complete set of jobs

A complete Linux pass has the conclusion `success` for `ci-ok`, `Lint and validate`, each job that the Linux scope selects, the browser job and the site job. A job in a called workflow has the name `<caller> / <job>`, so the script compares the part before ` / `.

The list is in `scripts/ci-scope.mbtx`. A test reads `ci.yml` and fails when the list and the jobs with the Linux scope are different. So a new job cannot be missing from the proof.

`classify_ci_run_jobs` in `scripts/release.mbtx` stays as it is for direct runs. It does not look at the site job, because the release has its own site job.

The script reads the newest attempt of a run. A run that passed after a retry of a failed job counts, as it does for the merge. A run that is in progress again has no conclusion, so it does not count.

### PROOF-3. A direct failure removes the proof

Example: the run on `main` was short, and the nightly run then failed for the same commit because the runner image changed. The release plan reads only successful direct runs, so it would see no direct run and accept the pull request pass. Today the release runs its own checks in this case, and it must continue to do so.

The script therefore gives no proof when a direct run of the commit has a failed or timed-out job in one of its attempts. This rule includes the run that the script is a part of: without it, "Re-run all jobs" after a failure could find the proof, skip the job that failed, and give a green `main` without a new test. The fast-track workflow then sees only the direct results, and its current rules show the failure and run the checks that are missing.

### PROOF-4. Keep the proof in the scope script

`moonx scripts/ci-scope.mbtx` makes the decision for a push. A new call, `moonx scripts/ci-scope.mbtx --pull-request-pass <commit>`, writes the ID of the proven run, or nothing. It writes nothing in the mode `report`. It writes the reason to the standard error output, and a missing proof is not a failure.

`scripts/release.mbtx` makes this call through its lookups when it finds no direct run, so its tests can give the answer. The job `plan` of `fast-track.yml` already starts task scripts. It makes the call and gives the run ID to the job `check-ci` as an output.

An alternative is a copy of the proof in each program. Three copies of the same lookups can become different.

The two jobs of `fast-track.yml` read the runs of `ci.yml` in JavaScript in the workflow. The standards tell us to move the logic that a change touches into a tested script. The commands `ci-checks` and `check-ci` of `scripts/fast-track.mbtx` thus replace those two parts. The job `check-ci` now needs a checkout and the setup action. The list of the direct events is one shared block in the three scripts, with a test that compares the copies.

### MODE-1. Put the mode in the script

The mode is one constant in `scripts/ci-scope.mbtx`, with the values `report` and `reuse`. It starts as `report`. A change of the mode is a reviewed commit, and it is a part of the tested tree. The functions get the mode as an argument, so the tests cover the two modes.

A repository variable is an alternative. It changes without a review, and a run does not show its history.

### MODE-2. Conditions to turn reuse on

The owner decides with the report of at least 10 merges that selected the Linux jobs. For each proven pass, the log of the pull request run and the log of the run on `main` must name the same tree. The log is a different source from the field that PROOF-1 reads, so this check can find an error in it. One different tree stops the change of the mode.

A run on `main` that fails after a proven pass is not a wrong decision by itself. Record its cause in the issue.

### NIGHT-1. Run the Linux jobs each night

The repeat runs find unstable tests. Without them, only a pull request finds such a test. `ci.yml` gets a `schedule` trigger at 05:00 UTC, two hours before the nightly platform tests. An event without a base commit already selects every Linux job.

The script first looks for a complete Linux pass in the direct runs (`push`, `merge_group`, `workflow_dispatch`, `schedule`) of the same commit. With such a pass, the night has nothing new to test, and the run has only the lint job. A pull request pass does not count here. An error of the lookup gives a complete run.

In the mode `report`, the runs on `main` are complete, so the nightly run tests the Linux jobs only after a light, failed or cancelled run.

A separate workflow is an alternative. It needs a copy of the job list, and its results are not in the runs of `ci.yml` that the metrics and the two consumers read.

### USE-1. Count a scheduled run as a direct run

A scheduled run checks out the head of `main` directly. The release plan and the fast-track workflow thus accept `schedule` as a direct event. The fast-track page also shows a nightly failure (PROOF-3).

### SEC-1. Keep the permissions read-only

The lint job gets `actions: read`. It needs this permission to list runs and jobs. It already has `contents: read` and `pull-requests: read`. The job `plan` of `fast-track.yml` gets `pull-requests: read`, and the step that makes the call gets `GH_TOKEN`. Without them the proof would always be missing, and nobody would see it. The job `plan` of `release.yml` already has the permissions. The proof trusts a pull request from a branch of this repository, as the slice records do. The author of such a branch can also change `ci.yml` itself, so review of the pull request stays the control.

The workflow puts no text from a pull request into a command. The script passes only a commit ID that it has parsed, and numbers.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The field of PROOF-1 has a different meaning than expected, or GitHub changes it, and `main` keeps an untested tree | The mode `report` comes first, and MODE-2 compares the two logged trees. A missing field gives a complete run |
| An unstable test passes on the pull request and nobody sees it on `main` | The nightly run tests each new head of `main` |
| The tree is the same, but the runner image or an external service changed | The nightly run finds this in less than one day. The tools are pinned in the tree |
| A new Linux job is not in the proof | The test of PROOF-2 compares the list with `ci.yml` |
| A reader takes a short run on `main` as a full test | The summary names the source run, and consumers require the complete set of jobs |
| The API is slow or has an error | The script runs every job and writes the reason. Each call has a time limit |
| A short run on `main` does not save the shared caches (Playwright, Rego JARs), so after a tool update each pull request downloads them | The nightly run saves them on `main` |
| A nightly failure gets no attention | GitHub sends a message for a failed scheduled run, and `mise run factory:metrics` reads the runs of `ci.yml` |

## Migration Plan

1. Merge this change with the mode `report`. The runs on `main` still run every job.
2. Collect at least 10 merges, and compare the trees as MODE-2 says.
3. The owner decides. A pull request with one changed line sets the mode to `reuse`.
4. To go back, set the mode to `report`. No stored data needs a cleanup.
