# cli/launch Specification

## Purpose
Give the commands that open, inspect and stop Mission Control, so that a person or a script can do this with one command on each operating system.

```console
$ mission-control web
Mission Control 0.5.0 is running.
  http://127.0.0.1:3090/?access_token=Vq3…
Opened your browser. To stop Mission Control: mission-control stop
```

## Requirements

### Requirement: Web command
WHEN a user runs `mission-control web`, the command SHALL find or start the server of the instance, SHALL wait until it answers, SHALL print a link, SHALL open the link in the browser, and SHALL then end.

#### Scenario: First start
- **WHEN** a user runs `mission-control web` and no server runs
- **THEN** the command prints a link, the browser opens it, the command exits with 0, and the server continues

### Requirement: Folder argument
WHERE a user gives a folder to `web` or `desktop`, the command SHALL add the folder to the project list and SHALL open it. IF the folder does not exist, THEN the command SHALL print a message that names it and SHALL exit with 1.

#### Scenario: Current folder
- **WHEN** a user runs `mission-control web .` in `/code/docs`
- **THEN** the list has `/code/docs`, and the view opens it

### Requirement: Browser is optional
WHERE a user gives `--no-open`, or the command runs in an SSH session, the `web` command SHALL NOT open a browser. IF the browser does not open, THEN the command SHALL say so, SHALL print the link and SHALL exit with 0.

#### Scenario: No browser
- **WHEN** a user runs `mission-control web --no-open`
- **THEN** the command prints the link, opens no browser and exits with 0

### Requirement: Port option
WHERE a user gives `--port`, the command SHALL start the server on that port, and port 0 SHALL mean a free port. IF the server of the instance already runs on another port, THEN the command SHALL print both ports and SHALL exit with 1.

#### Scenario: Other port
- **WHEN** the instance `stable` runs on port 3090 and a user runs `mission-control web --port 4000`
- **THEN** the command prints 3090 and 4000 and exits with 1

#### Scenario: Free port with a server that runs
- **WHEN** the instance `stable` runs and a user runs `mission-control web --port 0`
- **THEN** the command uses the server that runs and exits with 0

#### Scenario: Not a port
- **WHEN** a user runs `mission-control web --port 70000`
- **THEN** the command prints a usage message that names `70000` and exits with 2

### Requirement: Link for scripts
WHILE the format is `text`, the `web` command SHALL write the link alone on one line of standard output, and SHALL write each other line to standard error.

#### Scenario: Script reads the link
- **WHEN** a script reads the standard output of `mission-control web --no-open`
- **THEN** the output is one line that has only the link

### Requirement: Desktop command
WHEN a user runs `mission-control desktop`, the command SHALL start the desktop app of the instance and SHALL end with 0 when the server answers. IF the server does not answer in 10 seconds, THEN the command SHALL print the last lines of the server log and its path and SHALL exit with 1.

#### Scenario: Start the window
- **WHEN** a user runs `mission-control desktop` and the app is installed
- **THEN** the window opens, and the command exits with 0

### Requirement: Search for the desktop app
The `desktop` command SHALL use the first desktop app that it finds in this order: the path in `MISSION_CONTROL_DESKTOP`, the folder `desktop/<instance>` below the base folder, and the folder `desktop/<channel>` below the base folder.

#### Scenario: App for the instance
- **WHEN** the folders `desktop/dev` and `desktop/stable` both have the app and a stable build runs `mission-control desktop --instance dev`
- **THEN** the command starts the app in `desktop/dev`

### Requirement: No desktop app
IF the `desktop` command finds no desktop app, THEN the command SHALL print that the app is not installed, SHALL name `mission-control desktop install` and `mission-control web`, SHALL download nothing, and SHALL exit with 1.

#### Scenario: Not installed
- **WHEN** a user runs `mission-control desktop` on a machine without the app
- **THEN** the command prints `the desktop app is not installed`, `mission-control desktop install` and `mission-control web`, and exits with 1

### Requirement: Status command
WHEN a user runs `mission-control status`, the command SHALL show the name, the version, the address and the number of views of each instance that runs. WHERE the user gives `--instance`, the command SHALL show that instance only.

#### Scenario: Two instances
- **WHEN** the instances `stable` and `nightly` run and a user runs `mission-control status`
- **THEN** the command prints one line for each, in the order of the names, and exits with 0

#### Scenario: Nothing runs
- **WHEN** no instance runs and a user runs `mission-control status`
- **THEN** the command says that Mission Control is not running and exits with 0

### Requirement: Stop command
WHEN a user runs `mission-control stop`, the command SHALL stop the server of the instance and SHALL end when the server has ended. IF no server runs, THEN the command SHALL say so and SHALL exit with 0.

#### Scenario: Stop
- **WHEN** the instance `stable` runs and a user runs `mission-control stop`
- **THEN** the command prints `Mission Control stopped.` and exits with 0, and a new server can use the same port

### Requirement: Serve command
WHEN a user runs `mission-control serve`, the command SHALL run the server in the foreground, SHALL print a link, and SHALL open no browser. WHEN the user stops the command with Ctrl+C, the server SHALL stop as it does for `mission-control stop`.

#### Scenario: Server already runs
- **WHEN** the server of the instance runs and a user runs `mission-control serve`
- **THEN** the command prints that the instance already runs and its address, and exits with 1

### Requirement: Windows
The commands `web`, `desktop`, `status`, `stop` and `serve` SHALL work on Windows, and SHALL accept Windows paths.

#### Scenario: Windows folder
- **WHEN** a user runs `mission-control web C:\code\docs` on Windows
- **THEN** the list has the project `docs` with the path `C:\code\docs`

### Requirement: Verbs of the desktop command
WHEN the first argument of `mission-control desktop` is `install`, `update` or `upgrade`, the command SHALL run that verb and SHALL NOT open a folder with this name. The command SHALL open such a folder when the user gives a path, such as `./install`.

#### Scenario: Folder with the name of a verb
- **WHEN** the working directory has a folder `install` and a user runs `mission-control desktop ./install`
- **THEN** the window opens the project `install`

### Requirement: Token command
WHEN a user runs `mission-control token`, the command SHALL find or start the server of the instance, SHALL request a single-use 8-digit access code from `POST /control/code`, SHALL copy the code to the system clipboard unless `--no-copy` is set, and SHALL exit with 0.

#### Scenario: Generate and copy an access code
- **WHEN** a user runs `mission-control token`
- **THEN** the command prints an `XXXX-XXXX` code, copies it to the clipboard when available, and exits with 0

#### Scenario: Skip clipboard with --no-copy
- **WHEN** a user runs `mission-control token --no-copy`
- **THEN** the command prints the `XXXX-XXXX` code without touching the system clipboard and exits with 0

### Requirement: Token output formats
WHILE the format is `text`, the `token` command SHALL write the `XXXX-XXXX` access code alone on one line of standard output and SHALL write each other message to standard error. WHILE the format is `json`, the `token` command SHALL write a JSON object containing `instance`, `version`, `address`, `code`, `expires_in_seconds`, and `copied` to standard output.

#### Scenario: Script reads the code in text mode
- **WHEN** a script reads the standard output of `mission-control token --no-copy`
- **THEN** the output is one line that has only the `XXXX-XXXX` access code

#### Scenario: Script reads JSON output
- **WHEN** a script runs `mission-control token --no-copy --format json`
- **THEN** standard output contains one JSON object with the `code`, `expires_in_seconds`, and `copied` fields
