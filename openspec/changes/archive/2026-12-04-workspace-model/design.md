# Design

## Context

See [proposal.md](proposal.md) for why this change exists and which published modules it affects.

Today, Mission Control stores a flat list of `Project` entries in `projects.json` (`pkgs/server/core/project_list.mbt`, `pkgs/server/core/project_file.mbt`) and serves seven RPC commands over SignalR (`pkgs/contracts/app/commands.mbt`, `pkgs/server/operations.mbt`). The Rabbita web UI (`apps/web`) renders the unified adaptive shell over `@app.Project` entries while isolating preview workflow and scorecard fixtures in `apps/web/mockup.mbt`.

This design keeps the repository's existing split: `pkgs/contracts/app` owns the validated wire contracts (`ToJson`/`FromJson`), `pkgs/server/core` owns the pure 4-target domain model and VCS rules (`wasm`, `wasm-gc`, `js`, `native`), and `pkgs/server` owns the minimal I/O shell (`native`, `wasm`).

## Goals / Non-Goals

**Goals:**
- Apply *Domain Modeling Made Functional* (DMMF) principles: keep serializable wire DTOs (`pkgs/contracts/app`) and TOML persistence DTOs (`project_file.mbt`) strictly separate from the core business model (`pkgs/server/core`), connected by explicit boundary mappers (`to_domain` / `from_domain` / `to_wire`).
- Make illegal workspace, head-position, default-selection, and anchor states unrepresentable via discriminated unions, typestate workflow pipelines, and explicit domain events returned from the pure core.
- Model `0..N` peer workspaces for repositories (supporting bare Git repositories with zero worktrees and worktree removal) while keeping plain-folder projects strictly at one workspace (`Anchor::Folder`).
- Make VCS backends open for extension without modifying closed switch statements, using validated `BackendId` values, an `Inquiry[T]` decision tree, a `pub(open) trait VcsBackend`, and a single `Machine` I/O trait.
- Replace `projects.json` with human-readable `projects.toml` (`format = 1`, decoded directly from `@toml.TomlValue`).
- Prefer TOML (`.toml`) over YAML (`.yaml`, `.yml`) for `mission-control` configuration files via `moon-lander-config` ordered format layers while keeping existing YAML configs working.
- Keep `FakeMachine` acceptance tests running the exact same Git porcelain parser and backend rules as production.

**Non-Goals:**
- Backward compatibility or automatic migration from `projects.json` (pre-alpha; future compatibility diagnostics and guided repairs belong in a dedicated `mission-control doctor` capability).
- Composed workspace sources and layered `workspace.mounts` configuration (deferred to `workspace-sources`).
- Creating or deleting Git worktrees (`workspace-lifecycle`).
- Removing the `Mockup` status bar chip from `apps/web`.

## Decisions

Follow one user flow to see how the parts fit together. A user adds `/code/payments/services/api`, a subfolder of a Git checkout with a linked worktree at `/worktrees/payments-billing` and a Git submodule at `/code/payments/vendor/shared-lib`. `Backends::locate` returns an `Inquiry[Located]` answered by `Machine`, resolving `/code/payments/services/api` to `Checkout(backend="git", store="/code/payments/.git", root="/code/payments")` so `ProjectList::admit` registers the repository once. Adding `/code/payments/vendor/shared-lib` resolves to its own submodule repository store (`/code/payments/.git/modules/vendor/shared-lib`). Adding a bare repository `/code/archive.git` registers it with zero workspaces (`ProjectWorkspaces::Empty`), and the UI guides the user to attach or create a workspace.

```text
  Trust Boundary (Wire JSON DTOs)    Core Business Model (4-target pure)      Persistence Boundary (TOML DTOs)
  pkgs/contracts/app                 pkgs/server/core                         pkgs/server/core/project_file.mbt
  +----------------------------+     +----------------------------------+     +------------------------------+
  | AddProject / WorkspaceRef  |---->| Workflows (Typestate Pipelines): |---->| SavedProjectsFile (priv DTO) |
  | Project / Workspace /      |<----|  * Unvalidated -> Validated ->   |<----| SavedProject / SavedRepo     |
  |   ProjectWorkspaces (DTOs) |     |    Located -> Admission + Events |     | -> projects.toml             |
  +----------------------------+     |  * Entry + Observation ->        |     +------------------------------+
        ^                            |    DomainProjectWorkspaces       |
        | explicit to_wire mappers   |  * VcsBackend -> Inquiry[T]      |---> Machine (Real / Fake I/O)
        +----------------------------+----------------------------------+
```

### WS-1. Separate serializable wire DTOs (`pkgs/contracts/app`) from core business types (`pkgs/server/core`)

