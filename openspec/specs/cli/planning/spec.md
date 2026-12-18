# cli/planning Specification

## Purpose

Gives a person, a script or an agent the planning data of a project from the command line, with the same content as the planning view.

## Requirements

### Requirement: List the planning data
WHEN a user runs `mission-control planning list`, the command SHALL print each roadmap with its milestones in order, then the milestones on no roadmap, then the workstreams. Each milestone SHALL have its identifier, exact type, target, result and counts of work.

#### Scenario: Text for a person
- **WHEN** a user runs the command in a project with one roadmap of two milestones
- **THEN** the output shows the roadmap and its two milestones in the order of the document

#### Scenario: No planning documents
- **WHEN** a project has no planning document
- **THEN** the command says so and ends with exit code 0

### Requirement: Select a roadmap or a type
WHERE a user gives `--roadmap <path>`, the command SHALL print only that roadmap. WHERE a user gives `--type <name>` with a built-in type, the command SHALL print the documents of that type and of its declared subtypes. WHERE the type is a declared type, the command SHALL print only the documents with that exact type. IF the roadmap or the type does not exist, THEN the command SHALL name the ones that exist and end with the exit code for invalid input.

#### Scenario: Declared type
- **WHEN** a user runs the command with `--type "Release Gate"`
- **THEN** the output has only the documents of the exact type `Release Gate`

#### Scenario: Built-in type has the subtypes
- **WHEN** a user runs the command with `--type milestone` and the project has a `Release Gate`
- **THEN** the output has the `Release Gate`

### Requirement: Select the scope of the ledger
WHERE a user gives `--scope`, the command SHALL count the work from that scope of the ledger, with the same values as `ledger report`. The output SHALL name the scope.

#### Scenario: Shared scope
- **WHEN** a user runs the command with `--scope` for the shared journal in a clone with no local record
- **THEN** the output names the shared scope and counts the published work

### Requirement: JSONL records for planning
WHERE a user gives `--format jsonl`, the command SHALL print one versioned record for each roadmap, milestone and workstream. The published schemas SHALL describe each record.

#### Scenario: Same data as the server
- **WHEN** a script reads the JSONL records of a project that the server shows
- **THEN** the records have the same milestones, results and counts as the planning view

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

### Requirement: Create a GitHub milestone from the command line
WHEN a user runs `planning create-github <milestone> --repo <owner/name>`, the command SHALL preview the destination, identity and fields and give a confirmation reference. WHERE the user gives `--title`, `--description` or `--due`, the command SHALL use those values for GitHub only. WHEN the user confirms with `--confirm` and the current reference, the command SHALL report the address and the next `planning map` command without writing the document.

#### Scenario: Review before publication
- **WHEN** the command names a milestone and repository without a confirmation
- **THEN** the command shows the review and creates nothing

#### Scenario: Confirm a creation
- **WHEN** GitHub creates the reviewed milestone
- **THEN** the command prints its address and how to preview the mapping and ends with exit code 0

#### Scenario: Cannot confirm creation
- **WHEN** the review is stale, GitHub refuses or the result is unknown
- **THEN** the command gives the reason or how to check the repository, returns a failure code and writes no mapping
