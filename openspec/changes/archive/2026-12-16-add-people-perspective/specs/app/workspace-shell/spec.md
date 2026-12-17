# Spec Delta

## MODIFIED Requirements

### Requirement: Activity perspectives
WHILE a project is open, the UI SHALL let the user select a perspective through the strip items `Intent` (`Plan`), `Delivery` (`Build` and `Review`) and `Knowledge` (`Knowledge`), via pointer or the `1` to `8` keys, keeping the open project and active item across switches. WHILE `Delivery` is selected, the top bar SHALL show a switch between `Build` and `Review` that Left/Right arrow keys can move.

#### Scenario: Switch from Plan to Review
- **WHEN** a user opens a project in `Intent`, selects a workflow item, selects `Delivery` and then `Review` in its switch
- **THEN** the UI shows the reading packet for that item and keeps the same open project

#### Scenario: Switch from Review to Build
- **WHEN** a user resolves a review finding in `Review` and selects `Build` in the switch of `Delivery`
- **THEN** the `Build` pipeline reflects the updated scorecard and gate state for that item

#### Scenario: Perspective keyboard shortcuts
- **WHEN** no dialog or text input has focus and a user presses a key from `1` to `8`
- **THEN** the UI selects the strip item at that position from the top: `Home`, `Config DB`, `Intent`, `Delivery`, `Knowledge`, `Agents`, `Process` or `People`

#### Scenario: Arrow-key navigation inside the perspective tablist
- **WHEN** focus is on the active tab of the `Delivery` switch and the user presses `ArrowRight` or `ArrowLeft`
- **THEN** the UI moves focus and activates the other tab of `Build` and `Review` while associating it with the perspective tabpanel

#### Scenario: Arrow keys stay in Delivery
- **WHEN** focus is on the `Review` tab of the `Delivery` switch and the user presses `ArrowRight`
- **THEN** the UI activates `Build` and does not open `Plan` or `Knowledge`

#### Scenario: No switch outside Delivery
- **WHEN** a user selects `Intent`
- **THEN** the top bar shows no perspective switch

### Requirement: Left strip of icons
The UI SHALL show a narrow strip of icons at the left edge with the items `Home`, `Config DB`, `Intent`, `Delivery`, a divider, `Knowledge`, `Agents`, `Process` and `People`, and at its bottom `Settings`, which opens the Settings overlay, and the account item. Each item SHALL have an accessible name, SHALL show its name and key in a tooltip, and the selected item SHALL be marked as the current page.

#### Scenario: Items and divider
- **WHEN** a user opens Mission Control
- **THEN** the strip shows eight items with a divider after `Delivery`, and `Settings` at the bottom

#### Scenario: Settings at the bottom
- **WHEN** a user selects `Settings` at the bottom of the strip
- **THEN** the Settings overlay opens, and the strip item that was selected stays selected

#### Scenario: Current item for a screen reader
- **WHEN** a user selects `Delivery`
- **THEN** the `Delivery` button has `aria-current="page"` and no other strip item has it

### Requirement: Strip items open views
WHEN a user selects a strip item, the UI SHALL open Today for Home, the product catalog for Config DB, the shared directory for People, Plan for Intent, Build or the last of Build and Review for Delivery, and Knowledge for Knowledge. WHEN the user selects Agents, the UI SHALL show Sessions and a main work area for the active workspace or offer project selection if none is open. WHEN the user selects Process, the UI SHALL open Automation.

#### Scenario: Intent opens Plan
- **WHEN** a project is open and a user selects `Intent`
- **THEN** the main area shows the `Plan` perspective of that project

#### Scenario: Products opens the Products view
- **WHEN** a project is open and a user selects `Config DB` or presses `2`
- **THEN** the strip marks `Config DB` and the main area opens the Products view instead of a placeholder

#### Scenario: Placeholder
- **WHEN** the user selects `Agents` or `Process`
- **THEN** the main area shows the selected view without a placeholder

#### Scenario: Process opens Automation
- **WHEN** a user selects Process or presses its shortcut
- **THEN** the strip marks Process and the main area opens Automation

#### Scenario: No open project
- **WHEN** no project is open and a user selects `Intent` or presses `3`
- **THEN** the strip marks `Intent`, and the main area asks the user to select a project in the list column

#### Scenario: Jump to Review keeps the strip correct
- **WHEN** a user opens the reading packet of a change from the inspector of `Plan`
- **THEN** the UI shows `Review`, and the strip marks `Delivery`

#### Scenario: Open Agents from a rule
- **WHEN** the user selects `Agents` or presses `6` outside an input or dialog while the drawer shows a draft
- **THEN** the strip marks `Agents`, the list column shows Sessions, and the main area shows the same draft with its rule target
- **AND** the drawer closes and the project and workspace stay selected

#### Scenario: Open Agents before selecting a workspace
- **WHEN** the user opens `Agents` without an active workspace
- **THEN** the list column offers project selection and the main area explains how to open a workspace
- **AND** the UI makes no unfiltered session request

#### Scenario: Open Sessions on a small screen
- **WHEN** the user selects a session in the primary sidebar sheet
- **THEN** the sheet closes and focus moves to the selected conversation in the main area
