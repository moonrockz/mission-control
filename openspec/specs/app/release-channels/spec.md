# app/release-channels Specification

## Purpose

Classify Mission Control release channels into Non-Production and Production grades, track out-of-band release and post-release verification state in `release/ledger` on `__mission-control__`, resolve effective runtime channel dynamically for no-rebuild promotion, and enforce `mooncakes.io` version immutability.

## Requirements

### Requirement: Channel grades and dynamic runtime channel resolution
The release channel model SHALL classify `Dev`, `Nightly`, `Insiders`, and `Preview` as `NonProduction`, and `Stable` as `Production`. WHEN a binary has a fast-track identity, the release service SHALL use its embedded channel and NonProduction grade regardless of entries for its source version. WHEN a binary has no fast-track identity, the release service SHALL look up `Version::current()` in verified `release/ledger` records before falling back to `Channel::current()`.

#### Scenario: One binary changes effective channel upon promotion without rebuild
- **WHEN** a `0.19.0` binary evaluates its effective channel after `ChannelReleasePublished(0.19.0, Preview)` and again after `ReleasePromoted(0.19.0, Preview -> Stable)`
- **THEN** the binary resolves `Preview` (`NonProduction`) before promotion and `Stable` (`Production`) after promotion with zero rebuild

#### Scenario: An insiders build shares a version with stable
- **WHEN** the ledger promotes version 0.19.0 to stable and the running binary is insiders-42 of version 0.19.0
- **THEN** the runtime channel and feature flags still use Insiders and NonProduction

### Requirement: Non-Production fast release path and async verification
WHEN a release targets the channel `Nightly` or `Preview`, the release pipeline SHALL publish a GitHub `prerelease` (never `latest`) after Linux validation, browser checks, binary/desktop builds, and Linux smoke checks pass, SHALL append `ChannelReleasePublished` to `release/ledger`, and SHALL dispatch asynchronous post-release verification at `--ref v<version>`.

#### Scenario: Preview release ships without waiting on starved macOS runners
- **WHEN** a release runs for channel `preview` and Linux checks, browser checks, and artifact builds succeed
- **THEN** the workflow creates GitHub Release `v0.19.0` with `prerelease: true`, records `verification: Pending` in `release/ledger`, and dispatches `post-release-verify.yml` at `--ref v0.19.0`

#### Scenario: Async post-release verification binds a CiRunJobRef attestation
- **WHEN** asynchronous post-release verification passes on `windows-x64` for `v0.19.0`
- **THEN** the job appends a `CiRunJobRef` attestation to `attest/<YYYY>` and `PostReleaseVerificationRecorded(Windows, Passed, attestation_id)` to `release/ledger`

### Requirement: Read-verified release ledger and no-rebuild promotion
WHEN promoting a `NonProduction` release to `Stable`, the promotion service SHALL verify on read that every `PostReleaseVerificationRecorded` or `channel:stable` attestation is cryptographically or CI-job verified, SHALL hash `checksums.txt` and every downloaded asset against `checksums.txt`, SHALL flip the GitHub Release from `prerelease` to `latest` without rebuilding binaries, and SHALL append `ReleasePromoted` carrying `attestation_id`.

#### Scenario: Forged unsigned verification event cannot unlock promotion
- **WHEN** a rogue writer appends `PostReleaseVerificationRecorded(Macos, Passed)` directly to `release/ledger` without a valid verified attestation in `attest/<YYYY>`
- **THEN** the promotion evaluator ignores the forged event on read and refuses promotion

#### Scenario: Replaced release asset blocks promotion
- **WHEN** `checksums.txt` matches the attested digest but one binary archive on GitHub Release `v0.19.0` was replaced with different bytes
- **THEN** asset verification against `checksums.txt` fails closed with `ArtifactDigestMismatch` and leaves the release as a prerelease

### Requirement: Mooncakes.io immutability enforcement
The release pipeline SHALL NOT publish to `mooncakes.io` during a `NonProduction` release unless the explicit `mooncakes.io` pre-publish bar is satisfied, and SHALL check out the exact promoted `commit_sha` and skip already-published versions idempotently during promotion or retry.

#### Scenario: Non-Production release defers mooncakes.io publication
- **WHEN** a `preview` release runs without a `gate:mooncakes-publish` attestation or completed cross-OS smoke checks
- **THEN** the GitHub prerelease succeeds and zero modules are published to `mooncakes.io`

#### Scenario: Promotion publishes exact commit and skips published modules
- **WHEN** `v0.19.0` at commit `a1b2c3d4...` is promoted to `Stable` after `main` has moved ahead
- **THEN** `publish` checks out `a1b2c3d4...`, publishes only unpublished modules for `0.19.0`, and skips already-published versions idempotently
