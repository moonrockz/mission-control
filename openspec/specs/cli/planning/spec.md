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
