# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts shape the approach.

**Where the time goes** (pull request run 53146129733, `ubuntu-latest`, 4 processors):

| Job | Whole job | Compile of the release command | Rest |
| --- | --- | --- | --- |
| `build` | 19.0 min | about 17 min | 2 min |
| `smoke-tests-linux` | 33.4 min | 17.8 min | 15.6 min |
| `test-browser` | 38.0 min | 16.7 min | 21.3 min |
| `test` | 17.5 min | none (debug builds) | 17.5 min |

**What the compile is.** `moon build apps/cli/native --target native --release` runs 314 tasks. A local measurement with the compile of one file left out finished all other tasks in 20 seconds. The one file is `_build/native/release/build/moonrockz/mission-control-cli/native/native.c`, with 616 to 630 MB.

**When that file changes.** Measured locally, in one folder:

| Experiment | Result |
| --- | --- |
| Build the same commit again | Equal file |
| Add a comment to a test file | Equal file |
| Add a comment line at the top of a source file | Different file, because the C has line numbers |
| Build 99 product packages, or only `apps/cli/native` | Equal file |
| Build the same commit in a different folder | Different file, because the C has absolute paths |
| 24 merges to `main`, from #302 to #326 | 2 changed the file: #303 and the release v0.20.0 (#313) |

A GitHub runner always uses the same checkout folder, so the absolute paths do not prevent reuse. These 24 merges had much CI work. A period with more product work will have more changes of the file.

**What the tools do.** `moon` runs the compiler that `MOON_CC` names. `ccache` 4.14.4 can take the place of a compiler through a link with the name `clang`. In the Linux image of the local CI proxy, with `clang` 18.1.3, the second build of `tests/dry-provider` reused 48 of 48 results and made an identical program. On the file of 616 MB, with a stand-in for the slow compile, a lookup that found a result took less than 1 second and 131 MB of memory. A lookup without a result added about 9 seconds and 2.0 GB of memory in the preprocessor.

## Goals / Non-Goals

**Goals:**

- The longest Linux job takes about 22 minutes when the C of the command did not change.
- The key does not depend on a list of inputs that we keep by hand.
- A run without a stored result is not slower than now by more than 1 minute.

**Non-Goals:**

- Fewer compiles in a run where the C of the command changed.
- A faster `test` job. It can use the same store later, after a measurement.

## Decisions

### CCH-1. Keep the result of the C compiler, not the program

The store keeps what `clang` made from one C file. Each job still runs `moon build`, so MoonBit reads the checked-out sources and makes the C each time, and the job links its own program.

This makes the key exact. We do not list the folders that can change the command. The C file is the full result of the sources, the dependencies, the embedded web bundle and the MoonBit compiler.

Alternatives:

- *Keep the program, with a key from file paths.* The list must name each package, dependency and generated file. A missing entry tests an old program and CI stays green. A list that is too wide loses most of the reuse.
- *Keep `_build` of moon.* It has gigabytes, and its reuse depends on file times that a checkout changes.
- *`sccache`.* It can also do this. `ccache` has the exact link method and the setting for the compiler version that we tested.

### CCH-2. Use the version text of the compiler in the key

By default, `ccache` identifies a compiler by the size and time of its file. On Ubuntu, `clang` is a file of 140 KB that loads `libLLVM.so` and `libclang-cpp.so`. A hash of that file does not change when only the libraries change. The setting is thus `CCACHE_COMPILERCHECK='%compiler% --version'`, which gives the package revision, such as `Ubuntu clang version 18.1.3 (1ubuntu1)`.

The other inputs are defaults of `ccache`: the source, the content of each included header and the options. The change sets no `sloppiness` value, because each one weakens a comparison.

### JOB-1. Each job keeps its own build

Each of the three jobs restores the store and builds as it does now. No job waits for a different job.

The first idea was one producer job that hands the program to the browser and smoke jobs. The measurements made it the weaker choice:

| Case | Now | Each job with the store | One producer job |
| --- | --- | --- | --- |
| C of the command did not change: end of `test-browser` | 38 min | about 22 min | about 25 min, because it waits for `build` |
| C of the command changed: end of `test-browser` | 38 min | about 38 min | about 41 min |
| C of the command changed: compiles | 3 | 3 | 1 |

The times of the last two columns are estimates. A producer saves about 34 runner minutes in the case that is rare, and it makes each run about 3 minutes slower. This repository is public, so the minutes have no cost, but the jobs use runner places. We can add a producer later, and the store stays useful for it.

### STO-1. One job writes the store

`build` compiles each product package, so its store has each release result that the other two jobs need. `build` also compiles `tests/launch-program` in debug mode, which the smoke job uses.

