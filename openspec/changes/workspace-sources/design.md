# Design

## Context

See [proposal.md](proposal.md) for motivation and affected published modules.

`workspace-model` established three separated layers: validated JSON wire types in `pkgs/contracts/app`, a pure 4-target core business model driven by `Inquiry[T]` and open traits in `pkgs/server/core`, and an async `Machine` I/O shell in `pkgs/server` (`native` and `wasm`). Configuration in `apps/cli/settings` uses `moon-lander-config@0.17.0` to load TOML (preferred) and YAML layers across `system -> user -> project -> local`. `AppConfig::load` (`apps/cli/settings/app_settings.mbt`) already loads trusted own files separately from untrusted project files so a cloned repository cannot inject app settings. `pkgs/server/real_folder.mbt` already uses `@fs.realpath` on native targets.

## Goals / Non-Goals

**Goals:**
- Keep validated wire DTOs (`pkgs/contracts/app`) separate from pure 4-target core domain models (`pkgs/server/core`) via explicit `to_wire` mappers.
- Make illegal source and mount states unrepresentable: split `MountedSource` into `Resolved` and `Refused`, give `InTreeSource` its own `InTreeStatus`, and represent root vs nested paths via `InTreeLocation`.
- Enforce workspace confinement by construction on both lexical paths (`TreePath`) and canonical filesystem paths (`Inquiry::RealPath` symlink containment check).
- Keep one shared 4-target `workspace.mounts` config parser in `pkgs/server/core` used by both `pkgs/server` and `apps/cli/settings`, without merging mount tables across trust boundaries.
- Keep in-tree discovery (`SourceAdapter`) and mount resolution (`MountProvider`) open for extension over `Inquiry[T]`.
- Surface every refusal, missing target, and unreadable config file in `WorkspaceSources` without failing workspace inspection.

**Non-Goals:**
- Parsing OpenSpec, OKF, or RDF document contents (owned by `openspec-adapter`, `rdf-core`, and `data-dictionary`).
- Filesystem watching or push events for source edits (no `workspace_sources_changed` event in this change).
- Remote network mount providers (only `LocalFolderMountProvider` ships in this change).
- Editing configuration files from the web UI.

## Decisions

Follow one worked example through the pipeline. A developer opens the `payments` Git workspace at `/code/payments` (workspace URN `urn:mc:ws:payments-a1b2c3d4`). The folder contains `openspec/`, `docs/index.md`, and `.mission-control/dictionary/`. The user's `~/.config/mission-control/mission-control.toml` mounts `/org/pci-kb` as `org-kb` (`role = "knowledge-base"`). The repository's `mission-control.toml` declares three mounts: `shared-glossary` at `shared/glossary` (`role = "dictionary"`), `symlink-escape` at `shared/link` (a symlink pointing to `/etc`), and `org-kb` at `local-kb` (attempting to shadow the user mount).

When `list_workspace_sources` runs, the core discovers the three in-tree sources, loads the trusted and workspace config layers separately, verifies real paths via `Inquiry::RealPath`, resolves `org-kb` (`UserMount`, `Available`) and `shared-glossary` (`ProjectMount`, `Available`), refuses `symlink-escape` (`Refused(EscapesWorkspace)`) and the colliding project `org-kb` (`Refused(ShadowsTrustedMount)`), and returns one immutable `WorkspaceSources` reply.

### Data flow across trust boundaries

```mermaid
flowchart LR
  SysUser["System & User Config<br/>(FileRole::System / Global)"] --> Trusted["Trusted Mounts<br/>(SystemMount / UserMount)"]
  ProjLoc["Project & Local Config<br/>(searched from workspace.root)"] --> Untrusted["Confined Mounts<br/>(ProjectMount / LocalMount)"]
  Trusted --> Eval["Pure Composer & Trust Evaluator<br/>(pkgs/server/core via Inquiry[T])"]
  Untrusted --> Eval
  Adapters["SourceAdapters<br/>(openspec, okf, dictionary)"] --> Eval
  Eval --> Machine["Machine I/O<br/>(Look, Names, ReadFile, RealPath)"]
  Machine --> Eval
  Eval --> Wire["WorkspaceSources Wire DTO<br/>(list_workspace_sources)"]
  Wire --> CLI["CLI: workspace sources"]
  Wire --> Web["Web: Settings Mounts & Sidebar"]
```

### SRC-1. Single ownership of boundary types and unrepresentable invalid states (`pkgs/contracts/app` & `pkgs/server/core`)

