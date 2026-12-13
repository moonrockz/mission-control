# Spec Delta

## MODIFIED Requirements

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

### Requirement: Home list column
WHILE Home is selected, the list column SHALL show `Today` as the active view and `Reviewer` as a disabled item with the text `No view yet` until Wave 6 delivers `My reviews`.

#### Scenario: Persona view
- **WHEN** a user looks at the list column of Home
- **THEN** `Today` is selected, `Owner` is no longer shown as a placeholder, and `Reviewer` shows `No view yet` and cannot be selected

## ADDED Requirements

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
WHILE Home is visible on `Today`, the UI SHALL provide selectable perspectives for `Product owner`, `Engineering director`, `Architect`, `Engineering lead`, and `Engineer` with each perspective's starting question and relevant emphasis. WHEN a user switches perspective, the UI SHALL preserve the selected work item, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** a user selects a work item in `Today` and switches perspective from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new perspective reorders items, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`
