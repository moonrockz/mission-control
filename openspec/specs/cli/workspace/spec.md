# cli/workspace Specification

## Purpose

Let a user, script, or agent list and inspect peer workspaces from the command line through the instance server, matching the live state shown in the UI.

```console
$ mission-control workspace list payments
payments-a1b2c3d4          git  main          /code/payments
payments-billing-7c1f8a2b  git  feat/billing  /worktrees/payments-billing
$ mission-control workspace show payments/payments-billing-7c1f8a2b
```

## Requirements

### Requirement: Server for workspace commands
WHEN a user runs a `workspace` command, the command SHALL find or start the server of the instance, SHALL run the operation through that server, and SHALL open no browser or desktop view.

#### Scenario: Start server on demand
- **WHEN** no server runs and a user runs `mission-control workspace list`
- **THEN** the command starts the server, prints the workspaces, exits with 0, and opens no view

### Requirement: Workspace list command
WHEN a user runs `mission-control workspace list [<project>]`, the command SHALL list each registered workspace of the target project with its URN or short ID, name, backend, checkout position, folder state, and path. WHERE the user omits `<project>`, the command SHALL resolve the project that contains the current directory.

#### Scenario: List Git worktrees for current project
- **WHEN** a user runs `mission-control workspace list` inside a Git repository with two worktrees and only the current one registered
- **THEN** the command prints only the current workspace and exits with 0

#### Scenario: Project with zero workspaces
- **WHEN** a user runs `mission-control workspace list payments` on a bare Git project with zero worktrees
- **THEN** the command reports that the project has no workspaces and exits with 0

#### Scenario: Unavailable repository store
- **WHEN** the repository store of `payments` is unavailable and a user runs `mission-control workspace list payments`
- **THEN** the command prints the unavailable reason and any remembered workspaces and exits with 1

#### Scenario: JSONL output
- **WHEN** a user runs `mission-control workspace list payments --format jsonl`
- **THEN** the command writes one JSONL workspace record per workspace including its full URN ID and exits with 0

#### Scenario: Folder outside any project
- **WHEN** the current directory does not belong to any listed project and the user runs `mission-control workspace list`
- **THEN** the command prints a message that names the folder and `mission-control project add`, and exits with 1

### Requirement: Workspace show command
WHEN a user runs `mission-control workspace show [<workspace>]`, the command SHALL print the full URN identifier, name, backend, checkout position, folder state, path, and last-opened time of the workspace. WHERE the user omits `<workspace>`, the command SHALL show the workspace that contains the current directory. WHERE `<workspace>` uses `<project>/<workspace>`, the command SHALL resolve that workspace in `<project>`.

#### Scenario: Show current workspace
- **WHEN** a user runs `mission-control workspace show` inside a checked-out Git worktree
- **THEN** the command prints the workspace details including its full `urn:mc:ws:` ID and exits with 0

#### Scenario: Show workspace across projects
- **WHEN** a user runs `mission-control workspace show payments/payments-billing-7c1f8a2b` from outside `payments`
- **THEN** the command prints the matching workspace details and exits with 0

#### Scenario: Unknown workspace argument
- **WHEN** a user runs `mission-control workspace show nope` and no workspace in the current project matches `nope`
- **THEN** the command prints a message that names `nope` and exits with 1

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

### Requirement: Workspace create, rename, reset, and delete commands
WHEN a user runs `mission-control workspace create`, `workspace rename`, `workspace reset`, or `workspace delete`, the command SHALL invoke the matching instance server RPC (`create_workspace`, `rename_workspace`, `reset_workspace`, or `delete_workspace`) and SHALL print the resulting workspace state in text or JSONL format.

#### Scenario: Create and delete a worktree from the CLI
- **WHEN** a user runs `mission-control workspace create ../wt-demo --branch feat/demo` inside a Git project with a present default primary checkout and then runs `mission-control workspace delete wt-demo`
- **THEN** the first command creates the linked worktree and exits with 0, and the second removes it and exits with 0

### Requirement: Manage registrations from the CLI
WHEN a user runs `workspace add <project> <path>`, the CLI SHALL bind an existing checkout of that project. WHEN the user runs `workspace forget <project>/<workspace>`, the CLI SHALL remove the registration without deleting files. IF the target is ambiguous or belongs to another repository, THEN the CLI SHALL exit with 1 and leave the registration set unchanged.

#### Scenario: Headless migration
- **WHEN** a user adds an old checkout by path and runs workspace list in a new process
- **THEN** the list includes that checkout with its original identifier and omits unselected candidates

#### Scenario: Forget an unavailable checkout
- **WHEN** the user forgets a registered missing checkout by its exact identifier
- **THEN** the command exits with 0 and the next list omits that identifier
