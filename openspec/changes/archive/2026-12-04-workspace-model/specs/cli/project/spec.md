# Spec Delta

## MODIFIED Requirements

### Requirement: Project add command
WHEN a user runs `mission-control project add <folder>`, the command SHALL add the folder to the project list (applying optional `--title` and `--caption` flags when given) and SHALL print the project. WHERE the folder is in the list, the command SHALL say so, SHALL print the project and SHALL exit with 0.

#### Scenario: New project
- **WHEN** a user runs `mission-control project add /code/docs`
- **THEN** the command prints the ID, the display title and the path of the project and exits with 0

#### Scenario: New project with title and caption
- **WHEN** a user runs `mission-control project add /code/payments --title "Payments Platform" --caption "Billing services"`
- **THEN** the command stores the title and caption, prints the project, and exits with 0

#### Scenario: Folder does not exist
- **WHEN** a user runs `mission-control project add /code/nope`
- **THEN** the command prints a message that names `/code/nope` and exits with 1

### Requirement: Project show command
WHEN a user runs `mission-control project show <project>`, the command SHALL print the details of the project: its ID, its display title, its caption when set, its name, its backend identifier, its path, the state of its folder, the time when the user added it and the time when the user opened it last. WHERE the user gives no project, the command SHALL show the nearest listed project that contains the current folder.

#### Scenario: Current folder
- **WHEN** the list has `/code/research` and a user runs `mission-control project show` in `/code/research/data`
- **THEN** the command prints the details of `research`

#### Scenario: Current folder is in no project
- **WHEN** no listed project contains the current folder and a user runs `mission-control project show`
- **THEN** the command prints a message that names the folder and `mission-control project add`, and exits with 1

### Requirement: Project argument
The `project show` and `project remove` commands SHALL read their argument as a project URN ID when it starts with `urn:mc:proj:`, as a path when it has a path separator or is `.` or `..`, and as a unique short ID, display title or folder name in each other case. IF no project matches, THEN the command SHALL print a message that names the argument and SHALL exit with 1.

#### Scenario: Remove by URN
- **WHEN** the list has a project with ID `urn:mc:proj:docs-a1b2c3d4` and a user runs `mission-control project remove urn:mc:proj:docs-a1b2c3d4`
- **THEN** the command removes that project and exits with 0

#### Scenario: Show by unique short ID
- **WHEN** the list has a project with ID `urn:mc:proj:docs-a1b2c3d4` and a user runs `mission-control project show docs-a1b2c3d4`
- **THEN** the command prints the details of that project and exits with 0

#### Scenario: Unknown project
- **WHEN** a user runs `mission-control project show nope` and no project has that name
- **THEN** the command prints a message that names `nope` and exits with 1

#### Scenario: Folder that no longer exists
- **WHEN** the folder of the listed project `/code/old` does not exist and a user runs `mission-control project remove /code/old`
- **THEN** the list does not have the project, and the command exits with 0
