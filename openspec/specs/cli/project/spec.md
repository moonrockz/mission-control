# cli/project Specification

## Purpose
Let a person, a script or an agent manage the projects of Mission Control from the command line, with the same operations and the same result as in the UI.

```console
$ mission-control project add .
Added mission-control (3) /code/moonrockz/mission-control
$ mission-control project list
3  mission-control  /code/moonrockz/mission-control
4  docs             /work/docs
```

## Requirements

### Requirement: Server for the project commands
WHEN a user runs a `project` command, the command SHALL find or start the server of the instance, SHALL do the operation through that server, and SHALL open no view.

#### Scenario: No server runs
- **WHEN** no server runs and a user runs `mission-control project list`
- **THEN** the command starts the server, prints the projects and exits with 0, and no browser and no window opens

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

### Requirement: Project list command
WHEN a user runs `mission-control project list`, the command SHALL print the ID, the name and the path of each project in the order of the list, and SHALL mark each project whose folder does not exist.

#### Scenario: Two projects
- **WHEN** the list has `/code/research` and then `/work/docs`
- **THEN** the command prints `research` before `docs` and exits with 0

#### Scenario: No projects
- **WHEN** the list is empty
- **THEN** the command says that there are no projects and exits with 0

### Requirement: Project show command
WHEN a user runs `mission-control project show <project>`, the command SHALL print the details of the project: its ID, its display title, its caption when set, its name, its backend identifier, its path, the state of its folder, the time when the user added it and the time when the user opened it last. WHERE the user gives no project, the command SHALL show the nearest listed project that contains the current folder.

#### Scenario: Current folder
- **WHEN** the list has `/code/research` and a user runs `mission-control project show` in `/code/research/data`
- **THEN** the command prints the details of `research`

#### Scenario: Current folder is in no project
- **WHEN** no listed project contains the current folder and a user runs `mission-control project show`
- **THEN** the command prints a message that names the folder and `mission-control project add`, and exits with 1

### Requirement: Project remove command
WHEN a user runs `mission-control project remove <project>`, the command SHALL remove the project from the list and SHALL print the project that it removed. The command SHALL NOT change a file in the folder.

#### Scenario: Remove by name
- **WHEN** the list has one project `docs` and a user runs `mission-control project remove docs`
- **THEN** the list does not have `docs`, the folder is the same, and the command exits with 0

#### Scenario: No project given
- **WHEN** a user runs `mission-control project remove`
- **THEN** the command prints a usage message and exits with 2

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

### Requirement: Ambiguous project name
IF more than one project has the name that the user gives, THEN the command SHALL change nothing, SHALL print the ID and the path of each match, and SHALL exit with 1.

#### Scenario: Two projects with one name
- **WHEN** the list has `/work/docs` and `/home/docs` and a user runs `mission-control project remove docs`
- **THEN** the command prints both projects with their IDs and exits with 1, and the list is the same

### Requirement: Live result in the views
WHEN a `project` command changes the list, each connected view of the instance SHALL show the change without a reload.

#### Scenario: Add from the terminal
- **WHEN** a browser is connected and a user runs `mission-control project add /code/docs`
- **THEN** the browser shows the project `docs`, and its open project does not change

### Requirement: Project commands on Windows
The `project` commands SHALL work on Windows and SHALL accept Windows paths.

#### Scenario: Windows path
- **WHEN** a user runs `mission-control project add C:\code\docs` on Windows
- **THEN** the list has the project `docs` with the path `C:\code\docs`
