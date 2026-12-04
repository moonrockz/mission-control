# app/projects Specification

## Purpose
Keep the list of the folders that the user works in, so that Mission Control is one tool that lists and opens the projects on the machine.

## Requirements

### Requirement: Add a project
WHEN a user adds a folder that exists, the system SHALL put it at the end of the project list of the instance. The system SHALL accept a folder that is not a Git repository.

#### Scenario: First project
- **WHEN** a user adds the folder `/code/research` to an empty list
- **THEN** the list has one project with the name `research` and the path `/code/research`

### Requirement: Refused folder
IF a user adds a path that does not exist or that is not a folder, THEN the system SHALL keep the list as it is and SHALL give a message that names the path and the problem.

#### Scenario: Path of a file
- **WHEN** a user adds the path `/code/notes.txt`, which is a file
- **THEN** the message says that `/code/notes.txt` is not a folder, and the list does not change

### Requirement: One entry for each folder
The system SHALL list a folder one time. WHEN a user adds a folder that is in the list, the system SHALL open that project and SHALL NOT add a second one.

#### Scenario: Another way to write the path
- **WHEN** the list has `/code/research` and a user adds `/code/research/../research/`
- **THEN** the list has one project, and the system opens it

### Requirement: Project names
The system SHALL use the name of the folder as the name of a project. WHILE two projects in the list have the same name, the system SHALL also show the parent folder of each.

#### Scenario: Same name
- **WHEN** the list has `/work/docs` and `/home/docs`
- **THEN** the system shows `docs` with `work`, and `docs` with `home`

### Requirement: Project of the current folder
WHEN a user opens Mission Control and gives no folder, the system SHALL open the nearest listed project that contains the current folder. IF no listed project contains it, THEN the system SHALL open the project that the user opened last.

#### Scenario: Folder in a project
- **WHEN** the list has `/code/research` and `/code/research/papers`, and the user runs `mission-control web` in `/code/research/papers/2026`
- **THEN** the system opens `/code/research/papers`

#### Scenario: Other folder
- **WHEN** no listed project contains the current folder and the user opened `/code/research` last
- **THEN** the system opens `/code/research`

### Requirement: Remove a project
WHEN a user removes a project from the list, the system SHALL remove the entry and SHALL NOT change a file in the folder.

#### Scenario: Files stay
- **WHEN** a user removes the project `/code/research`
- **THEN** the list does not have the project, and the folder and its files are the same

### Requirement: Folder that no longer exists
WHILE the folder of a listed project does not exist, the system SHALL keep the project in the list and SHALL show `Folder not found`.

#### Scenario: Folder was moved
- **WHEN** a user moves the folder of a listed project to another place and a view connects
- **THEN** the view lists the project with the text `Folder not found`

### Requirement: Live changes
WHEN the project list changes, the system SHALL show the change in all connected views of the instance without a reload.

#### Scenario: Two views
- **WHEN** a browser and a desktop window are connected and the user adds a project in the browser
- **THEN** the window shows the project

### Requirement: Open project of each view
Each view SHALL have its own open project, and SHALL keep it after a reload.

#### Scenario: Two browsers
- **WHEN** one view opens `research` and another view opens `docs`
- **THEN** each view keeps its own project after a reload

### Requirement: Project details
The system SHALL give these details of a project: its ID, its name, its path, the state of its folder, the time when the user added it, and the time when the user opened it last, if the user opened it.

#### Scenario: Project that was never opened
- **WHEN** a user adds a project and does not open it
- **THEN** its details have the time when the user added it and no time of the last open

### Requirement: Project ID
The system SHALL give each project a whole number from 1 as its ID. The ID SHALL stay the same while the project is in the list, and the system SHALL NOT use the ID of a removed project again.

#### Scenario: Removed and added again
- **WHEN** a user removes the project with the ID 3 and adds the same folder again
- **THEN** the project has another ID

### Requirement: Saved list
The system SHALL save the project list in a file with a format number. IF the file is damaged or has a newer format, THEN the server SHALL report a failure that names the file, and SHALL NOT change the file.

#### Scenario: Newer format
- **WHEN** the project file has a format number that the server does not know
- **THEN** the server does not start, the message names the file, and the file is the same
