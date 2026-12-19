# Spec Delta

## MODIFIED Requirements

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
