# app/home Specification

## Purpose

Give the person one place that shows the work that needs them and the health of the runs in flight, over each project in the list. Home is the first item of the left strip. It opens Setup on first use and Today on return.

```text
Home   Today   My reviews (3)   Setup   [Entire suite] | Tracked activity | Your setup
       Engineer                                       | Scope and age    | Project
       What should I work on, and what can I reuse?    | Projects         | Progress
       Action items                                   | Discovery        | Resume setup
         Selected work and resources                  |                  |
       Work in flight, Parked and Recent              |                  |
```

## Requirements

### Requirement: Home opens on Today

WHEN a person opens Home without a deliberate destination, the UI SHALL open Setup automatically on first use and show Today with the saved persona question on return.

#### Scenario: First page

- **WHEN** a returning user opens Mission Control with no route
- **THEN** Home shows Today, My reviews and Setup, the current persona and the question, with setup available even without a project

#### Scenario: Setup stays within reach

- **WHEN** a returning user opens Home after each setup step has an answer or was skipped
- **THEN** Your setup offers Resume setup until required work is complete and Manage setup afterwards, even with optional steps open
- **AND** each button stays complete from 320 px to 1440 px, and goes to the next line when the line has no room for it

#### Scenario: Action items without a sentence about the persona

- **WHEN** Today shows action items that do not come from a source of assigned work
- **THEN** the list has its title and its number, and no sentence that describes the persona
- **AND** the list of an engineer with a source of assigned work still says `Assigned to you`

#### Scenario: First use

- **WHEN** a person starts with an empty instance
- **THEN** the checklist opens with the known repository context, and Finish later allows work without another automatic interruption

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
The Today view SHALL count `Action items` beside the list heading and show active branch runs (`Runs in flight`), active runs `Off plan` and all `Open pull requests` in one compact health strip above the list. The UI SHALL exclude parked runs from action and run counts and show `—` for unknown pull request counts.

#### Scenario: Off plan count
- **WHEN** two runs have the health `Off plan`
- **THEN** the number `Off plan` is 2 and its value uses the alert color

#### Scenario: No gh
- **WHEN** the reply has the pull request state `Unknown`
- **THEN** `Open pull requests` shows `—` and a note below the actions gives the project and the reason reported by `gh` or its caller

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
The Today view SHALL list pending personal work from configured `[work]` sources, active `Stuck` or `Off plan` runs and one item per open trigger request on an active run. WHERE no sources are configured, the UI SHALL include non-draft open pull requests. The UI SHALL offer one primary destination for the selected item where available. The UI SHALL offer `Review`, a run link and permitted decisions for a selected trigger request.

#### Scenario: Pull request to review
- **WHEN** zero personal work sources are configured and the tracked open pull request #121 is not a draft
- **THEN** the panel has a review item for #121 and selecting it shows the control `Open` opening it on its host

#### Scenario: Pull request of a branch that is not fetched
- **WHEN** zero personal work sources are configured and the user requests repository activity and the open pull request #130 is not a draft and no run has its branch
- **THEN** the panel has a review item for #130 and selecting it shows the control `Open`

#### Scenario: Stuck change
- **WHEN** the run `add-factory-situation-ledger` has the health `Stuck`
- **THEN** selecting that item explains that it is done and not archived and shows the control `Show` opening `Delivery` on that run

#### Scenario: Connected GitHub and Jira fixture queue with explicit deduplication
- **WHEN** `[work]` enables `github_assignments = true` and a `jira_fixture`, and a GitHub PR (`activity = "pull-request-review"`, `revision = <sha>`) matches a Jira item carrying an explicit link to that PR with the same `activity` and `revision` alongside a distinct Jira task
- **THEN** the panel counts the linked pair once while preserving both source links, shows the distinct Jira task separately, never falls back to unconfigured repository PRs, and offers one primary destination for the selected item

#### Scenario: Waiting for an owner
- **WHEN** the owner selects a pending approval in Today on an active run
- **THEN** the panel offers review, approve and reject for that request and counts it once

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

WHILE Home is selected, the UI SHALL show Today, My reviews with the pending count and Setup in one keyboard accessible tab row without a duplicate list column.