Following *Domain Modeling Made Functional* (serialization at the trust boundary), we maintain three distinct layers of types so serialization concerns never leak into business rules and internal domain invariants never couple to wire shapes:

1. **Serializable Wire DTOs (`pkgs/contracts/app`):** Carry `ToJson`/`FromJson`, display path strings (`path : String`), and validated boundary value objects (`WorkspaceId`, `BackendId`, `WorkspaceName`, `LineName`, `RevisionId`, `Position`, `WorkspaceSet`, `ProjectWorkspaces`). Wire decoding parses through smart constructors one time at the boundary.
2. **Core Business Model (`pkgs/server/core`):** Has **zero** JSON or TOML serialization traits. Uses real canonical `FolderPath` values, the `ProjectList` aggregate root, `Entry` entities, `Anchor`, `DomainWorkspace`, `DomainWorkspaceSet`, `DomainProjectWorkspaces`, typestate workflow pipelines, and explicit `DomainEvent` values returned for the imperative shell to act on.
3. **Persistence DTOs (`pkgs/server/core/project_file.mbt`):** Package-private TOML DTOs (`SavedProjectsFile`, `SavedProject`, `SavedRepository`, `SavedWorkspace`) with explicit `to_domain` / `from_domain` mappers so storage layout can evolve independently of the core business model.

Closed enums are used only where the domain is closed by nature (`Position`, `ProjectWorkspaces`, `AddedTarget`, `UnavailableReason`); open axes use validated IDs (`BackendId`, `WorkspaceId`).

```moonbit
// Open identifiers & validated metadata (private fields + smart constructors + ToJson/FromJson)
struct BackendId { text : String }        // 1..64 of a-z, 0-9, '-'; starts with a-z/0-9 ("folder", "git", later "jj")
struct ProjectId { urn : String }         // RFC 8141 URN: "urn:mc:proj:<nss>"
                                          // where <nss> is 1..128 of a-z, 0-9, '-', starting with a-z/0-9
struct ProjectTitle { text : String }     // 1..120 chars, trimmed, single-line, no control characters
struct ProjectCaption { text : String }   // 1..240 chars, trimmed, single-line, no control characters
struct WorkspaceId { urn : String }       // RFC 8141 URN: "urn:mc:ws:<nss>"
                                          // where <nss> is 1..128 of a-z, 0-9, '-', starting with a-z/0-9
struct WorkspaceName { text : String }    // non-empty, trimmed, no control characters
struct LineName { text : String }         // non-empty branch or bookmark name, no whitespace/control chars
struct RevisionId { text : String }       // 40 or 64 lowercase hex characters

/// Exact checkout history state (4 legal cases; eliminates branch?/head?/detached flag grid).
pub(all) enum Position {
  Unversioned
  Unborn(line~ : LineName)
  OnLine(line~ : LineName, revision~ : RevisionId)
  Detached(revision~ : RevisionId)
}

pub(all) struct Workspace {
  id : WorkspaceId
  name : WorkspaceName
  /// Display path text, as `Project.path` is. The server enforces path rules.
  path : String
  backend : BackendId
  folder : FolderState
  position : Position
  opened : UnixMillis?
}

/// Non-empty set of workspaces with unique IDs where `default_id` is always a member.
struct WorkspaceSet {
  workspaces : ReadOnlyArray[Workspace]
  default_id : WorkspaceId
}
pub(all) suberror WorkspaceSetError {
  NoWorkspace
  DuplicateWorkspace(WorkspaceId)
  DefaultNotMember(WorkspaceId)
}
pub fn WorkspaceSet::WorkspaceSet(
  workspaces : ArrayView[Workspace],
  default_id~ : WorkspaceId,
) -> WorkspaceSet raise WorkspaceSetError
pub fn WorkspaceSet::default_workspace(self : WorkspaceSet) -> Workspace
pub fn WorkspaceSet::get(self : WorkspaceSet, id : WorkspaceId) -> Workspace?

pub(all) struct RememberedWorkspace {
  id : WorkspaceId
  name : WorkspaceName
  path : String
  opened : UnixMillis?
}

pub(all) enum UnavailableReason {
  StoreMissing
  BackendNotKnown(BackendId)
  ToolMissing
  TimedOut
  Failed(String)
}

/// Exact workspace state of a project (0..N for repositories; Populated(1) for plain folders).
pub(all) enum ProjectWorkspaces {
  Empty
  Populated(WorkspaceSet)
  Unavailable(reason~ : UnavailableReason, remembered~ : Array[RememberedWorkspace])
}

pub(all) enum AddedTarget {
  WorkspaceRoot(WorkspaceId)
  RepositoryOnly
}
pub(all) struct AddedProject {
  project : Project
  addition : Addition
  target : AddedTarget
}
pub(all) struct WorkspaceRef { project : ProjectId; workspace : WorkspaceId }
pub(all) struct WorkspacesChanged { project : ProjectId; workspaces : ProjectWorkspaces }
```

