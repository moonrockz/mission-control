# tooling/fast-track Specification

## Purpose

Publish manual `insiders` and `dev` fast-track builds per platform as soon as startup and checksum gates pass, report missing and post-publication checks back to the release page, maintain a newest-good-build channel index with automatic rollback on failure, and keep fast-track builds strictly separated from stable releases.

## Requirements

### Requirement: Start of a fast-track build
WHEN an administrator starts the fast-track workflow, the workflow SHALL accept the channels `insiders` and `dev` only. The workflow SHALL build `insiders` only from a commit on `main`, and SHALL build `dev` from each branch of the repository. The workflow SHALL run from main and pin the selected branch to one commit. IF the original actor or the actor that starts a rerun lacks administrator access, THEN the workflow SHALL stop before publication.

#### Scenario: Insiders from main
- **WHEN** an administrator starts the workflow on `main` with the channel `insiders`
- **THEN** the workflow builds the newest commit of `main`

#### Scenario: Insiders from a branch
- **WHEN** an administrator starts the workflow with source branch `fix/today` with the channel `insiders`
- **THEN** the workflow stops before the first build and names the channel `dev`

#### Scenario: Stable
- **WHEN** a person starts the workflow with the channel `stable`
- **THEN** the workflow stops with an error that names `release.yml`

#### Scenario: Person without the right
- **WHEN** a person with write access and no administrator right starts the workflow
- **THEN** the workflow stops and publishes nothing

### Requirement: Platforms of a build
WHERE the administrator names platforms, the workflow SHALL build only these, and the release page SHALL name the platforms that the build does not have. The default SHALL be all platforms of a stable release.

#### Scenario: Linux only
- **WHEN** an administrator starts an insiders build with the platform `linux-x64`
- **THEN** the workflow uses no macOS and no Windows machine, and the page says that the build is for `linux-x64` only

### Requirement: Publication without a wait
WHEN the files of one platform are ready, the workflow SHALL publish them and SHALL NOT wait for another platform, for a test or for a smoke check. The workflow SHALL NOT publish a file if an attempted start failed or its checksum is wrong. WHERE no machine of the build can start the file, the release page SHALL say that the file was never started.

#### Scenario: No macOS machine
- **WHEN** the files for Linux and Windows are ready and the macOS app still waits for a machine
- **THEN** the release has the files for Linux and Windows, and its page says that the macOS app is not ready

#### Scenario: Program that does not start
- **WHEN** the command for Linux ends with an error when the build starts it
- **THEN** the workflow publishes no Linux command and the run fails

#### Scenario: Failing CI
- **WHEN** the CI of the commit failed or did not end
- **THEN** the workflow publishes the build, and the release page names the failed or open CI run

### Requirement: Known gaps
The workflow SHALL write each check of a stable release that did not pass for this commit to the summary of the run before the first build, and to the list `Not checked` of the release page.

#### Scenario: Browser checks did not run
- **WHEN** a build has no browser checks for its commit
- **THEN** the release page names the three browser engines in the list `Not checked`

#### Scenario: CI passed before
- **WHEN** the CI of the same commit passed the native tests
- **THEN** the list `Not checked` does not have the native tests, and the page has the link to that run

### Requirement: Checks after the publication
WHEN a fast-track build is published, the workflow SHALL start its remaining checks and SHALL write each result to the release page. IF a check fails, THEN the workflow SHALL put a warning with the name of the check at the top of the page and SHALL offer the newest earlier build without a failed check for updates.

#### Scenario: Late failure
- **WHEN** `insiders-42` is published and its check on Windows fails 20 minutes later
- **THEN** the page of `insiders-42` starts with a warning, and an update gives `insiders-41`

#### Scenario: All checks pass
- **WHEN** each check of `insiders-42` passes
- **THEN** the list `Not checked` is empty and the page has the link to the checks

#### Scenario: No good build
- **WHEN** the first build of a channel fails a check
- **THEN** an update gives no build and names the failed check

### Requirement: Application version of a fast-track build
The workflow SHALL calculate the next stable version from the full history of the pinned main commit before reserving an Insiders number. The version SHALL exceed the latest stable tag. The workflow SHALL use that version for every Insiders checkout, packaged identity and desktop manifest. The workflow SHALL keep the source version for Dev. The workflow SHALL NOT change the source branch or reserve a stable tag.

#### Scenario: Insiders targets the next minor release
- **WHEN** the source declares 0.19.0 and the automatic release calculation returns v0.20.0
- **THEN** the Insiders CLI, desktop app, server and desktop manifest report 0.20.0 and a dev build of the same source reports 0.19.0

#### Scenario: The selected source no longer matches the calculation
- **WHEN** main moves between checkout and source selection or a newer version cannot be established
- **THEN** the workflow stops before reserving a number

