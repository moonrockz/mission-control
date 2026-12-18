## ADDED Requirements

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
