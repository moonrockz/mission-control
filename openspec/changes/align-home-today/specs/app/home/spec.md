## MODIFIED Requirements

### Requirement: Home opens on Today
WHEN the page opens with no route or with the route `#/home`, the UI SHALL select the Home item of the strip and SHALL show the Today view.

#### Scenario: First page
- **WHEN** a user opens Mission Control with no route
- **THEN** the strip marks Home and the main area shows Today and My reviews tabs, a Today breadcrumb with the current perspective, and its question as the main heading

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

### Requirement: Home persona perspectives preserving work context
WHILE Home is visible on `Today` or `My reviews`, the UI SHALL provide a keyboard-accessible perspective picker through the Account button and the Command Palette for `Product owner`, `Engineering director`, `Architect`, `Engineering lead`, and `Engineer` with each perspective's starting question and relevant emphasis. WHEN a user switches perspective, the UI SHALL preserve the selected work item, selected review and revision, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** a user selects a work item in `Today` and switches perspective from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new perspective reorders items, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`

#### Scenario: Change perspective from Account
- **WHEN** the user opens Account and selects Architect with the keyboard
- **THEN** the Home perspective changes to Architect and the active profile stays the same

### Requirement: Home list column
WHILE Home is selected, the UI SHALL provide Today and My reviews with its pending count in one tab row on the canvas and omit the duplicate list column, splitter and mobile sheet.

#### Scenario: Persona view
- **WHEN** a user opens Home and uses the arrow keys on the tabs
- **THEN** Today and My reviews switch with a single focus target per view, and Account still offers all five perspectives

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
WHILE Today has actions, the UI SHALL show one selected row with its source, identifier, status, title and component or project, and SHALL show its details beside the list above the activity sections. WHEN no selected action is available, the UI SHALL select the first available row.

#### Scenario: Select another row
- **WHEN** the user selects a second action with Enter and changes perspective
- **THEN** the second action stays selected and the details and primary action still belong to it

### Requirement: Focused resources
WHERE a work item supplies links, the UI SHALL show the linked product, capability and component in this order, followed by documents, with direct navigation and a return to the same row. WHERE policy information is available, the UI SHALL show the effective and proposed minima.

#### Scenario: Follow a capability
- **WHEN** the user opens the capability of NW-42 and selects Back
- **THEN** Today restores keyboard focus to NW-42

#### Scenario: Narrow screen
- **WHEN** the user selects an action at a width of 390 pixels
- **THEN** the details appear below the list without horizontal page scrolling and the user can reach the primary action with the keyboard

#### Scenario: No actions
- **WHEN** the scope has no action items
- **THEN** Today shows an empty message without stale details and keeps activity controls available

## ADDED Requirements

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