Changes to `Project` and RPC commands:
- Add `title : ProjectTitle`, `caption : ProjectCaption?`, and `backend : BackendId` to `Project` (all stored or derived from the anchor, so `list_projects` runs no `git` subprocess). `AddProject` accepts optional `title : ProjectTitle?` and `caption : ProjectCaption?` (defaulting `title` to the sanitized folder/repository name via total `default_project_title(anchor)` and `caption` to `None`).
- Do NOT store `default_workspace` on `Project` (the default exists only inside `ProjectWorkspaces::Populated`, so it can never dangle).
- Omit `is_main_checkout` from the wire (`workspace-lifecycle` will add backend-neutral deletion capability metadata when needed).
- Add commands `list_workspaces : Command[ProjectId, ProjectWorkspaces]`, `open_workspace : Command[WorkspaceRef, Workspace]`, and event `workspaces_changed : Event[WorkspacesChanged]`.

**Two identity invariants:**
1. **Deterministic RFC 8141 URNs for both `ProjectId` and `WorkspaceId`:**
   - `project_id_of(anchor : Anchor) -> @app.ProjectId` computes `urn:mc:proj:<slug>-<fnv1a32hex>`, where `<slug>` is the lowercase sanitized project name (stripping trailing `.git` on bare stores, fallback `project`) and `<fnv1a32hex>` is the 8-character lowercase hex FNV-1a 32-bit digest of the canonical anchor key (`folder:<canonical_key>` for `Anchor::Folder`, or `<backend>:<canonical_store_key>` for `Anchor::Repository`). Because it is deterministic from the anchor, no `next` counter or stored `id` is needed in `projects.toml`, and removing and re-adding the same project yields the same URN.
   - `workspace_id_of(root : FolderPath) -> @app.WorkspaceId` computes `urn:mc:ws:<slug>-<fnv1a32hex>`, where `<slug>` is the lowercase sanitized basename of `root` (fallback `workspace`) and `<fnv1a32hex>` is the 8-character lowercase hex FNV-1a 32-bit digest of `root`'s canonical platform key (never `Hash::hash`, so all four targets and all releases produce the exact same URN).
   - Both IDs survive `git switch`, worktree reordering, and server restarts, require zero disk writes on read, and serve directly as valid RDF IRIs in follow-on changes. Both expose `.short_id()` returning `<slug>-<fnv1a32hex>` for compact display and CLI lookup.
2. **Derived default workspace:** The default workspace in `WorkspaceSet` is the `Present` workspace with the most recent `opened` timestamp, else the first `Present` workspace, else the first workspace returned by the backend. No default ID is stored on disk.

**Alternative considered:** Keeping sequential integer `ProjectId`s (`1`, `2`, `3`) with a `next` counter in `projects.toml` and storing short readable workspace IDs on first discovery. Rejected because integer IDs cannot act as stable RDF IRIs, break bookmarks when removing and re-adding a project, and require storing a mutable `next` counter + redundant `id` field that can drift from the anchor.

### WS-2. Core business model, DMMF typestate workflows, and Git submodule/subfolder rules (`pkgs/server/core`)

`pkgs/server/core` models the bounded context as pure immutable business types (never carrying `ToJson`/`FromJson` or TOML tags), aggregate root `ProjectList`, typestate workflow pipelines, and explicit `DomainEvent` outputs projected to wire DTOs only at the server shell boundary (`to_wire_project`, `to_wire_workspace`, `to_wire_workspaces`):

