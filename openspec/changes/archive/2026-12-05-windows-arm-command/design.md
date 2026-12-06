# Design

## Context

mise compares the names of the release files with the system and the processor. On Windows on ARM, no file of v0.6.0 has both. The archive of the site names no system and no processor, so nothing excludes it, and mise selects it.

A local copy of the list of v0.6.0, with and without the new file, gave this result with mise 2026.10.13:

| Files | Selection on `windows-arm64` |
| --- | --- |
| v0.6.0 | `site-0.6.tar.gz` |
| v0.6.0 and `mission-control-windows-arm64.zip` | `mission-control-windows-arm64.zip` |

## Goals / Non-Goals

**Goals:** the line in the README installs the command on Windows on ARM.

**Non-Goals:** a faster command for this processor.

## Decisions

### D-1. A second archive with the program for x64

`scripts/dist.mbtx` has the new target `WindowsArm64`. Its archive has the program of the target `WindowsX64`. Windows 11 on ARM runs programs for x64, and the desktop app for this system is also the one for x64.

The name says what machine the file is for, not how the program was compiled. A program for ARM64 can later use the same name, and no user must change a line.

Alternatives:

- **Only a longer line in the README.** Each user of Windows on ARM must then find it, and the short line continues to install the wrong file without an error.
- **Another name for the archive of the site.** The file would still name no processor. mise could then give an error in place of a wrong installation, but the user would still have no command.

### D-2. The check runs on Windows on ARM

The job `smoke` gets the runner `windows-11-arm`. A check on x64 would not show that the program starts there. The job already starts each other command on a machine of its platform.

### D-3. Earlier releases keep their list of files

`release_assets` gives the new file only for versions after 0.6.0, as it does for the engine of the Rego policies. `mise run release:status` would otherwise report v0.6.0 as a release that is not complete.

## Risks / Trade-offs

| Risk | Response |
| --- | --- |
| GitHub has no free machine with Windows on ARM | "Re-run failed jobs" continues the release |
| A user expects a program for ARM64 | The README says that it is the program for x64 |
