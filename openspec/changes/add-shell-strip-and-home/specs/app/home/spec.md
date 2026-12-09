# Spec Delta

## Purpose

Give the person one place that shows the work that needs them and the health of the runs in flight, over each project in the list. Home is the first item of the left strip, and it opens on the Today view.

```text
+----+--------------+-------------------------------------------------+
| H  | Home         | Home / Today    as of 12:10 · base fetched 3 h  |
| P  |  Today       | [Action items 3] [Runs 6] [Off plan 2] [PRs 2]  |
| I  |  Owner (no   | Work in flight                 | Action items   |
| D  |   view yet)  |  run | where | size | idle | hlth | Recent         |
| -- |              |                                |                |
| K  |              |                                |                |
+----+--------------+-------------------------------------------------+
```

## ADDED Requirements

### Requirement: Home opens on Today
WHEN the page opens with no route or with the route `#/home`, the UI SHALL select the Home item of the strip and SHALL show the Today view.

#### Scenario: First page
- **WHEN** a user opens Mission Control with no route
- **THEN** the strip marks Home and the main area shows `Home / Today`

### Requirement: Runs of each project
WHILE Home is visible, the UI SHALL show the runs of each available project in the project list, and SHALL name the project of each run WHERE the list has more than one project.

#### Scenario: Two projects
- **WHEN** the project list has `mission-control` and `payments`, and each has runs
- **THEN** the table shows the runs of both projects, each with its project name

#### Scenario: Unavailable project
- **WHEN** the runs of `payments` are unavailable
- **THEN** Home shows the runs of the other projects and a note that names `payments` and the reason

### Requirement: Refresh of Home
WHEN Home becomes visible, the UI SHALL ask the server for the runs. WHILE Home stays visible, the UI SHALL ask again each 30 seconds, and SHALL show the time of the last reply and the time of the last update of the base reference.

#### Scenario: Open Home
- **WHEN** a user selects Home in the strip
- **THEN** the UI asks for the runs of each project and shows the time of the reply

#### Scenario: Hidden Home
- **WHEN** a user selects Delivery and 60 seconds pass
- **THEN** the UI does not ask for the runs for Home

### Requirement: Four numbers
The Today view SHALL show four numbers: `Action items`, `Runs in flight` for the runs that have a branch, `Off plan` for the runs with that health, and `Open pull requests` for the open pull requests of each project. WHERE the pull request state is `Unknown`, the UI SHALL show `—` for `Open pull requests`.

#### Scenario: Off plan count
- **WHEN** two runs have the health `Off plan`
- **THEN** the number `Off plan` is 2 and its card shows the alert color

#### Scenario: No gh
- **WHEN** the reply has the pull request state `Unknown`
- **THEN** `Open pull requests` shows `—` and a note that `gh` is not available

### Requirement: Work in flight table
The Today view SHALL show a table `Work in flight` with one row for each run: the run name and its branch, where it is with its ticked and all tasks, its size against the budget, its idle time and its health. The UI SHALL show the rows of all projects in the order of runs of the contracts.

#### Scenario: Order of rows
- **WHEN** one run is `On plan` and one run is `Off plan`
- **THEN** the `Off plan` row is first

#### Scenario: Size against the budget
- **WHEN** a run has 2,400 requirement lines and 3 commits after its last delivery commit
- **THEN** its row shows both numbers and a bar that is full and has the alert color

#### Scenario: Health has text
- **WHEN** a row shows a health
- **THEN** the row shows the health as text next to its color

### Requirement: Action items panel
The Today view SHALL show the panel `Action items` with one item for each open pull request of a project that is not a draft, each run with the health `Stuck`, and each run with the health `Off plan`. Each item SHALL have one control: `Open` for a pull request, which opens the pull request on its host, and `Show` for a run, which opens Delivery on that run.

#### Scenario: Pull request to review
- **WHEN** the open pull request #121 is not a draft
- **THEN** the panel has a review item for #121 with the control `Open`

#### Scenario: Pull request of a branch that is not fetched
- **WHEN** the open pull request #130 is not a draft and no run has its branch
- **THEN** the panel has a review item for #130

#### Scenario: Stuck change
- **WHEN** the run `add-factory-situation-ledger` has the health `Stuck`
- **THEN** the panel has an item that says it is done and not archived, with the control `Show`

### Requirement: Recent panel
The Today view SHALL show the panel `Recent` with the 10 newest events of the pull requests that merged in the last 24 hours and the last commits of the runs, newest first, each with its time.

#### Scenario: Merge and commit
- **WHEN** #112 merged at 10:16 and the branch `campaign/extensions-wave-a` got a commit at 11:58
- **THEN** the commit is above the merge in `Recent`

### Requirement: Home list column
WHILE Home is selected, the list column SHALL show the view `Today` and each persona view that has no view yet as an item that cannot be selected, with the text `No view yet`.

#### Scenario: Persona view
- **WHEN** a user looks at the list column of Home
- **THEN** `Today` is selected, and `Reviewer` shows `No view yet` and cannot be selected
