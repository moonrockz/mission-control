# Spec Delta

## MODIFIED Requirements

### Requirement: In-tree source discovery
WHEN the server inspects a present workspace, the server SHALL discover recognized OpenSpec (`openspec/`) and local dictionary (`.mission-control/dictionary/`) folders, and SHALL get the knowledge bundles of the workspace from bundle discovery. WHEN a discovered folder's canonical path stays inside the workspace root, the server SHALL list it as `Available`; IF its canonical path escapes the workspace root, THEN the server SHALL list it as `EscapesWorkspace` with its lexical path only.

#### Scenario: Workspace with OpenSpec, root OKF, and local dictionary
- **WHEN** a workspace root `/code/payments` contains `openspec/`, `index.md` with `okf_version`, and `.mission-control/dictionary/`
- **THEN** source inspection returns two available in-tree sources with roles `intent` and `dictionary`, and one available OKF bundle source at the workspace root

#### Scenario: In-tree symlink escaping workspace reported with lexical path only
- **WHEN** a workspace root `/code/payments` has `openspec` as a symlink pointing to `/etc`
- **THEN** source inspection reports that source with status `EscapesWorkspace` and lexical path `/code/payments/openspec`

#### Scenario: Workspace with missing folder skips in-tree discovery
- **WHEN** a client requests sources for a remembered workspace whose folder state is `Missing`
- **THEN** the server returns zero in-tree sources and zero workspace bundles together with evaluated trusted external mounts and does not fail the call

## ADDED Requirements

### Requirement: Bundle sources in the workspace source list
WHEN a client requests `list_workspace_sources`, the server SHALL return each knowledge bundle as a bundle source with its identifier, name, kind, container (the workspace or the identifier of its mount), location in the container, access mode, status and the strategies that found it. The server SHALL keep each mount with the knowledge base role in the list as a mounted source.

#### Scenario: Bundle inside a knowledge base mount
- **WHEN** the user `mission-control.toml` mounts `/org/kb` as `org-kb` with the knowledge base role and `/org/kb/bundles/fx/index.md` declares `okf_version: "0.3"`
- **THEN** `list_workspace_sources` returns the mounted source `org-kb`, a folder bundle at the root of `org-kb`, and an OKF bundle at `bundles/fx` whose container is `org-kb`

#### Scenario: Access of bundles
- **WHEN** a workspace has the in-tree bundle `kb/finance` and a read-only knowledge base mount with a bundle
- **THEN** `list_workspace_sources` gives `kb/finance` the access `read-write` and gives the mount bundle the access of its mount
