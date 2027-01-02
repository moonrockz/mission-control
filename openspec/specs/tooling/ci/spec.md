# tooling/ci Specification

## Purpose
Give each change the checks that can find a fault in it, so that a change of only the requirements gets a result in minutes and a change of the code gets all applicable tests before a merge. A merge needs only results that the change can control, and a release needs the results of each system.

The requirement files are `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml`. Each other file of the repository is a code file, also a guide or a workflow.

## Requirements

### Requirement: Change of only requirements
WHEN a pull request or a push to `main` changes only requirement files, the CI workflow SHALL run the lint, validate and requirement checks, and SHALL skip each other job.

#### Scenario: Archive of a change
- **WHEN** a pull request moves a folder from `openspec/changes/` to `openspec/changes/archive/` and updates `openspec/specs/`
- **THEN** the lint job runs, no build or test job runs, and `ci-ok` passes

#### Scenario: Requirement and code
- **WHEN** a pull request changes `openspec/specs/cli/launch/spec.md` and `apps/cli/main.mbt`
- **THEN** every job runs

#### Scenario: Schema of the proposals
- **WHEN** a pull request changes only `openspec/schemas/mission-control/schema.yaml`
- **THEN** every job runs

#### Scenario: File that leaves the code
- **WHEN** a pull request moves `docs/guides/desktop.md` to `openspec/specs/desktop.md`
- **THEN** every job runs

### Requirement: Code that already passed
WHEN a pull request comes from a branch of this repository, and the code files of its run are the same as in an earlier run of the same pull request that passed, the CI workflow SHALL run the lint, validate and requirement checks, and SHALL skip each other job that has a passed result for this code.

#### Scenario: Task tick after a full run
- **WHEN** the full CI passed for a code pull request, and the next push only ticks a task in `tasks.md`
- **THEN** no build or test job runs, and `ci-ok` passes

#### Scenario: Task tick after a failure
- **WHEN** a test job failed for a code pull request, and the next push only ticks a task
- **THEN** every job runs

#### Scenario: Main moved
- **WHEN** the full CI passed for a code pull request, other code was merged into `main`, and the next push only ticks a task
- **THEN** every job runs, because the merged code is different

### Requirement: Unknown scope
IF the CI workflow cannot find the changed files or a safe earlier result, THEN the CI workflow SHALL run every job selected for the event (Linux jobs for `push` and `merge_group`, the selected `slices` input for `workflow_dispatch`, and Linux plus any labeled slices for `pull_request`).

#### Scenario: First push of a branch
- **WHEN** the commit before a push to `main` is not in the history
- **THEN** every Linux job runs

#### Scenario: Pull request from a fork
- **WHEN** the Linux CI passed for a pull request from a fork that changes code, and the next push only ticks a task
- **THEN** every job selected for that pull request runs, because an earlier run of a fork is no safe evidence

#### Scenario: Merge group
- **WHEN** the CI workflow runs for a merge group
- **THEN** every Linux job runs

#### Scenario: Run by hand
- **WHEN** a person starts the CI workflow by hand with `workflow_dispatch`
- **THEN** every job matching the `slices` input runs (default `linux`, or any chosen combination up to `full`)

### Requirement: Requirement checks
The CI workflow SHALL validate all OpenSpec changes and specs in strict mode in each run, and SHALL run the acceptance tests that read the `openspec/` tree of the repository in each run.

#### Scenario: Requirement without a scenario
- **WHEN** a pull request adds a requirement without a scenario
- **THEN** the lint job fails, and `ci-ok` fails

#### Scenario: Requirement not in EARS form
- **WHEN** a pull request changes only requirement files, and one requirement sentence is not in EARS form
- **THEN** the lint job fails, and `ci-ok` fails

### Requirement: Browser selection for a Linux code run
WHEN an ordinary Linux code run has a validated comparison for a same-repository pull request or push to main, the workflow SHALL omit `test-browser` only if every path is known to be independent of the browser suites and the pull request does not request `ci:full`. The workflow SHALL keep every other selected check and withhold a complete Linux pass when browser checks were omitted.

#### Scenario: Independent tools code
- **WHEN** the comparison contains only standalone tools CLI source and guide prose
- **THEN** the selected Linux jobs run without the product browser suites and no full Linux record is written