```moonbit
// Core business entities & value objects (use FolderPath, never raw String paths)
pub enum Anchor {
  /// Plain folder: always exactly one workspace (the folder itself).
  Folder(FolderPath)
  /// Repository store (for example, Git common dir) with remembered checkout roots.
  Repository(backend~ : @app.BackendId, store~ : FolderPath, seen~ : SeenWorkspaces)
}

pub struct DomainWorkspace {
  id : @app.WorkspaceId
  name : @app.WorkspaceName
  root : FolderPath
  backend : @app.BackendId
  folder : @app.FolderState
  position : @app.Position
  opened : @app.UnixMillis?
}

/// Core non-empty workspace set guaranteeing `default` is a member (no serialization traits).
struct DomainWorkspaceSet {
  workspaces : ReadOnlyArray[DomainWorkspace]
  default_id : @app.WorkspaceId
}

pub enum DomainProjectWorkspaces {
  Empty
  Populated(DomainWorkspaceSet)
  Unavailable(reason~ : @app.UnavailableReason, remembered~ : ReadOnlyArray[SeenWorkspace])
}

/// Explicit domain events returned by core workflows for the imperative shell.
pub enum DomainEvent {
  ProjectAdmitted(@app.ProjectId, @app.AddedTarget)
  ProjectRemoved(@app.ProjectId)
  WorkspaceOpened(@app.ProjectId, @app.WorkspaceId, @app.UnixMillis)
  WorkspacesReconciled(@app.ProjectId, DomainProjectWorkspaces)
}

// Typestate workflow 1: Admit Project
// UnvalidatedPath -> ValidatedFolder -> Located -> Admission
pub struct UnvalidatedFolderPath { raw : String }
pub struct ValidatedFolder { path : FolderPath }

pub enum Located {
  PlainFolder(ValidatedFolder)
  Checkout(backend~ : @app.BackendId, store~ : FolderPath, root~ : FolderPath)
  BareStore(backend~ : @app.BackendId, store~ : FolderPath)
}

pub enum Admission {
  Added(Entry, @app.AddedTarget)
  Existing(Entry, @app.AddedTarget)
}

// Typestate workflow 2: Observe & Reconcile Workspaces
pub struct Checkout {
  root : FolderPath
  folder : @app.FolderState
  position : @app.Position
}
pub enum Observation {
  Checkouts(ReadOnlyArray[Checkout])
  NoAnswer(@app.UnavailableReason)
}

// Pure core workflow signatures (dependencies injected via Inquiry[T]; shell acts on events)
pub fn ProjectList::admit(
  self : ProjectList,
  located : Located,
  now : @app.UnixMillis,
) -> (ProjectList, Admission, ReadOnlyArray[DomainEvent])
pub fn Entry::reconcile(
  self : Entry,
  observation : Observation,
) -> (Entry, DomainProjectWorkspaces, ReadOnlyArray[DomainEvent])
pub fn ProjectList::open_workspace(
  self : ProjectList,
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  now : @app.UnixMillis,
) -> (ProjectList, Entry, DomainWorkspace, ReadOnlyArray[DomainEvent]) raise OpenWorkspaceError

// Explicit boundary projections (core business model -> wire DTOs in pkgs/contracts/app)
pub fn DomainWorkspace::to_wire(self : DomainWorkspace) -> @app.Workspace
pub fn DomainProjectWorkspaces::to_wire(self : DomainProjectWorkspaces) -> @app.ProjectWorkspaces
```

**Git backend rules (pure 4-target package `pkgs/server/backends/git`, minimum Git 2.36 for `--path-format=absolute` and `worktree list --porcelain -z`):**
- **Locate:** Runs `git -C <folder> rev-parse --path-format=absolute --git-common-dir --show-toplevel --is-bare-repository --show-superproject-working-tree`.
  - **Normal checkout or subfolder inside a checkout:** `--is-bare-repository` is `false` and `--show-toplevel` is `<root>`. Any subfolder inside `<root>` (such as `/code/payments/services/api`) resolves to `Located::Checkout(backend="git", store=<common_dir>, root=<root>)`, so adding a subfolder opens or adds the enclosing Git repository project rather than creating a duplicate.
  - **Git submodule (or subfolder inside a submodule):** Git reports `--show-toplevel` as the submodule's own root and `--git-common-dir` as the submodule's own store (for example, `/code/payments/.git/modules/vendor/shared-lib`), distinct from the superproject's `/code/payments/.git`. It therefore resolves to `Located::Checkout` anchored on the submodule's own store and root, keeping submodules cleanly distinct from their superproject's peer worktrees! When `project_of_folder` searches for the project containing the current directory, the deepest matching checkout or folder root wins: if the submodule is registered, it opens the submodule; if only the superproject is registered, the superproject matches.
  - **Bare repository:** `--is-bare-repository` is `true` -> `Located::BareStore(backend="git", store=<common_dir>)`. Project display name derives from the store folder name (stripping trailing `.git` when non-empty, e.g., `/code/payments.git` -> `payments`).
  - **Not a Git repository (or `git` unavailable):** Returns `None` from `GitBackend::locate`, so `Backends::locate` falls through to `Located::PlainFolder(folder)`.
