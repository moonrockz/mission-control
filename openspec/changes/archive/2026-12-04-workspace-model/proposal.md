# Proposal

## Why

Mission Control treats every listed project as one flat folder stored in `projects.json`. A user who works with Git worktrees or bare repositories cannot list or switch between peer checkouts without creating duplicate projects. Flat structs with nullable fields also allow impossible combinations (such as a detached head that also carries a branch name, or a default workspace ID that points to nothing).

This change introduces the foundational peer workspace domain model using discriminated unions, typestate, open-closed MoonBit traits (`Inquiry[T]`, `VcsBackend`, and `Machine`), deterministic URN identifiers for both projects (`urn:mc:proj:...`) and workspaces (`urn:mc:ws:...`), TOML project storage (`projects.toml`), TOML-preferred `mission-control` configuration files, CLI inspection commands, and live workspace switching in the web UI.

## What Changes

- **BREAKING (pre-alpha storage & IDs):** Replace `projects.json` with `projects.toml` (`format = 1`, parsed directly via `moonbit-community/toml@0.5.2`) using native TOML RFC 3339 offset datetimes and no stored `next` counter or redundant `id`. Replace integer `ProjectId` with deterministic RFC 8141 URN `urn:mc:proj:<slug>-<fnv1a32hex>`. No reader for `projects.json` is kept.
- Make TOML (`mission-control.toml`, `.mission-control/mission-control.toml`, `.config/mission-control/config.toml`, `mission-control.local.toml`) the preferred configuration file format for `mission-control` via `moon-lander-config` ordered format layers, keeping YAML (`.yaml`, `.yml`) accepted at lower precedence for existing files.
- Add open-closed wire contracts and discriminated unions in `pkgs/contracts/app`:
  - Validated open identifiers and metadata: `ProjectId` (deterministic RFC 8141 URN `urn:mc:proj:<slug>-<fnv1a32hex>`), `ProjectTitle`, `ProjectCaption`, `WorkspaceId` (deterministic RFC 8141 URN `urn:mc:ws:<slug>-<fnv1a32hex>`), `BackendId`, `WorkspaceName`, `LineName`, and `RevisionId`.
  - Discriminated unions: `Position` (`Unversioned | Unborn | OnLine | Detached`), `WorkspaceSet` (smart-constructed non-empty set whose `default_id` is guaranteed to be a member), `ProjectWorkspaces` (`Empty | Populated(WorkspaceSet) | Unavailable`), `AddedTarget` (`WorkspaceRoot(WorkspaceId) | RepositoryOnly`), and `UnavailableReason`.
  - Shared RPC commands (`list_workspaces`, `open_workspace`), event (`workspaces_changed`), `Project.backend : BackendId`, `Project.title : ProjectTitle`, and `Project.caption : ProjectCaption?`.
- Add the `workspace` command noun (`workspace list` and `workspace show`) to the shared command tree in `pkgs/contracts`.
- Add the pure 4-target core business model in `pkgs/server/core`, kept strictly separate from wire JSON DTOs (`pkgs/contracts/app`) and private TOML persistence DTOs (`project_file.mbt`) with explicit boundary mappers (`to_domain`, `from_domain`, `to_wire`):
  - `Anchor` discriminated union (`Folder(FolderPath)` with exactly one workspace, or `Repository(backend~, store~, seen~)` with zero or more peer workspaces), `DomainWorkspace`, `DomainWorkspaceSet`, `DomainProjectWorkspaces`, and explicit `DomainEvent` outputs.
  - Typestate workflow pipelines (`UnvalidatedFolderPath -> ValidatedFolder -> Located -> Admission` and `Entry + Observation -> DomainProjectWorkspaces`).
  - Pure `Inquiry[T]` decision tree (`Done | Run | Look | Names`), open `VcsBackend` trait and `Backends` registry, open `MetadataDeriver` trait (with `FnMetadataDeriver` lambda adapter and `MetadataDerivers` priority chain for deriving default title/caption from Git details or folder paths), and deterministic `project_id_of(anchor)` / `workspace_id_of(root)` URN derivation.
  - Pure Git `-z` porcelain parser (`GitStanza`, `GitHead`) with linked worktree, bare repository, and Git submodule resolution.
- Replace ad-hoc folder probing in `pkgs/server` with a single async `Machine` I/O trait (real and fake implementations) that answers `Inquiry[T]`, plus RPC handlers for `list_workspaces`, `open_workspace`, and `workspaces_changed`.
- Update project addition and lookup so any subfolder or linked worktree of a Git checkout resolves to its enclosing Git repository project, while Git submodules resolve as distinct Git repositories (and plain nested folders stay distinct).
- Add `mission-control workspace list [<project>]` and `mission-control workspace show [<workspace>]` in `apps/cli`.
- Wire live peer workspace listing and switching into `apps/web` (sidebar expansion for multi-workspace projects, single row for 1 workspace, guided setup state for `Empty`, unavailable notice for `Unavailable`, top-bar Workspace Pill, command palette entries, and `#/projects/<project-urn>/workspaces/<workspace-urn>` hash routing) and regenerate `pkgs/server/ui/bundle.mbt`.

