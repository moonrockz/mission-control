# Spec Delta

## ADDED Requirements

### Requirement: Counterparts in the planning list
WHEN a user runs `mission-control planning list`, the command SHALL read the counterparts of the plan from their platforms and SHALL print each one with its platform, title, state and counts. IF a counterpart cannot be read, THEN the command SHALL name it with the reason, and SHALL print the rest of the plan and end with the exit code for success.

#### Scenario: Mapped milestone
- **WHEN** a milestone maps to a GitHub milestone with 14 issues, of which 9 are closed
- **THEN** the output of the milestone has the title of the GitHub milestone, that it is open, and 9 of 14 issues closed

#### Scenario: No connection
- **WHEN** a user runs the command with a mapped milestone and GitHub cannot be reached
- **THEN** the output has the plan and the work of the ledger, names the counterpart with the reason, and the exit code is 0

#### Scenario: No mapping
- **WHEN** no milestone has a counterpart
- **THEN** the command reads no platform, and its text has no line about counterparts

#### Scenario: Slow platform
- **WHEN** GitHub does not answer before the time limit of a refresh
- **THEN** the command prints the plan, names each counterpart that it did not read, and ends with exit code 0

#### Scenario: Earlier server
- **WHEN** the server is an earlier version that cannot read counterparts
- **THEN** the command prints the plan of that server, says that the server cannot read counterparts, and ends with exit code 0

### Requirement: Counterparts in the JSONL records
WHERE a user gives `--format jsonl`, the record of each milestone SHALL have its counterparts, with the address, the platform and the facts or the reason why they are not known. The published schema SHALL describe them, SHALL say that the counts of work include them, and SHALL accept a record without them.

#### Scenario: Script reads a counterpart
- **WHEN** a script reads the record of a mapped milestone whose platform cannot be reached
- **THEN** the record has the address and the reason, and the record obeys the published schema

### Requirement: Change a mapping from the command line
WHEN a user runs `mission-control planning map <milestone> <address>...` or `planning unmap <milestone> <address>...`, the command SHALL print the exact change of the document and its fingerprint, and SHALL write nothing. WHERE the user gives that text with `--expected-fingerprint`, the command SHALL write the change. The command SHALL name a milestone by its identifier or by the name of its document.

#### Scenario: Look first
- **WHEN** a user runs `planning map self-corrections https://github.com/acme/billing/milestone/7`
- **THEN** the output has the file and the lines before and after, the file is not changed, and the output has the complete command that writes it

#### Scenario: Confirm
- **WHEN** a user runs the command that the preview gave
- **THEN** the document has the address in `maps_to`, and each other byte of the document is as before

#### Scenario: Document changed after the preview
- **WHEN** somebody saves the document after the preview and the user runs the command that the preview gave
- **THEN** the command writes nothing, prints the new preview and ends with a code for failure

#### Scenario: Remove the last address
- **WHEN** a user confirms `planning unmap` with the only address of a milestone
- **THEN** the document has no field `maps_to`

#### Scenario: Nothing to change
- **WHEN** the milestone already has the address
- **THEN** the command says so, writes nothing and ends with exit code 0

#### Scenario: Unknown milestone
- **WHEN** no milestone has the identifier or the name
- **THEN** the command names the milestones that exist and ends with the exit code for invalid input

### Requirement: List what a milestone can map to
WHEN a user runs `mission-control planning counterparts`, the command SHALL print the open counterparts that each platform offers for the project, each with its address, title and due date. WHERE a user gives `--from <place>`, the command SHALL use that place of the platform, which is `<owner>/<name>` for GitHub.

#### Scenario: Repository of the project
- **WHEN** the project has the remote `origin` on GitHub and the repository has two open milestones
- **THEN** the output has the two milestones with the addresses that `planning map` accepts

#### Scenario: Project with no GitHub repository
- **WHEN** the project has no remote on GitHub and the user gives no `--from`
- **THEN** the command says that it found no GitHub repository and names `--from`
