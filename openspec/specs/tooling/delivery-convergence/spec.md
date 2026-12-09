# tooling/delivery-convergence Specification

## Purpose

Show, from the facts of a branch, if the work moves toward delivery or stays in requirements and rework, and give an agent with a new context the facts to decide the next step. The check is `checks/drafts/delivery-convergence/check.mbtx`, and the agent and skill are `delivery-manager`.

A requirement file is a file under `openspec/changes/`. A delivery file is each other file: code, tests, guidance, scripts, configuration and the main specs. A delivery commit is a commit that adds or removes a line of a delivery file, or that changes a binary delivery file. A commit that changes no file is not a delivery commit. Git reads a moved file as a removal and an addition. The commits after the last delivery commit are the commits that are newer than the newest delivery commit, in the order of their commit dates; with no delivery commit, they are all the commits.

A task line of a `tasks.md` file starts, after spaces, with `- [x]` or `- [X]` for a ticked task, or with `- [ ]` for an open task.

## Requirements

### Requirement: Report of a branch
WHEN the check runs, the check SHALL read each commit that is not a merge commit and that is on the current branch after its merge base with the base reference, and SHALL report the number of commits, the lines added to requirement files, the lines added to delivery files, the commits after the last delivery commit, and the lines added to requirement files after the last delivery commit. The base reference SHALL be `origin/main` unless the caller gives a different one.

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
- **THEN** the report has 0 commits, and the check exits with code 0

### Requirement: Tasks of a branch
WHEN the check runs, the check SHALL report, for each change directory under `openspec/changes/` that a commit of the branch changes and that has a `tasks.md` file, the number of ticked tasks and the number of open tasks of that file at the current commit.

#### Scenario: Change with ticked tasks
- **WHEN** the branch changes `openspec/changes/add-widget/tasks.md`, and the file has 3 ticked tasks and 9 open tasks
- **THEN** the report names `add-widget` with 3 ticked tasks and 9 open tasks

### Requirement: Budgets of requirement work
IF the requirement lines after the last delivery commit are more than the line budget, or the commits after the last delivery commit are more than the commit budget, THEN the check SHALL name each budget that the branch exceeds and SHALL exit with code 1. The line budget SHALL be 2,000 lines and the commit budget SHALL be 5 commits unless the caller gives other values. Otherwise the check SHALL exit with code 0.

#### Scenario: Batch of requirements
- **WHEN** a branch adds 3,698 requirement lines in one commit and has no delivery commit
- **THEN** the check names the line budget and exits with code 1

#### Scenario: Branch in budget
- **WHEN** a branch adds 900 requirement lines in two commits and has no delivery commit
- **THEN** the check exits with code 0

### Requirement: Usage and read errors of the check
IF an argument of the check is not known, or a budget is not a whole number above zero, THEN the check SHALL print the usage and SHALL exit with code 2. IF Git cannot read the branch or finds no merge base with the base reference, THEN the check SHALL print the error of Git and SHALL exit with code 1.

#### Scenario: Budget that is not a number
- **WHEN** a caller gives `--max-lines many`
- **THEN** the check prints the usage and exits with code 2

#### Scenario: Unknown base reference
- **WHEN** a caller gives `--base no-such-branch`
- **THEN** the check prints the error of Git and exits with code 1

### Requirement: Verdict of the delivery manager
WHEN an agent runs the agent `delivery-manager` with the approved plan, the agent `delivery-manager` SHALL run the check on the branch of the work and SHALL give one verdict: continue with the next task that it names, cut the scope to a smaller step that it names, or ask the owner one question. The agent `delivery-manager` SHALL change no file.

#### Scenario: Over budget with code tasks open
- **WHEN** the check exits with code 1, and the plan has an open task that writes code for a change whose requirements are reviewed
- **THEN** the verdict names that task as the next step, and names the requirement work that waits until that task is done

#### Scenario: Plan does not fit the work
- **WHEN** the report shows that the work of the branch is outside the approved plan
- **THEN** the verdict asks the owner one question about the plan
