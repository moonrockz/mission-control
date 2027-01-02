# tooling/release Specification

## Purpose
Make the build and release scripts parse their inputs and classify failures once, as typed values, so that a typo or an unexpected text cannot change what a release does.

## Requirements

### Requirement: Release inputs
The release script SHALL parse the GitHub event, `dry_run`, skip flags, `attestation_reason`, `reuse_run_id`, optional `channel`, `promote_version`, `attestation_id`, and the ref once into typed values (a run trigger of dry run, push, or promotion, a channel, a smoke-override or attestation selection, and a git ref of branch or version tag), and SHALL stop with a typed error naming any invalid event, flag, reason, run ID, channel, or ref type.

#### Scenario: Unknown event
- **WHEN** the release plan runs with the event `pull_request` or `pull-request`
- **THEN** the script stops with a typed error that names the event, and plans no release

#### Scenario: Invalid skip flag
- **WHEN** the release plan runs with `SKIP_MACOS_SMOKE=yes`
- **THEN** the script stops with a typed error that names `yes`, and plans no release

#### Scenario: Unknown release channel
- **WHEN** the release plan runs with `CHANNEL=canary`
- **THEN** the script stops with a typed error that names `canary`, and plans no release

### Requirement: Build targets
The build, test and distribution scripts SHALL parse each target argument into a backend (`wasm`, `wasm-gc`, `js` or `native`) or a distribution target, and SHALL stop with a usage error for any other text before they run a build.

#### Scenario: Misspelled target
- **WHEN** a user runs `mise run test -- jss`
- **THEN** the script stops with a usage error that names `jss`, and runs no test

### Requirement: Failure classes
The publish and release scripts SHALL classify a failed command once into refused, conflict, transient, already published or other, from one table, and SHALL retry only transient failures.

#### Scenario: Same table in both scripts
- **WHEN** the publish and the release script classify the same output
- **THEN** both give the same class

### Requirement: Script exit codes
Every task script SHALL exit with 0 for success, 1 for a failure and 2 for a usage error.

#### Scenario: Usage error
- **WHEN** a user runs `moonx scripts/versions.mbtx` with no arguments
- **THEN** the script prints its usage and exits with 2

### Requirement: Release facts
The release script SHALL read whether the commit is on main and the state of the GitHub release (missing, incomplete or complete) as typed values, and SHALL skip only a version whose release is complete.

#### Scenario: Draft release
- **WHEN** the GitHub release of the version is a draft with every asset
- **THEN** the plan releases the version

### Requirement: Typed script errors
The version and credentials scripts SHALL give each error as a typed case, and SHALL print the message of that case.

#### Scenario: No version line
- **WHEN** the root `moon.mod` has no version line
- **THEN** the version check fails with the message `The root moon.mod has no version line.`

### Requirement: Whole breaking change notes
WHEN a commit body wraps a `BREAKING CHANGE:` footer at a line that starts with `Type::name` or `owner/module:`, the changelog SHALL show the whole footer.

#### Scenario: Wrapped footer
- **WHEN** a footer line ends with `use OpenSpecProfile() or` and the next line starts with `OpenSpecProfile::of_tree.`
- **THEN** the breaking change note ends with `OpenSpecProfile::of_tree.`

### Requirement: Shared version scope
The version script SHALL require the root version for every workspace module except `moonrockz/mission-control-tools`, and SHALL NOT change the tools version when it sets the workspace version.

#### Scenario: Tools version differs
- **WHEN** the root `moon.mod` is 0.1.0 and `apps/tools/moon.mod` is 0.3.0
- **THEN** `mise run validate:versions` passes when every other module and sibling import is 0.1.0

### Requirement: Separate release workflows
The main Release workflow SHALL NOT build, tag or publish the tools CLI, and its tag filter SHALL NOT match a `tools-v` tag.

#### Scenario: Tools tag push
- **WHEN** the tag `tools-v0.1.0` is pushed
- **THEN** the main Release workflow does not start

### Requirement: Desktop app version
The version script SHALL require the root version for the module `apps/desktop-host` and its sibling imports, and SHALL set that version with the workspace version, although the module is not a workspace member.

