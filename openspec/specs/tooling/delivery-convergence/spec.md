# tooling/delivery-convergence Specification

## Purpose

Show, from the facts of a branch, if the work moves toward delivery or stays in requirements and rework, and give an agent with a new context the facts to decide the next step. The command is `mission-control-tools factory converge` (with a thin draft wrapper at `checks/drafts/delivery-convergence/check.mbtx`), and the agent and skill are `delivery-manager`.

A requirement file is a file under `openspec/changes/`. A delivery file is each other file: code, tests, guidance, scripts, configuration and the main specs. A delivery commit is a commit that adds or removes a line of a delivery file, or that changes a binary delivery file. A commit that changes no file is not a delivery commit. Git reads a moved file as a removal and an addition. The commits after the last delivery commit are the commits that are newer than the newest delivery commit, in the order of their commit dates; with no delivery commit, they are all the commits.

A task line of a `tasks.md` file starts, after spaces, with `- [x]` or `- [X]` for a ticked task, or with `- [ ]` for an open task.

## Requirements

### Requirement: Report of a branch
WHEN `factory converge` runs, the tools CLI SHALL read each commit that is not a merge commit and that is on the current branch after its merge base with the base reference, and SHALL report the number of commits, the lines added to requirement files, the lines added to delivery files, the commits after the last delivery commit, and the lines added to requirement files after the last delivery commit. The base reference SHALL be `origin/main` unless the caller gives a different one.

#### Scenario: Requirements only
- **WHEN** a branch has two commits after its merge base, and the two commits add 3,000 lines under `openspec/changes/` and no line elsewhere
- **THEN** the report has 2 commits, 3,000 requirement lines, 0 delivery lines, 2 commits after the last delivery commit, and 3,000 requirement lines after the last delivery commit

#### Scenario: Delivery after requirements
- **WHEN** a branch has a commit that adds 800 requirement lines, and a later commit that adds 120 lines to a `.mbt` file
- **THEN** the report has 0 commits and 0 requirement lines after the last delivery commit

#### Scenario: Merge from the base
- **WHEN** a branch merges `main` into itself after `main` gets new commits
- **THEN** the report counts no commit of `main` and no merge commit

#### Scenario: Binary or moved delivery file
- **WHEN** a commit after 900 requirement lines only changes a binary delivery file, or only moves a delivery file
- **THEN** the report has 0 commits after the last delivery commit

#### Scenario: Branch at its base
- **WHEN** the current commit is the merge base
- **THEN** the report has 0 commits, and the command exits with code 0

### Requirement: Tasks of a branch
WHEN a caller runs `mission-control-tools factory converge`, the tools CLI SHALL report, for each change directory under `openspec/changes/` that a commit of the branch changes and that has a `tasks.md` file, the number of ticked tasks and the number of open tasks of that file at the current commit, in the order of the names of the changes.

#### Scenario: Change with ticked tasks
- **WHEN** the branch changes `openspec/changes/add-widget/tasks.md`, and the file has 3 ticked tasks and 9 open tasks
- **THEN** the report names `add-widget` with 3 ticked tasks and 9 open tasks

#### Scenario: Changes in the order of their names
- **WHEN** a commit changes `openspec/changes/add-zed/tasks.md`, and a later commit changes `openspec/changes/add-check-extensions/tasks.md`
- **THEN** the report names `add-check-extensions` before `add-zed`

### Requirement: Budgets of requirement work
IF the requirement lines after the last delivery commit are more than the line budget, or the commits after the last delivery commit are more than the commit budget, THEN the tools CLI SHALL name each budget that the branch exceeds and SHALL exit with code 1. The line budget SHALL be 2,000 lines and the commit budget SHALL be 5 commits unless the caller gives other values with `--max-lines` and `--max-commits`. Otherwise the tools CLI SHALL exit with code 0.

