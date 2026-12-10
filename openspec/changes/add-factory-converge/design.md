# Design

## Context

See [proposal.md](proposal.md) for the motivation. The current state:

- The check `checks/drafts/delivery-convergence/check.mbtx` has 1,028 lines. It has the domain types (`Budget`, `BaseRef`, `Options`, `FileKind`, `FileChange`, `Commit`, `TaskCount`, `Report`, `Exceeded`), the parser of `git log --numstat`, the Git reader (`Repository`), the text report, the feature runner of `fixtures/convergence.feature`, and four Git tests in temporary repositories.
- A script cannot import a package of this repository (`CODING_STANDARDS.md`, section 6). Thus a `.mbtx` file and a package cannot share one MoonBit implementation.
- The tools binary (`apps/tools`, module `moonrockz/mission-control-tools`) has `supported_targets = "wasm+native"` in its `moon.mod` (`apps/tools/moon.mod:17`), so each package of the module builds only on wasm and native. The `factory` group is in `apps/tools/factory_cli.mbt`. Its parser `parse_flag_set` gives a usage error (exit code 2) for an unknown option, an option without a value and a repeated option. It runs Git with `@process.collect_output("git", ...)` in `apps/tools/factory_git.mbt`.
- `mise run test` selects the packages of a target from the `supported_targets` line of each `moon.pkg` (`scripts/test.mbtx:196-208`, `:220`). It does not read `moon.mod`. A package of `apps/tools` without that line in its `moon.pkg` fails on js and wasm-gc: `Selected package(s) do not support target backend 'js'`.
- `execute_factory` (`apps/tools/factory_host.mbt:328-333`) runs `clean_git_environment()` and `load_owner_policy(repo_root)` for each `FactoryCommand`, before it reads the action.
- `parse` sends `factory help` to `Help` (`apps/tools/cli.mbt:195`), which prints the top-level `usage()` (`apps/tools/cli.mbt:109-119`). The `factory` group has no usage text of its own.
- Mission Control does not pin the released tools binary. It runs the tools from source: `mise run factory -- <subcommand>` runs `moon run -q apps/tools -- factory`.
- `scripts/smoke-tools.mbtx` runs the release binary on Linux, macOS and Windows in the `smoke` job of `release-tools.yml`. The branch `ci/tools-release-smoke` changes that job: the job runs `moonx scripts/smoke-tools.mbtx` in place of `mise run smoke:tools`, and it installs MoonBit with mise only on Linux x64 and with `hustcer/setup-moonbit` on the other runners. The `validate` job tests `apps/tools`, `apps/openspec-ext` and `tests/openspec-ext-acceptance` on wasm and native (`release-tools.yml:97-98`).

## Goals / Non-Goals

**Goals:**

- One implementation of the convergence facts, in a MoonBit library package that the binary runs.
- The scenarios and the Git tests of the current check run against that package, and a smoke check runs the release binary.
- The text report keeps its lines, so the delivery-manager skill reads the same facts.

**Non-Goals:**

- A Git reader in a language other than MoonBit, or a reader that does not start Git.
- A configurable rule for requirement files.
- A change to the ledger commands, or a link between `converge` and the ledger.
- A build of the tools packages on js or wasm-gc.

## Decisions

The decisions follow one run. An agent in `moonrockz/eventing-scala` works on the branch `campaign/x/add-codec`. It reaches the checkpoint "before a pull request opens", and runs:

```shell
mission-control-tools factory converge --base origin/campaign/x/integration
```

The branch has two commits after its merge base: commit `a` adds 1,500 lines to `openspec/changes/add-codec/proposal.md`, and commit `b` adds 40 lines to `openspec/changes/add-codec/tasks.md`, with 2 ticked and 6 open tasks.

#### Data flow of one run

```mermaid
flowchart LR
  A["arguments"] --> P["cli: parse, then converge: Options::parse"]
  P -- "usage error" --> U["reason and usage() on stderr, exit 2"]
  P --> G["converge/git: read the branch"]
  G -- "git merge-base, git log --numstat, git cat-file" --> GIT[("Git repository of the current folder")]
  G -- "Git error" --> E["error on stderr, exit 1"]
  G --> R["converge: Report, Exceeded"]
  R --> T["text report on stdout, budgets on stderr"]
  R --> J["one JSON line on stdout"]
  T --> X["exit 0 or 1"]
  J --> X
```