Following the pattern used for `BackendId` and `WorkspaceId` in `pkgs/contracts/app/workspace.mbt`, `pkgs/contracts/app` owns the shared validated boundary value types (with `ToJson`/`FromJson`), while `pkgs/server/core` imports them as `@app.*` and wraps canonical `FolderPath` values in pure core types (`DomainInTreeSource`, `DomainMountedSource`, `DomainWorkspaceSources`, `MountSpec`) with zero JSON/TOML traits.

Validated boundary value types (`pkgs/contracts/app`):
- `SourceId`: RFC 8141 URN `urn:mc:src:<slug>-<fnv1a32hex>`. `<slug>` is the lowercase ASCII alphanumeric and `-` slug of `SourceName` (fallback `"source"`). The 8-hex FNV-1a digest hashes:
  - In-tree: `"{workspace_id}|in-tree|{adapter}|{location}"` (implicit `"in-tree"` trust scope)
  - Mounted: `"{workspace_id}|mount|{trust_tier}|{kind_or_unknown}|{name}"` (using `"unknown"` when `RefusedMount.kind` is `None`)
  Scoping by `workspace_id` and trust scope guarantees unique RDF IRIs across peer worktrees and across shadowed mounts.
- `SourceName`: 1..64 of `a-z`, `0-9`, `.`, `_`, `-`; starts with `a-z` or `0-9`. Reports failures with `SourceNameRule` (`Empty | TooLong | InvalidStart | InvalidChar`) wrapped in `SourceNameError::InvalidSourceName(text~ : String, rule~ : SourceNameRule)`.
- `AdapterId` and `MountKind`: 1..64 of `a-z`, `0-9`, `-`; starts with `a-z` or `0-9` (using the same rule-enum + `text~`/`rule~` error shape as `BackendIdError`).
- `ConfigOrigin`: non-empty trimmed single-line path or file label (1..512 Unicode scalar values, no control characters).
- `TreePath`: normalized relative path confined to a workspace root (1..256 Unicode scalar values). `TreePath::TreePath(raw : String) -> TreePath raise TreePathError` reports `InvalidTreePath(text~ : String, rule~ : TreePathRule)` where `TreePathRule` enforces:
  - Rejects empty text (`Empty`) and length > 256 Unicode scalar values (`TooLong`).
  - Rejects any control character (`ControlChar`).
  - Rejects `\` in any position (`BackslashNotAllowed`) and `:` in any position (`ColonNotAllowed`) on all platforms so Windows traversal (`shared\..\..\secrets`) and drive prefixes (`C:foo`) are impossible.
  - Rejects leading `/` (`AbsolutePath`), empty segments `//` (`EmptySegment`), `.` segments (`DotSegment`), and `..` segments (`PathTraversal`).
- `InTreeLocation`: `WorkspaceRoot | Subpath(TreePath)` (allows an OKF `index.md` at the workspace root without allowing empty `TreePath`).

Discriminated unions (`pkgs/contracts/app`):
```moonbit
pub(all) enum SourceRole { Intent; KnowledgeBase; Dictionary; Policy }
pub(all) enum SourceAccess { ReadOnly; ReadWrite }
pub(all) enum TrustTier { ProjectMount; LocalMount; UserMount; SystemMount }
pub(all) enum InTreeStatus { Available; EscapesWorkspace; Unavailable(String) }
pub(all) enum ResolvedMountStatus { Available; Missing; Unavailable(String) }

pub(all) enum MountRefusalReason {
  InvalidPath(TreePathError)
  WriteAccessNotAllowed
  EscapesWorkspace
  ShadowsTrustedMount
  UnknownMountKind(MountKind)
  InvalidEntry(String)
}

pub(all) struct InTreeSource {
  id : SourceId
  name : SourceName
  adapter : AdapterId
  role : SourceRole
  location : InTreeLocation
  path : String
  access : SourceAccess
  status : InTreeStatus
}

pub(all) struct ResolvedMount {
  id : SourceId
  name : SourceName
  kind : MountKind
  role : SourceRole
  target : String
  resolved_path : String
  access : SourceAccess
  trust : TrustTier
  origin : ConfigOrigin
  status : ResolvedMountStatus
}

pub(all) struct RefusedMount {
  id : SourceId
  name : SourceName
  kind : MountKind?
  role : SourceRole?
  target : String?
  trust : TrustTier
  origin : ConfigOrigin
  reason : MountRefusalReason
}

pub(all) enum MountedSource {
  Resolved(ResolvedMount)
  Refused(RefusedMount)
}

pub(all) enum WorkspaceSource {
  InTree(InTreeSource)
  Mounted(MountedSource)
}

pub(all) enum SourceProblem {
  ConfigReadFailed(origin~ : ConfigOrigin, reason~ : String)
  ConfigParseFailed(origin~ : ConfigOrigin, reason~ : String)
  ConfigTooLarge(origin~ : ConfigOrigin)
  InvalidMountName(origin~ : ConfigOrigin, name~ : String, rule~ : SourceNameRule)
}

pub(all) struct WorkspaceSources {
  workspace : WorkspaceId
  sources : ReadOnlyArray[WorkspaceSource]
  problems : ReadOnlyArray[SourceProblem]
}
```

