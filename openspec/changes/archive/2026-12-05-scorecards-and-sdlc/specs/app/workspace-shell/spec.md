# app/workspace-shell Delta Specification

## ADDED Requirements

### Requirement: Live status bar without Mockup chip
The UI SHALL render the bottom status bar with live connection state, instance badge (when non-stable), surface label, and server version without displaying a `Mockup` chip.

#### Scenario: Status bar omits Mockup chip
- **WHEN** a user opens Mission Control in a browser
- **THEN** the status bar shows connection status, surface label, and version, and does not show a `Mockup` chip