#### Scenario: Persona view

- **WHEN** a user opens Home and uses the arrow keys on the tabs
- **THEN** focus follows the selected tab, and Account still offers all seven personas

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
WHILE Home is visible on `Today` or `My reviews`, the UI SHALL offer a keyboard-accessible picker in Account and the Command Palette for `Product owner`, `Director of Engineering`, `Director of Product`, `Architect`, `Engineering Lead`, `Team Lead`, and `Engineer` with distinct questions and priorities. WHEN the persona changes, the UI SHALL preserve the selected work item, selected review and revision, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** a user selects a work item in `Today` and switches persona from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new persona reorders items, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`

#### Scenario: Change perspective from Account
- **WHEN** the user opens Account and selects Architect with the keyboard
- **THEN** the Home persona changes to Architect and the active profile stays the same

#### Scenario: Saved leadership choices
- **WHEN** a user saves Team Lead or Director of Product in setup and returns to Today
- **THEN** Team Lead prioritizes blockers and assignments and Director of Product prioritizes work linked to products and delivery risk

#### Scenario: Existing director
- **WHEN** setup loads the saved key `engineering-director`
- **THEN** the picker shows Director of Engineering with the same priority order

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

### Requirement: Today project scope
WHEN a user selects a project, the UI SHALL scope all Today facts and controls, My reviews, pending counts and notices to that project. WHEN the user selects Entire suite or the project leaves, the UI SHALL show all listed projects. WHILE a comparison, draft or response is active, the UI SHALL prevent scope changes that could transfer a response. The UI SHALL keep repository discovery local to Today.

#### Scenario: Inspect one project
- **WHEN** the user selects payments, opens its repository activity and returns to tracked activity
- **THEN** only tracked payments activity contributes to Today and My reviews counts only requests from payments

#### Scenario: Leave discovery for My reviews
- **WHEN** a user opens My reviews during discovery and changes project
- **THEN** Today shows the new tracked project and ignores the old discovery reply

#### Scenario: Keep review context
- **WHEN** a user starts a review note, visits Today and returns to My reviews
- **THEN** the scope stays fixed and the note remains with its original request

#### Scenario: A request disappears
- **WHEN** a refresh removes the selected request or its project while a draft or response is active
- **THEN** the comparison closes, the controls unlock, focus returns to the visible reviews tab and neither its draft nor feedback from a late reply appears on another request with the same ID

### Requirement: Focused action
WHILE Today has actions, the UI SHALL show one selected row with its source, identifier, status, title and component or project, and SHALL show its details directly below the selected row before the next action. WHEN no selected action is available, the UI SHALL select the first available row.

#### Scenario: Select another row
- **WHEN** the user selects a second action with Enter and changes persona
- **THEN** the second action stays selected and the details and primary action still belong to it

### Requirement: Focused resources
WHERE a work item supplies links, the UI SHALL show the linked product, capability and component in this order, followed by documents, with direct navigation and a return to the same row. WHERE policy information is available, the UI SHALL show the effective and proposed minima.

#### Scenario: Follow a capability
- **WHEN** the user opens the capability of NW-42 and selects Back
- **THEN** Today restores keyboard focus to NW-42

#### Scenario: Narrow screen
- **WHEN** the user selects an action at a width of 390 pixels
- **THEN** the details appear directly below that action without horizontal page scrolling and the user can reach the primary action with the keyboard

#### Scenario: No actions
- **WHEN** the scope has no action items
- **THEN** Today shows an empty message without stale details and keeps activity controls available

### Requirement: Home action context
WHEN the user activates Runs in flight, the UI SHALL move focus to Work in flight. WHERE work reports identify ready or blocked items or open findings, the UI SHALL convey these states in text and use distinct semantic colors for ready work and warnings. WHERE a perspective has a relevant linked destination, the UI SHALL offer a contextual action and keep source links available.

#### Scenario: Inspect a component
- **WHEN** an architect selects a hosted item linked to a component
- **THEN** the primary action opens the component in Products and the user can still visit the host

#### Scenario: Only explicit evidence counts
- **WHEN** one open finding and one resolved finding arrive with a task titled "not blocked"
- **THEN** the summary reports one open finding and makes no claim of a blocker

#### Scenario: Reach the run list
- **WHEN** the user presses Enter on Runs in flight
- **THEN** Work in flight receives focus and scrolls into view

### Requirement: Trigger results in Today
WHEN an active run has a trigger result, the UI SHALL show its latest verdict or notice with the run and list open approvals, questions, scope decisions, overdue work, missing artifacts and failures needing intervention as action items. The UI SHALL remove resolved requests from the count and keep their history accessible in Delivery.

#### Scenario: Continue
- **WHEN** the delivery manager returns continue
- **THEN** Today shows the verdict without another action item

#### Scenario: Answer in a terminal
- **WHEN** an owner answers a question in the CLI and Today refreshes
- **THEN** the question leaves the pending count and the run history shows the answer

#### Scenario: Parked question
- **WHEN** a run with a pending question becomes parked
- **THEN** Today excludes the question from both the panel and count and authorized users can still open its history in Delivery

### Requirement: First use and return

WHEN a new user opens Home for the first time, the UI SHALL open optional setup with a persona preview and retain known repository context.

#### Scenario: Deliberate route

- **WHEN** a user opens a deliberate project or workspace link
- **THEN** the destination stays active without an automatic checklist

#### Scenario: Existing installation

- **WHEN** a user has previous setup data or prior project activity
- **THEN** Home keeps saved choices and offers relevant remaining steps without interrupting the user

#### Scenario: Finish later

- **WHEN** a user skips a step or finishes later and restarts
- **THEN** setup stays closed and the terminal and Home resume from the saved progress

#### Scenario: Other repository

- **WHEN** a user visits a different repository
- **THEN** guidance reuses the personal choices and offers links for that repository

### Requirement: Review directory relationships

WHEN a user edits an Individual or a Team, the system SHALL support selecting existing records, explicit creation, distinct identifiers for equal names, review of membership changes from either end and separate direct ownership.

#### Scenario: Membership changes

- **WHEN** an Individual leaves one of two Teams after review
- **THEN** both views show the remaining membership and preserve direct ownership, group relationships and permissions

#### Scenario: Missing team

- **WHEN** the user searches for an unknown team name
- **THEN** no Team exists until the user explicitly creates it

### Requirement: Personal feedback checks

The UI SHALL surface only the current person’s accessible pending feedback decisions and return checks on Today.

#### Scenario: A delivered outcome needs a check

- **WHEN** a delivered outcome needs a check
- **THEN** the person can return to the journey and record success or a linked follow-up. Waiting work and another person’s checks do not appear as personal actions.

### Requirement: Separate Home panels

WHILE Home is open, the UI SHALL place Your setup with context, progress and a Resume setup or Manage setup action in the secondary sidebar and Tracked activity with scope, freshness, project setup and discovery in the companion sidebar. The UI SHALL keep independent controls, saved layout choices and native panel behavior.

#### Scenario: Today stays about work

- **WHEN** a person hides one panel
- **THEN** the other stays available and the canvas retains actions, selected work, runs and recent items without either summary

#### Scenario: Both sidebars are hidden

- **WHEN** a person changes scope beside the Home tabs with both sidebars hidden
- **THEN** the activity panel reflects the same scope when reopened and Setup retains the intended Project

#### Scenario: Space is limited

- **WHEN** a person uses a narrow or scaled window or leaves Zen or Reading
- **THEN** each applicable panel is reachable by keyboard and can close with focus returned, without losing the saved layout or mixing discovery with tracked activity

### Requirement: Setup in context

WHEN a person selects Setup or resumes from a project or repository, the UI SHALL use the same checklist for that context, hide the duplicate summary and preserve drafts and the prior work selection on return.

#### Scenario: Return to a review

- **WHEN** a person opens Setup from My reviews and goes back
- **THEN** the selected review, revision and draft remain available

#### Scenario: Repository choices

- **WHEN** a person opens setup for a project or starts New repository
- **THEN** the intended checkout, guided setup, existing repository, starter, demo, optional steps, Assist, permissions, preview, cancel and back remain available where applicable
