# Proposal

## Why

On [#194](https://github.com/moonrockz/mission-control/pull/194), CI ran the same 3,878 native tests twice. The [Zig run](https://github.com/moonrockz/mission-control/actions/runs/49081256579/job/150977373343) alone took nearly 69 minutes. The team needs Zig to cross-compile release binaries and wants to choose when to investigate a compiler difference.

## What Changes

- Run the native test suite once in ordinary CI and remove the duplicate job from the full local CI plan.
- Keep `mise run test:native-zig` for an explicit diagnostic run.
- Preserve portable tests, platform smoke tests, cross-builds, release verification and the merge gate for all remaining jobs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/local-ci` follows the revised CI jobs and excludes the manual Zig diagnostic at every level.

## Tracking

[Approved amendment to campaign #184, wave 4](https://github.com/moonrockz/mission-control/issues/184#issuecomment-7669300282) and Beads `moonbase-3dz`.

## Impact

Update the CI workflow, local coverage table, executable scenarios and factory guidance. Retain the Zig version, its wrapper and the distribution workflows. An issue specific to the alternate compiler may surface later if nobody runs the diagnostic.
