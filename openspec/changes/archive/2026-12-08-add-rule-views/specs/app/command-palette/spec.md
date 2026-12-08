# Spec Delta

## ADDED Requirements

### Requirement: Knowledge views in the palette
WHILE a project is open, the palette SHALL list `Open Data Dictionary`, `Open Knowledge Base` and `Open Rules` in the `Navigation` category. WHEN a user runs one of them, the UI SHALL activate the Knowledge perspective with that view. The view switch of the Knowledge perspective and the palette SHALL use the same action for each view.

#### Scenario: Open Rules from the palette
- **WHEN** a project is open in `Plan`, and a user opens the palette, types `rules` and presses Enter
- **THEN** the palette closes, and the UI activates `Knowledge` with the view `Rules`

#### Scenario: No open project
- **WHEN** the project list is empty and a user opens the palette
- **THEN** the palette has no action that opens a view of the Knowledge perspective