The name of a saved store is `compiler-store-v1-<os>-<arch>-week<number>-<run id>-<attempt>`. The number counts the weeks from Monday to Sunday, in UTC, since 1970, so it has no special case at the change of a year. GitHub does not let a job replace a saved cache, so each save has a new name. A job restores with the prefix that ends after the week. GitHub looks first in the caches of the pull request and then in the caches of `main`, and takes the newest one that matches. A pull request with its own store can thus miss a newer result of `main` and compile one more time. It cannot use a wrong result for this reason, because a result that does not match is not used.

`build` saves only when it has a new result, also when a later step of the job fails. A composite action has no step that runs at the end of a job. The workflow thus has separate steps for `report` and for the save, after the build, with the condition `!cancelled()`.

`CCACHE_MAXSIZE` is 500 MB, and `ccache` removes the results that were not used for the longest time. The release object has about 80 MB, and about 20 MB when compressed (measured on macOS).

A run on `main` reads only the stores of `main`, so a pull request cannot put a result into `main` or into a different pull request.

### TOOL-1. A tested script sets up the store

The mise task `ci:compiler-store` runs `scripts/compiler-store.mbtx`. The script installs `ccache` with `mise install github:ccache/ccache@4.14.4`, and the version is a constant in the script. It is not in the `tools` of the task, because the setup action installs the tools of all tasks with `--include-task-tools`. A failed download would then fail `lint`, `test-browser`, the smoke jobs and some release jobs.

The script has three commands:

- `name` gives the prefix and the full name of the store for the current week.
- `prepare` installs `ccache`, makes the folder with the link `clang`, starts an empty log of the results and writes `MOON_CC` and the `CCACHE_*` values to `GITHUB_ENV`. The build commands of the jobs do not change.
- `report` reads the log of the results (`CCACHE_STATSLOG`), writes the summary, and gives the output `new-results`.

The composite action `.github/actions/compiler-store` runs `name`, restores the store and runs `prepare`. `smoke-tests.yml` and its action get an input for the store. Its default is off, and only the Linux caller in `ci.yml` sets it.

### FAIL-1. The setup of the store cannot fail a job

The steps of the store have `continue-on-error: true`. `prepare` writes `MOON_CC` as its last action. Before that, it compiles a C file of one line through the link, two times, and the second compile must reuse the result of the first. A check with only `--version` is not sufficient, because `ccache` answers it also when its folder has no write access. If something fails, `MOON_CC` stays `clang` and the job builds as it does now. The script writes a GitHub warning with the reason.

After a correct setup, `ccache` can still fail a compile, for example when the disk is full. Such a failure also stops a compile without the store in most cases, so we accept it.

### AGE-1. A new store each week

The week in the name of the store limits the life of a wrong result to 7 days, also in a pull request that has its own store.

The first idea was a nightly run that compiles again and replaces the results. That is weaker for two reasons. The nightly run skips the Linux jobs when a direct run of the commit already passed (`LinuxDecision::of_night` in `scripts/ci-scope.mbtx`), which is the usual case in the mode `report`. And a pull request reads its own store first, so a new store on `main` does not replace it.

The cost is one compile in each Linux job in the first run of a week, and one for each pull request that runs before `main` has a store of that week.

### REL-1. Release files do not use the store

The release workflows do not call the action or the task. A test starts at each workflow that builds or verifies release files (`binaries.yml`, `release.yml`, `release-tools.yml`, `fast-track.yml` and `post-release-verify.yml`) and follows each local `uses:`. It fails when one of these files uses the store, with one exception: the smoke action can have the steps behind its input. The test then makes sure that the default of the input is off and that no release caller sets it. A user gets only programs from a full compile.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| `ccache` gives a wrong result | The key has the inputs that the compiler reads. AGE-1 limits the life of a result to one week. Release files never use the store. |
| `ccache` does not see a new header that hides an old one with the same name in an earlier folder. Its manual gives this limit, and the review reproduced it. | The jobs use one fixed order of folders, and the C of the command includes only the headers of the MoonBit toolchain. AGE-1 limits the rest. |
| The mode `reuse` of `reuse_mode` stops the Linux jobs on most pushes to `main`. Then only the nightly run updates the store of `main`. | After a merge that changed the command, each pull request compiles one time until the next nightly run, and then uses its own store. The same occurs at the start of each week. The owner must know this before the change of the mode. Record it in `moonbase-7dr`. |
| GitHub removes the store, because the repository has more than 10 GB of caches | GitHub removes the caches that were not used for the longest time, and each Linux run reads the store of `main`. A missing store only costs time. |
| A new runner image changes `clang` or a header | The next run compiles again. |
| The stored result hides a new compiler warning | `ccache` also stores the warnings and writes them again. |
| The preprocessor needs 2.0 GB more memory when there is no result | It ends before the compile starts. Task 2.4 checks the first run. |
| The download of `ccache` fails | FAIL-1. |

## Migration Plan

The pull request of this change is the first test. Its first run has no store and must compile. A second run with the same C must reuse the results. After the merge, the first run on `main` saves the store that the pull requests read.

To go back, remove the steps of the store from the three jobs. No other job reads the store.
