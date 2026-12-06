## ADDED Requirements

### Requirement: Diagnostics toggle in the palette
The palette SHALL include `Open Diagnostics` when the Diagnostics Monitor panel is closed and `Close Diagnostics` when the panel is open, also while the UI is disconnected so users can inspect connection diagnostics.

#### Scenario: Toggle Diagnostics from the command palette
- **WHEN** a user opens the command palette, types `diagnostics`, and presses Enter
- **THEN** the palette closes and the Diagnostics Monitor panel opens
