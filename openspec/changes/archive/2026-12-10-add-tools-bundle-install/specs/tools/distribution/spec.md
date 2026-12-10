# Spec Delta

## MODIFIED Requirements

### Requirement: Validate the Markdown schema archive
WHEN the tools release workflow builds the Markdown schema archive, the tools release workflow SHALL verify its attestation, SHALL validate the extracted schema with the pinned OpenSpec CLI, and SHALL check that the archive has exactly the files of the moonrockz-design bundle in the binary of the same release and that each extracted file has the bytes of that bundle, before release.

#### Scenario: Missing design template
- **WHEN** the released archive omits the Markdown design template
- **THEN** the workflow fails before it publishes the release

#### Scenario: Extra file in the archive
- **WHEN** the released archive has a file that the moonrockz-design bundle does not have
- **THEN** the workflow fails and names the file before it publishes the release

#### Scenario: Archive and binary differ
- **WHEN** a file of `moonrockz-design.zip` differs from the same file of the moonrockz-design bundle in the binary
- **THEN** the workflow fails before it publishes the release

## ADDED Requirements

### Requirement: Bundle smoke check on each platform
WHEN the tools release workflow smoke checks a binary on Linux, macOS or Windows, the smoke check SHALL install and check the moonrockz-design bundle and the factory bundle in a new temporary Git repository, and SHALL run the binary with a path from which it removed each directory that has a MoonBit command.

#### Scenario: Windows smoke check
- **WHEN** the smoke check runs the Windows binary
- **THEN** `openspec install --schema moonrockz-design`, `openspec check --bundle`, `factory install --agents all` and `factory check --bundle` exit with 0 in the temporary repository

#### Scenario: No MoonBit on the path of the binary
- **WHEN** the smoke check makes the path for the binary on Linux, macOS or Windows
- **THEN** no directory of that path has `moon`, `moon.exe`, `moonx` or `moonx.exe`, and `git --version` exits with 0 with that path
