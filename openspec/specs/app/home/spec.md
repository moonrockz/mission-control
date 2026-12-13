# app/home Specification

## Purpose

Give the person one place that shows the work that needs them and the health of the runs in flight, over each project in the list. Home is the first item of the left strip, and it opens on the Today view.

```text
+----+--------------+-------------------------------------------------+
| H  | Home         | Home / Today    as of 12:10 · base fetched 3 h  |
| P  |  Today       | [Action items 3] [Runs 6] [Off plan 2] [PRs 2]  |
| I  |  Owner (no   | Work in flight                 | Action items   |
| D  |   view yet)  |  run | tasks | size | idle | hlth | Recent         |
| -- |              |                                |                |
| K  |              |                                |                |
+----+--------------+-------------------------------------------------+
```

## Requirements

### Requirement: Home opens on Today
WHEN the page opens with no route or with the route `#/home`, the UI SHALL select the Home item of the strip and SHALL show the Today view.

#### Scenario: First page
- **WHEN** a user opens Mission Control with no route
- **THEN** the strip marks Home and the main area shows `Home / Today`

### Requirement: Runs of each project
WHILE Home is visible, the UI SHALL show tracked activity for each available project by default, and SHALL name the project of each run WHERE the list has more than one project.

#### Scenario: Two projects
- **WHEN** the project list has `mission-control` and `payments`, and each has tracked runs
- **THEN** the table shows the runs of both projects, each with its project name

#### Scenario: Unavailable project
- **WHEN** the runs of `payments` are unavailable
- **THEN** Home shows the runs of the other projects and a note that names `payments` and the reason

### Requirement: Refresh of Home
WHEN Home becomes visible, the UI SHALL request tracked activity for projects with registrations. WHILE the tracked view stays visible and connected, the UI SHALL ask again each 30 seconds, and SHALL show the time of the last reply and the time of the last update of the base reference.

#### Scenario: Open Home
- **WHEN** a user selects Home in the strip
- **THEN** the UI asks for the runs of each registered project and shows the time of the reply

#### Scenario: Hidden Home
- **WHEN** a user selects Delivery and 60 seconds pass
- **THEN** the UI does not ask for the runs for Home

### Requirement: Four numbers
The Today view SHALL show four numbers: `Action items` for the items of the panel `Action items`, `Runs in flight` for the active runs that have a branch, `Off plan` for the active runs with that health, and `Open pull requests` for all open pull requests in the selected scope. The UI SHALL NOT count a parked run in `Action items`, `Runs in flight` or `Off plan`. WHERE the pull request state is `Unknown`, the UI SHALL show `—` for `Open pull requests`.

#### Scenario: Off plan count
- **WHEN** two runs have the health `Off plan`
- **THEN** the number `Off plan` is 2 and its card shows the alert color

#### Scenario: No gh
- **WHEN** the reply has the pull request state `Unknown`
- **THEN** `Open pull requests` shows `—` and a note that `gh` is not available

#### Scenario: Parked runs do not count
- **WHEN** a project has 3 active runs with a branch and 20 parked runs
- **THEN** `Runs in flight` is 3

### Requirement: Work in flight table
The Today view SHALL show a table `Work in flight` with one row for each active run: the run name and its branch, its ticked and all tasks in the column `Tasks`, its size against the budget, its idle time and its health. The UI SHALL show the rows of all projects in the order of runs of the contracts. WHERE a project has parked runs, the table SHALL end with the folder of parked runs (requirement "Folder of parked runs").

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
The Today view SHALL show the panel `Action items` with one item for each open pull request in the selected scope that is not a draft, each active run with the health `Stuck`, and each active run with the health `Off plan`. Each item SHALL have one control: `Open` for a pull request, which opens the pull request on its host, and `Show` for a run, which opens Delivery on that run.

#### Scenario: Pull request to review
- **WHEN** the tracked open pull request #121 is not a draft
- **THEN** the panel has a review item for #121 with the control `Open`

#### Scenario: Pull request of a branch that is not fetched
- **WHEN** the user requests repository activity and the open pull request #130 is not a draft and no run has its branch
- **THEN** the panel has a review item for #130

#### Scenario: Stuck change
- **WHEN** the run `add-factory-situation-ledger` has the health `Stuck`
- **THEN** the panel has an item that says it is done and not archived, with the control `Show`

### Requirement: Folder of parked runs
WHERE the runs of the projects have parked runs, the UI SHALL show one folder row with the label `Parked (N)`, where N is the number of parked runs, after the active runs in the table `Work in flight` and in the list column of `Delivery`. The folder SHALL be a disclosure button with `aria-expanded`, and a click, `Enter` or `Space` on it SHALL open a closed folder and close an open folder.

#### Scenario: Closed by default
- **WHEN** a user opens Home for the first time and the runs have 24 parked runs
- **THEN** the table ends with the closed folder `Parked (24)`, with `aria-expanded="false"`, and shows no parked row

#### Scenario: No parked runs
- **WHEN** the runs have no parked run
- **THEN** the UI shows no folder

### Requirement: Rows of parked runs
WHILE the folder of parked runs is open, the UI SHALL show one row for each parked run with its branch or change, its reason (`merged #N` or `idle`) and the age of its last commit. WHILE the folder is closed, the UI SHALL NOT render the rows of the parked runs.

#### Scenario: Open the folder
- **WHEN** a user presses `Enter` on the closed folder
- **THEN** the folder has `aria-expanded="true"` and shows one row for each parked run, with `merged #96` for a branch whose pull request #96 merged

### Requirement: Kept choice of the folder
The UI SHALL show the folder of parked runs closed WHEN the browser has no kept choice, and the browser SHALL keep the choice open or closed for the next page.

#### Scenario: Kept choice
- **WHEN** a user opens the folder and loads the page again
- **THEN** the folder is open

### Requirement: Recent panel
The Today view SHALL show the panel `Recent` with the 10 newest events in the selected scope from the pull requests that merged in the last 24 hours and the last commits of the runs, newest first, each with its time.

#### Scenario: Merge and commit
- **WHEN** both events are in scope and #112 merged at 10:16 and the branch `campaign/extensions-wave-a` got a commit at 11:58
- **THEN** the commit is above the merge in `Recent`

### Requirement: Home list column
WHILE Home is selected, the list column SHALL show the view `Today` and each persona view that has no view yet as an item that cannot be selected, with the text `No view yet`.

#### Scenario: Persona view
- **WHEN** a user looks at the list column of Home
- **THEN** `Today` is selected, and `Reviewer` shows `No view yet` and cannot be selected

### Requirement: Discover repository activity
WHEN a user selects Discover repository activity for a Git project, the UI SHALL show a labelled repository-wide result for that project on request only, keep it separate from tracked data and offer a return to tracked activity. WHEN the user leaves discovery or reloads the page, the UI SHALL return to tracked scope without changing membership.

#### Scenario: Nothing tracked
- **WHEN** a Git project has no registrations
- **THEN** Home offers Add workspace and Discover repository activity without a runs request for that project

#### Scenario: No discovery polling
- **WHEN** the user opens discovery, waits 60 seconds and returns to tracked activity
- **THEN** the UI requests repository activity once and the tracked counts and tables exclude unregistered branches

#### Scenario: Late reply
- **WHEN** discovery finishes after the user returns to tracked activity
- **THEN** the table, parked folder, counts, action items and recent activity continue to use only tracked data
