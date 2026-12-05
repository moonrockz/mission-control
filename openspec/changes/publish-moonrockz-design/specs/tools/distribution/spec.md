## MODIFIED Requirements

### Requirement: Release assets

A tools release SHALL hold `mission-control-tools-linux-x64.tar.gz`, `mission-control-tools-linux-arm64.tar.gz`, `mission-control-tools-darwin-arm64.tar.gz`, `mission-control-tools-darwin-x64.tar.gz`, `mission-control-tools-windows-x64.zip`, `moonrockz-design.zip` and `checksums.txt`. Each binary archive SHALL contain its executable at the root. The checksums file SHALL contain the SHA-256 of each archive.

#### Scenario: Verify a download

- **WHEN** a user downloads the release assets and runs `sha256sum -c checksums.txt`
- **THEN** each archive reports OK

#### Scenario: Install the Markdown schema from a release

- **WHEN** a consumer extracts `moonrockz-design.zip` under `openspec/schemas/`
- **THEN** the resulting `moonrockz-design` directory contains the schema, its four templates and its license and notice files

## ADDED Requirements

### Requirement: Validate the Markdown schema archive

WHEN the tools release workflow builds the Markdown schema archive, the tools release workflow SHALL verify its attestation and SHALL validate the extracted schema with the pinned OpenSpec CLI before release.

#### Scenario: Missing design template

- **WHEN** the released archive omits the Markdown design template
- **THEN** the workflow fails before it publishes the release
