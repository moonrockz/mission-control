# Spec Delta

## MODIFIED Requirements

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

### Requirement: Recent panel
The Today view SHALL show the panel `Recent` with the 10 newest events in the selected scope from the pull requests that merged in the last 24 hours and the last commits of the runs, newest first, each with its time.

#### Scenario: Merge and commit
- **WHEN** both events are in scope and #112 merged at 10:16 and the branch `campaign/extensions-wave-a` got a commit at 11:58
- **THEN** the commit is above the merge in `Recent`

## ADDED Requirements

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
