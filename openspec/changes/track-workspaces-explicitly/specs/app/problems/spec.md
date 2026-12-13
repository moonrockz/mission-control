# Spec Delta

## MODIFIED Requirements

### Requirement: Load and refresh of the problem list
WHEN the Problems tab becomes visible for a workspace without current results, the UI SHALL request its problem list once. WHILE the `Problems` tab is in view, the page is visible and the UI is connected, the UI SHALL invoke the command each 30 seconds. WHILE the drawer is closed or shows a different tab, the UI SHALL make no timed call. WHEN a user activates `Refresh` in the tab, the UI SHALL invoke the command.

#### Scenario: Workspace opens
- **WHEN** a user opens the workspace `main` with the drawer closed
- **THEN** the UI makes no problem list request and the status bar shows no count until results exist

#### Scenario: Timer only with the tab in view
- **WHEN** the drawer shows `Events` for two minutes
- **THEN** the UI invokes `list_workspace_problems` zero times in that period

#### Scenario: Closed drawer
- **WHEN** the drawer is closed for two minutes, and the UI does not reload the analysis of the workspace
- **THEN** the UI invokes `list_workspace_problems` zero times in that period, and the counts of the status bar do not change

#### Scenario: Open the tab and refresh
- **WHEN** the user opens Problems with no current list and the first request still runs after 30 seconds
- **THEN** one request is pending, the timer skips that tick and the status bar shows the counts after success

#### Scenario: Explicit retry
- **WHEN** a user activates Refresh after a failure
- **THEN** the UI retries for the active workspace and keeps the previous counts marked stale until the reply arrives