In `pkgs/server/core`, `MountTarget` is `Relative(TreePath) | HostPath(FolderPath)` and `MountSpec` carries `{ name, kind, role, target, access, trust, origin }`. Because `ResolvedMount` always carries a resolved `FolderPath` and `RefusedMount` carries none, an available mount without a root or a refused mount with a root is unrepresentable.

**Alternative considered:** One flat `MountedSource` struct with `resolved_root : FolderPath?` and shared `SourceStatus`. Rejected because it allowed impossible states (`Refused` with a resolved root, or `InTreeSource` marked `Refused`).

### SRC-2. Open-closed `SourceAdapter` & `MountProvider` traits and `Inquiry` extensions (`pkgs/server/core`, `pkgs/server`)

Extend `Inquiry[T]` (`pkgs/server/core/inquiry.mbt`) with two steps answered by `Machine` (`pkgs/server/machine.mbt`):
- `ReadFile(FolderPath, (FileText) -> Inquiry[T])`, where `FileText = Found(String) | Missing | TooLarge | TimedOut | Failed(String)`. `RealMachine::read_file` caps reads at 1 MiB under `MachineTimeout`.
- `RealPath(FolderPath, (RealPathAnswer) -> Inquiry[T])`, where `RealPathAnswer = Resolved(FolderPath) | Missing | TimedOut | Failed(String)`. `RealMachine::real_path` uses `@fs.realpath` under `MachineTimeout`, matching `pkgs/server/real_folder.mbt`.

Open registries in `pkgs/server/core`:
```moonbit
/// Workspace root availability resolved once before running adapters and providers.
pub(all) enum WorkspaceRoot {
  Present(root~ : FolderPath, real~ : FolderPath)
  Missing(root~ : FolderPath)
  Unavailable(root~ : FolderPath, reason~ : String)
}

pub(open) trait SourceAdapter {
  fn id(Self) -> @app.AdapterId
  fn discover(
    Self,
    workspace_id : @app.WorkspaceId,
    workspace_root : FolderPath,
    real_root : FolderPath,
  ) -> Inquiry[ReadOnlyArray[DomainInTreeSource]]
}

pub(open) trait MountProvider {
  fn kind(Self) -> @app.MountKind
  fn resolve(
    Self,
    workspace_id : @app.WorkspaceId,
    workspace_root : WorkspaceRoot,
    spec : MountSpec,
  ) -> Inquiry[DomainMountedSource]
}
```

Before running adapters or providers, the composer probes `workspace_root` with `RealPath(workspace_root)` to construct `WorkspaceRoot`:
- `Resolved(real)` -> `Present(root~, real~)` (in-tree adapters run with both canonical paths guaranteed).
- `Missing` -> `Missing(root~)` (in-tree adapters are skipped; trusted external mounts still resolve).
- `TimedOut` -> `Unavailable(root~, reason="resolving workspace real path timed out")` and `Failed(msg)` -> `Unavailable(root~, reason=msg)` (in-tree adapters are skipped; trusted external mounts still resolve, while relative mounts report `Unavailable(reason)`).

Add `FolderPath::join_tree(self : FolderPath, path : @app.TreePath) -> FolderPath` inside `pkgs/server/core` (delegating to `FolderPath::join`) and use existing inclusive `FolderPath::contains` (`pkgs/server/core/folder_path.mbt`) for containment checks.

