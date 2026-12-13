## MODIFIED Requirements

### Requirement: Agent actions in the command palette
The palette SHALL include `Enlist Agent` and idempotent `Open Agent Sessions` when a project is open, SHALL focus Sessions for `Open Agent Sessions` in the Agents view or open and focus the drawer elsewhere, SHALL disable both actions while disconnected from the server, and SHALL dispatch the same pure `ActionChosen` messages as the shell controls.

#### Scenario: Opening Agent Sessions from the command palette is idempotent
- **WHEN** a project is open and connected outside the Agents view and a user invokes `Open Agent Sessions` from the command palette when the drawer is closed, and again when the drawer is already open
- **THEN** the palette closes and the Agent Sessions drawer is open and focused in both cases

#### Scenario: Enlist Agent is disabled while disconnected
- **WHEN** the UI shows `Reconnecting…` and a user opens the palette
- **THEN** `Enlist Agent` and `Open Agent Sessions` are disabled

#### Scenario: The Agents view already shows a conversation
- **WHEN** the user invokes `Open Agent Sessions` twice in Agents
- **THEN** focus stays in Sessions, opening the list sheet if needed, and the conversation stays selected without a drawer

#### Scenario: Enlist from the Agents view
- **WHEN** the user invokes `Enlist Agent` in Agents
- **THEN** the main area focuses the new session composer for that workspace without using a target from a hidden perspective