The arguments go to the parser of the `converge` package. A usage error stops the run before Git starts. The Git reader runs three kinds of Git calls and gives text to the pure parser. The pure core makes the report and the exceeded budgets. The CLI writes the text form or the JSON form. See [Data flow of one run](#data-flow-of-one-run).

### CMD-1. The name `factory converge`

The subcommand is `mission-control-tools factory converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]`. The name that issue #145 proposed is kept.

- The `factory` group is the place of the software factory in the binary. The delivery manager is a part of the factory, and the README of the tools already documents the group for consumers.
- `converge` is the verb of the check (delivery convergence) and is short.
- Alternatives: `factory delivery-check` is longer and does not say what it measures. A new top-level group `delivery` adds a group for one command.

The subcommand takes no storage option. The common options of the group (`--repo`, `--storage`, `--branch`, `--store-path`) select the ledger store, and `converge` does not use the store. An option that a command does not use is a usage error, as in each other `factory` subcommand. The run reads the repository of the current folder, as the current check does.

### CMD-2. Help and usage

The tools CLI has one usage text, `usage()` in `apps/tools/cli.mbt`. This change adds one line to it:

```text
  factory converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]  Report the delivery convergence facts of the current branch
```

- `mission-control-tools factory help` stays `Help` and prints `usage()`, so it lists `factory converge` with its four options.
- `mission-control-tools factory` with no subcommand stays the usage error `MissingFactoryCommand`. Its message adds `converge` to the list of commands.
- A usage error of `factory converge` prints `mission-control-tools: <reason>` and `usage()` on standard error, with exit code 2, as each other usage error of the tools CLI does.

This change adds no separate usage text for the `factory` group or for `factory converge`.

### CMD-3. Dispatch before the ledger setup

`converge` has its own command value: `Command::FactoryConverge(@converge.Options)`. `parse` matches `["factory", "converge", .. rest]` before `["factory", .. rest]`, and gives `rest` to `Options::parse`. The value has no `FactoryContext`.

`execute` in `apps/tools/main.mbt` sends `FactoryConverge` to `execute_converge`, not to `execute_factory`. Thus a run of `converge` does not call `clean_git_environment()` or `load_owner_policy(repo_root)`, and does not resolve a repository path for the ledger. A repository with a symbolic link at `.config`, or with a `.config/factory-owners.json` that is not valid, does not stop `converge`.

| Option | Result | Choice |
| --- | --- | --- |
| `converge` is an action of `FactoryCommand` | `execute_factory` runs the owner policy and the environment setup first. A ledger setting of the repository can stop a command that does not use the ledger | Rejected |
| A separate command value that dispatches before the ledger setup | The run does only Git reads | Chosen |

### PKG-1. One implementation in the tools module

The pure core moves into a new library package `apps/tools/converge` (`moonrockz/mission-control-tools/converge`). The Git reader moves into `apps/tools/converge/git`. The main package of the binary imports both. The draft check becomes a thin caller of the binary from source.

| Option | Result | Choice |
| --- | --- | --- |
| The `.mbtx` check keeps its copy, and the binary gets a second copy | Two implementations that can differ | Rejected |
| The `.mbtx` check imports the package | A script cannot import a package of this repository | Not possible |
| The core goes into `pkgs/factory` (`moonrockz/mission-control-factory`) | That module is the published, pure ledger model. A Git fact reader is a different domain, adds published API, and ties the tools to a mooncakes release | Rejected |
| The draft folder is removed | The check leaves the factory check lifecycle, and `mise run checks -- draft delivery-convergence` stops | Rejected |
| A library package in the tools module, and a thin draft caller | One implementation. The module has its own release, and the binary already ships it | Chosen |

The thin caller `checks/drafts/delivery-convergence/check.mbtx` keeps the shared `ExitCode` block and the required `README.md` and `fixtures/` (the runner `scripts/checks.mbtx` checks them). It runs `moon run -q apps/tools -- factory converge` with its own arguments, from the repository root, and exits with the exit code of that run. It has one test: the arguments go to the command unchanged. The caller has no Git tests, so it loses its copy of the folder-tree removal, and `scripts/test-scripts.mbtx` removes its path from the list of copies.

`fixtures/convergence.feature` moves to `tests/factory-converge-acceptance/features/convergence.feature`. The draft folder keeps `fixtures/.gitkeep` and its `README.md` points to the new place.

### PKG-2. The pure core and the shell

The `converge` package has no I/O. Its `moon.pkg` has `supported_targets = "wasm+native"`, because the module supports only these targets and `mise run test` reads only `moon.pkg`. It has:

- the domain types of the current check, with their custom constructors (`Budget::Budget`, `BaseRef::BaseRef`);
- `Options::parse(args) -> Options raise ConvergeUsageError` for `--base`, `--max-lines`, `--max-commits` and `--json`. It gives a usage error for an unknown argument, an option without a value, an option that comes two times, and a budget that is not a whole number above zero. `parse` in `apps/tools/cli.mbt` changes the error into a `UsageError` of the tools, so the usage text and exit code 2 stay the same (design CMD-2);
- `log_args`, `parse_log`, `change_folders`, `TaskCount::of`, `Report::Report`, `Report::exceeded`, `Report::render` and the JSON encoder of design OUT-2, `report_json(report, options, tool : @extension.Tool) -> Json`. The caller gives the `Tool` value, so the core does not read the name and the version of the binary. `apps/tools` gives `tool()` of `apps/tools/version.mbt`.

The `converge/git` package has the shell. Its `moon.pkg` has `supported_targets = "wasm+native"`. It has a `GitReader` with the folder of the repository as a typed path, and `read_report(base) -> Report raise ConvergeReadError`. The folder is a value of a path type, not a `String`: the reader uses the `RepositoryPath` type of the tools (`@extension.RepositoryPath`, as `Command::OpenSpec` does), or a path type of the `converge/git` package with a smart constructor when that type does not fit. The paths of the files in the repository, such as `openspec/changes/add-codec/tasks.md`, are values of a type of the `converge` package, made from the parsed `git log` output.

A repeated option was the last value in the current check (`--base a --base b` used `b`). The new parser gives a usage error, as each other `factory` subcommand does. This is the only change of behavior of the arguments, and the delta spec has its scenario.

### GIT-1. Git calls and the settings of the machine

The reader runs these calls in the repository of the current folder, as the current check does:

| Call | Purpose |
| --- | --- |
| `git merge-base <base> HEAD` | The merge base |
| `git -c core.quotePath=true -c core.attributesFile= -c core.bigFileThreshold=512m log --no-merges --no-renames --date-order --no-show-signature --numstat --diff-algorithm=myers --no-color --no-ext-diff --no-textconv --no-relative --ignore-submodules=none --format=@@commit %H <merge-base>..HEAD --` | The commits and their line counts |
| `git -c core.precomposeUnicode=false cat-file -t HEAD:<folder>/tasks.md`, then `git -c core.precomposeUnicode=false cat-file blob HEAD:<folder>/tasks.md` when the type is `blob` | The tasks of each changed change |

The options of the `log` and `cat-file` calls fix each part of the output that a setting can change:

| Setting | Effect without the option | Option |
| --- | --- | --- |
| `core.quotePath=false` | Paths with other characters are not quoted | `-c core.quotePath=true` |
| `color.ui=always` | Color codes in the output | `--no-color` |
| `diff.renames=copies` | A moved file shows as one rename line | `--no-renames` |
| `log.showSignature=true` | Signature lines in the output | `--no-show-signature` |
| `diff.algorithm=histogram` or `patience` | Different line counts for the same diff | `--diff-algorithm=myers` |
| `core.bigFileThreshold` set to a low value | Text requirement files show as `-` (binary), so the report has 0 requirement lines | `-c core.bigFileThreshold=512m` |
| `diff.external`, a diff driver | An external program writes the diff | `--no-ext-diff` |
| A `textconv` driver | Converted text gives different line counts | `--no-textconv` |
| `diff.relative=true` | Paths relative to the current folder | `--no-relative` |
| `diff.ignoreSubmodules=all` | A changed submodule has no line, so a delivery commit is lost | `--ignore-submodules=none` |
| `core.attributesFile` of the user with `*.md binary` | Requirement lines show as `-`, so the report has 0 requirement lines | `-c core.attributesFile=` |
| The attributes file of the system (`$(prefix)/etc/gitattributes`) | The same as `core.attributesFile` | `GIT_ATTR_NOSYSTEM=1` in the environment of each Git call |
| `core.precomposeUnicode=true` | Decomposed UTF-8 folder names from `git log` do not match tree entries in `cat-file` on macOS | `-c core.precomposeUnicode=false` on both `cat-file` calls |

`git -c core.precomposeUnicode=false cat-file -t` and `git -c core.precomposeUnicode=false cat-file blob` read the object of the commit. They do not use a `textconv` driver, they keep decomposed UTF-8 paths as Git recorded them, and they give the type of the object. `HEAD:<folder>/tasks.md` that is a folder has the type `tree`, so the reader does not count it as a `tasks.md` file. The earlier calls `cat-file -e` and `show` accepted a folder: `show` printed the list of the folder.

Before it starts Git, the reader resolves the executable path once per report from absolute directories in `PATH` so Windows `CreateProcessW` never runs a planted `git.exe` in the current repository folder. On POSIX it splits `PATH` on `:`, keeps only entries that start with `/`, and selects the first entry whose `git` file resolves (`follow_symlink=true`) to a regular executable file. On Windows it reads `PATH` without case, splits on `;`, removes surrounding quotes, keeps only absolute directory entries (`<drive>:\`, `<drive>:/`, or `\\`), and checks only `git.exe` (never `.cmd` or `.bat`, which `moonbitlang/async` cannot spawn directly and which would pass arguments through `cmd.exe`) for a regular file. When no absolute `PATH` directory holds `git`, the reader fails with `GitNotStarted("git was not found on PATH")`.

Thus the binary does not need to turn off the configuration of the user. It must not turn it off: a setting such as `safe.directory` of the system can be necessary for the user to read the repository.

The attribute files of the repository stay in effect: a committed `.gitattributes` file and `$GIT_DIR/info/attributes`. Git has no option that turns off `info/attributes`. The repository sets these files on purpose to mark binary files, so the report follows them. The requirement "Report independent of Git settings" names configuration values and the attribute files of the user and of the system, not the attribute files of the repository.

The reader keeps the environment of the caller and adds only `GIT_ATTR_NOSYSTEM=1`. It does not remove `GIT_DIR` or the other local variables, which the ledger commands remove. The ledger commands work in a different worktree, but `converge` reads the repository that the caller is in, so a `GIT_DIR` of the caller is correct for it.

The binary starts the program `git` and no other program. It does not need `moon`, `moonx` or `mise`. The smoke check proves this with a `PATH` that has a folder with only `git` (design TEST-2).

### OUT-1. The text form

For the example run, the text form is:

```text
factory converge: base origin/campaign/x/integration
commits: 2
requirement lines: 1540
delivery lines: 0
commits after the last delivery commit: 2
requirement lines after the last delivery commit: 1540
tasks of add-codec: 2 ticked, 6 open
```

The report lines are the lines of the current check. Only the first line changes, from `delivery-convergence: base <ref>` to `factory converge: base <ref>`. The run is in budget, so it exits with code 0.

Each exceeded budget is one line on standard error, with the prefix of the `factory` group:

```text
mission-control-tools factory: line budget exceeded: 3698 requirement lines after the last delivery commit, budget 2000
mission-control-tools factory: commit budget exceeded: 6 commits after the last delivery commit, budget 5
```

A Git error is one line on standard error with the same prefix, and exit code 1. A usage error follows design CMD-2.

### OUT-2. The JSON form

With `--json`, standard output is one line: the compact text of `Json::stringify()`, as each other `--json` output of the tools CLI (`apps/tools/cli.mbt:261`, `apps/tools/factory_host.mbt:631`). The line has no path of the machine. For the example run with `--max-lines 1000`, when the version of the binary is `0.3.0`:

```json
{"tool":"mission-control-tools","version":"0.3.0","command":"factory converge","base":"origin/campaign/x/integration","ok":false,"commits":2,"requirement_lines":1540,"delivery_lines":0,"commits_after_last_delivery":2,"requirement_lines_after_last_delivery":1540,"tasks":[{"change":"add-codec","ticked":2,"open":6}],"budgets":{"lines":1000,"commits":5},"exceeded":[{"LineBudget":{"lines":1540,"budget":1000}}]}
```

The keys:

| Key | JSON type | Empty value | Stability |
| --- | --- | --- | --- |
| `tool` | string | Never empty: `mission-control-tools` | Stable |
| `version` | string | Never empty: `version()` of `apps/tools/version.mbt` | The value changes with each release |
| `command` | string | Never empty: `factory converge` | Stable |
| `base` | string | Never empty: the base reference of the run, `origin/main` when the caller gives none | Stable |
| `ok` | boolean | Always present: true only when `exceeded` is an empty array | Stable |
| `commits` | number, whole, 0 or more | 0 for a branch at its base | Stable |
| `requirement_lines` | number, whole, 0 or more | 0 when no commit adds a requirement line | Stable |
| `delivery_lines` | number, whole, 0 or more | 0 when no commit adds a delivery line | Stable |
| `commits_after_last_delivery` | number, whole, 0 or more | 0 when the newest commit is a delivery commit | Stable |
| `requirement_lines_after_last_delivery` | number, whole, 0 or more | 0 when the newest commit is a delivery commit | Stable |
| `tasks` | array of objects `{"change": string, "ticked": number, "open": number}` | `[]` when no changed change has a `tasks.md` file | Stable |
| `budgets` | object `{"lines": number, "commits": number}` | Always the two keys, with the budgets of the run | Stable |
| `exceeded` | array of `Exceeded` values in the wrapper form | `[]` when the run is in budget | Stable |

`Exceeded` is a discriminated union. Its JSON uses the wrapper form of `CODING_STANDARDS.md` (section "Discriminated unions and typestate"): an object with the constructor name as its one key, and the payload as the value of that key. The two cases:

| Case | JSON |
| --- | --- |
| `LineBudget(lines~, budget~)` | `{"LineBudget":{"lines":1540,"budget":1000}}` |
| `CommitBudget(commits~, budget~)` | `{"CommitBudget":{"commits":6,"budget":5}}` |

- "Stable" means that a later version can add a key, but removes a key, renames a key or changes its JSON type only in a release that the changelog marks as a breaking change.
- `tasks` is in the order of the names of the changes. `exceeded` has `LineBudget` before `CommitBudget`, and has each case at most one time.
- The encoder writes the keys in the order of the table, so the output is the same on each system.
- The JSON form has no budget line on standard error. A Git error or a usage error gives no object: standard output is empty, and the text of the error is on standard error, as in the text form.
- The tests make the expected text with `version()`, not with a literal version. Thus `scripts/versions.mbtx set-tools` and its test `set-tools to a new version keeps the tools tests green` do not break them.

### TEST-1. Where each test runs

| Test | Place | What it proves |
| --- | --- | --- |
| The scenarios of `convergence.feature` | `tests/factory-converge-acceptance/` (moonspec, wbtest) | The report, the tasks, the budgets and the argument errors of the code that the binary runs |
| The Git tests: merge from the base, moved file, binary file, branch at its base, Git errors, Git settings, `tasks.md` folder | `tests/factory-converge-acceptance/` | The reader against real Git, with `@core.isolated_git_settings()`, the fixture environment of this section and `remove_tree` of `pkgs/server` |
| A repository without a ledger, a `.config` that is a link (a junction on Windows), a `factory-owners.json` that is not valid, a report over a budget, a `tasks.md` with bytes that are not UTF-8, a change with a name that is not ASCII | `tests/factory-converge-acceptance/git_wbtest.mbt` | The reader reads no ledger setting and writes nothing, with `remove_tree` of `pkgs/server` for each temporary repository |
| Dispatch of `factory converge`, storage option, help, JSON text, exit codes of a read error | `apps/tools/converge_cli_wbtest.mbt` | The binary uses the package, and `FactoryConverge` is a command value of its own, which `execute` runs without the ledger setup. `execute_converge` takes a read function, so these tests start no Git and write no folder |
| The laws of the core | `tests/factory-converge-laws/` | `parse_log` of rendered commits, the counts after the last delivery commit, `ok` and the order of `exceeded`, the range of `Budget` (design LAW-1) |
| Real binary | `scripts/smoke-tools.mbtx` | The release binary on each system, without MoonBit on `PATH` (design TEST-2) |
| Thin caller | `checks/drafts/delivery-convergence/check.mbtx` | The arguments go to the command unchanged |

The acceptance suite follows `CODING_STANDARDS.md`: acceptance tests go under `tests/<area>-acceptance/`. The suite imports `moonrockz/mission-control-tools/converge` and `moonrockz/mission-control-tools/converge/git`, so `tests/moon.mod` imports `moonrockz/mission-control-tools`. The workspace resolves that import from the member `apps/tools` in `moon.work`. The suite has `supported_targets = "wasm+native"`, because the reader uses `moonbitlang/async/process`. `tests/moon.mod` has `preferred_target = "js"`, so each command for the suite gives `--target wasm` or `--target native`.

The Git fixtures of the suite do not read the environment of the caller for Git. Each Git call of a fixture, and each call of `GitReader` in a fixture, gets an environment that:

- removes each variable that `git rev-parse --local-env-vars` names, with a match that ignores case on Windows, as `filter_git_local_env` in `apps/tools/factory_env.mbt:40-60` does;
- sets `GIT_CEILING_DIRECTORIES` to the parent folder of the temporary repository, as `tests/runs-acceptance/repository_wbtest.mbt:51` does;
- uses the isolated Git settings of `@core.isolated_git_settings()`.

Thus `GIT_DIR=.git mise exec -- moon test tests/factory-converge-acceptance --target wasm`, which a Git hook can start, tests the temporary repositories and not the repository of the caller. The CLI itself keeps the environment of the caller (design GIT-1).

### LAW-1. Laws, contracts and proofs

`tests/factory-converge-laws/` has the property-based laws of the core, with `@expect.for_all`, explicit seeds and case counts, on wasm and native:

- `parse_log` of rendered commits gives the same commits. The generator makes paths with characters that Git writes as escapes (a tab, a quote, a backslash, control characters and characters that are not ASCII), and the renderer quotes them as `quote_c_style` of Git does.
- `commits_since_delivery <= commits` and `requirement_lines_since_delivery <= requirement_lines`.
- `ok` of the JSON form is true only when `exceeded` is empty, and `exceeded` has `LineBudget` before `CommitBudget`, each one only when its count is above its budget.
- `Budget` accepts exactly the numbers from 1 to 999999999.

The assessment of `CODING_STANDARDS.md` section 5:

- `declare`: not used. The API and its implementation are in one change, and `pkg.generated.mbti` already records each signature. A declaration would only repeat that check.
- `moon prove`: not used. The parsers read `String` values with iterators, and `Report::Report` folds an array of commits. These are out of the practical subset of the verifier. The `ok` rule is one comparison in `report_json`. The laws above and the boundary unit tests of `Budget` are the evidence.

### TEST-2. The smoke check without MoonBit

The smoke check of `factory converge` in `scripts/smoke-tools.mbtx` runs the release binary with an environment that has no MoonBit toolchain on `PATH`:

1. It finds the `git` program in the folders of `PATH`, with the shared `path_folders` block (the block that `scripts/test-scripts.mbtx` keeps the same in each script).
2. It makes a temporary folder that has only `git`:
   - POSIX: a symbolic link `git` to the program that step 1 found.
   - Windows: the folder of the `git.exe` that step 1 found, when that folder has no `moon`, `moonx` or `mise` program. The Git for Windows `cmd\git.exe` is a launcher that finds the installation from its own path, so a copy or a link of it in a different folder does not start Git. This is a guess: task 3.2 verifies it on the Windows runner and records the result.
3. It copies the environment of the run, removes each key whose name is `PATH` with a match that ignores case, and adds `PATH` with only the folder of step 2.
4. It sets `GIT_ATTR_NOSYSTEM=1`, `GIT_CONFIG_NOSYSTEM=1` and an empty `GIT_CONFIG_GLOBAL`, as the other smoke checks do.
5. Before it runs the binary, it looks for `moon` and `moonx` in the folders of the new `PATH`, and stops with a failure when it finds one.

Homebrew installs `git`, `mise` and other programs in one folder (`/opt/homebrew/bin`), so a `PATH` with only the folder of `git` can have `mise` on macOS. Step 2 prevents this on POSIX. On Windows, `PATH` can have the key `Path`, so a new key `PATH` without step 3 gives two keys.

The smoke job of `release-tools.yml` runs `moonx scripts/smoke-tools.mbtx` after the change of the branch `ci/tools-release-smoke`. The script runs with MoonBit, but the binary runs with the environment of steps 3 and 4. The check does not use `mise` and does not assume a place of the MoonBit toolchain: mise installs it on Linux x64, and `hustcer/setup-moonbit` installs it on the other runners.

### VER-1. The import of the tools module in `tests/moon.mod`

`tests/moon.mod` imports `moonrockz/mission-control-tools@<version>`, and the version is the version of the tools family, not of the workspace. `scripts/versions.mbtx` checks the sibling imports of the workspace version and does not check an import of an independent module (`mismatches`, `independent~`). Thus the import can stay at an old version after `set-tools`.

This change adds the import to the tools family of `scripts/versions.mbtx`:

- `check-tools` (and the check of `mise run validate:versions`) reads the `moonrockz/mission-control-tools@<version>` import of `tests/moon.mod`, and fails when it is not the version of `apps/tools/moon.mod`.
- `set-tools <version>` sets that import.
- The test `set-tools to a new version keeps the tools tests green` copies the members that the new packages need, and also runs `moon test apps/tools/converge apps/tools/converge/git --target wasm`. It does not copy the `tests` module, so a unit test of `scripts/versions.mbtx` checks the change of the import text.

### CI-1. The release workflow

The `validate` job of `release-tools.yml` (lines 97-98) adds `apps/tools/converge`, `apps/tools/converge/git`, `tests/factory-converge-acceptance` and `tests/factory-converge-laws` to its two `moon test` commands, on wasm and on native. `moon test apps/tools` already includes the packages under `apps/tools`; the job names them so that a change of the package list cannot drop them.

### SKILL-1. The delivery-manager skill

Step 2 of the method in `.agents/skills/delivery-manager/SKILL.md` becomes:

```shell
mission-control-tools factory converge --base <base>
```

The skill names the minimum version of `mission-control-tools` that has the command: the first release after this change. It adds the source form for Mission Control, which does not pin the binary: `mise run factory -- converge --base <base>`. It also says that `--json` gives the same facts as one JSON line. The text about the runner of the checks ("the runner gives a check no arguments") goes, because the agent does not run the check through the runner. `references/signals.md` points to the tools README in place of the check README. `SOFTWARE_FACTORY.md` (table of parts) and `AGENTS.md` (delivery manager section) name the command and keep the draft folder as the trial of the check.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A consumer reads the first line `delivery-convergence: base` | The skill reads the report lines, which stay the same. The README and the changelog give the new first line |
| A repeated option was accepted and is now a usage error | No guidance passes an option two times. The scenario "Option two times" covers it |
| `moon run apps/tools` in the thin caller builds the tools on wasm | The `factory` mise tasks already run the tools so. The draft runner trial shows the result |
| Consumers get the command only after a tools release | The release is a later pull request, out of scope. The skill names the minimum tools version |
| The settings test cannot set `log.showSignature` without a key | The setting changes only the output of signed commits. The test sets it and makes unsigned commits; the option `--no-show-signature` stays in `log_args`, and a unit test checks it there |
| Only one unit test holds `-c core.quotePath=true`, `--no-color` and `--no-show-signature` | The Git test "the settings of Git do not change the report" sets `core.quotePath=false`, `color.ui=always` and `log.showSignature=true`, but its report does not change when one of these options goes: the path with `é` is below the folder of the change, `--numstat` has no colors, and the commits have no signature. Only the unit test "log arguments fix the output of each setting of Git" in `apps/tools/converge/converge_wbtest.mbt` fails when one of the three options goes. Keep that test when `log_args` changes |
| `$GIT_DIR/info/attributes` or a committed `.gitattributes` with `*.md binary` gives 0 requirement lines | Git has no option to turn these files off. They are settings of the repository that mark files on purpose. The README of the tools states it |
| The Windows form of the smoke `PATH` does not start Git | Task 3.2 verifies it on the Windows runner before the wave lands, and records the result in issue #149 |
| The smoke check of `converge` needs the change of `ci/tools-release-smoke` | Task 3.2 starts after that change is on the integration branch |

## Migration Plan

1. Land the packages, the tests, the subcommand and the thin caller in one squash wave of campaign #149.
2. In the same wave, change the skill, the README, the changelog, the factory guidance, `scripts/versions.mbtx` and `release-tools.yml`.
3. A later tools release ships the subcommand. Then `moonrockz/eventing-scala` pins that version and runs the command.

Rollback: revert the squash commit. The draft check then has its own implementation again.

At the archive, the Purpose of `openspec/specs/tooling/delivery-convergence/spec.md` changes to name `mission-control-tools factory converge` in place of `check.mbtx`, because a delta cannot change a Purpose.

## Review record

The adversarial review of task 0.1 ran on revision `50c09040` (reviewer: Gemini 4 Neon). The verdict was "does not hold". The full report is in the review thread of campaign #149. Each finding, its correction and the check that closes it:

| Finding | Correction | Closure check |
| --- | --- | --- |
| F1 (P0) The packages do not build on js and wasm-gc | `supported_targets = "wasm+native"` in the `moon.pkg` of each new package (PKG-2) | Task 1.1: `moon check` and `moon test` on wasm and native, and `mise run test` |
| F2 (P0) The JSON form had no stable shape | Compact output, wrapper form of `Exceeded`, table of keys, `version()` (OUT-2) | Task 1.3: full text of each union case |
| F3 (P0) Git settings change the report | `--ignore-submodules=none`, `-c core.attributesFile=`, `GIT_ATTR_NOSYSTEM=1`, `cat-file -t` and `cat-file blob` (GIT-1) | Task 2.4: one regression case for each, which fails without the option |
| F4 (P1) The design gave two usage texts | One `usage()` with the line of `factory converge` (CMD-2) | Task 3.1: `factory help`, `factory`, `factory converge --head topic` |
| F5 (P1) The ledger setup runs before `converge` | A separate command value that dispatches before it (CMD-3) | Task 3.1: a repository with a linked `.config` and with a `factory-owners.json` that is not valid |
| F6 (P1) The commands of task 2.1 used the js target | `--target wasm` and `--target native`; the import resolves from `moon.work` (TEST-1) | Task 2.1 |
| F7 (P1) The fixtures read the Git environment of the caller | Fixture environment of TEST-1 | Task 2.3: `GIT_DIR=.git mise exec -- moon test tests/factory-converge-acceptance --target wasm` |
| F8 (P1) The smoke `PATH` had MoonBit tools and failed on Windows | Smoke environment of TEST-2 | Task 3.2: the smoke check on Linux, macOS and Windows |
| F9 (P2) Release jobs, version checks, tasks and gate did not agree with the design | VER-1, CI-1, SKILL-1, typed path in PKG-2, gate of task 6.2 | Tasks 3.3, 3.4, 5.1, 6.2 |

## Open Questions

- Should `factory converge` accept `--repo <path>`, as the ledger commands do? This change says no, because the current check reads the current folder and no caller needs a different folder. A consumer that needs it can ask, and a later change adds it.
- Should a later version write an error object in the JSON form for a Git error? This change writes the error only on standard error. A caller that reads JSON reads the exit code first.
