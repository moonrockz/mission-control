# cli/workspace Delta Specification

## ADDED Requirements

### Requirement: Workspace create, rename, reset, and delete commands
WHEN a user runs `mission-control workspace create`, `workspace rename`, `workspace reset`, or `workspace delete`, the command SHALL invoke the matching instance server RPC (`create_workspace`, `rename_workspace`, `reset_workspace`, or `delete_workspace`) and SHALL print the resulting workspace state in text or JSONL format.

#### Scenario: Create and delete a worktree from the CLI
- **WHEN** a user runs `mission-control workspace create ../wt-demo --branch feat/demo` inside a Git project and then runs `mission-control workspace delete wt-demo`
- **THEN** the first command creates the linked worktree and exits with 0, and the second removes it and exits with 0
