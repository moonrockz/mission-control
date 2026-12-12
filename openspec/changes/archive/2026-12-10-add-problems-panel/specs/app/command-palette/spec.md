# Spec Delta

## ADDED Requirements

### Requirement: Problems actions in the palette
The palette SHALL include `View: Show Problems` when the `Problems` tab is not in view and `View: Hide Problems` when it is in view, also while the UI is disconnected. WHILE the problem list has a matching problem, the palette SHALL include `Navigation: Go to Next Problem` and `Navigation: Go to Previous Problem` with their shortcuts. WHILE a workspace is open and the UI is connected, the palette SHALL include `View: Refresh Problems`.

#### Scenario: Show Problems from the command palette
- **WHEN** the drawer is closed, and a user opens the command palette, types `problems`, selects `View: Show Problems` and presses Enter
- **THEN** the palette closes and the drawer opens with the `Problems` tab

#### Scenario: Next problem from the palette
- **WHEN** the problem list has three matching problems and the first one is selected, and a user runs `Navigation: Go to Next Problem`
- **THEN** the second problem is selected, and the entry showed the shortcut `F8`

#### Scenario: No matching problem
- **WHEN** the filters of the `Problems` tab hide each problem of the open workspace
- **THEN** the palette has no entry `Go to Next Problem` and no entry `Go to Previous Problem`

#### Scenario: Refresh needs a connection
- **WHEN** the UI is disconnected
- **THEN** the palette has no entry `Refresh Problems`, and has the entry `Show Problems`

## MODIFIED Requirements

### Requirement: Diagnostics toggle in the palette
The palette SHALL include `Open Diagnostics` when the bottom drawer is closed or shows the `Problems` tab, and `Close Diagnostics` when the drawer shows `Events` or `Activity`, also while the UI is disconnected so users can inspect connection diagnostics. WHEN a user runs `Open Diagnostics`, the UI SHALL show the diagnostics tab that the user selected last, or `Events` when the user selected none.

#### Scenario: Toggle Diagnostics from the command palette
- **WHEN** a user opens the command palette, types `diagnostics`, and presses Enter
- **THEN** the palette closes and the Diagnostics Monitor panel opens

#### Scenario: Open Diagnostics from the Problems tab
- **WHEN** the drawer shows `Problems`, the user selected no diagnostics tab before, and the user opens the command palette, types `diagnostics`, and presses Enter
- **THEN** the palette showed `Open Diagnostics` and no entry `Close Diagnostics`, and the drawer stays open and shows `Events`
