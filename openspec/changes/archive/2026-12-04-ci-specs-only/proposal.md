# Proposal

## Why

Each pull request runs the full CI, also when it changes no code. Pull request #49 only archived an OpenSpec change and used 52 minutes of machine time. A push that only ticks a task in a code pull request is more expensive: about 61 minutes of CI, and about 54 minutes of the Release dry run when the pull request changes a release file. The macOS machines of GitHub are also a bottleneck, and two jobs of #54 were cancelled because none was free.

These changes of only requirements cannot break a build. Only one test suite reads the real requirements, and CI does not run `openspec validate` at all.

`main` also has no rule that stops a merge with a failed test. Such a rule needs a check that is red only for a fault in the change. `ci-ok` is not such a check now: it is also red when GitHub has no free macOS machine. This happened to each of the two macOS jobs in 3 of the last 39 runs, also on `main` after #55.

## What Changes

- CI finds out if a run has new code to test. A run has none in two cases:
  - The pull request or the push to `main` changes only requirements: `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml`.
  - The same code already passed the full CI in the same pull request, for example before a push that only ticks a task.
- A run without new code runs only lint, validate and the checks of the requirements. The other jobs are skipped. The estimate is 2 minutes of machine time.
- CI runs `openspec validate --all --strict` in each run. Now only a person runs it.
- The Release dry run of a pull request does not run again for the same code after it passed.
- The Site workflow does not deploy after a push to `main` that changes only requirements. The site does not show them.
- When CI cannot find out what changed, it runs everything.
- The tests that run on each system become one group, `smoke-tests`, for Linux and Windows. `ci-ok` needs this group. The same tests on macOS are a second group, `smoke-tests-macos`. They run and show their result, and `ci-ok` does not wait for them.
- A release runs the group for macOS and Windows before it publishes. Now it runs only the binaries and the desktop app there, and not the launch scenarios.
- A rule for `main` needs `ci-ok` before a merge. An administrator can merge a pull request without it.

Out of scope:

- A light run for other files without code, such as `docs/` and `README.md`. The docs site has them, and its tests read them.
- A selection of the jobs by package.
- The Release dry run as a necessary check. It is another workflow, so `ci-ok` cannot need its jobs, and it runs only for some pull requests.
- A light run of the Release workflow on `main` or by hand, and of the workflow of the tools. They always run in full.
- Other rules for `main`, such as a review or a merge queue.

## Capabilities

### New Capabilities

- `tooling/ci`: when a CI run or a Release dry run tests the code, and when it checks only the requirements, and which results a merge and a release need.

### Modified Capabilities

- `tooling/release`: a pull request builds and checks the desktop app one time for each different code.
- `docs-site`: CI builds the site for each pull request that has new code, and not for each pull request. A push to `main` with only requirements does not deploy the site.

## Tracking

The beads epic is `moonbase-0hp`.

## Impact

- `.github/workflows/ci.yml`, `.github/workflows/release.yml` and `.github/workflows/site.yml`.
- A new reusable workflow, `.github/workflows/smoke-tests.yml`, with the jobs `test-launch` and `check-desktop` of `ci.yml`.
- A new composite action, `.github/actions/scope`, and a new task script, `scripts/ci-scope.mbtx`, with scenarios in `scripts/features/ci_scope.feature`.
- `AGENTS.md`.
- The settings of the repository on GitHub: one new ruleset for `main`, after the merge.
- No published module changes.
