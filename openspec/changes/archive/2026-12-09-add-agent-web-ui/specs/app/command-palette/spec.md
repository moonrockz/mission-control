# Spec Delta

## ADDED Requirements

### Requirement: Agent actions in the command palette
The palette SHALL include `Enlist Agent` and idempotent `Open Agent Sessions` when a project is open, SHALL keep the drawer open (focusing it) if `Open Agent Sessions` is invoked while the drawer is already open, SHALL disable both actions while disconnected from the server, and SHALL dispatch the same pure `ActionChosen` messages as the shell controls.

#### Scenario: Opening Agent Sessions from the command palette is idempotent
- **WHEN** a project is open and connected and a user invokes `Open Agent Sessions` from the command palette when the drawer is closed, and again when the drawer is already open
- **THEN** the palette closes and the Agent Sessions drawer is open and focused in both cases

#### Scenario: Enlist Agent is disabled while disconnected
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette
- **THEN** `Enlist Agent` and `Open Agent Sessions` are disabled