- **Observe:** Runs `git -C <store> worktree list --porcelain -z` and parses NUL-delimited stanzas into private `GitStanza` (`BareStore(FolderPath)` | `Tree(root~, head~ : GitHead, prunable~, locked~)`) where `GitHead` is `Branch(LineName, RevisionId) | Unborn(LineName) | Detached(RevisionId)`. `BareStore` stanzas are recognized without being emitted as checkouts (so a bare repo with no worktrees yields `Observation::Checkouts([])` -> `ProjectWorkspaces::Empty`). Malformed individual stanzas are isolated cleanly without panicking.
- **Reconcile & timestamps:** `Entry::reconcile(observation)` updates `SeenWorkspaces` and produces `(Entry, ProjectWorkspaces)` purely (`Empty`, `Populated(WorkspaceSet)`, or `Unavailable`). `ProjectList::open_workspace(ref, now)` updates both the workspace's `opened` timestamp and the project's `opened` timestamp in one atomic transition.

**Alternative considered:** Keeping subfolders inside a Git checkout as separate plain-folder projects. Rejected by user direction in favor of resolving subfolders to their enclosing Git repository while handling Git submodules distinctly by their own repository store. Plain non-Git nested folders (such as `/code/research` and `/code/research/papers`) continue to stay distinct plain-folder projects.

### WS-3. Replace `projects.json` with `projects.toml` (pre-alpha)

Mission Control is pre-alpha, and TOML provides strict typing (native RFC 3339 offset datetimes, native `Int64` integers, built-in duplicate-key rejection, and clean table syntax without indentation pitfalls). We replace `<base>/instances/<instance>/projects.json` with `projects.toml` using `moonbit-community/toml@0.5.2` (already in the workspace on all four targets) and remove the JSON store without a migration reader.

```toml
format = 1

[[projects]]
title = "notes"
added = 2025-12-03T00:00:00Z
opened = 2025-12-03T01:00:00Z
folder = "/code/notes"

[[projects]]
title = "Payments Platform"
caption = "Billing and checkout services"
added = 2025-12-03T00:00:00Z
opened = 2025-12-03T01:00:00Z

[projects.repository]
backend = "git"
store = "/code/payments/.git"

[[projects.repository.workspaces]]
root = "/code/payments"
opened = 2025-12-03T01:00:00Z

[[projects.repository.workspaces]]
root = "/worktrees/payments-billing"

[[projects]]
title = "payments"
added = 2025-12-03T00:00:00Z

[projects.repository]
backend = "git"
store = "/code/payments.git"
```

Codec rules in `pkgs/server/core/project_file.mbt` (strictly private persistence DTOs mapped via `to_domain` / `from_domain`):
- Isolate TOML structure inside private persistence DTOs (`SavedProjectsFile`, `SavedProject`, `SavedRepository`, `SavedWorkspace`); core domain types (`ProjectList`, `Entry`, `Anchor`, `SeenWorkspaces`) carry zero TOML serialization code.
- Encode `title` (validated `ProjectTitle`) on every `[[projects]]` table and `caption` (validated `ProjectCaption`) when present; if a hand-edited `projects.toml` omits `title`, decode derives `default_project_title(anchor)`. Invalid empty, padded, or control-character `title`/`caption` values fail as `Damaged` naming the field path.
- Encode `added` and `opened` timestamps as native unquoted TOML RFC 3339 UTC offset datetimes (`YYYY-MM-DDTHH:MM:SSZ` when whole seconds, or `YYYY-MM-DDTHH:MM:SS.mmmZ` when sub-second milliseconds are non-zero) using pure 4-target civil-date arithmetic.
- Decode timestamps directly from `TomlDateTime(OffsetDateTime(_))` (accepting `Z` or `±HH:MM` offsets and optional fractional seconds parsed to milliseconds, `>= 1970-01-01T00:00:00Z`). Reject ambiguous offset-less TOML local datetimes (`LocalDateTime`/`LocalDate`/`LocalTime`), strings, or raw integers as `Damaged` naming the field path.
- Require `format = 1` (any format `> 1` raises `NewerFormat`; any structural, duplicate-key, or value breach raises `Damaged` naming the field path).
- Each `[[projects]]` table has **exactly one** of `folder` or `repository` (the TOML key is the sum tag of `Anchor`).
- Store no derived or redundant fields (`next`, `id`, `default_workspace`, `WorkspaceId`, or branch names), so the file cannot contradict itself (`Entry.id` is derived deterministically from `Entry.anchor` via `project_id_of`).
- Reject duplicate anchors or a checkout root appearing under two repositories.

### WS-4. Open-closed trait architecture: `Inquiry[T]`, `VcsBackend`, `MetadataDeriver`, and `Machine`

MoonBit traits have no type parameters, no associated types, and no downcast. To keep every VCS backend and metadata deriver pure, 4-target, and open-closed (adding Jujutsu or a manifest/README title deriver requires zero edits to core `match` statements and zero I/O code), backends and metadata derivers return a pure `Inquiry[T]` decision tree answered by a single `Machine` I/O trait in `pkgs/server`:

