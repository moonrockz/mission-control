# Tasks

## 1. Build one binary

Beads: `moonbase-nwd.1`

- [x] 1.1 Add the steps `build-binary TARGET` and `build-wasm` to `scripts/dist.mbtx`, let `build` use them, and let `pack` read the programs from `_build/binaries/` and check them before it writes a file. Verify with scenarios in `scripts/features/dist.feature` for the build of each target, an unknown target, a target without its own build, a target that the product does not have, the wrong host, the arguments and a missing binary.
- [x] 1.2 Let `mise run build:windows` and `mise run build:tools-windows` run `build-binary windows-x64`, and let `release-tools.yml` upload and download `_build/binaries/`. Verify with `mise run build:release` and `mise run build:tools` on this Mac, and with a dry run of `release-tools.yml` on the branch.
- [x] 1.3 Update the task list in `README.md` and the descriptions of the mise tasks. Verify that each documented command runs as written.

## 2. Workflows

Beads: `moonbase-nwd.2`

- [x] 2.1 Add `.github/workflows/binaries.yml`, and call it in `ci.yml` and `release.yml` in place of `build-windows`. Let `cross-build` and `build` use the artifacts. Verify with `actionlint`, with the workflow scenarios of `scripts/features/ci_scope.feature`, and with a scenario that the matrix has each target with its own build.
- [x] 2.2 Put the builds of `wasm`, `wasm-gc` and `js` into one job, and their tests into one job. Verify that the log of each new job names each target, and that the number of tests is the same as before.
- [x] 2.3 Update the jobs in `AGENTS.md`, the header of `release.yml` and the header of `release-tools.yml`. Verify that each job that they name exists.

## 3. Check on GitHub

Beads: `moonbase-nwd.3`

- [x] 3.1 Verify with the pull request that CI and the Release dry run pass with each smoke test, and that "Re-run failed jobs" keeps the other binaries. Verify that the programs in `dist/` have the same SHA-256 as the programs of the last CI run on `main` with the same code of the commands, or explain each difference. Record the time to `ci-ok`, the waiting times and the total machine time, before and after, in the pull request.

## Workflow follow-up

- Archive this change in its own pull request, after the review.
- Decide the open question of the design: one build for CI and the Release dry run.
