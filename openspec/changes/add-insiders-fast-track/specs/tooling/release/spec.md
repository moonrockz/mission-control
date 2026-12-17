# Spec Delta

## ADDED Requirements

### Requirement: Channels of the fast track
IF the channel is `insiders` or `dev`, THEN the Release workflow SHALL stop before the first build and SHALL name the fast-track workflow.

#### Scenario: Insiders channel in the Release workflow
- **WHEN** an administrator starts `release.yml` with `channel=insiders`
- **THEN** the plan stops with an error that names `fast-track.yml`, and publishes nothing

## MODIFIED Requirements

### Requirement: Non-Production fast release and async post-release verification workflow
WHEN the Release workflow runs for the channel `nightly` or `preview`, the workflow SHALL require Linux validation, 3-engine browser checks, artifact builds, and Linux smoke checks, SHALL create a GitHub `prerelease`, SHALL defer `mooncakes.io` publication by default, SHALL record `ChannelReleasePublished` in `release/ledger`, and SHALL dispatch `post-release-verify.yml` at `--ref v<version>`.

#### Scenario: Preview channel creates prerelease and status reports deferred publish
- **WHEN** `release.yml` runs with `channel=preview` and all Linux, browser, and build jobs succeed
- **THEN** `release` publishes GitHub Release `v0.19.0` with `prerelease: true`, skips `mooncakes.io`, dispatches `post-release-verify.yml` at `--ref v0.19.0`, and `release:status` reports `PrereleaseDeferred` without error