```moonbit
// pkgs/server/core (4-target, pure, zero I/O)
pub(all) enum Inquiry[T] {
  Done(T)
  Run(ToolCall, (ToolAnswer) -> Inquiry[T])
  Look(FolderPath, (Looked) -> Inquiry[T])
  Names(FolderPath, (Listing) -> Inquiry[T])
}
pub fn[T, U] Inquiry::then(self : Inquiry[T], next : (T) -> Inquiry[U]) -> Inquiry[U]

pub(open) trait VcsBackend {
  fn id(Self) -> @app.BackendId
  /// Classifies `folder` for this backend, or returns `None` when it does not belong.
  fn locate(Self, FolderPath) -> Inquiry[Located?]
  /// Observes all working trees anchored at `store`.
  fn observe(Self, FolderPath) -> Inquiry[Observation]
}

/// Partial project metadata contributed by one deriver; merges left-biased (first Some wins).
pub(all) struct DerivedMetadata {
  title : @app.ProjectTitle?
  caption : @app.ProjectCaption?
}
pub fn DerivedMetadata::empty() -> DerivedMetadata
pub fn DerivedMetadata::or_else(self : DerivedMetadata, fallback : DerivedMetadata) -> DerivedMetadata

/// Open-closed strategy for deriving default project title and caption from a located anchor.
pub(open) trait MetadataDeriver {
  fn derive(Self, Located) -> Inquiry[DerivedMetadata]
}

/// Functional adapter so callers and tests can supply a plain lambda as a `MetadataDeriver`.
pub struct FnMetadataDeriver((Located) -> Inquiry[DerivedMetadata])

/// Registry of VCS backends in priority order; plain folder is the total fallback.
struct Backends { list : ReadOnlyArray[&VcsBackend] }
pub fn Backends::Backends(list : ArrayView[&VcsBackend]) -> Backends raise DuplicateBackend
pub fn Backends::locate(self : Backends, folder : FolderPath) -> Inquiry[Located]
pub fn Backends::observe(self : Backends, anchor : Anchor) -> Inquiry[Observation]

/// Ordered chain of metadata derivers; resolves with explicit user overrides first,
/// then derivers in priority order, then total `default_project_title(anchor)` fallback.
struct MetadataDerivers { list : ReadOnlyArray[&MetadataDeriver] }
pub fn MetadataDerivers::resolve(
  self : MetadataDerivers,
  located : Located,
  explicit~ : DerivedMetadata,
) -> Inquiry[(@app.ProjectTitle, @app.ProjectCaption?)]
```

```moonbit
// pkgs/server (native + wasm boundary — single I/O trait)
pub(open) trait Machine {
  async fn run(Self, @core.ToolCall) -> @core.ToolAnswer noraise
  async fn look(Self, @core.FolderPath) -> @core.Looked noraise
  async fn names(Self, @core.FolderPath) -> @core.Listing noraise
}
async fn[T] answer(inquiry : @core.Inquiry[T], machine : &Machine) -> T noraise
```

- `RealMachine` enforces a tool allow-list (`git` in this change) and bounded timeouts integrated with `pkgs/server/folder_states.mbt` so a slow network drive never stalls other calls.
- `FakeMachine` holds an in-memory directory tree and scripted tool replies, so `tests/workspace-acceptance/` executes the **real** `GitBackend`, `GitMetadataDeriver`, `parse_worktree_list`, and `Entry::reconcile` logic deterministically.
- **Built-in `MetadataDeriver` chain:** `[GitMetadataDeriver, FolderPathDeriver]` followed by the total `default_project_title(anchor)` fallback:
  - `GitMetadataDeriver` (`pkgs/server/backends/git`): for Git `Checkout` or `BareStore`, runs `git -C <store> config --get remote.origin.url` via `Inquiry::Run` and derives a clean `caption` (such as `owner/repo` from SSH/HTTPS remotes) when available, leaving `title` to the folder/repository name unless overridden. Any error or missing remote returns `DerivedMetadata::empty()` cleanly without failing project admission.
  - `FolderPathDeriver` (`pkgs/server/core`): derives `title` from the canonical folder or bare-store basename (stripping trailing `.git` on bare stores).
  - Explicit user values (`--title` / `--caption` or `AddProject`) always take precedence over derived metadata, and future derivers (for example, `README.md` or manifest files) plug into `MetadataDerivers` without modifying core admission logic.
- If `projects.toml` contains a stored `BackendId` that is not registered in `Backends`, `Backends::observe` returns `Observation::NoAnswer(BackendNotKnown(id))` cleanly instead of aborting.

### WS-5. Server refresh lifecycle and CLI resolution

