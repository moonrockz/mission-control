# Proposal

## Why

A pull request that changes only a test waits about 40 minutes for CI. The longest job, `test-browser`, uses 17 of its 38 minutes to compile the release `mission-control` command. At the same moment, `build` and `smoke-tests-linux` compile the same command on two other machines (run 53146129733).

Almost all of that time is one call of the C compiler. MoonBit writes the command as one C file of about 600 MB in about 20 seconds, and `clang` then needs about 17 minutes for it. That C file was the same before and after 22 of the last 24 merges to `main`. CI thus usually compiles a file that it compiled before.

The outcome: when the C of the command did not change, the longest Linux job takes about 22 minutes, and each test still runs.

## What Changes

- The three Linux jobs that build the release command (`build`, `test-browser`, `smoke-tests-linux`) keep the results of the C compiler in a store and reuse a result when its inputs are equal: the C source, each header, the compiler options and the version of the compiler.
- Each job still makes the C from the sources, links its own program and runs each of its tests.
- The job `build` is the only job that saves the store.
- Each calendar week starts with an empty store, so CI compiles each C file again at least one time in each week that uses it.
- A problem during the setup of the store does not stop a job. The job then compiles as it does now.
- The workflows that build or verify release files do not read or write the store.
- Each of the three jobs writes to its summary how many results it reused, and if it compiled the command.

Out of scope:

- One job that builds the command and hands the program to the other jobs. See decision JOB-1 in [design.md](design.md).
- The jobs `test` and `test-portable`, and the smoke tests on macOS and Windows.
- A reuse of test results. `reuse-pr-pass-on-main` covers that subject.
- The use of the compiler store on a local machine.
- A smaller C file, or a change of the optimization level.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/ci`: new requirements for the reuse of compiled C in the Linux jobs, its inputs, its failure behavior, its maximum age, and the release workflows.

## Tracking

Beads issue `moonbase-2xl`.

## Impact

- New: `scripts/compiler-store.mbtx` with its feature file, and a composite action `.github/actions/compiler-store`.
- Changed: `.github/workflows/ci.yml`, `.github/workflows/smoke-tests.yml`, `.github/actions/smoke-tests/action.yml`, `.config/mise/config.toml`, the coverage table of `scripts/ci-local.mbtx`, `scripts/features/ci_scope.feature`, `SOFTWARE_FACTORY.md` and `AGENTS.md`.
- New CI tool: `ccache` 4.14.4, which the script of the store installs with mise. The setup action does not install it. The program that we release does not contain it.
- GitHub cache: about 50 MB for each saved store. The repository now uses 11.3 GB of caches, and GitHub starts to remove caches at 10 GB.
- Published modules: none changes.
- Domain terms: no new concept for the data dictionary.