Built-in adapters and providers:
1. `OpenSpecSourceAdapter` (`"openspec"`): probes `openspec` via `Look` and `RealPath`. If `real_root.contains(real_target)` holds, emits `Available`; if it fails, emits `InTreeStatus::EscapesWorkspace` keeping only the lexical path (`workspace_root/openspec`, never the external real path); if `RealPath` times out or fails, emits `Unavailable(reason)`.
2. `OkfSourceAdapter` (`"okf"`): probes root `index.md` (`WorkspaceRoot`) and scans at most 64 non-hidden top-level subdirectories (skipping names starting with `.`) for `index.md`, applying the same `real_root.contains(real_target)` check and `InTreeStatus::EscapesWorkspace` rule with lexical path only.
3. `DictionarySourceAdapter` (`"dictionary"`): probes `.mission-control/dictionary` via `Look` and `RealPath` containment with the same `InTreeStatus::EscapesWorkspace` rule (avoiding false positives from generic top-level `dictionary/` code folders).
4. `LocalFolderMountProvider` (`"folder"`):
   - For `ProjectMount` and `LocalMount` (which always carry `MountTarget::Relative(tree_path)`): when `workspace_root` is `Present(root~, real~)`, computes `target = root.join_tree(tree_path)`, probes via `Look` and `RealPath`, and checks `real.contains(real_target)`. If containment fails (for example a committed symlink `shared/glossary -> /etc`), returns `Refused(EscapesWorkspace)` with no resolved path. When `workspace_root` is `Missing`, returns `Resolved(Missing)`; when `Unavailable(reason~)`, returns `Resolved(Unavailable(reason))`.
   - For `UserMount` and `SystemMount`: `HostPath(folder)` resolves via `Look` regardless of `WorkspaceRoot` (`Folder -> Available`, `Missing -> Missing`, `File | TimedOut | Failed -> Unavailable`). `Relative(tree_path)` resolves against `root.join_tree(tree_path)` when `Present`, `Missing` when `Missing`, or `Unavailable` when `Unavailable`.

`FakeMachine` (`pkgs/server`, `native` and `wasm`) scripts `read_file` and `real_path` identically to `look` and `names`, so `tests/workspace-acceptance/` (`native` and `wasm`) tests symlink escapes, oversized files, and layered configs without touching the host filesystem. Pure unit and law tests in `pkgs/contracts`, `pkgs/server/core`, `apps/cli/settings`, and `tests/workspace-laws/` run on all four targets (`wasm`, `wasm-gc`, `js`, `native`).

### SRC-3. Separate trust-layer loading for `workspace.mounts` (`pkgs/server/core`, `apps/cli/settings`)

Add `"moonrockz/moon-lander-config@0.17.0"` to `pkgs/server/moon.mod` and place the shared 4-target `workspace.mounts` loader in `pkgs/server/core/mount_config.mbt`. Both `pkgs/server` and `apps/cli/settings` call this single implementation.

