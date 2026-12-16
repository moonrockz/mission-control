# Spec Delta

## MODIFIED Requirements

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

### Requirement: Admin smoke override
WHERE a `workflow_dispatch` release enables an unsigned skip flag without a verified signed attestation, the release script SHALL require a single-line `attestation_reason` (>= 8 chars), verify via GitHub API that `GITHUB_TRIGGERING_ACTOR` holds `admin`, and restrict unsigned overrides on `>= 1.0.0` releases and `skip_linux_smoke`, `skip_validate`, and `skip_browser` to pre-1.0 releases. IF any guard fails, THEN the script SHALL fail with a typed error before building.

#### Scenario: Administrator skips macOS smoke
- **WHEN** a triggering actor with repository permission `admin` starts `release.yml` via `workflow_dispatch` on `main` with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the release plan succeeds, writes `skip-macos-smoke=true` and `skip-windows-smoke=false` to `GITHUB_OUTPUT`, and writes an audit record with the actor and reason to `GITHUB_STEP_SUMMARY`

#### Scenario: Missing attestation reason blocks override
- **WHEN** a triggering actor with repository permission `admin` starts `release.yml` via `workflow_dispatch` with `skip_macos_smoke=true` and an empty `attestation_reason` and no verified signed attestation
- **THEN** the release script stops with a typed error requiring `attestation_reason`, and no build starts

#### Scenario: Non-administrator attempts smoke override
- **WHEN** a triggering actor with repository permission `write` starts or re-runs `release.yml` via `workflow_dispatch` with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the release script stops with a typed error stating that only a repository administrator may skip platform smoke checks, and no build starts

#### Scenario: Push event with skip environment variable
- **WHEN** the release plan runs for a `push` event with `SKIP_MACOS_SMOKE=true` and no verified signed attestation
- **THEN** the release script refuses the override with a typed error

### Requirement: Release verification gate
The Release workflow SHALL gate `publish` and `release` through `release-ok` (`if: always()`), re-verifying inputs, admin role, `attestation_reason`, `reuse_run_id`, resolved channel grade, and active attestations, allowing `skipped` only for authorized overrides or `NonProduction` deferred cross-OS jobs. The `publish` and `release` jobs SHALL check `!cancelled()` and `needs.<job>.result == 'success'` (allowing skipped `publish` on `NonProduction` releases).

#### Scenario: Admin skip does not skip GitHub release
- **WHEN** an administrator runs a release with `skip_macos_smoke=true` and a valid `attestation_reason`, `verify-macos` and `smoke-darwin-x64` are `skipped`, and every other required job is `success`
- **THEN** `release-ok` succeeds, `publish` runs, and `release` creates the GitHub release

#### Scenario: Cancelled macOS runner blocks publish
- **WHEN** a normal `stable` release has no active macOS override or attestation and GitHub cancels `verify-macos` in the queue
- **THEN** `release-ok` fails, and neither `publish` nor `release` runs

#### Scenario: Non-Production release creates GitHub prerelease when publish is skipped
- **WHEN** `channel=preview` sets `publish-mooncakes=false`, `release-ok` succeeds, and `publish` is `skipped`
- **THEN** `release` still executes and creates GitHub Release `v0.19.0` with `prerelease: true`

### Requirement: Consolidated post-build release verification
WHEN the Release workflow finishes packing `dist/` for a `Production` release, the Release workflow SHALL run the built-artifact archive smoke check (version and extension classifier) and desktop installation and HTTPS verification for `darwin-arm64` in `verify-macos` on one clean `macos-latest` runner, and for `windows-x64` in `verify-windows` on one clean `windows-latest` runner, without checking out or rebuilding the repository from source in Wave 2.

#### Scenario: Single macOS runner per release wave
- **WHEN** a normal `stable` release runs on `main`
- **THEN** Wave 1 acquires one `macos-latest` runner (`build-desktop`) and finishes before `build` packs `dist/`, and Wave 2 acquires one clean `macos-latest` runner (`verify-macos`), so at most one `macos-latest` runner is requested at any time

