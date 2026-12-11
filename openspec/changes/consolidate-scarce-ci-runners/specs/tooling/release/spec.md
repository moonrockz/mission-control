# Spec Delta

## ADDED Requirements

### Requirement: Admin smoke override
WHERE a person starts the Release workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true`, the release script SHALL enforce an audited workflow guard that verifies via the GitHub collaborator permission API that `GITHUB_TRIGGERING_ACTOR` (falling back to `GITHUB_ACTOR`) holds `admin`. IF the event is not `workflow_dispatch`, the actor is not `admin`, or the check fails, THEN the script SHALL fail with a typed error before any build starts.

#### Scenario: Administrator skips macOS smoke
- **WHEN** a triggering actor with repository permission `admin` starts `release.yml` via `workflow_dispatch` on `main` with `skip_macos_smoke=true`
- **THEN** the release plan succeeds, writes `skip-macos-smoke=true` and `skip-windows-smoke=false` to `GITHUB_OUTPUT`, and writes an audit warning to `GITHUB_STEP_SUMMARY`

#### Scenario: Non-administrator attempts smoke override
- **WHEN** a triggering actor with repository permission `write` starts or re-runs `release.yml` via `workflow_dispatch` with `skip_macos_smoke=true`
- **THEN** the release script stops with a typed error stating that only a repository administrator may skip platform smoke checks, and no build starts

#### Scenario: Push event with skip environment variable
- **WHEN** the release plan runs for a `push` event with `SKIP_MACOS_SMOKE=true`
- **THEN** the release script refuses the override with a typed error

### Requirement: Release verification gate
The Release workflow SHALL gate `publish` and `release` through `release-ok` (`if: always()`), which re-verifies `admin` permission for `GITHUB_TRIGGERING_ACTOR` on active smoke overrides, allows `skipped` only for overridden jobs, and fails on any failure, cancellation, or unexpected skip. The `publish` and `release` jobs SHALL use explicit `!cancelled()` and `needs.<job>.result == 'success'` checks so intentional skips do not block publication.

#### Scenario: Admin skip does not skip GitHub release
- **WHEN** an administrator runs a release with `skip_macos_smoke=true`, `verify-macos` and `smoke-darwin-x64` are `skipped`, and every other required job is `success`
- **THEN** `release-ok` succeeds, `publish` runs, and `release` creates the GitHub release

#### Scenario: Cancelled macOS runner blocks publish
- **WHEN** a normal release has `skip_macos_smoke=false` and GitHub cancels `verify-macos` in the queue
- **THEN** `release-ok` fails, and neither `publish` nor `release` runs

### Requirement: Consolidated post-build release verification
WHEN the Release workflow finishes packing `dist/`, the Release workflow SHALL run the archive smoke check, the desktop installation check, and the platform smoke tests for `darwin-arm64` in `verify-macos` on one clean `macos-latest` runner, and for `windows-x64` in `verify-windows` on one clean `windows-latest` runner, running archive and desktop checks before checking out the repository.

#### Scenario: Single macOS runner per release wave
- **WHEN** a normal release runs on `main`
- **THEN** Wave 1 acquires one `macos-latest` runner (`build-desktop`) and finishes before `build` packs `dist/`, and Wave 2 acquires one clean `macos-latest` runner (`verify-macos`), so at most one `macos-latest` runner is requested at any time

#### Scenario: Retrying a flaky launch test after dist is built
- **WHEN** `build-desktop` and `build` pass and `verify-macos` fails during launch tests, and a person selects "Re-run failed jobs"
- **THEN** GitHub re-runs only `verify-macos` and downstream gate/publish jobs, reusing the existing `build-desktop` and `dist` artifacts

## MODIFIED Requirements

### Requirement: Release inputs
The release script SHALL parse the GitHub event, `dry_run`, `skip_macos_smoke`, `skip_windows_smoke`, and the ref once into typed values (a run trigger of dry run or push, a smoke-override selection, and a git ref of branch or version tag), and SHALL stop with a typed error that names any unknown event, flag value, or ref type.

#### Scenario: Unknown event
- **WHEN** the release plan runs with the event `pull_request` or `pull-request`
- **THEN** the script stops with a typed error that names the event, and plans no release

#### Scenario: Invalid skip flag
- **WHEN** the release plan runs with `SKIP_MACOS_SMOKE=yes`
- **THEN** the script stops with a typed error that names `yes`, and plans no release

### Requirement: Check of the desktop app before a release
WHEN the desktop app files are built, the Release workflow SHALL install the app on a clean runner of each platform and verify that its server reports the release version, and SHALL publish nothing if a check fails. WHERE an administrator starts the Release workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true`, the workflow SHALL skip that platform's desktop check while still running the Linux check.

#### Scenario: File that is missing in an archive
- **WHEN** an archive of the app does not have its program in a normal release
- **THEN** the verification job of that platform fails, and the workflow publishes nothing

#### Scenario: Admin skips Windows smoke
- **WHEN** an administrator starts the Release workflow via `workflow_dispatch` on `main` with `skip_windows_smoke=true`
- **THEN** the workflow skips `verify-windows` and `smoke-windows-arm64`, still runs the Linux and macOS checks, and publishes after `release-ok` passes

### Requirement: Command that can make an encrypted connection
The command in the release archive of each platform of the app SHALL make encrypted connections to GitHub. WHEN the release files are built, the workflow SHALL check this with a request to GitHub from each platform's command, and SHALL publish nothing on failure. WHERE an administrator starts the Release workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true`, the workflow SHALL skip that platform's check while still running the Linux check.

#### Scenario: Command that cannot load OpenSSL
- **WHEN** `mission-control-linux-x64.tar.gz` has a static command, which cannot load OpenSSL
- **THEN** the check of `linux-x64` fails, and the workflow publishes nothing

### Requirement: Command for Windows on ARM
WHEN the Release workflow releases a version after 0.6.0, the GitHub release SHALL have `mission-control-windows-arm64.zip` with a command that starts on Windows on ARM. WHEN the release files are built, the workflow SHALL start this command in `smoke-windows-arm64` on a machine with Windows on ARM unless an administrator started the Release workflow by hand with `skip_windows_smoke` set to `true`. IF the command runs and does not start, THEN the workflow SHALL publish nothing.

#### Scenario: Installation with mise
- **WHEN** a user on Windows on ARM runs `mise use -g github:moonrockz/mission-control`
- **THEN** mise installs `mission-control-windows-arm64.zip`, and `mission-control version` gives the version of the release

#### Scenario: Release before this file
- **WHEN** a maintainer runs `mise run release:status` and the newest release is v0.6.0
- **THEN** the check does not ask for `mission-control-windows-arm64.zip`

#### Scenario: Admin skips Windows smoke on release
- **WHEN** an administrator starts the Release workflow via `workflow_dispatch` on `main` with `skip_windows_smoke=true`
- **THEN** the workflow skips `smoke-windows-arm64` and still includes `mission-control-windows-arm64.zip` in the release

## REMOVED Requirements

### Requirement: Desktop builds of a pull request
**Reason**: The Release workflow no longer triggers on `pull_request` events so that ordinary pull requests do not acquire macOS and Windows desktop build and smoke runners.
**Migration**: Run `gh workflow run release.yml --ref <branch> -f dry_run=true` manually when testing desktop packaging or release workflow changes before merge.