#### Scenario: Mixed change
- **WHEN** the same comparison includes a server contract, browser fixture, tool pin or unknown path
- **THEN** the browser job is required and an unexpected skip fails the gate

#### Scenario: Move out of the UI
- **WHEN** a file moves from the UI into an independent directory
- **THEN** the original path keeps the browser checks selected

### Requirement: Knowledge base documents
WHEN a validated same-repository pull request or push to `main` changes only regular `100644` Markdown files under `kb/` outside `kb/generated/`, optionally alongside requirement files, the CI workflow SHALL run lint, validation and strict knowledge base checks, SHALL keep explicitly requested platform slices, SHALL skip the ordinary Linux jobs and SHALL NOT record a full Linux pass.

#### Scenario: Plan update
- **WHEN** a pull request edits only plans under `kb/mission-control/plans/` and carries no platform labels
- **THEN** the lint job checks the knowledge base, `ci-ok` requires that job to succeed, and the build, test, browser, site and smoke jobs are skipped

#### Scenario: Broken knowledge link
- **WHEN** a changed document introduces a broken link that the validator reports as a warning
- **THEN** strict validation fails the lint job and `ci-ok` fails

#### Scenario: Mixed or unsafe change
- **WHEN** a comparison includes a knowledge document and application code, a file under `kb/generated/`, a non-Markdown file under `kb/`, a symbolic link or an executable document
- **THEN** the workflow keeps ordinary coverage and validates the knowledge base when a Markdown document changed

#### Scenario: Missing comparison
- **WHEN** the checkout lacks the previous commit of a push
- **THEN** strict knowledge validation runs alongside ordinary coverage

### Requirement: Static site image assets
WHEN a validated same-repository pull request or push to `main` changes only regular image blobs under `site/assets/screenshots/` or `site/assets/front-page/`, optionally combined with requirement files or eligible guide prose, the CI workflow SHALL run the lint, validate, and site checks, SHALL keep any explicitly requested non-Linux slices, SHALL skip the ordinary Linux build and test jobs, and SHALL NOT write a complete Linux pass record.

#### Scenario: Screenshot-only pull request
- **WHEN** a same-repository pull request adds or updates `.png` files under `site/assets/screenshots/` or `.webp` files under `site/assets/front-page/` with ordinary `100644` file mode
- **THEN** the lint and site jobs run, the ordinary Linux build, test, browser, Rego, and Linux smoke jobs are skipped, `ci-ok` passes, and no complete Linux slice cache record is written

#### Scenario: Screenshot added after a code pass
- **WHEN** the Linux slice already passed for a same-repository code pull request and a subsequent push adds or updates a regular image blob under `site/assets/screenshots/`
- **THEN** the program digest matches the passed Linux slice, the site digest invalidates, only the lint and site jobs run, and `ci-ok` passes

#### Scenario: Unsafe asset mode or non-image path
- **WHEN** a pull request commits an executable file, a symbolic link, a non-image file under `site/assets/screenshots/`, or an asset outside `site/assets/screenshots/` and `site/assets/front-page/`
- **THEN** the CI workflow falls back to ordinary code coverage and runs the selected Linux jobs

### Requirement: Only a complete result counts
The CI workflow SHALL record a code pull request slice (`ci-linux`, `ci-windows`, `ci-macos`, or `ci-binaries`) as passed only when every job of that slice succeeded for the current code hash, and SHALL save the cache records from `ci-ok` only for the slices that ran and passed in that run.

#### Scenario: No Windows machine
- **WHEN** a pull request carries `ci:windows`, every Linux job passed, GitHub cancels `smoke-tests-windows` because no machine is free, and the next push only ticks a task
- **THEN** the Linux slice is reused, and `smoke-tests-windows` runs again because its slice has no passed record

#### Scenario: No macOS machine
- **WHEN** a pull request carries `ci:macos`, every Linux job passed, GitHub cancels `smoke-tests-macos` because no machine is free, and the next push only ticks a task
- **THEN** the Linux slice is reused, and `smoke-tests-macos` runs again because its slice has no passed record

#### Scenario: Adding a label after Linux passed
- **WHEN** the Linux slice passed and saved its record for a pull request, and a maintainer adds `ci:windows` and selects "Re-run all jobs"
- **THEN** the re-run skips the Linux jobs and runs only `smoke-tests-windows`