#### Scenario: A packaged version differs from the plan
- **WHEN** a native startup check reports the expected Insiders tag and commit but an earlier version
- **THEN** the workflow refuses to upload that target

### Requirement: Number and tag of a build
The workflow SHALL give each build of a channel the next number, and SHALL use the tag `<channel>-<number>`. The GitHub release SHALL be a prerelease and SHALL NOT be the latest release. The workflow SHALL NOT use a number again.

#### Scenario: Two builds of one version
- **WHEN** two insiders builds come from commits with the version 0.19.0
- **THEN** their tags are `insiders-42` and `insiders-43`, and the latest release is still v0.18.0

#### Scenario: Two runs at the same time
- **WHEN** two administrators start an insiders build at the same time
- **THEN** the builds have different numbers

#### Scenario: Tag starts no stable release
- **WHEN** the workflow makes the tag `insiders-42`
- **THEN** the workflow `release.yml` does not start

### Requirement: Separation from stable
The fast-track workflow SHALL have no access to the credentials for `mooncakes.io` and SHALL publish no module. The release tools SHALL refuse the promotion of a fast-track build. A fast-track run SHALL NOT wait for a stable release and SHALL NOT cancel one.

#### Scenario: Promotion
- **WHEN** an administrator asks for the promotion of `insiders-42`
- **THEN** the tools refuse and say that a stable release needs its own build and checks

#### Scenario: Both at the same time
- **WHEN** a stable release waits for a macOS machine and an administrator starts an insiders build
- **THEN** the insiders build starts, and the stable release continues

### Requirement: Local verification of an Insiders macOS smoke failure
WHEN an administrator on `main` submits an attestation for the full macOS smoke suite, the workflow SHALL verify the signature with the trusted Mac's configured key. It SHALL bind the pass to the repository, numbered Insiders tag, release ID, report digest, commit, suite definition, platform, log digest and completion time. It SHALL require a pass after the hosted failure, no other failure and no outstanding check.

#### Scenario: Trusted verification after a hosted failure
- **WHEN** both the original and triggering administrators have permission and valid evidence resolves the only failed check of an Insiders prerelease
- **THEN** the release shows the hosted failure and signed local pass, and the workflow refreshes the Insiders index under the channel lock with the usual integrity checks, without rebuilding, pruning or changing stable releases

#### Scenario: Ineligible evidence
- **WHEN** a signature is invalid, the key is absent, the tag or commit differs, the report has changed, another failure remains or the evidence predates the failure
- **THEN** the workflow refuses the update and leaves the release and index unchanged

#### Scenario: Retry after the index write failed
- **WHEN** the same verified evidence is submitted again for the same unchanged release
- **THEN** the workflow can refresh the index without adding another attestation or losing the original failure

### Requirement: Pull request pass in an Insiders build
WHERE the reuse mode of CI is `reuse`, WHEN the fast-track workflow builds a commit that has a proven pull request pass, the fast-track workflow SHALL count the passed jobs of that pull request run as checked, and SHALL link that run on the release page.

#### Scenario: Insiders build after a short run on main
- **WHEN** the run on `main` skipped the Linux jobs because of a pull request pass
- **THEN** the build does not repeat those Linux checks, and the release page links the pull request run

#### Scenario: No proof
- **WHEN** the commit has no proven pull request pass and no direct pass
- **THEN** the release page shows the missing checks as not checked, and the workflow runs them as before

#### Scenario: Nightly failure for the same commit
- **WHEN** the nightly run failed a job for the commit, and the pull request run passed that job
- **THEN** the workflow does not use the pull request run, and the release page has the warning, the failed check and the status `failed`

### Requirement: Nightly result as direct evidence
The fast-track workflow SHALL read a scheduled run of `ci.yml` for the exact commit as a direct run, with its passed and failed jobs.

#### Scenario: Nightly pass
- **WHEN** only the nightly run passed the Linux jobs for the commit
- **THEN** the workflow counts those jobs as checked

### Requirement: Split CI job in the checks of a build
WHEN the fast-track workflow reads a run of `ci.yml`, the fast-track workflow SHALL report the check `Test (native)` as passed only when each of its parts succeeded in that run, and as failed when one of its parts failed. The workflow SHALL report each browser from the part of that browser only.

#### Scenario: One part of the native tests failed
- **WHEN** the part `modules` succeeded and the part `suites` failed in the same run
- **THEN** the release page names `Test (native)` as failed, for each order of the jobs in the answer of GitHub

#### Scenario: One browser failed
- **WHEN** the part `webkit` failed, and the parts `chromium` and `firefox` succeeded
- **THEN** the release page names `WebKit` as failed, and `Chromium` and `Firefox` as passed

#### Scenario: Cancelled part
- **WHEN** the part `suites` succeeded and the part `modules` was cancelled
- **THEN** the workflow does not report `Test (native)` as passed
