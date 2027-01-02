# Proposal

## Why

A pull request with code waits about 26 minutes for CI. Two jobs set that time: `Test (native)` with 23.0 minutes and `test-browser` with 21.1 minutes (run 53216670741 on `main`). Each other Linux job needs 14.4 minutes or less.

Each of the two jobs does work that does not depend on the rest of the job. `Test (native)` builds and runs 177 separate test packages. `test-browser` runs the same checks in three browsers, one after the other or on shared processors.

The outcome: a pull request with code waits about 17 minutes, each test still runs, and CI shows the name of the browser or of the group of tests that failed.

## What Changes

- `Test (native)` runs as two parts at the same time: `suites` has the packages under `tests/`, and `modules` has all other packages.
- `test-browser` runs as three parts at the same time, one for each of Chromium, WebKit and Firefox.
- `mise run test` gets the option `--part`, and `mise run test:browser` gets the option `--engine`. Without the option, each command runs everything, as it does now.
- Tests make sure that the parts in the workflow are all the parts that the scripts know, so no test and no browser can be missed.
- The scripts that read the results of CI jobs by name count a split job as passed only when each of its parts passed: the pull request pass, the release plan, the fast-track build and the factory metrics.

Out of scope:

- More parallel work in one job. See decision SPLIT-1 in [design.md](design.md) for the measurement.
- The Linux smoke tests, which become one of the longest jobs.
- Smaller test programs. 20 of the 467 native test programs use about 70% of the link time.
- The browser jobs of the release and fast-track workflows, the single `Validate` job of a release, and the smoke tests on macOS and Windows.
- A change of the tests or of their number.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/ci`: new requirements for the parts of the two jobs, the complete coverage of the parts, and the result of a split job.
- `tooling/release`: a new requirement for a split job in the release plan.
- `tooling/fast-track`: a new requirement for a split job in the checks of a build.
- `tooling/software-factory`: a new requirement for a split job in the factory metrics.
- `tooling/local-ci`: a new requirement for the steps of a split job.

## Tracking

Beads issue `moonbase-5jv`. The measurement is in `moonbase-4f2`.

## Impact

- Changed workflow: `.github/workflows/ci.yml`. The job IDs `test` and `test-browser` stay, so `ci-ok` and the branch rule do not change.
- Changed scripts: `scripts/test.mbtx`, `scripts/browser.mbtx`, `scripts/ci-scope.mbtx`, `scripts/release.mbtx`, `scripts/fast-track.mbtx`, `scripts/factory-metrics.mbtx` and `scripts/ci-local.mbtx`, with their tests and feature files.
- Changed guidance: `SOFTWARE_FACTORY.md`, `tests/README.md` and `docs/guides/release-process.md`.
- Machines: a run with code uses 12 Linux machines at the same time after the lint job, and not 9. The organization can use 20 at the same time.
- Runner minutes: about 10 more for each run, and about 30 to 45 more when the C of the release command changed. The repository is public, so the minutes have no cost.
- Published modules: none changes.
- Domain terms: no new concept for the data dictionary.
