# Proposal

## Why

On Windows on ARM, `mise use -g github:moonrockz/mission-control` installs the archive of the documentation site and no command. The release has no file for `windows-arm64`, so mise selects a file that names no platform. The README tells people to use this line.

```powershell
mise use -g github:moonrockz/mission-control
# v0.6.0 installs site-0.6.tar.gz. The next release installs mission-control-windows-arm64.zip.
mission-control version
```

## What Changes

- Each release after v0.6.0 has `mission-control-windows-arm64.zip`. It has the same program as `mission-control-windows-x64.zip`, which Windows on ARM can run.
- The Release workflow starts the command of this file on a machine with Windows on ARM before it publishes.
- The README and the guide "Getting started" give the line that installs v0.6.0 and earlier releases on Windows on ARM.

### Out of scope

- A program for ARM64. MoonBit has no toolchain for Windows on ARM.
- The release of `mission-control-tools`. Its users name the file of each platform, and `windows-arm64` uses the file for x64.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/release`: the GitHub release has a command for Windows on ARM.

## Impact

- `scripts/dist.mbtx` and `scripts/release.mbtx`, with their scenarios.
- `.github/workflows/release.yml`: one more machine in the job `smoke`.
- A release has about 2.4 MB more.