- **When `workspaces_changed` fires:** The server re-observes a project's workspaces on `list_workspaces`, `add_project` (when adding a worktree to an existing project), and `open_workspace`. When the reconciled `ProjectWorkspaces` or `SeenWorkspaces` changes, the server saves `projects.toml` (if remembered roots or `opened` timestamps changed) and publishes `workspaces_changed` to all connected views. No background Git polling daemon is introduced in this change.
- **CLI project & workspace resolution:**
  - `project show` / `project remove` / `workspace list <project>`: accept full `urn:mc:proj:...` URN, path (contains separator or `.`/`..`), unique short ID suffix (`<slug>-<fnv1a32hex>`), or project name; ambiguous matches print all candidates with their URNs and paths and exit with 1.
  - `mission-control workspace show [<workspace>]`:
    - With no argument: resolves the project and workspace containing the current working directory.
    - With `<project>/<workspace>` (matching project URN/short ID/name and full `WorkspaceId` URN or unique short ID suffix): resolves directly across projects.
    - With `<workspace>` alone: resolves within the project containing the current working directory, matching either the full URN, unique short ID suffix, or workspace name; ambiguous matches print all candidates and exit with 1.

### WS-6. Typed route and workspace state in `apps/web`

In `apps/web`:
- Replace separate `open : @app.ProjectId?` + loose workspace fields with a typed `Route` parser (`NoRoute | ProjectRoute(@app.ProjectId) | WorkspaceRoute(@app.ProjectId, @app.WorkspaceId)`) that parses `#/`, `#/projects/<project-urn>`, and `#/projects/<project-urn>/workspaces/<workspace-urn>` once at the hash boundary (also accepting percent-encoded `%3A` colons).
- Model the open project's workspace loading state as a sum (`Loading | Ready(@app.ProjectWorkspaces) | Failed(String)`) scoped to the active project so stale workspace data from a previous project can never display after switching.
- Primary sidebar:
  - Displays each project's `title` (and `caption` as subtitle when present; `parent` when two projects share the same display title).
  - Plain folder or single-workspace `Populated` project: renders as one project row (preserving existing single-project browser tests).
  - Multi-workspace `Populated` project: expands peer workspace cards beneath the project header showing workspace name, `Position` summary (branch / detached revision), and missing indicator.
- Main area & top bar:
  - `Populated(set)`: shows the active workspace in the top-bar Workspace Pill (with switcher) and command palette, and renders `Plan`, `Build`, and `Review` perspectives. If the URL hash names a workspace ID not in `set`, falls back to `set.default_workspace()` and updates the hash.
  - `Empty`: renders a guided empty state ("No workspaces in this project yet") explaining how to attach an existing checkout via `Add project…` / `mission-control project add` (and keeps Settings accessible).
  - `Unavailable(reason~, remembered~)`: displays the reason and remembered workspace paths without crashing.

### WS-7. Prefer TOML for `mission-control` configuration files (`apps/cli/settings`)

To align Mission Control's user and project configuration files with `projects.toml` while preserving compatibility with existing YAML configs, `apps/cli/settings` registers `moonrockz/moon-lander-config/parsers/toml` (`@config_toml.format()`) alongside `@config_yaml.format()` and configures explicit ordered format layers in `SearchPlace::builder`:

```moonbit
let config_format_layers : @conventions.FormatLayers = try! @conventions.FormatLayers::new([
  @conventions.FormatGroup::new(
    ["yaml", "yml"].map(@conventions.Extension::parse),
  ),
  @conventions.FormatGroup::new([@conventions.Extension::parse("toml")]),
])

let builder = @config.builder()
  |> @config.format(@config_toml.format())
  |> @config.format(@config_yaml.format())
  |> @config.env_vars(env_vars)
  |> @conventions.add(conventions |> @conventions.format_layers(config_format_layers))
```

- **Explicit precedence without cross-format ambiguity:** Because `moon-lander-config` treats unordered multi-format files in one directory as ambiguous, `FormatLayers` orders `["yaml", "yml"]` before `["toml"]` (later groups win shared keys). A directory containing only `.toml` or only `.yaml` loads cleanly; a directory containing both merges them with `.toml` overriding `.yaml`; same-group collisions (such as `.yaml` + `.yml`, or `mission-control.toml` + `.mission-control/mission-control.toml`) continue to fail as ambiguous.
- **User-file recommendation in warnings (`apps/cli/settings/app_settings.mbt`):** `ignored_settings` inspects `File(Global)` reports in order. If any user config file is loaded, it names the highest-precedence loaded user file (TOML if loaded, else YAML); if no user file exists yet, it recommends the preferred TOML path (`mission-control.toml`).
- **Scope boundary:** `openspec/config.yaml` (owned by OpenSpec) and rule-pack files (`.rules/*.yaml`) are unchanged.

