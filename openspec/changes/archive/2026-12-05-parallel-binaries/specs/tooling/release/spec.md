# Spec Delta

## ADDED Requirements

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
