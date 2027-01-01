# Spec Delta

## ADDED Requirements

### Requirement: Pull request pass on main
WHERE the reuse mode is `reuse`, WHEN a push to `main` has a proven pull request pass, the CI workflow SHALL skip the Linux jobs and the site job, and SHALL run the lint, validate and requirement checks.

#### Scenario: Merge of a pull request that is up to date
- **WHEN** the complete Linux pass of a pull request tested the same tree as the new commit on `main`, and the mode is `reuse`
- **THEN** only the lint job runs, and `ci-ok` passes

#### Scenario: Lint failure on main
- **WHEN** the push has a proven pull request pass and the lint job fails
- **THEN** `ci-ok` fails

### Requirement: Proof of a pull request pass
The CI workflow SHALL accept a pull request pass for a commit of `main` only when a merged pull request of this repository made that commit, and one successful `pull_request` run of `ci.yml` for that pull request tested the same Git tree with a success for every Linux job, the browser job, the site job, the lint job and `ci-ok`.

#### Scenario: Concurrent merge
- **WHEN** a different pull request merged after the run of this pull request, so the run tested a different tree
- **THEN** every selected Linux job runs

#### Scenario: Same head in a second pull request
- **WHEN** the run of the merged pull request failed, and a second pull request with the same head passed
- **THEN** every selected Linux job runs, because the passed run is not a run of the merged pull request

#### Scenario: Head with the same tree and a run with a different tree
- **WHEN** the head has the same tree as the new commit, but its run tested a merge with a file that `main` does not have now
- **THEN** every selected Linux job runs

#### Scenario: Rebase merge of one commit
- **WHEN** a rebase merge makes one new commit with the tree that the pull request run tested
- **THEN** the pull request pass is proven

#### Scenario: Light last run
- **WHEN** the last push of the pull request only ticked a task, so its run skipped the Linux jobs
- **THEN** every selected Linux job runs

#### Scenario: Browser job was not necessary
- **WHEN** the pull request run skipped `test-browser` because the change was independent of the browser
- **THEN** the run is not a complete pass, and every selected Linux job runs

#### Scenario: Pull request from a fork
- **WHEN** the head of the merged pull request is in a fork
- **THEN** every selected Linux job runs

#### Scenario: Merge by an administrator without a pass
- **WHEN** an administrator merged the pull request and its `ci-ok` failed
- **THEN** every selected Linux job runs

### Requirement: Missing proof
IF the CI workflow cannot read a fact of the proof, THEN the CI workflow SHALL run every selected job and SHALL write the reason.

#### Scenario: GitHub API error
- **WHEN** the API gives an error or an answer that the script cannot read
- **THEN** the lint job does not fail for this reason, every selected Linux job runs, and the summary names the failed lookup

#### Scenario: Direct push
- **WHEN** no merged pull request made the commit
- **THEN** every selected Linux job runs

### Requirement: Direct failure and a pull request pass
IF an attempt of a direct run of `ci.yml` for the commit has a failed or timed-out job, THEN the CI workflow SHALL treat the pull request pass as not proven.

#### Scenario: Run again after a nightly failure
- **WHEN** the nightly run failed for a commit, and a maintainer runs the short run of that commit on `main` again
- **THEN** every selected Linux job runs

#### Scenario: Run again after a failure on main
- **WHEN** the first attempt of the run on `main` failed a Linux job, and a maintainer selects "Re-run all jobs"
- **THEN** every selected Linux job runs, and a consumer gets no proof for the commit after the new attempt passes

### Requirement: Report mode
WHILE the reuse mode is `report`, the CI workflow SHALL write the decision that the mode `reuse` would make, and SHALL run every job that it selects without a pull request pass.

#### Scenario: Proven pass in report mode
- **WHEN** a push to `main` has a proven pull request pass and the mode is `report`
- **THEN** the summary names the pull request run, and every selected Linux job runs

### Requirement: Visible reuse decision
WHEN the CI workflow runs for a push to `main` that selects the Linux jobs, the lint job SHALL write the mode, the decision, the tree, and the link to the pull request run or the reason for a full run to the run summary.

#### Scenario: Maintainer looks for the tests
- **WHEN** a maintainer opens a run on `main` that skipped the Linux jobs
- **THEN** the summary has a link to the pull request run that tested the same tree

### Requirement: Tested tree in the log
WHEN the CI workflow finds the scope of a run, the lint job SHALL write the Git tree of its checkout to the log.

#### Scenario: Check of the report
- **WHEN** a maintainer compares a reported pull request run with the run on `main`
- **THEN** the logs of the two lint jobs give the two trees

### Requirement: Nightly Linux run
WHEN the nightly schedule starts the CI workflow, the CI workflow SHALL run every Linux job on the head of `main`, unless one direct run of `ci.yml` for that commit already has a complete Linux pass.

#### Scenario: Merge that used a pull request pass
- **WHEN** the last run on `main` skipped the Linux jobs because of a pull request pass
- **THEN** the nightly run runs every Linux job

#### Scenario: Day without a merge
- **WHEN** the nightly run of the day before passed all Linux jobs for the same commit
- **THEN** the nightly run runs only the lint job

#### Scenario: Failed night
- **WHEN** a Linux job failed in the nightly run of the day before for the same commit
- **THEN** the nightly run runs every Linux job again

#### Scenario: Scarce runners
- **WHEN** the nightly schedule starts the CI workflow
- **THEN** the run uses no macOS or Windows runner

## MODIFIED Requirements

### Requirement: Linux-only default CI
WHEN a pull request without `ci:*` platform labels or a push to `main` changes code, the CI workflow SHALL run only the Linux jobs, or only the lint job when a push to `main` uses a proven pull request pass, and SHALL skip the Windows smoke tests, the macOS smoke tests, and the native binary cross-builds.

#### Scenario: Unlabeled code pull request
- **WHEN** a pull request with no `ci:*` label changes `apps/cli/main.mbt`
- **THEN** the CI workflow runs the Linux build, test, browser, Rego, site, and Linux smoke jobs, skips Windows smoke tests, macOS smoke tests, `binaries`, and `cross-build`, and passes `ci-ok` when the Linux jobs pass

#### Scenario: Release merge on main
- **WHEN** a release pull request merges into `main` and changes `moon.mod`
- **THEN** the CI workflow runs only the Linux jobs on `push` to `main`, and acquires no macOS or Windows runner while the Release workflow runs
