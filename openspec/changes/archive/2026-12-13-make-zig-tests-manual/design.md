# Design

## Context

CI uses the same native package selection with two compilers. The second pass can reveal compiler or runtime differences, but it builds test executables for the host. Release packaging has its own cross-builds and smoke checks.

## Goals / Non-Goals

Remove the automatic duplicate pass while preserving the manual diagnostic. Leave tool versions, ordinary test selection, build targets, CI labels and release workflows unchanged.

## Decisions

### CI-1. Keep one ordinary native test job

Remove `test-native-zig` and its cache step from `.github/workflows/ci.yml` and remove exactly that dependency from `ci-ok`. Keep the native job running `mise run test -- native`. Keep the check that the merge gate accounts for all jobs. Splitting the duplicate run across runners would still require the second compilation.

### CI-2. Match the local plan to CI

Remove only that job from the local coverage table. Keep the existing ordered plan test and check all levels for the absence of the manual command. Document how to run it separately. Keep the wrapper and its fast script tests.

## Risks / Trade-offs

A Zig-specific problem may first appear during a cross-build. Use the manual diagnostic to investigate a compiler change. Platform smoke checks still exercise the distributed programs during release.

## Migration Plan

Land the workflow, proxy and guidance together in #194. No user configuration changes. To roll back, restore the job, its dependency, proxy entry and associated expectations together.

## Open Questions

None.
