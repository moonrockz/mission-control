# Spec Delta

## MODIFIED Requirements

### Requirement: Primary sidebar
The UI SHALL show in the primary sidebar on the left the list column of the selected strip item. WHILE `Intent` or `Knowledge` is selected, the list column SHALL show the projects with a control that adds a project, and the UI SHALL show the name and the path of the open project in the main area.

#### Scenario: Open a project
- **WHEN** `Intent` is selected and a user selects the project `research` in the primary sidebar
- **THEN** the primary sidebar marks `research`, and the main area shows its name and its path

#### Scenario: Empty list
- **WHEN** `Intent` is selected and the project list is empty
- **THEN** the main area shows `Add a project to start`

#### Scenario: List column of Home
- **WHEN** a user selects `Home` in the strip
- **THEN** the primary sidebar shows the views of Home and not the projects