#### Scenario: Batch of requirements
- **WHEN** a branch adds 3,698 requirement lines in one commit and has no delivery commit
- **THEN** the command names the line budget and exits with code 1

#### Scenario: Branch in budget
- **WHEN** a branch adds 900 requirement lines in two commits and has no delivery commit
- **THEN** the command exits with code 0

#### Scenario: Budgets from the caller
- **WHEN** a caller gives `--max-lines 100 --max-commits 1`, and the branch has one commit that adds 101 requirement lines
- **THEN** the command names the line budget, does not name the commit budget, and exits with code 1

### Requirement: Usage and read errors of the check
IF an argument of `mission-control-tools factory converge` is not known, an option has no value, an option comes two times, or a budget is not a whole number above zero, THEN the tools CLI SHALL print the reason and the usage to standard error and SHALL exit with code 2 before it starts Git. IF Git cannot read the branch or finds no merge base with the base reference, THEN the tools CLI SHALL print the error of Git to standard error and SHALL exit with code 1.

#### Scenario: Budget that is not a number
- **WHEN** a caller gives `--max-lines many`
- **THEN** the command prints the usage and exits with code 2

#### Scenario: Budget of zero
- **WHEN** a caller gives `--max-commits 0`
- **THEN** the command prints the usage and exits with code 2

#### Scenario: Unknown argument
- **WHEN** a caller gives `--head topic`
- **THEN** the command prints the usage and exits with code 2

#### Scenario: Option two times
- **WHEN** a caller gives `--base main --base topic`
- **THEN** the command prints the usage and exits with code 2

#### Scenario: Unknown base reference
- **WHEN** a caller gives `--base no-such-branch`
- **THEN** the command prints the error of Git and exits with code 1

#### Scenario: Branch without a merge base
- **WHEN** the current branch has no common commit with the base reference
- **THEN** the command prints the error of Git and exits with code 1

### Requirement: Verdict of the delivery manager
WHEN an agent runs the agent `delivery-manager` with the approved plan, the agent `delivery-manager` SHALL run `mission-control-tools factory converge` on the branch of the work and SHALL give one verdict: continue with the next task that it names, cut the scope to a smaller step that it names, or ask the owner one question. The agent `delivery-manager` SHALL change no file.

#### Scenario: Over budget with code tasks open
- **WHEN** the command exits with code 1 with a report, and the plan has an open task that writes code for a change whose requirements are reviewed
- **THEN** the verdict names that task as the next step, and names the requirement work that waits until that task is done

#### Scenario: Plan does not fit the work
- **WHEN** the report shows that the work of the branch is outside the approved plan
- **THEN** the verdict asks the owner one question about the plan

#### Scenario: Consumer repository without MoonBit
- **WHEN** the agent `delivery-manager` runs in a repository that pins the `mission-control-tools` binary and has no MoonBit toolchain
- **THEN** the agent runs `mission-control-tools factory converge --base <base>` and gets the report

### Requirement: JSON form of the report
WHEN a caller gives `--json`, the tools CLI SHALL print one line on standard output with one compact JSON object, and SHALL print no budget line on standard error. The exit code SHALL be the same as without `--json`.

#### Scenario: JSON report in budget
- **WHEN** a caller runs `mission-control-tools factory converge --json` on a branch in budget
- **THEN** standard output is one line with one JSON object that has `"ok":true` and `"exceeded":[]`, and the command exits with code 0

#### Scenario: Git error with JSON
- **WHEN** a caller runs `mission-control-tools factory converge --json --base no-such-branch`
- **THEN** standard output is empty, standard error has the error of Git, and the command exits with code 1

### Requirement: Keys of the JSON report
WHEN the tools CLI prints the JSON form of the report, the object SHALL have the keys `tool`, `version`, `command`, `base`, `ok`, `commits`, `requirement_lines`, `delivery_lines`, `commits_after_last_delivery`, `requirement_lines_after_last_delivery`, `tasks`, `budgets` and `exceeded`, in that order, with the JSON types and the empty values of the table in the scenario "Keys of a JSON report".

