# Spec Delta

## MODIFIED Requirements

### Requirement: Home list column
WHILE Home is selected, the list column SHALL show `Today` and `My reviews` (with the count of pending review requests when greater than zero) as selectable views, and SHALL NOT show disabled placeholders for `Owner` or `Reviewer`.

#### Scenario: Persona view
- **WHEN** a user looks at the list column of Home
- **THEN** `Today` and `My reviews` are selectable views, and neither `Owner` nor `Reviewer (No view yet)` appears

### Requirement: Home persona perspectives preserving work context
WHILE Home is visible on `Today` or `My reviews`, the UI SHALL provide selectable perspectives for `Product owner`, `Engineering director`, `Architect`, `Engineering lead`, and `Engineer` with each perspective's starting question and relevant emphasis. WHEN a user switches perspective, the UI SHALL preserve the selected work item, selected review and revision, linked resource focus, and actor permissions.

#### Scenario: Switch perspective while keeping selected work and permissions
- **WHEN** a user selects a work item in `Today` and switches perspective from `Engineer` to `Architect`
- **THEN** the header updates to `Are our implementations consistent with our architecture?`, the same work item stays selected in focus even if the new perspective reorders items, and actor permissions remain unchanged

#### Scenario: Open a PRD or ADR before a delivery run exists
- **WHEN** a selected work item or product links a PRD, ADR, or charter resource in a workspace with zero delivery runs
- **THEN** activating the linked document opens that resource directly in `Knowledge` with Back navigation returning to `Today`

## ADDED Requirements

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
