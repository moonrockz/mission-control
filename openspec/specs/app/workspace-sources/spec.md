# app/workspace-sources Specification

## Purpose

Compose each workspace's in-tree intent, knowledge base, and dictionary folders with configured mounts under strict trust and symlink containment rules. Every source has a deterministic workspace-scoped URN identifier and an explicit availability or refusal status.

```text
Workspace (/code/payments, urn:mc:ws:payments-a1b2c3d4)
  +-- InTreeSource  (openspec/, docs/, .mission-control/dictionary/) [ReadWrite, Available]
  +-- MountedSource (shared/glossary)                                [ProjectMount, ReadOnly, Available]
  +-- MountedSource (shared/link -> /etc)                            [ProjectMount, Refused(EscapesWorkspace)]
  +-- MountedSource (/org/pci-kb)                                    [UserMount, ReadOnly, Available]
```

## Requirements

### Requirement: In-tree source discovery
WHEN the server inspects a present workspace, the server SHALL discover recognized OpenSpec (`openspec/`), OKF (`index.md` at workspace root or up to 64 top-level non-hidden subdirectories), and local dictionary (`.mission-control/dictionary/`) folders. WHEN a discovered folder's canonical path stays inside the workspace root, the server SHALL list it as `Available`; IF its canonical path escapes the workspace root, THEN the server SHALL list it as `EscapesWorkspace` with its lexical path only.

#### Scenario: Workspace with OpenSpec, root OKF, and local dictionary
- **WHEN** a workspace root `/code/payments` contains `openspec/`, `index.md`, and `.mission-control/dictionary/`
- **THEN** source inspection returns three available in-tree sources with roles `intent`, `knowledge-base` (at `WorkspaceRoot`), and `dictionary`

#### Scenario: In-tree symlink escaping workspace reported with lexical path only
- **WHEN** a workspace root `/code/payments` has `openspec` as a symlink pointing to `/etc`
- **THEN** source inspection reports that source with status `EscapesWorkspace` and lexical path `/code/payments/openspec`

#### Scenario: Workspace with missing folder skips in-tree discovery
- **WHEN** a client requests sources for a remembered workspace whose folder state is `Missing`
- **THEN** the server returns zero in-tree sources together with evaluated trusted external mounts and does not fail the call

### Requirement: Deterministic workspace-scoped URN source identity
The server SHALL assign each composed source a deterministic RFC 8141 URN of the form `urn:mc:src:<slug>-<fnv1a32hex>` derived from the workspace identifier, trust scope (`in-tree` or mount `TrustTier`), and canonical source origin key. The server SHALL assign distinct `SourceId` values across peer worktrees and across colliding trust tiers.

#### Scenario: Peer worktrees get distinct source URNs
- **WHEN** a Git repository has two peer worktrees that each contain `openspec/`
- **THEN** each worktree's `openspec` source has a distinct, deterministic `urn:mc:src:` identifier that stays unchanged across restarts

### Requirement: Tree path and symlink confinement
The system SHALL validate every workspace-relative source path as a normalized `TreePath` (1 to 256 Unicode scalar values) that contains no `\` or `:` in any position, no leading `/`, no `.` or `..` segments, no empty segments, and no control characters. WHEN a mount uses `ProjectMount` or `LocalMount`, the server SHALL also verify that the canonical real path stays inside the canonical workspace root.

#### Scenario: Backslash traversal rejected on all platforms
- **WHEN** a caller parses `shared\..\..\secrets` or `C:shared` as a `TreePath`
- **THEN** parsing fails with `BackslashNotAllowed` or `ColonNotAllowed`

#### Scenario: Committed symlink escape refused
- **WHEN** a repository `mission-control.toml` mounts `shared/glossary` and `shared/glossary` is a symlink pointing to `/etc`
- **THEN** source inspection lists `shared/glossary` as `Refused(EscapesWorkspace)` with no resolved path

### Requirement: Mounted source trust and collision rules
WHEN a mount is declared in `Project` or `Local` configuration, the server SHALL require `ReadOnly` access and a relative `TreePath` inside the workspace root, and SHALL refuse any violating entry. WHEN a `Project` or `Local` mount reuses the name of a `System` or `User` mount, the server SHALL keep the trusted mount active and SHALL list the lower-trust entry as `Refused(ShadowsTrustedMount)`.

#### Scenario: Project mount with invalid path or write access refused
- **WHEN** a repository `mission-control.toml` declares mount `escape` with `path = "../secrets"` and mount `docs` with `path = "docs"` and `access = "read-write"`
- **THEN** source inspection lists `escape` as `Refused(InvalidPath(PathTraversal))` and `docs` as `Refused(WriteAccessNotAllowed)`

#### Scenario: Project mount cannot shadow user mount
- **WHEN** the user's `mission-control.toml` declares `org-kb` pointing to `/org/pci-kb` and the repository `mission-control.toml` also declares `org-kb` pointing to `local-kb`
- **THEN** the user's `org-kb` remains `Resolved` (`UserMount`) and the repository entry is listed separately with its own URN as `Refused(ShadowsTrustedMount)`

#### Scenario: User config mounts external folder and reports missing target
- **WHEN** the user's `mission-control.toml` declares `org-kb` at `/org/pci-kb` (present) and `archived-kb` at `/org/missing` (absent)
- **THEN** `org-kb` is `Resolved` (`Available`) and `archived-kb` is `Resolved` (`Missing`)

#### Scenario: Unknown mount kind refused
- **WHEN** a configuration file declares a mount with `kind = "s3"` and no provider handles `"s3"`
- **THEN** source inspection lists that mount as `Refused(UnknownMountKind("s3"))`

### Requirement: Workspace source RPC and config problems
WHEN a client requests `list_workspace_sources` for a workspace, the server SHALL return all discovered sources, evaluated mounts, and any configuration read, parse, size, or invalid-mount-name problems (`SourceProblem`). IF the project or workspace identifier is unknown, THEN the server SHALL refuse the call with an error naming the identifier.

#### Scenario: Malformed project config reported as problem without hiding trusted mounts
- **WHEN** the repository's `mission-control.toml` contains invalid TOML syntax while the user's `mission-control.toml` declares `org-kb`
- **THEN** `list_workspace_sources` returns the user's `org-kb` mount and includes a `ConfigParseFailed` entry in `problems` naming the repository file

#### Scenario: Invalid mount name reported as problem
- **WHEN** a configuration file declares `[workspace.mounts."Bad Name"]`
- **THEN** `list_workspace_sources` includes `InvalidMountName` in `problems` naming `"Bad Name"` and the origin file without dropping valid mounts

#### Scenario: Unknown workspace identifier refused
- **WHEN** a client requests `list_workspace_sources` for a workspace URN that does not belong to the project
- **THEN** the server refuses the call with a message naming that workspace URN
