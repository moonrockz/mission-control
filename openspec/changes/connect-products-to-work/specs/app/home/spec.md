# Spec Delta

## MODIFIED Requirements

### Requirement: Action items panel
The Today view SHALL show the panel `Action items` with the person's pending assignments from enabled work sources (GitHub assignments and configured Jira fixtures), plus each active run with health `Stuck` or `Off plan`. WHERE no personal work source is configured, the panel SHALL retain each open pull request that is not a draft. The panel SHALL give one primary action for each item and SHALL deduplicate identical requests only on an explicit link with matching activity and revision.

#### Scenario: Pull request to review
- **WHEN** no personal work source is configured and the tracked open pull request #121 is not a draft
- **THEN** the panel has a review item for #121 with the control `Open`

#### Scenario: Pull request of a branch that is not fetched
- **WHEN** no personal work source is configured and the user requests repository activity and the open pull request #130 is not a draft and no run has its branch
- **THEN** the panel has a review item for #130

#### Scenario: Stuck change
- **WHEN** the run `add-factory-situation-ledger` has the health `Stuck`
- **THEN** the panel has an item that says it is done and not archived, with the control `Show`

#### Scenario: Connected GitHub and Jira fixture queue with deduplication
- **WHEN** GitHub assignments and a Jira fixture are configured and two entries share an explicit link for the same activity and revision alongside a distinct Jira task
- **THEN** the panel counts the linked pair once while preserving both source links, shows the distinct Jira task separately, and offers one primary action per item

## ADDED Requirements

### Requirement: Connected work sources contract and outage safety
WHEN a client invokes `list_workspace_work` for a workspace, the server SHALL query configured work sources through an open-closed `WorkSource` contract (supporting GitHub assignments via `gh` and a workspace-confined Jira JSON fixture), SHALL filter items to the authorized actor without widening permissions during outages, and SHALL report each unavailable source with its reason and last successful refresh time while still returning available sources.

#### Scenario: Jira fixture loads while GitHub is unavailable
- **WHEN** a workspace configures a valid Jira fixture and `gh` is unavailable or unauthenticated
- **THEN** `list_workspace_work` returns the Jira fixture items, marks GitHub `Unavailable` with its reason, preserves read-only actor permissions, and does not fabricate an empty GitHub queue

#### Scenario: Out-of-order work refresh reply is discarded
- **WHEN** a newer `list_workspace_work` request is issued for the same workspace before an earlier slower reply arrives
- **THEN** the UI discards the stale reply using its monotonic work request sequence and keeps the newer work items and source statuses intact

#### Scenario: Jira fixture path escaping workspace is refused
- **WHEN** a workspace configures a Jira fixture path that traverses or symlinks outside the workspace root
- **THEN** the server refuses that fixture source with a containment reason and reads no file outside the workspace

### Requirement: Home persona perspectives preserving work context
WHILE Home is visible on `Today`, the UI SHALL provide selectable perspectives for `Product owner`, `Engineering director`, `Architect`, `Engineering lead`, and `Engineer` with each perspective's starting question and relevant emphasis, while keeping `Today` as the initial view and `Reviewer` (`My reviews`) marked `No view yet` until Wave 6. Switching perspective SHALL preserve the selected work item, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** an engineer selects a work item in `Today` and switches perspective from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new ordering or filter changes its position, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`