#### Scenario: Cancelled run
- **WHEN** a new push cancels a run
- **THEN** the cancelled run saves no passed record for any slice

### Requirement: Result of ci-ok
The check `ci-ok` SHALL require success for each selected job, including `test-browser` unless the Linux slice is skipped or browser coverage is explicitly independent. The check SHALL reject any failure, cancellation or unexpected skip.

#### Scenario: Unlabeled pull request
- **WHEN** an unlabeled code pull request passes all Linux jobs and skips `smoke-tests-windows`, `smoke-tests-macos`, `binaries`, and `cross-build`
- **THEN** `ci-ok` passes without waiting for a macOS or Windows runner

#### Scenario: Failure on Windows
- **WHEN** a pull request carries `ci:windows` and `smoke-tests-windows` fails
- **THEN** `ci-ok` fails and names `smoke-tests-windows`

#### Scenario: No macOS machine for a merge
- **WHEN** GitHub has no macOS machine and a pull request has no `ci:macos` or `ci:full` label (or removes that label and re-runs), and each selected job passed
- **THEN** `ci-ok` passes without waiting for a macOS runner

#### Scenario: Failure on macOS
- **WHEN** a pull request carries `ci:macos` and `smoke-tests-macos` fails or is cancelled
- **THEN** `ci-ok` fails until `smoke-tests-macos` passes or the `ci:macos` label is removed and the run is re-run

#### Scenario: Unexpected skip of a selected slice
- **WHEN** `macos-scope` is `run` and `smoke-tests-macos` has result `skipped`
- **THEN** `ci-ok` fails and names `smoke-tests-macos`

### Requirement: Merge into main
The repository SHALL accept a change of `main` only when `ci-ok` passed for it. WHERE an administrator merges a pull request, the repository SHALL allow the merge without `ci-ok`.

#### Scenario: Failed test
- **WHEN** `ci-ok` failed for a pull request, and a person without the administrator role merges it
- **THEN** GitHub refuses the merge

#### Scenario: Decision of an administrator
- **WHEN** GitHub cancels the Windows jobs because no machine is free, and an administrator chooses to merge without the rule
- **THEN** GitHub merges the pull request

#### Scenario: Direct push
- **WHEN** a person pushes a new commit directly to `main`
- **THEN** GitHub refuses the push