#### Scenario: Keys of a JSON report
- **WHEN** a caller runs `mission-control-tools factory converge --json` on a branch at its base
- **THEN** each key of the object has the JSON type and the empty value of this table

| Key | JSON type | Empty value |
| --- | --- | --- |
| `tool` | string | Never empty: `mission-control-tools` |
| `version` | string | Never empty: the version of the binary |
| `command` | string | Never empty: `factory converge` |
| `base` | string | Never empty: the base reference of the run |
| `ok` | boolean | Always present: true only when `exceeded` is empty |
| `commits` | whole number | 0 or more |
| `requirement_lines` | whole number | 0 or more |
| `delivery_lines` | whole number | 0 or more |
| `commits_after_last_delivery` | whole number | 0 or more |
| `requirement_lines_after_last_delivery` | whole number | 0 or more |
| `tasks` | array of `{"change", "ticked", "open"}` objects, in the order of the names of the changes | `[]` when no changed change has a `tasks.md` file |
| `budgets` | object `{"lines", "commits"}` | Always the two keys |
| `exceeded` | array of exceeded budgets, `LineBudget` before `CommitBudget` | `[]` when the run is in budget |

### Requirement: Exceeded budgets in the JSON report
WHEN the tools CLI writes an exceeded budget in the JSON form of the report, the tools CLI SHALL write an object with the constructor name `LineBudget` or `CommitBudget` as its one key and the payload as the value of that key.

#### Scenario: JSON report over the line budget
- **WHEN** a caller runs `mission-control-tools factory converge --json` on a branch that adds 3,698 requirement lines in one commit
- **THEN** standard output is one line with one JSON object that has `"ok":false` and `"exceeded":[{"LineBudget":{"lines":3698,"budget":2000}}]`, and the command exits with code 1

#### Scenario: JSON report over the commit budget
- **WHEN** a caller runs `mission-control-tools factory converge --json` on a branch with 6 commits after the last delivery commit that add 60 requirement lines
- **THEN** standard output is one line with one JSON object that has `"ok":false` and `"exceeded":[{"CommitBudget":{"commits":6,"budget":5}}]`, and the command exits with code 1

### Requirement: Report independent of Git settings
WHEN the tools CLI reads the commits and the files of a branch for `factory converge`, the tools CLI SHALL give Git the options and the environment that fix the format of its output and the line counts, so that a configuration value of the repository, of the user or of the system, or an attribute file of the user or of the system, does not change the report.

#### Scenario: Settings that change the output of Git
- **WHEN** the repository sets `core.quotePath=false`, `color.ui=always`, `diff.renames=copies` and `log.showSignature=true`
- **THEN** the report is the same as the report without these settings

#### Scenario: Submodules ignored in the configuration
- **WHEN** the repository sets `diff.ignoreSubmodules=all`, and the only commit after 900 requirement lines changes the commit of a submodule
- **THEN** the report has 0 commits after the last delivery commit

#### Scenario: Attribute file of the user
- **WHEN** the global Git configuration sets `core.attributesFile` to a file with the line `*.md binary`, and a branch adds 3 lines to `openspec/changes/add-widget/proposal.md`
- **THEN** the report has 3 requirement lines

#### Scenario: Folder with the name tasks.md
- **WHEN** a branch adds `openspec/changes/add-widget/tasks.md/notes.md`, and `openspec/changes/add-widget/` has no file `tasks.md`
- **THEN** the report has no task counts for `add-widget`

### Requirement: Run without the MoonBit toolchain
WHEN a caller runs `mission-control-tools factory converge`, the tools CLI SHALL start no program other than `git`.

#### Scenario: Path with Git only
- **WHEN** the release binary runs `factory converge` in a temporary repository with a `PATH` whose only folder has `git` and no `moon`, `moonx` or `mise` program
- **THEN** the command prints the report and exits with code 0