### Out of Scope

- Composed workspace sources (`InTreeSource`, `MountedSource`, `SourceAdapter`, `MountProvider`, layered `workspace.mounts` config with `Project`/`Local` read-only relative `TreePath` trust rules, and live Settings `Mounts & Workspaces`). Follow-on change `workspace-sources` adds composed sources independently.
- Creating, renaming, resetting, or deleting Git worktrees (`workspace-lifecycle`).
- Setup, configuration, and storage diagnostics or guided migrations (`mission-control doctor` is planned as a dedicated future capability for diagnosing and fixing setup, config, and data-compatibility issues once post-alpha compatibility is required).
- Canonical intent, OpenSpec/BMAD adapters, RDF datasets, data dictionaries, document scorecards, and SDLC workflow execution (`canonical-intent`, `openspec-adapter`, `rdf-core`, `data-dictionary`, `scorecards-and-sdlc`).
- Removing the `Mockup` status bar chip from `apps/web`.

## Capabilities

### New Capabilities
- `app/workspaces`: Peer workspace ownership under a project (zero or more for repositories; exactly one for plain folders), open-closed VCS backend discovery via `Inquiry[T]` and `Machine`, URN workspace identity, and live workspace switching.
- `cli/workspace`: Command-line listing and inspection of workspaces through the instance server.

### Modified Capabilities
- `app/projects`: Store projects in `projects.toml` with RFC 3339 offset datetimes and anchor tags (`folder` or `repository`), use deterministic URN `ProjectId`s (`urn:mc:proj:<slug>-<fnv1a32hex>`), resolve subfolders and linked worktrees of a Git checkout to the enclosing Git project while treating Git submodules as distinct repositories, and report `backend` in project details.
- `cli/project`: Accept `urn:mc:proj:...` URNs and unique short IDs (alongside paths and names) in `project show` and `project remove`.
- `cli/configuration`: Prefer TOML (`.toml`) configuration files over YAML (`.yaml`, `.yml`) at all standard system, user, and project locations via ordered format layers, and recommend `mission-control.toml` when no user file exists yet.
- `contracts/commands`: Add the `workspace` noun (`list`, `show`) to the command tree and define shared workspace commands and events in `pkgs/contracts/app`.
- `app/workspace-shell`: Wire live `ProjectWorkspaces` (`Empty`, `Populated`, `Unavailable`) into the sidebar, top-bar Workspace Pill, command palette, and URL hash routing.

## Tracking

Implementation tasks are grouped in `tasks.md`. Beads issue IDs will be added when implementation starts.

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-contracts` (`pkgs/contracts`): open IDs (`ProjectId` URN, `WorkspaceId` URN, `BackendId`, `WorkspaceName`, `LineName`, `RevisionId`), discriminated unions (`Position`, `WorkspaceSet`, `ProjectWorkspaces`, `AddedTarget`), `workspace` command tree entries, and Proton RPC commands/events.
  - `moonrockz/mission-control-server` (`pkgs/server` and `pkgs/server/core`): new `moonbit-community/toml@0.5.2` dependency, `projects.toml` codec, `Anchor`/`Located`/`Admission`/`Observation` typestates, `Inquiry[T]` + `VcsBackend` trait + `Backends` registry, pure Git backend package, `Machine` I/O trait, RPC handlers, `pkgs/server/README.md`, and regenerated `pkgs/server/ui/bundle.mbt`.
  - `moonrockz/mission-control-cli` (`apps/cli`): `workspace list` and `workspace show` commands, plus TOML-preferred configuration discovery in `apps/cli/settings` (`@config_toml.format()` and `@conventions.format_layers` ahead of YAML).
  - `moonrockz/mission-control-web` (`apps/web`): live `ProjectWorkspaces` state, `Route` hash parser, workspace switching UI, `Empty`/`Unavailable` states, and `apps/web/README.md`.
- **Documentation & tests affected:**
  - `docs/guides/web-ui.md`, `docs/guides/validate-knowledge.md`, `apps/cli/README.md`, `apps/cli/settings/README.mbt.md`, `tests/workspace-laws/`, `tests/workspace-acceptance/`, `tests/cli-acceptance/`, `tests/launch-acceptance/`, and `tests/launch-browser/launch.spec.cjs`.
- **No changes to:** `pkgs/mdc`, `pkgs/ears`, `pkgs/okf`, `pkgs/rego`, `apps/desktop`, `apps/openspec-ext`, or `apps/tools`.