Design rules:
1. **No cross-boundary merging:** `moon-lander-config` merges tables field by field. To prevent a cloned repository file from overwriting `path` or `access` on a user mount, the loader evaluates trusted host files separately from workspace-discovered files (following `AppConfig::load` in `apps/cli/settings/app_settings.mbt`). Every file discovered from `workspace_root` is untrusted, including `UserOverride` (`mission-control.user.toml`), because a repository can commit it:
   - `FileRole::System` -> `TrustTier::SystemMount`
   - `FileRole::Global | Explicit` -> `TrustTier::UserMount`
   - `FileRole::Workspace | Member | Legacy | EnvironmentFile | ProfileFile` (found from `workspace_root` upward, never the server's working directory) -> `TrustTier::ProjectMount`
   - `FileRole::LocalOverride | UserOverride` (found from `workspace_root`) -> `TrustTier::LocalMount`
2. **Explicit host environment on `ServerRuntime`:** Add `host_env : @core.HostEnv` (platform, system config dir, user config dir, and env snapshot) to `ServerRuntime`, populated once in `serve` and injected in tests.
3. **File-only configuration (no env mount tier) and `config show` isolation:** `workspace.mounts` is read only from configuration files; `MISSION_CONTROL__WORKSPACE__MOUNTS__*` environment variables are ignored. In `apps/cli/settings`, `config show` excludes `workspace.mounts.*` keys from the generic merged `all_files()` setting display and prints `workspace.mounts.*` solely from the separate trust-layer loader so cross-tier merged or env-injected mount keys never appear.
4. **No collision with `moon-lander-config` workspaces feature:** `moon-lander-config` reserves `workspace.members`, `workspace.exclude`, and `workspace.default_member` only when its optional workspaces feature is enabled. Mission Control leaves that feature disabled; `workspace.mounts` does not collide with it.
5. **Entry validation and trust precedence:**
   - Mount table keys failing `SourceName` validation emit `SourceProblem::InvalidMountName(origin~, name~, rule~)` without aborting the remaining entries.
   - Required keys per `[workspace.mounts.<name>]`: `kind`, `role`, `path`. Optional key: `access` (default `"read-only"`).
   - Unknown keys inside a mount table produce a warning in `config show` (continuing) and are ignored on valid entries; missing required keys or invalid `role`/`access` values produce `Refused(InvalidEntry(...))` in workspace inspection and exit 1 in `config show`.
   - `ProjectMount` and `LocalMount` entries require `access = ReadOnly` and a valid relative `TreePath` (else `Refused(WriteAccessNotAllowed)` or `Refused(InvalidPath(TreePathError))`).
   - Within trusted layers, `UserMount` replaces a `SystemMount` of the same `SourceName`. Within workspace layers, `LocalMount` replaces a `ProjectMount` of the same `SourceName`. If a `ProjectMount` or `LocalMount` reuses a `SourceName` already defined by `SystemMount` or `UserMount`, the trusted mount stays active and the lower-trust entry is appended as `Refused(ShadowsTrustedMount)`.
   - Unreadable, malformed, or >1 MiB config files append a `SourceProblem` to `WorkspaceSources.problems` without aborting the remaining layers.

### SRC-4. Server RPC, CLI `workspace sources`, and JSONL schemas

- `pkgs/contracts`: Add `sources` under `workspace` (`mission-control.workspace.sources`) while preserving the existing `Command tree` clauses.
- `pkgs/contracts/app`: Add `list_workspace_sources : Command[WorkspaceRef, WorkspaceSources]`.
- `pkgs/server`: Implement `list_workspace_sources`:
  - Unknown project or unknown workspace URN -> refuse with an error naming the identifier.
  - Workspace whose folder is `Missing` or `RealPath` failed -> skip in-tree discovery, still evaluate trusted external mounts via `WorkspaceRoot::Missing`/`Unavailable`, and return `WorkspaceSources` without error.
  - Present workspace -> run `SourceAdapters`, `MountProviders`, and layered config via `Machine`.
- `apps/cli`: Add `mission-control workspace sources [<workspace>]` (accepting `<workspace>` or `<project>/<workspace>`, defaulting to current directory's workspace). In text mode, print ID/short ID, name, role, trust tier, access, status, and path/refusal reason on stdout, and print each entry of `problems` on stderr. In `--format jsonl` mode, write one `workspace.source` record per source matching `apps/cli/schemas/workspace.source/0.1.json`, and one `workspace.source.problem` record per problem matching `apps/cli/schemas/workspace.source.problem/0.1.json`. Exits with 0 when the workspace resolves (even if individual mounts are `Missing`/`Refused` or `problems` is non-empty), and exits with 1 only when the project or workspace cannot be resolved.

### SRC-5. Live Settings -> Mounts & Workspaces and honest sidebar mount counts (`apps/web`)

- Add `SourcesLoad` (`Idle | Loading | Ready(@app.WorkspaceSources) | Failed(String)`) per `@app.WorkspaceId` in `apps/web/model.mbt`.
- Dispatch `list_workspace_sources` whenever the active workspace becomes populated or changes, and on every open of Settings -> **Mounts & Workspaces** so edits to `mission-control.toml` appear immediately on reopen.
- Update Settings rail badge (`apps/web/view_settings.mbt`) from `"Preview"` to the live total source count (`"{n} sources"`) when `Ready`, `"Loading…"` while loading, or `"—"` when no workspace is open.
- Replace the static `Mounts` tab in `apps/web/view_settings.mbt` with live **In-Tree Sources**, **Configured Mounts** (with trust tier badge, access pill, status pill, origin file, and `.mc-warning` refusal reason), **Configuration Problems** (when non-empty), empty-mount `mission-control.toml` guidance, and loading/error/no-workspace states.
- On 3-row sidebar workspace cards (`apps/web/view.mbt`), show the live available mounted source count from `SourcesLoad::Ready` on the active card and omit the preview `mounted_sources` count on cards whose live sources have not loaded, eliminating mixed real and fake counts.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| TOCTOU race between `RealPath` check and a later file read in follow-on changes | `workspace-sources` inspects metadata only and returns canonical `resolved_path`; follow-on content readers (`openspec-adapter`, `data-dictionary`) re-verify containment on open. |
| Scanning deeply nested directories on slow network filesystems | `OkfSourceAdapter` inspects only root `index.md` and at most 64 non-hidden top-level subdirectories; every `Machine` call runs detached under `MachineTimeout`. |
| Adding `moon-lander-config` to `pkgs/server/moon.mod` widens server dependencies | `moon-lander-config` is already a pure 4-target repository dependency in `apps/cli/moon.mod`; sharing it in `pkgs/server/core` prevents config-parser drift between CLI and server. |
| Breaking change to `Inquiry[T]` and `Machine` affects downstream implementers | Mission Control is pre-alpha (`0.6.0`), and both types are explicitly marked **BREAKING** in [proposal.md](proposal.md). |
