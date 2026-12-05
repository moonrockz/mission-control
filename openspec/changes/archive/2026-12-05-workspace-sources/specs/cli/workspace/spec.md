# Spec Delta

## ADDED Requirements

### Requirement: Workspace sources command
WHEN a user runs `mission-control workspace sources [<workspace>]`, the command SHALL query the instance server for the composed sources and problems of the target workspace. The command SHALL print sources to standard output (or `workspace.source` JSONL records) and problems to standard error (or `workspace.source.problem` JSONL records). WHERE `<workspace>` is omitted, the command SHALL use the current directory; WHERE `<project>/<workspace>` is given, it SHALL resolve in `<project>`.

#### Scenario: List in-tree and mounted sources
- **WHEN** a user runs `mission-control workspace sources` inside a workspace that has `openspec/` and a configured `org-kb` mount
- **THEN** the command prints both sources with their roles, trust tiers, and `available` status and exits with 0

#### Scenario: JSONL output for workspace sources and problems
- **WHEN** a workspace has a malformed project config alongside a user mount and a user runs `mission-control workspace sources payments/payments-a1b2c3d4 --format jsonl`
- **THEN** the command writes `workspace.source` records and a `workspace.source.problem` record to standard output and exits with 0

#### Scenario: Text output prints problems to standard error
- **WHEN** a workspace has a `ConfigParseFailed` problem and a user runs `mission-control workspace sources` in text mode
- **THEN** the command prints the valid sources on standard output, writes the problem message naming the file to standard error, and exits with 0

#### Scenario: Refused mount appears in output
- **WHEN** a workspace has a project-declared mount with `path = "../secrets"` and a user runs `mission-control workspace sources`
- **THEN** the command prints the mount with status `refused` and the refusal reason and exits with 0

#### Scenario: Unknown workspace argument for sources
- **WHEN** a user runs `mission-control workspace sources nope` and no workspace matches `nope`
- **THEN** the command prints a message that names `nope` and exits with 1