#### Scenario: Desktop app has an old version
- **WHEN** the root `moon.mod` is 0.5.0 and `apps/desktop-host/moon.mod` is 0.4.0
- **THEN** `mise run validate:versions` fails and names `apps/desktop-host/moon.mod`

### Requirement: UI bundle check
The validation task SHALL build the web UI and SHALL fail when the bundle in the server package is not equal to the new build. WHEN the release script sets a version, the script SHALL write the bundle again.

#### Scenario: Old bundle
- **WHEN** a change to `apps/web` does not include a new bundle
- **THEN** `mise run validate` fails and names `mise run web:bundle`

### Requirement: Release files of the desktop app
WHEN the Release workflow releases a version, the GitHub release SHALL have `desktop.json` and the archives of the app and of the engine for each platform of the app. The workflow SHALL NOT mark the release as complete without one of these files.

#### Scenario: One build fails
- **WHEN** the build of the app for `darwin-arm64` fails
- **THEN** the workflow creates no release, and "Re-run failed jobs" continues the release after the cause is gone

#### Scenario: Release without the app
- **WHEN** the GitHub release of the newest version has no `desktop.json`
- **THEN** `mise run release:status` fails and names the file

### Requirement: Check of the desktop app before a release
WHEN the desktop app files are built, the Release workflow SHALL install the app on a clean runner of each platform and verify that its server reports the release version, and SHALL publish nothing if a check fails. WHERE an administrator starts the Release workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true` and a valid `attestation_reason`, the workflow SHALL skip that platform's desktop check while still running the Linux check.

#### Scenario: File that is missing in an archive
- **WHEN** an archive of the app does not have its program in a normal release
- **THEN** the verification job of that platform fails, and the workflow publishes nothing

#### Scenario: Admin skips Windows smoke
- **WHEN** an administrator starts the Release workflow via `workflow_dispatch` on `main` with `skip_windows_smoke=true` and a valid `attestation_reason`
- **THEN** the workflow skips `verify-windows` and `smoke-windows-arm64`, still runs the Linux and macOS checks, and publishes after `release-ok` passes

### Requirement: Command that can make an encrypted connection
The command in each platform archive SHALL make encrypted connections to GitHub. WHEN the release files are built, the workflow SHALL verify this with a request to GitHub on each platform, and SHALL publish nothing on failure. WHERE an administrator runs `workflow_dispatch` with `skip_macos_smoke` or `skip_windows_smoke` and a valid `attestation_reason`, the workflow SHALL skip that platform while still checking Linux.

#### Scenario: Command that cannot load OpenSSL
- **WHEN** `mission-control-linux-x64.tar.gz` has a static command, which cannot load OpenSSL
- **THEN** the check of `linux-x64` fails, and the workflow publishes nothing

### Requirement: Commands for Linux x64
WHEN the Release workflow releases a version, the GitHub release SHALL have `mission-control-linux-x64.tar.gz` with a command for glibc 2.31 and later, and `mission-control-linux-x64-musl.tar.gz` with a static command.

#### Scenario: Linux without glibc
- **WHEN** a user starts the command of `mission-control-linux-x64-musl.tar.gz` on Alpine
- **THEN** the command starts, and needs no library of the system

### Requirement: Separate build for each binary
WHEN CI or the Release workflow builds the release files, the workflow SHALL build each native binary in its own job, without a wait for another binary, and SHALL pack the release files only after each binary is built.

#### Scenario: Windows build that takes long
- **WHEN** the build of `windows-x64` takes longer than the other builds
- **THEN** the other binaries are built at the same time, and only the pack job waits for it

#### Scenario: Failed build of one binary
- **WHEN** the build of `darwin-x64` fails, and a person runs the failed jobs again
- **THEN** the workflow builds only `darwin-x64` again, and packs the same files of the other binaries

### Requirement: Build of one binary
WHEN a person or a workflow names a target, the distribution script SHALL build the binary of only this target. IF the target has no build of its own, or the machine cannot build it, THEN the distribution script SHALL build nothing and SHALL name the reason.

#### Scenario: Static command for Linux
- **WHEN** a person builds the binary of `linux-x64-musl`
- **THEN** the script makes the static program, and does not build the one with glibc

#### Scenario: Windows on ARM
- **WHEN** a person builds the binary of `windows-arm64`
- **THEN** the script stops with a usage error that says that the archive has the program of `windows-x64`

#### Scenario: Windows binary on Linux
- **WHEN** a person builds the binary of `windows-x64` on Linux
- **THEN** the script fails and says that it needs a Windows machine

### Requirement: Complete set of binaries
IF a binary of the release is missing, THEN the distribution script SHALL fail before it writes a release file, and SHALL name the target.

#### Scenario: Missing artifact
- **WHEN** the pack step runs without the binary of `linux-arm64`
- **THEN** the script fails and names `linux-arm64`, and it writes no file to `dist/`

### Requirement: Command for Windows on ARM
WHEN releasing a version after 0.6.0, the GitHub release SHALL include `mission-control-windows-arm64.zip` with a runnable command. WHEN built, the workflow SHALL verify it in `smoke-windows-arm64` on Windows on ARM unless an administrator runs `workflow_dispatch` with `skip_windows_smoke=true` and a valid `attestation_reason`. IF the command does not start, THEN the workflow SHALL publish nothing.

#### Scenario: Installation with mise
- **WHEN** a user on Windows on ARM runs `mise use -g github:moonrockz/mission-control`
- **THEN** mise installs `mission-control-windows-arm64.zip`, and `mission-control version` gives the version of the release

#### Scenario: Release before this file
- **WHEN** a maintainer runs `mise run release:status` and the newest release is v0.6.0
- **THEN** the check does not ask for `mission-control-windows-arm64.zip`

#### Scenario: Admin skips Windows smoke on release
- **WHEN** an administrator starts the Release workflow via `workflow_dispatch` on `main` with `skip_windows_smoke=true` and a valid `attestation_reason`
- **THEN** the workflow skips `smoke-windows-arm64` and still includes `mission-control-windows-arm64.zip` in the release

### Requirement: Publish list has each imported workspace module
The publish list SHALL have each module of the workspace that a module of the list imports, at a position before the module that imports it. IF a module of the list imports a module of the workspace that is not in the list or that comes after it, THEN the tests of the publish script SHALL fail and SHALL name the two modules.

#### Scenario: An imported module is not in the list
- **WHEN** the tests of the publish script run the check with a fixture in which `moonrockz/numerics` is a member of the workspace, `moonrockz/rego` imports it, and no copy of the list has `moonrockz/numerics`
- **THEN** the check reports that `moonrockz/rego` imports `moonrockz/numerics`, which is not in the list

#### Scenario: An imported module comes later in the list
- **WHEN** the tests of the publish script run the check with a fixture in which `moonrockz/rego` comes before `moonrockz/numerics`
- **THEN** the check reports that `moonrockz/rego` imports `moonrockz/numerics`, which comes later

#### Scenario: A module outside the workspace is not necessary in the list
- **WHEN** the tests of the publish script run the check with a fixture in which a module of the list imports `moonbitlang/x`, which is not a member of the workspace
- **THEN** the check reports nothing for that import

#### Scenario: The lists of the repository
- **WHEN** the tests of the publish script read `moon.work`, the `moon.mod` file of each member and the publish list
- **THEN** the check reports nothing

### Requirement: Admin smoke override
WHERE a `workflow_dispatch` release enables an unsigned skip flag without a verified signed attestation, the release script SHALL require a single-line `attestation_reason` (8 to 1000 characters), verify via GitHub API that `GITHUB_TRIGGERING_ACTOR` holds `admin`, and restrict unsigned overrides on `>= 1.0.0` releases and `skip_linux_smoke`, `skip_validate`, and `skip_browser` to pre-1.0 releases. IF any guard fails, THEN the script SHALL fail with a typed error before building.

#### Scenario: Administrator skips macOS smoke
- **WHEN** a triggering actor with repository permission `admin` starts `release.yml` via `workflow_dispatch` on `main` with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the release plan succeeds, selects `verify-windows` and does not select `verify-macos`, and writes an audit record with the actor and reason to `GITHUB_STEP_SUMMARY`

#### Scenario: Missing attestation reason blocks override
- **WHEN** a triggering actor with repository permission `admin` starts `release.yml` via `workflow_dispatch` with `skip_macos_smoke=true` and an empty `attestation_reason` and no verified signed attestation
- **THEN** the release script stops with a typed error requiring `attestation_reason`, and no build starts

#### Scenario: Non-administrator attempts smoke override
- **WHEN** a triggering actor with repository permission `write` starts or re-runs `release.yml` via `workflow_dispatch` with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the release script stops with a typed error stating that only a repository administrator may skip platform smoke checks, and no build starts

#### Scenario: Push event with skip environment variable
- **WHEN** the release plan runs for a `push` event with `SKIP_MACOS_SMOKE=true` and no verified signed attestation
- **THEN** the release script refuses the override with a typed error

### Requirement: Browser checks on the application release candidate
WHEN the plan selects an application release or dry run, the Release workflow SHALL require `test-browser` to run Chromium, WebKit and Firefox on that candidate before `release-ok` can succeed, unless `plan` verified that `ci.yml` already passed `Test browser (chromium, webkit, firefox)` on the exact same commit or Git tree or an administrator explicitly enabled `skip_browser` pre-1.0 with an `attestation_reason`.

#### Scenario: Preparation did not run browsers
- **WHEN** a version preparation PR omitted browser checks or a developer deferred WebKit
- **THEN** Release runs the full suite independently of PR coverage unless an administrator attests `skip_browser=true`

#### Scenario: Unexpected browser skip
- **WHEN** the browser job fails, is cancelled or skips on a planned release without a verified `ci.yml` browser pass or attested `skip_browser=true`
- **THEN** the gate blocks publication

### Requirement: Release verification gate
The Release workflow SHALL gate `publish` and `release` through `release-ok` (`if: always()`), re-verifying inputs, admin role, `attestation_reason`, `reuse_run_id`, resolved channel grade, and active attestations, comparing them with the plan, and allowing `skipped` only for a job that the plan does not select. The `publish` and `release` jobs SHALL check `!cancelled()` and `needs.<job>.result == 'success'` (allowing skipped `publish` on `NonProduction` releases).

#### Scenario: Admin skip does not skip GitHub release
- **WHEN** an administrator runs a release with `skip_macos_smoke=true` and a valid `attestation_reason`, `verify-macos` and `smoke-darwin-x64` are `skipped`, and every other required job is `success`
- **THEN** `release-ok` succeeds, `publish` runs, and `release` creates the GitHub release

#### Scenario: Cancelled macOS runner blocks publish
- **WHEN** a normal `stable` release has no active macOS override or attestation and GitHub cancels `verify-macos` in the queue
- **THEN** `release-ok` fails, and neither `publish` nor `release` runs

#### Scenario: Non-Production release creates GitHub prerelease when publish is skipped
- **WHEN** `channel=preview` sets `publish-mooncakes=false`, `release-ok` succeeds, and `publish` is `skipped`
- **THEN** `release` still executes and creates GitHub Release `v0.19.0` with `prerelease: true`

#### Scenario: Plan and inputs disagree
- **WHEN** the plan has a waiver for Windows smoke, and the dispatch inputs do not have `skip_windows_smoke=true`
- **THEN** `release-ok` fails and names the check, and neither `publish` nor `release` runs

#### Scenario: Dry run has a plan that publishes
- **WHEN** the dispatch input `dry_run` is `true`, and the purpose of the plan is a publication
- **THEN** `release-ok` fails and names the purpose, and neither `publish` nor `release` runs

#### Scenario: Empty output
- **WHEN** a release has no `reuse_run_id`, and GitHub gives the gate no value for the output `reuse-run-id`
- **THEN** the gate reads the output as empty text, and does not fail for it

#### Scenario: Value for the jobs is not the value of the plan
- **WHEN** the plan is for `preview`, and the output `channel-grade` is `Production`
- **THEN** `release-ok` fails and names the output, and no GitHub release is created

#### Scenario: Failed job that the gate does not need
- **WHEN** the plan selects `verify-windows`, and `release-ok` does not need `verify-windows`
- **THEN** `release-ok` fails and names the job

#### Scenario: Job that the plan does not know
- **WHEN** `release-ok` needs a job that the plan does not name
- **THEN** `release-ok` fails and names the job

#### Scenario: Nothing to release
- **WHEN** a push finds a version whose release is complete
- **THEN** `release-ok` succeeds only when each build, smoke and verify job is `skipped`

### Requirement: Consolidated post-build release verification
WHEN the Release workflow finishes packing `dist/` for a `Production` release, the Release workflow SHALL run the built-artifact archive smoke check (version and extension classifier) and desktop installation and HTTPS verification for `darwin-arm64` in `verify-macos` on one clean `macos-latest` runner, and for `windows-x64` in `verify-windows` on one clean `windows-latest` runner, without checking out or rebuilding the repository from source in Wave 2.

#### Scenario: Single macOS runner per release wave
- **WHEN** a normal `stable` release runs on `main`
- **THEN** Wave 1 acquires one `macos-latest` runner (`build-desktop`) and finishes before `build` packs `dist/`, and Wave 2 acquires one clean `macos-latest` runner (`verify-macos`), so at most one `macos-latest` runner is requested at any time

#### Scenario: Resuming a release with reuse_run_id
- **WHEN** Wave 1 `build` and `site` succeeded in an earlier `release.yml` run for the exact same commit and an operator triggers `workflow_dispatch` with `reuse_run_id`
- **THEN** `plan` and `release-ok` verify repository, workflow path, non-fork origin, commit SHA, job success, and unexpired artifacts, `build` downloads and verifies `dist/` checksums and `desktop.json` version alignment (`verify-dist`) plus `site-asset`, and downstream jobs complete without rebuilding Wave 1

### Requirement: Signed Mission Control attestation smoke waiver
WHERE a direct `Production` release uses a Mission Control attestation on `__mission-control__` to waive `smoke:macos` or `smoke:windows` before `build`, the release script SHALL require a `Commit`-targeted SSH-signed attestation bound to exact `commit_sha` and `version` under `Pre1_0`, verified against `origin/main:.config/mission-control-signers`, non-revocation, non-expiry, and live GitHub `admin` permission.

#### Scenario: Pre-build commit-bound attestation waives macOS smoke
- **WHEN** `__mission-control__` contains a valid SSH-signed `Commit(commit_sha, version)` `smoke:macos` waiver verified against `origin/main:.config/mission-control-signers` and live `admin` permission
- **THEN** `plan` records a signed waiver for macOS smoke and does not select `verify-macos`, `release-ok` re-verifies the attestation, and the attestation ID and signer appear in `GITHUB_STEP_SUMMARY`

#### Scenario: Wrong commit SHA refuses smoke waiver
- **WHEN** a signed `smoke:macos` attestation binds commit `aaaa...` while `release.yml` runs on commit `bbbb...`
- **THEN** `plan` fails closed with a commit-mismatch error and skips no smoke job

#### Scenario: Waiver is revoked during the run
- **WHEN** `plan` accepts a signed `smoke:macos` waiver, and the waiver is revoked before `release-ok` runs
- **THEN** `release-ok` fails and names the attestation, and neither `publish` nor `release` runs

#### Scenario: Attestation with a different skip flag
- **WHEN** an administrator starts a pre-1.0 release with `skip_macos_smoke=true`, `skip_browser=true`, a valid `attestation_reason` and an attestation that is not valid
- **THEN** `plan` stops with a typed error, and no build starts

### Requirement: Protected GitHub Environment for release secrets and promotion
The Release workflow SHALL run `publish`, `release`, and promotion jobs inside a protected GitHub Environment (`release-production` restricted to `main` and `v*` refs) holding `MOONCAKES_USER_TOKEN`, and SHALL read `.config/mission-control-signers` explicitly from `origin/main` rather than the checked-out working tree.

#### Scenario: Topic-branch workflow edit cannot access release environment secrets
- **WHEN** a write collaborator dispatches a modified `release.yml` from a non-main branch
- **THEN** GitHub Environment branch protection blocks `publish`, `release`, and promotion from accessing `MOONCAKES_USER_TOKEN` or running against production

### Requirement: Channels of the fast track
IF the channel is `insiders` or `dev`, THEN the Release workflow SHALL stop before the first build and SHALL name the fast-track workflow.

#### Scenario: Insiders channel in the Release workflow
- **WHEN** an administrator starts `release.yml` with `channel=insiders`
- **THEN** the plan stops with an error that names `fast-track.yml`, and publishes nothing

### Requirement: Non-Production fast release and async post-release verification workflow
WHEN the Release workflow runs for the channel `nightly` or `preview`, the workflow SHALL require Linux validation, 3-engine browser checks, artifact builds, and Linux smoke checks, SHALL create a GitHub `prerelease`, SHALL defer `mooncakes.io` publication by default, SHALL record `ChannelReleasePublished` in `release/ledger`, and SHALL dispatch `post-release-verify.yml` at `--ref v<version>`.

#### Scenario: Preview channel creates prerelease and status reports deferred publish
- **WHEN** `release.yml` runs with `channel=preview` and all Linux, browser, and build jobs succeed
- **THEN** `release` publishes GitHub Release `v0.19.0` with `prerelease: true`, skips `mooncakes.io`, dispatches `post-release-verify.yml` at `--ref v0.19.0`, and `release:status` reports `PrereleaseDeferred` without error

### Requirement: Attestation-gated no-rebuild release promotion
WHEN `release.yml` runs in promotion mode for a `NonProduction` version, the workflow SHALL verify `checksums.txt` and every downloaded asset against the attested `Release` digest, SHALL verify passing `CiRunJobRef` jobs or a signed `channel:stable` admin attestation against `origin/main`, SHALL check out exact `commit_sha` to publish to `mooncakes.io`, SHALL flip the GitHub Release to `latest` without rebuilding binaries, and SHALL record `ReleasePromoted`.

#### Scenario: Promotion elevates prerelease without rebuilding archives
- **WHEN** an admin triggers promotion for `preview` release `v0.19.0` at commit `a1b2c3d4...` with a valid signed `Release` `channel:stable` attestation
- **THEN** the workflow verifies `checksums.txt` and all assets, checks out `a1b2c3d4...` for `publish`, flips GitHub Release `v0.19.0` to `latest` without running `binaries` or `build-desktop`, and appends `ReleasePromoted` to `release/ledger`

### Requirement: Pull request pass as release evidence
WHERE the reuse mode of CI is `reuse`, WHEN no direct run of `ci.yml` qualifies the candidate commit, the release plan SHALL accept the proven pull request pass of that commit as the `ci.yml` pass for `validate` and `test-browser`, and SHALL record the ID of the pull request run.

#### Scenario: Release of a commit with a short run on main
- **WHEN** an administrator starts a release for a commit whose run on `main` used a pull request pass
- **THEN** the plan names the pull request run as the evidence, and all platform, signing, provenance and publication gates stay the same

#### Scenario: Short run is not evidence
- **WHEN** the run on `main` skipped the Linux jobs and the plan cannot prove the pull request pass
- **THEN** the Release workflow runs its own validation and its own browser job

#### Scenario: Nightly failure of the candidate
- **WHEN** the pull request pass has the tree of the candidate, and the nightly run for the same commit failed
- **THEN** the Release workflow runs its own validation and its own browser job

#### Scenario: Release preparation pull request
- **WHEN** a release pull request ran only the preparation checks and merges into `main`
- **THEN** no pull request pass exists, and the Release workflow runs its own validation and its own browser job

#### Scenario: Report mode
- **WHEN** the mode is `report`
- **THEN** the release plan uses only direct runs of `ci.yml`, as before

### Requirement: One decision for each release check
WHEN the release script plans a release or a dry run, the release script SHALL record one decision for each of the checks validation, browser, Linux smoke, macOS smoke and Windows smoke: run, covered by a named CI run, waived by a named authority, or deferred by the channel. IF a check does not permit a decision, THEN the release script SHALL stop with a typed error.

#### Scenario: Preview channel defers checks
- **WHEN** the plan runs with `channel=preview` and no skip flag
- **THEN** the decisions for macOS smoke and Windows smoke are deferred, and no decision is a waiver

#### Scenario: Admin waives one platform
- **WHEN** an administrator starts a `stable` release with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the decision for macOS smoke is a waiver with the actor and the reason, and the decision for Windows smoke is run

#### Scenario: Signed waiver for a check that does not permit it
- **WHEN** a plan has a signed waiver for browser checks
- **THEN** the release script stops with a typed error that names the check

#### Scenario: Waiver that is not necessary
- **WHEN** an administrator starts a `preview` release with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the decision for macOS smoke is deferred, and the audit record also names the waiver as requested and not necessary

#### Scenario: Browser waiver after a CI pass
- **WHEN** an administrator starts a release with `skip_browser=true` and a valid `attestation_reason`, and CI passed the three browsers for the same commit
- **THEN** the decision for browser checks names the CI run, and the audit record also names the waiver as requested and not necessary

#### Scenario: Waiver that is not necessary and not permitted
- **WHEN** a person with the permission `write` starts a `preview` release with `skip_macos_smoke=true`
- **THEN** the release script stops with a typed error, and no build starts

### Requirement: Release jobs follow the plan
The Release workflow SHALL run a job other than `release-ok` after `plan` only when the plan selects that job, and a job that needs the release files SHALL also require the result `success` of `build`. IF a job condition does not have the form for its job, or a job reads an output that `plan` does not declare, THEN the factory check of the release conditions SHALL fail and SHALL name the job. IF `release-ok` can pass without its verification command, THEN the factory check SHALL fail.

#### Scenario: Reused files are verified
- **WHEN** a run with `reuse_run_id` skips the builders, and `build` succeeds
- **THEN** each smoke and verify job that the plan selects runs with the reused files

#### Scenario: No release files
- **WHEN** the build of one binary fails or is cancelled
- **THEN** no smoke or verify job starts

#### Scenario: Condition of another job
- **WHEN** the condition of `verify-macos` reads the entry of `verify-windows`
- **THEN** `mise run validate:factory` fails and names `verify-macos`

#### Scenario: Gate that verifies nothing
- **WHEN** the step of `release-ok` that runs the gate has `continue-on-error: true`
- **THEN** `mise run validate:factory` fails and names `release-ok`

#### Scenario: Missing entry
- **WHEN** the plan has no entry for `publish` in a `stable` release
- **THEN** `publish` does not run, and `release` creates no GitHub release

#### Scenario: Prerelease keeps its grade
- **WHEN** a `preview` release passes the gate
- **THEN** `release` creates the GitHub release with `prerelease: true`

### Requirement: Release audit record
WHEN a release or a dry run has a check that does not run, the release script SHALL write the check and the reason from its decision to `GITHUB_STEP_SUMMARY`. The record SHALL name an administrator or a signer only for a waiver that the script verified.

#### Scenario: Deferred checks are not a waiver
- **WHEN** the gate passes for a `preview` release with no skip flag
- **THEN** the record says that the channel defers macOS smoke and Windows smoke, and names no administrator

#### Scenario: A second administrator runs the failed jobs again
- **WHEN** one administrator starts a release with a waiver, and a different administrator runs its failed jobs again
- **THEN** the gate verifies the permission of the second administrator, and the record names both

### Requirement: Publication after the gate
The Release workflow SHALL start `publish` only after `release-ok` has the result `success`, for a release and for a promotion.

#### Scenario: Failed gate stops a promotion
- **WHEN** an administrator starts a promotion, `verify-promotion` succeeds, and `release-ok` fails
- **THEN** `publish` and `promote` do not run

### Requirement: Split CI job in a release plan
WHEN the release plan reads a run of `ci.yml` for the candidate, the release plan SHALL count a split job, such as `Test (native)` or `Test browser (chromium, webkit, firefox)`, as passed only when the run has each part of that job and each part succeeded.

#### Scenario: One browser is missing
- **WHEN** the run has a success for Chromium and WebKit, and no result for Firefox
- **THEN** the plan does not use that run for `test-browser`, and the Release workflow runs all three browsers

#### Scenario: All parts passed
- **WHEN** each part of `Test (native)` and of the browser job succeeded, with each other Linux job and `ci-ok`
- **THEN** the plan uses that run for `validate` and for `test-browser`
