# Proposal

## Why

Mission Control lists peer workspaces for each project, but it does not discover intent, knowledge, or dictionary sources inside a workspace or attach external mounts. Today, Settings -> **Mounts & Workspaces** and the sidebar mount count display static preview data.

This change adds composed workspace sources across the domain core, configuration loader, server RPC, CLI, and web UI. Each workspace composes auto-discovered in-tree sources with configured `workspace.mounts` under strict trust rules. System and user configuration files can mount external read-only host folders, while project and local files can only declare read-only relative `TreePath` mounts confined inside the workspace root (including symlink containment).

## What Changes

- **Validated wire contracts and command tree (`pkgs/contracts`, `pkgs/contracts/app`):**
  - Add `workspace sources` (`mission-control.workspace.sources`) to the shared command tree in `pkgs/contracts`.
  - Add validated boundary value types in `pkgs/contracts/app`: `SourceId` (deterministic RFC 8141 URN `urn:mc:src:<slug>-<fnv1a32hex>` scoped by workspace and trust scope), `SourceName` (`SourceNameRule`/`SourceNameError`), `AdapterId`, `MountKind`, `TreePath` (normalized relative path of 1 to 256 Unicode scalar values rejecting `\`, `:`, leading `/`, `.`, `..`, empty segments, and control characters via `TreePathRule`/`TreePathError`), and `ConfigOrigin`.
  - Add discriminated unions in `pkgs/contracts/app`: `InTreeLocation` (`WorkspaceRoot | Subpath(TreePath)`), `SourceRole` (`Intent | KnowledgeBase | Dictionary | Policy`), `SourceAccess` (`ReadOnly | ReadWrite`), `TrustTier` (`ProjectMount | LocalMount | UserMount | SystemMount`), `InTreeStatus` (`Available | EscapesWorkspace | Unavailable(String)`), `ResolvedMountStatus` (`Available | Missing | Unavailable(String)`), `MountRefusalReason` (`InvalidPath(TreePathError) | WriteAccessNotAllowed | EscapesWorkspace | ShadowsTrustedMount | UnknownMountKind(MountKind) | InvalidEntry(String)`), `MountedSource` (`Resolved(ResolvedMount) | Refused(RefusedMount)`), `WorkspaceSource` (`InTree(InTreeSource) | Mounted(MountedSource)`), `SourceProblem` (`ConfigReadFailed | ConfigParseFailed | ConfigTooLarge | InvalidMountName`), and `WorkspaceSources`.
  - Add RPC command `list_workspace_sources : Command[WorkspaceRef, WorkspaceSources]`.
- **Pure composed source core and layered config (`pkgs/server/core`, `pkgs/server`):**
  - **BREAKING (library API):** Extend `pub(all) enum Inquiry[T]` (`pkgs/server/core`) with `ReadFile(FolderPath, (FileText) -> Inquiry[T])` and `RealPath(FolderPath, (RealPathAnswer) -> Inquiry[T])`, and add matching methods `read_file` (capped at 1 MiB) and `real_path` to `pub(open) trait Machine` (`pkgs/server`).
  - Add `"moonrockz/moon-lander-config@0.17.0"` to `pkgs/server/moon.mod` so `pkgs/server/core` owns one 4-target `workspace.mounts` parser and trust evaluator shared with `apps/cli/settings`.
  - Load trusted (`System`, `User`) and workspace (`Project`, `Local`) layers separately without merging a mount table across trust boundaries, enforcing symlink containment via `Inquiry::RealPath` and rejecting lower-trust name shadowing (`ShadowsTrustedMount`).
  - Add open-closed traits `pub(open) trait SourceAdapter` (`SourceAdapters` with `OpenSpecSourceAdapter`, `OkfSourceAdapter`, and `DictionarySourceAdapter`) and `pub(open) trait MountProvider` (`MountProviders` with `LocalFolderMountProvider`).
  - Pass explicit `HostEnv` into `ServerRuntime` and wire the `list_workspace_sources` RPC handler in `pkgs/server`.
- **CLI inspection and JSONL schema (`apps/cli`, `apps/cli/settings`):**
  - Reuse the shared `pkgs/server/core` mount config loader in `apps/cli/settings` and display `workspace.mounts` entries and origins in `mission-control config show`.
  - Add `mission-control workspace sources [<workspace>]` (text and `--format jsonl`) writing `workspace.source` and `workspace.source.problem` records backed by `apps/cli/schemas/workspace.source/0.1.json` and `apps/cli/schemas/workspace.source.problem/0.1.json`.
- **Live Mounts UI (`apps/web`, `pkgs/server/ui/bundle.mbt`):**
  - Fetch `list_workspace_sources` when the active workspace changes or when Settings -> **Mounts & Workspaces** opens.
  - Replace the static preview stub in Settings -> **Mounts & Workspaces** and its rail badge (`"Preview"`) with live in-tree sources, mounts, trust tiers, origins, refusal diagnostics, and config problems.
  - Show the live available mounted source count on the active 3-row sidebar workspace card once loaded (and omit fake mount counts on inactive sibling cards), then regenerate `pkgs/server/ui/bundle.mbt`.

### Out of Scope

- Reading, parsing, or indexing document contents inside discovered sources (`openspec-adapter` `moonbase-149.5`, `rdf-core` `moonbase-149.3`, `data-dictionary` `moonbase-149.6`).
- Filesystem watching or push events for source changes (deferred until a live watcher exists).
- Remote network mount providers (Git URL, HTTP, OCI); only `LocalFolderMountProvider` (`kind = "folder"`) ships here.
- Editing mount files from the web UI, Git worktree lifecycle (`workspace-lifecycle` `moonbase-149.2`), `mission-control doctor` (`moonbase-149.8`), or removing the `Mockup` status bar chip (`scorecards-and-sdlc` `moonbase-149.7`).

## Capabilities

### New Capabilities
- `app/workspace-sources`: Composed workspace source discovery, workspace-scoped `urn:mc:src:` identity, `TreePath` and symlink confinement, layered mount trust rules, name-collision refusal, and structured config problems.

### Modified Capabilities
- `cli/configuration`: Read `workspace.mounts` from TOML/YAML configuration layers, enforce read-only relative `TreePath` rules on `Project`/`Local` layers, and show mounts and origins in `config show`.
- `cli/workspace`: Add `mission-control workspace sources [<workspace>]` supporting `<workspace>` and `<project>/<workspace>` resolution in text and JSONL modes.
- `cli/jsonl-output`: Add the `workspace.source` and `workspace.source.problem` record types and their `0.1` JSON Schemas.
- `contracts/commands`: Add `workspace sources` (`mission-control.workspace.sources`) to the command tree and `list_workspace_sources` to shared app commands.
- `app/workspace-shell`: Wire live `list_workspace_sources` into Settings -> **Mounts & Workspaces**, its rail badge, and the active 3-row sidebar workspace card.

## Tracking

- Beads parent epic: `moonbase-149` (*Live workspace platform roadmap (post workspace-model)*)
- Beads issue: `moonbase-149.1` (*OpenSpec: workspace-sources (composed workspace sources & mounts)*)
- Known unrelated macOS server process test bug: `moonbase-bpt`

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-contracts` (`pkgs/contracts`, `pkgs/contracts/app`): `workspace sources` command tree entry, validated source/mount wire types and discriminated unions, and `list_workspace_sources`.
  - `moonrockz/mission-control-server` (`pkgs/server/core`, `pkgs/server`): new `"moonrockz/moon-lander-config@0.17.0"` dependency, **BREAKING** `Inquiry::ReadFile` / `Inquiry::RealPath` and `Machine::read_file` / `Machine::real_path`, `HostEnv` on `ServerRuntime`, pure source composer, shared layered `workspace.mounts` evaluator, built-in `SourceAdapter`s and `LocalFolderMountProvider`, RPC handler, and regenerated `pkgs/server/ui/bundle.mbt`.
  - `moonrockz/mission-control-cli` (`apps/cli`, `apps/cli/settings`): `workspace.mounts` decoding via `pkgs/server/core`, `config show` display (excluding `workspace.mounts.*` from cross-tier merged output), `mission-control workspace sources`, and `apps/cli/schemas/workspace.source/0.1.json` + `apps/cli/schemas/workspace.source.problem/0.1.json`.
  - `moonrockz/mission-control-web` (`apps/web`): `SourcesLoad` state, live Settings -> **Mounts & Workspaces** view and rail badge, live active-workspace mount count on 3-row sidebar cards, and `pkg.generated.mbti`.
- **Unpublished test suites affected:**
  - `tests/workspace-laws/` (4-target), `tests/workspace-acceptance/` (`native+wasm`), `tests/cli-laws/`, `tests/cli-acceptance/`, and `tests/launch-browser/launch.spec.cjs`.
- **No changes to:** `pkgs/mdc`, `pkgs/ears`, `pkgs/okf`, `pkgs/rego`, `apps/desktop`, `apps/desktop-host`, `apps/openspec-ext`, or `apps/tools`.
