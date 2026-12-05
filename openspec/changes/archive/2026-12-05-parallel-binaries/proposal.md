# Proposal

## Why

`ci-ok` needs 20 to 24 minutes for a code change, and one job causes this. `Cross-build release outputs` waits for the Windows build, and then builds five native binaries one after the other. On `main` it took 14 to 20 minutes, and each other job was done at most 10 minutes after the start of the run. The Release workflow has the same sequence in its job `build`.

For example, in the run of `649d4c7` on `main`, `ci-ok` passed after 23.6 minutes. `Cross-build release outputs` started after 3.4 minutes and took 20.1 minutes.

## What Changes

- Each native binary gets its own job, and all these jobs start at the same time. This includes the Windows binary. The job that packs the release files waits for them and compiles no native binary.
- CI and the Release workflow use the same workflow file for these jobs.
- `scripts/dist.mbtx` can build one binary. On a local machine, `mise run build:release` does the same as before.
- The Release workflow of the tools CLI uses the same script step for its Windows binary, because `pack` reads the binaries from a new folder.
- CI puts the short builds and tests of the portable targets together. The number of CI jobs then grows by 1.

The estimate for `ci-ok` is about 9 minutes. `Test native (zig)` is then the longest job.

Out of scope:

- The release files. They keep their names, their content and their compiler settings.
- Parallel builds in the Release workflow of the tools CLI. It runs only for a release of the tools.
- The same build in CI and in the Release dry run of one pull request. The design names this as an open question.
- `Build (native)` in CI, which builds each workspace member for the host and not the release binaries.
- A smaller binary, or fewer lines of generated C.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/release`: each native binary is built separately, and the release files are packed only when every binary is there.

## Tracking

Beads epic `moonbase-nwd`, with the tasks `moonbase-nwd.1` (script), `moonbase-nwd.2` (workflows) and `moonbase-nwd.3` (check on GitHub).

## Impact

- `.github/workflows/ci.yml`, `.github/workflows/release.yml`, `.github/workflows/release-tools.yml`, and a new reusable workflow, `.github/workflows/binaries.yml`.
- `scripts/dist.mbtx` with its scenarios in `scripts/features/dist.feature`, the workflow scenarios in `scripts/features/ci_scope.feature`, and the mise tasks for them.
- `AGENTS.md` and `README.md`.
- No published module changes.