### Requirement: Smoke tests before a release
WHEN the Release workflow releases a version, the Release workflow SHALL publish only after built-artifact verification passed on macOS and Windows. WHERE an administrator starts the Release workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true` and a valid `attestation_reason`, the Release workflow SHALL allow publication without the verification jobs of the skipped operating system.

#### Scenario: Fault on macOS that was merged
- **WHEN** a pull request was merged with a macOS launch regression and a normal release starts on `main`
- **THEN** `verify-macos` fails, `release-ok` fails, and the Release workflow publishes no module and creates no GitHub release

#### Scenario: No macOS machine for a release
- **WHEN** GitHub cancels `verify-macos` of a release and a person runs the failed jobs again
- **THEN** `release-ok` blocks publication while cancelled, and the release continues after `verify-macos` passes

#### Scenario: Administrator skips macOS smoke during runner outage
- **WHEN** a repository administrator starts the Release workflow via `workflow_dispatch` on `main` with `skip_macos_smoke` set to `true` and a valid `attestation_reason`
- **THEN** the Release workflow skips `verify-macos` and `smoke-darwin-x64`, `release-ok` passes, and `publish` and `release` both run after Linux and Windows checks pass

### Requirement: Extension run before a release
WHEN the Release workflow has built the archives, the Release workflow SHALL run `mission-control kb validate` with the program of each archive for Linux, macOS and Windows, on a runner of the system of that archive, in a project whose rule pack has an extension classifier with a real module. The Release workflow SHALL publish only after each of these runs reported the findings that the facts of the module give.

#### Scenario: Program that does not run the module
- **WHEN** the program of the archive `darwin-arm64` reports `rego-classifier-failed` or `extension-unavailable` for the project of the check
- **THEN** the workflow publishes no module and creates no GitHub release

#### Scenario: Dry run of a pull request
- **WHEN** a pull request changes code, and its Release dry run builds the archives
- **THEN** the dry run runs the module with the program of each archive for Linux, macOS and Windows

#### Scenario: Archive for Windows
- **WHEN** the Release workflow has built the archive `windows-arm64`
- **THEN** the check of that archive runs `mission-control kb validate` on a Windows ARM64 runner, and the workflow publishes only after it reported the findings of the module

### Requirement: Linux-only default CI
WHEN a pull request without `ci:*` platform labels or a push to `main` changes code, the CI workflow SHALL run only the Linux jobs, or only the lint job when a push to `main` uses a proven pull request pass, and SHALL skip the Windows smoke tests, the macOS smoke tests, and the native binary cross-builds.

#### Scenario: Unlabeled code pull request
- **WHEN** a pull request with no `ci:*` label changes `apps/cli/main.mbt`
- **THEN** the CI workflow runs the Linux build, test, browser, Rego, site, and Linux smoke jobs, skips Windows smoke tests, macOS smoke tests, `binaries`, and `cross-build`, and passes `ci-ok` when the Linux jobs pass

#### Scenario: Release merge on main
- **WHEN** a release pull request merges into `main` and changes `moon.mod`
- **THEN** the CI workflow runs only the Linux jobs on `push` to `main`, and acquires no macOS or Windows runner while the Release workflow runs

### Requirement: Label-gated non-Linux CI
WHERE a pull request carries one or more of the labels `ci:windows`, `ci:macos`, `ci:binaries`, and `ci:full`, the CI workflow SHALL add the matching non-Linux slices to the Linux jobs for that pull request, where `ci:windows` selects `smoke-tests-windows`, `ci:macos` selects `smoke-tests-macos`, `ci:binaries` selects `binaries` and `cross-build`, and `ci:full` selects all three.

#### Scenario: Single platform label
- **WHEN** a code pull request carries the label `ci:macos`
- **THEN** the CI workflow selects the Linux jobs and `smoke-tests-macos`, and skips `smoke-tests-windows`, `binaries`, and `cross-build`

#### Scenario: Combined labels
- **WHEN** a code pull request carries both `ci:windows` and `ci:macos`
- **THEN** the CI workflow selects the Linux jobs, `smoke-tests-windows`, and `smoke-tests-macos`

#### Scenario: Full label
- **WHEN** a code pull request carries `ci:full`
- **THEN** the CI workflow selects the Linux jobs, `smoke-tests-windows`, `smoke-tests-macos`, `binaries`, and `cross-build`

### Requirement: Live labels on re-run
WHEN a `pull_request` run of the CI workflow executes and `GITHUB_TOKEN` is available, the scope script SHALL fetch the live labels of the pull request from the GitHub API so that toggling a `ci:*` label and selecting "Re-run all jobs" selects the current slices without a new commit.

#### Scenario: Label added before manual re-run
- **WHEN** the Linux slice passed for a pull request, a maintainer adds `ci:macos`, and the maintainer selects "Re-run all jobs" on that pull request run
- **THEN** the scope script reads `ci:macos` from the live GitHub API, hits the Linux slice cache, skips the Linux jobs, and runs only `smoke-tests-macos`

#### Scenario: Label removed during a runner outage
- **WHEN** `smoke-tests-macos` is cancelled on a pull request carrying `ci:macos`, the maintainer removes `ci:macos`, and the maintainer selects "Re-run all jobs"
- **THEN** the scope script reads no `ci:*` labels, reuses the passed Linux slice, skips `smoke-tests-macos`, and `ci-ok` passes

### Requirement: Consolidated smoke-test runner per system
WHEN the CI workflow runs smoke tests for an operating system, the smoke-test workflow SHALL execute the desktop syntax and type check, the extension kit tests, and the launch and platform tests in one job on one runner of that operating system, invoked through separate caller jobs (`smoke-tests-linux`, `smoke-tests-windows`, `smoke-tests-macos`).

#### Scenario: Labeled macOS pull request
- **WHEN** a pull request carries `ci:macos` and the macOS smoke slice has no cached pass
- **THEN** `smoke-tests-macos` acquires one `macos-latest` runner for all macOS smoke checks instead of three separate jobs

### Requirement: Scarce-runner budget check
The baseline factory validation (`mise run validate:factory`) SHALL run `ci-runner-budget` on `.github/workflows/*.yml`, and SHALL fail on any `pull_request` trigger in `release.yml` or `release-tools.yml`, any ungated macOS or Windows job in `ci.yml`, any pair of non-ancestor `macos-latest` jobs in one workflow, any unresolved runner expression, or more than one job per OS in `smoke-tests.yml`.

#### Scenario: Ungated macOS job added to CI
- **WHEN** a contributor adds a new `macos-latest` job or ungated `binaries.yml` call to `.github/workflows/ci.yml`
- **THEN** `mise run validate:factory` fails and names the offending workflow and job

#### Scenario: Release pull request trigger reintroduced
- **WHEN** a contributor adds an `on.pull_request` trigger to `.github/workflows/release.yml`
- **THEN** `mise run validate:factory` fails and reports the forbidden trigger

#### Scenario: Parallel macOS overlap across different depths
- **WHEN** a workflow has a `macos-latest` job needing `plan` and a second `macos-latest` job needing `site` (neither an ancestor of the other)
- **THEN** `mise run validate:factory` fails and names both jobs that can run concurrently

### Requirement: Knowledge commands in the smoke tests on Windows
WHEN the smoke tests run on Windows, the CI workflow SHALL run the launch scenarios of the `kb` commands with the real command in the native and the wasm forms, and the tests of the file system stores of `moonrockz/mission-control-knowledge` on the native target.

#### Scenario: Launch scenario of kb validate on Windows
- **WHEN** a pull request breaks the read of a drive path by `mission-control kb validate`
- **THEN** the launch job of the smoke tests on Windows fails, and `ci-ok` fails

#### Scenario: Machine store on Windows
- **WHEN** a pull request breaks the machine store for the layout of Windows drives
- **THEN** the smoke tests on Windows fail in the tests of the file system stores

### Requirement: Rego Java SDK dependency caching
WHEN the CI workflow runs `test-rego-wasm`, the CI workflow SHALL restore and save `_build/rego-wasm/jars` before running `mise run test:rego-wasm`, using a versioned cache key derived from the hash of `tests/rego-wasm-sdk/jars.sha256` so that a complete, checksum-valid cache reuses local JARs without requesting Maven Central.

#### Scenario: Complete valid cache hit in test-rego-wasm
- **WHEN** `test-rego-wasm` restores a complete, checksum-valid `_build/rego-wasm/jars` directory for an unchanged `tests/rego-wasm-sdk/jars.sha256`
- **THEN** `fetch-jars.mjs` verifies all 16 local SHA-256 digests and issues zero HTTP requests

#### Scenario: Damaged or missing cached entry recovers cleanly
- **WHEN** `_build/rego-wasm/jars` contains 15 valid JARs and 1 missing or checksum-mismatched JAR
- **THEN** `fetch-jars.mjs` downloads and verifies only the missing or damaged JAR and leaves the other 15 untouched

#### Scenario: Lockfile update invalidates cache
- **WHEN** a contributor updates a JAR version or checksum in `tests/rego-wasm-sdk/jars.sha256`
- **THEN** the cache key hash changes and `fetch-jars.mjs` downloads and verifies the updated JARs

### Requirement: Bounded retry for Rego Java SDK downloads
IF a pinned JAR download in `tests/rego-wasm-sdk/fetch-jars.mjs` receives HTTP `429`, HTTP `408`, HTTP `5xx`, or a transient network error, THEN the downloader SHALL retry with bounded exponential backoff honoring any `Retry-After` header within a shared total download deadline. IF a download receives a non-retryable `4xx` status, fails SHA-256 verification, or exhausts the attempt or deadline budget, THEN the downloader SHALL fail immediately and SHALL NOT write an invalid file to disk.

#### Scenario: Transient HTTP 429 honors Retry-After above default backoff
- **WHEN** Maven Central responds with HTTP `429` and `Retry-After: 8` on the first attempt and HTTP `200` with valid bytes on the second attempt
- **THEN** `fetch-jars.mjs` sleeps `8000` ms (rather than the `1000` ms initial exponential delay), retries the request, verifies the SHA-256 digest, and writes the JAR

#### Scenario: Shared total download deadline prevents job timeout
- **WHEN** repeated `429` or `503` responses with large `Retry-After` headers across one or more JARs would exceed the shared download deadline
- **THEN** `fetch-jars.mjs` stops before exceeding the deadline without starting another sleep or request and exits non-zero naming the failing JAR path and budget exhaustion

#### Scenario: Permanent 404 fails immediately without retry
- **WHEN** the server returns HTTP `404` for a JAR path
- **THEN** `fetch-jars.mjs` makes no second attempt and exits non-zero immediately

#### Scenario: Checksum mismatch leaves no corrupted file on disk
- **WHEN** the server returns HTTP `200` with bytes whose SHA-256 digest does not match `tests/rego-wasm-sdk/jars.sha256`
- **THEN** `fetch-jars.mjs` fails immediately without retrying and writes no JAR file to `_build/rego-wasm/jars`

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

### Requirement: Parts of the native tests
WHEN the Linux jobs run, the CI workflow SHALL run the native tests in two parts on separate machines: the part `suites` with each test package under `tests/`, and the part `modules` with each other test package.

#### Scenario: New package
- **WHEN** a pull request adds the package `pkgs/server/new` with native tests to a module of the workspace
- **THEN** the part `modules` runs its tests, and the part `suites` does not

#### Scenario: Same tests as before
- **WHEN** both parts run for the same files as one run of `mise run test -- native`
- **THEN** the sum of the tests of both parts is the number of tests of that one run

#### Scenario: Memory of a machine
- **WHEN** a part builds and runs its test programs
- **THEN** it has the limit of two test jobs at the same time

### Requirement: Parts of the browser checks
WHEN the browser checks run in the Linux jobs, the CI workflow SHALL run the checks of each of Chromium, WebKit and Firefox on a separate machine, with the release `mission-control` command.

#### Scenario: Checks of one browser
- **WHEN** the part `webkit` runs
- **THEN** it runs the browser store checks, the UI checks, the policy modules and the two launch checks in WebKit, and no check in a different browser

#### Scenario: Independent change
- **WHEN** the change is independent of the browser suites
- **THEN** no part of `test-browser` runs, and the run is not a complete Linux pass

### Requirement: Complete parts
IF the parts that `.github/workflows/ci.yml` runs are not exactly the parts that the test script or the browser script knows, THEN the script tests SHALL fail and name the difference.

#### Scenario: Missing browser
- **WHEN** a change removes `firefox` from the parts of `test-browser`, and the browser script still has Firefox
- **THEN** the script tests fail and name `firefox`

#### Scenario: Part that is not used
- **WHEN** the steps of `test` do not give the part of the machine to the test command
- **THEN** the script tests fail

### Requirement: Failure of one part
WHEN one part of a split job fails, the CI workflow SHALL let the other parts finish, and `ci-ok` SHALL fail.

#### Scenario: Failure in Firefox
- **WHEN** a UI check fails only in Firefox
- **THEN** the parts `chromium` and `webkit` finish with their own results, and `ci-ok` fails and names `test-browser`

### Requirement: Split job in a complete Linux pass
The CI workflow SHALL count a split job as passed in the search for a pull request pass or for a direct pass only when the run has each part of that job and each part succeeded.

#### Scenario: Missing part
- **WHEN** the list of jobs of a run has the parts `chromium` and `webkit` with a success and has no part `firefox`
- **THEN** the run is not a complete Linux pass

#### Scenario: Skipped job
- **WHEN** GitHub lists a skipped split job one time, with a name that has no part
- **THEN** the run is not a complete Linux pass

### Requirement: One command for all parts
WHEN a person runs `mise run test` without a part, or `mise run test:browser` without an engine, the command SHALL run each part. IF a person gives a part or an engine that does not exist, THEN the command SHALL run no test, SHALL name the possible values, and SHALL end with the exit code 2.

#### Scenario: Full native tests
- **WHEN** a person runs `mise run test -- native`
- **THEN** the command runs the packages of `suites` and of `modules`

#### Scenario: Unknown engine
- **WHEN** a person runs `mise run test:browser -- --engine safari`
- **THEN** no browser starts, the message names `chromium`, `webkit` and `firefox`, and the exit code is 2