### WS-8. Property-based domain and model laws (`tests/workspace-laws/`)

Because the core domain, wire DTOs, `projects.toml` codec, RFC 3339 timestamps, `Inquiry[T]`, and Git `-z` porcelain parser are pure and build on all four targets (`wasm`, `wasm-gc`, `js`, `native`), we verify their invariants with MoonBit QuickCheck and `moonrockz/expect` (`for_all`) under `tests/workspace-laws/`. Every generator constructs valid domain inputs by construction, provides validity-preserving `Shrink` implementations, and pins explicit seeds, case counts, and size limits for deterministic reproduction:

1. **Identity, smart-constructor, and wire DTO laws:**
   - Cross-spelling URN invariance for both `ProjectId` (`urn:mc:proj:`) and `WorkspaceId` (`urn:mc:ws:`): `FolderPath` equivalence across Linux/macOS/Windows implies identical derived URNs, valid RFC 8141 parsing, and invariance under branch/order/folder-state changes or remove-and-re-add cycles.
   - Smart-constructor round-trip and negative boundary laws for `ProjectId`, `ProjectTitle`, `ProjectCaption`, `WorkspaceId`, `BackendId`, `WorkspaceName`, `LineName`, `RevisionId`, and `WorkspaceSet` (unique IDs, non-empty, `default_id` guaranteed member), plus totality of `default_project_title(anchor)` across adversarial folder names (quotes, backslashes, newlines, Unicode).
   - Lossless JSON wire round-trip (`from_json(to_json(x)) == x`) across all `Position`, `ProjectWorkspaces`, `AddedTarget`, `Workspace`, and `Project` variants.
2. **Stateful aggregate & workflow laws (model-based, following `tests/launch-laws`):**
   - Arbitrary shrinkable sequences of `admit` (plain folder, checkout, checkout subfolder, bare store, submodule), `reconcile`, `open_workspace`, and `remove` checked against a simple reference model: unique anchors, deterministic `ProjectId` stability across remove-and-re-add, `Anchor::Folder` cardinality always `1`, `Anchor::Repository` `0..N` cardinality and derived default rule, `reconcile` idempotence, atomic `open_workspace` timestamp updates + `DomainEvent` emission, and deepest-ancestor `project_of_folder` resolution (submodules win over superprojects).
3. **Persistence codec & RFC 3339 timestamp laws:**
   - `UnixMillis` <-> RFC 3339 UTC `OffsetDateTime` bijection across leap years, century non-leap years, epoch/upper bounds, whole seconds, sub-second milliseconds, and non-UTC `±HH:MM` offset equivalence.
   - `projects.toml` encode/decode round-trip across mixed plain-folder, multi-worktree, and bare-repository lists on all platforms (verifying no redundant `id` or `next` fields are emitted), plus corruption rejection (offset-less local datetimes, duplicate anchors, dual/missing anchor tags, `format > 1`).
4. **`Inquiry[T]` monad, `MetadataDeriver` monoid, & Git `-z` porcelain parser laws:**
   - Left identity, right identity, and associativity of `Inquiry::then` under a pure interpreter.
   - `DerivedMetadata::or_else` monoid laws (left/right identity with `DerivedMetadata::empty()`, associativity), explicit user-override precedence, and totality of `MetadataDerivers::resolve` across arbitrary chains and adversarial paths.
   - Porcelain `-z` generate/parse round-trip across bare stanzas, branches, unborn heads, detached heads, `locked`/`prunable`, and special path characters (spaces, quotes, Unicode, newlines), plus totality (no panics on arbitrary/truncated input).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A stored `BackendId` in `projects.toml` is unknown to an older or custom build. | `Backends::observe` returns `Observation::NoAnswer(BackendNotKnown(id))` -> `ProjectWorkspaces::Unavailable` cleanly without aborting. |
| Machines with Git older than 2.36 lack `--path-format=absolute` or `worktree list --porcelain -z`. | Document Git >= 2.36 requirement; if `git` fails with an unsupported flag exit code, surface `Unavailable(Failed(...))` clearly rather than silently corrupting paths. |
| Changing `projects.json` to `projects.toml` breaks any existing pre-alpha local instance state file. | Accepted per pre-alpha policy; update `docs/guides/web-ui.md`, `pkgs/server/README.md`, and `tests/launch-acceptance/` to reference `projects.toml`. Once post-alpha compatibility is required, a dedicated `mission-control doctor` command will handle diagnosing and repairing setup, config, and data changes. |
| Windows paths inside Git porcelain output use forward slashes while native paths use backslashes. | Normalize every parsed path through `FolderPath::FolderPath(path, platform)` before comparison, deduplication, or FNV-1a digest computation. |
