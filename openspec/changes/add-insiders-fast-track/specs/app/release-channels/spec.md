# Spec Delta

## MODIFIED Requirements

### Requirement: Non-Production fast release path and async verification
WHEN a release targets the channel `Nightly` or `Preview`, the release pipeline SHALL publish a GitHub `prerelease` (never `latest`) after Linux validation, browser checks, binary/desktop builds, and Linux smoke checks pass, SHALL append `ChannelReleasePublished` to `release/ledger`, and SHALL dispatch asynchronous post-release verification at `--ref v<version>`.

#### Scenario: Preview release ships without waiting on starved macOS runners
- **WHEN** a release runs for channel `preview` and Linux checks, browser checks, and artifact builds succeed
- **THEN** the workflow creates GitHub Release `v0.19.0` with `prerelease: true`, records `verification: Pending` in `release/ledger`, and dispatches `post-release-verify.yml` at `--ref v0.19.0`

#### Scenario: Async post-release verification binds a CiRunJobRef attestation
- **WHEN** asynchronous post-release verification passes on `windows-x64` for `v0.19.0`
- **THEN** the job appends a `CiRunJobRef` attestation to `attest/<YYYY>` and `PostReleaseVerificationRecorded(Windows, Passed, attestation_id)` to `release/ledger`
