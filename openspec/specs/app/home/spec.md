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
The Today view SHALL show `Action items` with pending work items when one or more personal work sources are configured in `[work]` of `mission-control.toml`, plus each active run with health `Stuck` or `Off plan`. WHERE zero personal work sources are configured, the panel SHALL retain non-draft open pull requests. Each item SHALL have one primary control: `Open` for a pull request or external item on its host, `Show` for a run to open `Delivery`, or its workspace navigation control.

#### Scenario: Pull request to review
- **WHEN** zero personal work sources are configured and the tracked open pull request #121 is not a draft
- **THEN** the panel has a review item for #121 with the control `Open` opening it on its host

#### Scenario: Pull request of a branch that is not fetched
- **WHEN** zero personal work sources are configured and the user requests repository activity and the open pull request #130 is not a draft and no run has its branch
- **THEN** the panel has a review item for #130 with the control `Open`

#### Scenario: Stuck change
- **WHEN** the run `add-factory-situation-ledger` has the health `Stuck`
- **THEN** the panel has an item that says it is done and not archived, with the control `Show` opening `Delivery` on that run

#### Scenario: Connected GitHub and Jira fixture queue with explicit deduplication
- **WHEN** `[work]` enables `github_assignments = true` and a `jira_fixture`, and a GitHub PR (`activity = "pull-request-review"`, `revision = <sha>`) matches a Jira item carrying an explicit link to that PR with the same `activity` and `revision` alongside a distinct Jira task
- **THEN** the panel counts the linked pair once while preserving both source links, shows the distinct Jira task separately, never falls back to unconfigured repository PRs, and offers one primary control per item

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
WHILE Home is selected, the list column SHALL show `Today` and `My reviews` (with the count of pending review requests when greater than zero) as selectable views, and SHALL NOT show disabled placeholders for `Owner` or `Reviewer`.

#### Scenario: Persona view
- **WHEN** a user looks at the list column of Home
- **THEN** `Today` and `My reviews` are selectable views, and neither `Owner` nor `Reviewer (No view yet)` appears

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

### Requirement: Connected work sources contract and outage safety
WHEN a client invokes `list_workspace_work`, the server SHALL read `[work]` from layered `mission-control.toml` / `mission-control.local.toml` (not `workflow.toml`), SHALL query enabled sources through an open-closed `WorkSource` trait, SHALL deduplicate equal `(source_kind, external_id)` and explicit cross-source links with matching non-empty `activity` and `revision`, and SHALL report outages without widening actor permissions.

#### Scenario: Jira fixture loads read-only while GitHub is unavailable
- **WHEN** `[work]` enables `github_assignments = true` and a valid `jira_fixture` with no `[work] actor` and `gh` is unavailable
- **THEN** `list_workspace_work` marks GitHub `Unavailable`, reports `WorkActorSummary::ReadOnly`, returns only fixture items visible to an unverified actor without enabling privileged actions, and does not fabricate an empty GitHub queue

#### Scenario: Configured actor filters Jira fixture when GitHub is absent
- **WHEN** `[work]` sets `jira_fixture` and `actor = "ada"` with `github_assignments = false`
- **THEN** `list_workspace_work` returns only fixture items matching `ada` and leaves `save_workspace_workflow` unable to overwrite `[work]`

#### Scenario: GitHub issue without revision never cross-source merges
- **WHEN** a GitHub issue (`activity = "issue-assignment"`, `revision = None`) and a Jira fixture item link each other
- **THEN** both items remain distinct because cross-source deduplication requires both `activity` and `revision` to be present and equal

#### Scenario: Per-project work epoch protects five concurrent projects
- **WHEN** Home queries `list_workspace_work` across five projects and an earlier reply for project 1 arrives after a newer reply for project 1 while project 5 is still in flight
- **THEN** Home discards only the stale reply for project 1 and keeps the newer reply for project 1 and the valid reply for project 5

#### Scenario: Jira fixture path escaping workspace is refused
- **WHEN** `[work] jira_fixture` traverses with `..` or symlinks outside the workspace root
- **THEN** the server marks the Jira fixture source `Unavailable` with a containment reason and reads no file outside the workspace

### Requirement: Home persona perspectives preserving work context
WHILE Home is visible on `Today` or `My reviews`, the UI SHALL provide selectable perspectives for `Product owner`, `Engineering director`, `Architect`, `Engineering lead`, and `Engineer` with each perspective's starting question and relevant emphasis. WHEN a user switches perspective, the UI SHALL preserve the selected work item, selected review and revision, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** a user selects a work item in `Today` and switches perspective from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new perspective reorders items, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`

### Requirement: Reviews across workflows in My reviews
WHEN a user opens `Home / My reviews`, the UI SHALL load per-project review reports via `list_workspace_reviews` guarded by a per-project sequence epoch (preserving the last report across refresh failures without retry loops), SHALL list pending requests with artifact, revision, workflow trail, RACI role, assignment reason, details disclosure, progress effect, and distinct action (`Advise`, `Review`, `Decide`), and SHALL display `Informed` notices under `Recent` with zero pending actions.

#### Scenario: Product, engineering, architecture, and informational items stay distinct
- **WHEN** one person is `Consulted` on PRD-12 `v3`, `Responsible` on ENG-27 `v2`, `Accountable` on ADR-08 `v4`, and `Informed` on published ADR-05
- **THEN** `My reviews` lists PRD-12 (`Advise`), ENG-27 (`Review`), and ADR-08 (`Decide`) as pending requests, lists ADR-05 under `Recent` with `No response needed` and zero action buttons, and responding to one request leaves the remaining two pending

#### Scenario: Switching Home persona from My reviews preserves selected review and permissions
- **WHEN** a user selects ADR-08 `v4` in `My reviews` and switches the Home persona from `Engineer` to `Architect`
- **THEN** ADR-08 `v4` remains selected with unchanged actor authority and available decision controls

### Requirement: Approval comparison view and stale-revision recovery
WHEN a user opens a review's comparison and decision view, the UI SHALL show `< All reviews` return navigation, previous vs requested change summaries, linked capability and component cards, non-creditable prior-revision history, participation and independence status, and role-appropriate response actions. WHEN `submit_review_response` returns `StaleRevision`, the UI SHALL keep the draft note, refresh to the active revision, explain the mismatch, and require confirmation.

#### Scenario: Stale revision response recovers cleanly without losing draft text
- **WHEN** a user enters a decision note on ADR-08 `v3`, submits `Approve`, and the server returns `StaleRevision(expected="v4", received="v3")`
- **THEN** the UI displays a stale-revision notice naming `v3` and `v4`, updates the view to `v4`, keeps the user's draft note intact, and does not auto-submit on `v4`

#### Scenario: Keyboard and narrow-viewport accessibility in My reviews
- **WHEN** a user navigates between `Today` and `My reviews` using keyboard arrow keys and opens the approval view at a 390 px viewport width
- **THEN** roving focus moves cleanly across tabs and review controls, expandable assignment details toggle via keyboard, and the layout renders without horizontal overflow