#### Scenario: Resuming a release with reuse_run_id
- **WHEN** Wave 1 `build` and `site` succeeded in an earlier `release.yml` run for the exact same commit and an operator triggers `workflow_dispatch` with `reuse_run_id`
- **THEN** `plan` and `release-ok` verify repository, workflow path, non-fork origin, commit SHA, job success, and unexpired artifacts, `build` downloads and verifies `dist/` checksums and `desktop.json` version alignment (`verify-dist`) plus `site-asset`, and downstream jobs complete without rebuilding Wave 1

## ADDED Requirements

### Requirement: Signed Mission Control attestation smoke waiver
WHERE a direct `Production` release uses a Mission Control attestation on `__mission-control__` to waive `smoke:macos` or `smoke:windows` before `build`, the release script SHALL require a `Commit`-targeted SSH-signed attestation bound to exact `commit_sha` and `version` under `Pre1_0`, verified against `origin/main:.config/mission-control-signers`, non-revocation, non-expiry, and live GitHub `admin` permission.

#### Scenario: Pre-build commit-bound attestation waives macOS smoke
- **WHEN** `__mission-control__` contains a valid SSH-signed `Commit(commit_sha, version)` `smoke:macos` waiver verified against `origin/main:.config/mission-control-signers` and live `admin` permission
- **THEN** `plan` sets `skip-macos-smoke=true`, `release-ok` re-verifies the attestation, and the attestation ID and signer appear in `GITHUB_STEP_SUMMARY`

#### Scenario: Wrong commit SHA refuses smoke waiver
- **WHEN** a signed `smoke:macos` attestation binds commit `aaaa...` while `release.yml` runs on commit `bbbb...`
- **THEN** `plan` fails closed with a commit-mismatch error and skips no smoke job

### Requirement: Protected GitHub Environment for release secrets and promotion
The Release workflow SHALL run `publish`, `release`, and promotion jobs inside a protected GitHub Environment (`release-production` restricted to `main` and `v*` refs) holding `MOONCAKES_USER_TOKEN`, and SHALL read `.config/mission-control-signers` explicitly from `origin/main` rather than the checked-out working tree.

#### Scenario: Topic-branch workflow edit cannot access release environment secrets
- **WHEN** a write collaborator dispatches a modified `release.yml` from a non-main branch
- **THEN** GitHub Environment branch protection blocks `publish`, `release`, and promotion from accessing `MOONCAKES_USER_TOKEN` or running against production

### Requirement: Non-Production fast release and async post-release verification workflow
WHEN the Release workflow runs for a `NonProduction` channel (`dev`, `nightly`, `insiders`, or `preview`), the workflow SHALL require Linux validation, 3-engine browser checks, artifact builds, and Linux smoke checks, SHALL create a GitHub `prerelease`, SHALL defer `mooncakes.io` publication by default, SHALL record `ChannelReleasePublished` in `release/ledger`, and SHALL dispatch `post-release-verify.yml` at `--ref v<version>`.

#### Scenario: Preview channel creates prerelease and status reports deferred publish
- **WHEN** `release.yml` runs with `channel=preview` and all Linux, browser, and build jobs succeed
- **THEN** `release` publishes GitHub Release `v0.19.0` with `prerelease: true`, skips `mooncakes.io`, dispatches `post-release-verify.yml` at `--ref v0.19.0`, and `release:status` reports `PrereleaseDeferred` without error

### Requirement: Attestation-gated no-rebuild release promotion
WHEN `release.yml` runs in promotion mode for a `NonProduction` version, the workflow SHALL verify `checksums.txt` and every downloaded asset against the attested `Release` digest, SHALL verify passing `CiRunJobRef` jobs or a signed `channel:stable` admin attestation against `origin/main`, SHALL check out exact `commit_sha` to publish to `mooncakes.io`, SHALL flip the GitHub Release to `latest` without rebuilding binaries, and SHALL record `ReleasePromoted`.

#### Scenario: Promotion elevates prerelease without rebuilding archives
- **WHEN** an admin triggers promotion for `preview` release `v0.19.0` at commit `a1b2c3d4...` with a valid signed `Release` `channel:stable` attestation
- **THEN** the workflow verifies `checksums.txt` and all assets, checks out `a1b2c3d4...` for `publish`, flips GitHub Release `v0.19.0` to `latest` without running `binaries` or `build-desktop`, and appends `ReleasePromoted` to `release/ledger`
