# Design

## Context

See [proposal.md](proposal.md) for the reasons for this change. The requirements are in [specs/app/bundle-discovery/spec.md](specs/app/bundle-discovery/spec.md), [specs/app/workspace-sources/spec.md](specs/app/workspace-sources/spec.md) and [specs/cli/jsonl-output/spec.md](specs/cli/jsonl-output/spec.md).

Observed current state:

- `pkgs/server/core/workspace_sources.mbt` has the open trait `SourceAdapter` (`id`, `discover`) and the registry `SourceAdapters`, which refuses duplicate ids. `default_source_adapters()` gives `OpenSpecSourceAdapter`, `OkfSourceAdapter` and `DictionarySourceAdapter`. `compose_workspace_sources` runs the adapters, then resolves mounts with the `MountProvider` registry, and gives `DomainWorkspaceSources`.
- `OkfSourceAdapter` uses `Look` on `index.md` at the root and in up to 64 top-level folders (not hidden, not `openspec`). It does not read the file. It gives in-tree sources with `role = KnowledgeBase` and `adapter = okf`.
- All file access in the core goes through the pure `Inquiry` steps (`Look`, `Names`, `ReadFile`, `RealPath`). The machine runs them. Tests run them against fake trees.
- Mounts come from `[workspace.mounts.<name>]` in the `mission-control.toml` layers that `moon-lander-config` merges (System, User, Project, Local), with the trust rules of `mount_config.mbt`.
- `moonrockz/okf` exposes `split_header` and `scan_entries`, so another package can read the `okf_version` key with the same rule as `@okf.discover`.
- Consumers of in-tree knowledge base sources: the web Knowledge Base source cards (`apps/web/knowledge`, `apps/web/state`), the CLI `workspace sources` output and its `workspace.source/0.1` schema, the source laws and acceptance tests, and the Data Dictionary loader of the next change.

Constraints: pure four-target core; open-closed traits; smart constructors and closed enums; immutable values; DTOs separate from domain types; all artifacts in ASD-STE100.

## Goals / Non-Goals

**Goals:**

- One contract for discovery strategies, which a later strategy can implement without changes to the composer.
- A correct list of OKF bundles at all depths, and folder bundles from configuration and from the legacy rule.
- One bundle model for in-tree bundles and for bundles in mounts.

**Non-Goals:**

- Plugin strategies. The trait keeps this open (see DISC-1).
- Changes to `@okf.discover` or to OKF validation.
- A user interface to edit `[workspace.bundles]` or `[workspace.discovery]`.

## Decisions

**Worked example.** The workspace `/code/payments` and the user mount `org-kb`:

```text
/code/payments/
  mission-control.toml         [workspace.bundles.glossary] path = "glossary"
  openspec/                    (intent source)
  glossary/                    (no index.md)
  notes/index.md               (no okf_version)
  kb/finance/index.md          (okf_version: "0.3")
  kb/finance/fx/index.md       (okf_version: "0.3", inside kb/finance)
  node_modules/x/index.md      (okf_version, skipped)
/org/kb/                       (user mount org-kb, role knowledge-base, read-only)
  bundles/fx/index.md          (okf_version: "0.3")
```

#### Discovery flow

```mermaid
flowchart LR
  CFG["mission-control.toml layers\n[workspace.bundles], [workspace.discovery]"] --> PLAN["Discovery plan\n(DISC-4)"]
  SRC["compose_workspace_sources\n(mounts resolved)"] --> SCOPES["Scopes: workspace root,\nknowledge base mount roots"]
  PLAN --> RUN["Run enabled strategies\nin each scope (DISC-1, DISC-2)"]
  SCOPES --> RUN
  RUN --> MERGE["Merge by (scope, location),\nkeep strategy order (DISC-3)"]
  MERGE --> KIND["Read index.md frontmatter,\nset kind (DISC-3)"]
  KIND --> IDS["Ids, access, status\n(DISC-5)"]
  IDS --> WIRE["WorkspaceSource::Bundle\n(CON-1)"]
```

The [discovery flow](#discovery-flow) shows the stages. The server reads the configuration into a plan. It runs the enabled strategies in each scope, merges the results, sets the kind of each bundle from its `index.md`, gives ids and status, and adds the bundles to the workspace source list.

### DISC-1. A strategy trait and a strategy list

A new file `pkgs/server/core/bundle_discovery.mbt` holds the contract:

```moonbit
pub(open) trait BundleDiscoveryStrategy {
  fn id(Self) -> @app.StrategyId
  fn discover(Self, DiscoveryScope) -> Inquiry[DiscoveryResult]
}
```

- `DiscoveryResult` is an immutable record with `candidates : ReadOnlyArray[BundleCandidate]` and `problems : ReadOnlyArray[DiscoveryProblem]`. A record, not a pair, so that a later field (for example timing) does not break implementations. `DiscoveryProblem` has the cases `LimitReached(limit~ : DiscoveryLimit)` and `ScopeUnreadable(reason~ : String)`. The composer adds the strategy id and the scope, and maps each one to a `SourceProblem` (CON-1).
- A strategy that reaches a limit keeps the candidates that it found before the limit.

- `StrategyId` is a contract type with a smart constructor (lower-case kebab case, 1 to 64 characters) and the constants `declared()`, `okf_scan()` and `legacy()`.
- `DiscoveryScope` is an immutable record: the container (`Workspace` or `Mount(SourceId)`), the scope root `FolderPath`, its real path, the scope kind (workspace or mount), and the declared roots that apply to this scope.
- `BundleCandidate` is the location in the scope (`Root` or `Subpath(TreePath)`). The composer records the id of the strategy that ran, so a strategy cannot report a candidate in the name of a different strategy.
- `DiscoveryLimit` is a closed contract enum that tells which limit a strategy reached: `Folders(Int)` (the `okf-scan` folder count, 8,192), `Depth(Int)` (the `okf-scan` depth, 32) or `Names(Int)` (the `legacy` top-level names, 64).
- `BundleDiscoveryStrategies` is the ordered registry. Its constructor refuses duplicate ids with `DuplicateStrategy(StrategyId)`, as `SourceAdapters` does. `default_bundle_strategies()` gives `declared`, `okf-scan` and `legacy`.

A strategy only finds candidate folders. It does not set the kind, the id or the status. The composer does those once for all strategies (DISC-3, DISC-5). Thus a new strategy cannot give a wrong kind, and the rules for ids and containment stay in one place.

Strategies get their settings when they are built (for example, `DeclaredRootsStrategy` gets nothing, because the scope carries the declared roots). Thus `discover` stays a pure function of the scope.

Alternatives considered (from the conversation): moon-lander `mediator` topics give no reply, so the results need shared mutable state; moon-lander `plugins` are async and do not run WebAssembly on all four targets. Both rejected for now. A later `PluginStrategy` can implement this trait and call a plugin from the shell.

### DISC-2. The three built-in strategies

| Strategy | Scope root | Below the root | Limits |
| --- | --- | --- | --- |
| `declared` | In a mount scope: always the root | In the workspace scope: each declared root of the plan | none |
| `okf-scan` | the root, when its `index.md` declares `okf_version` | walk each folder at each depth; report a folder whose `index.md` declares `okf_version`; do not go into a reported folder | depth 32, 8,192 folders for each scope, then one problem |
| `legacy` | the root, when it has `index.md` | top-level folders with `index.md`, sorted, at most 64, not hidden; in the workspace scope also not `openspec` | 64 folders |

`okf-scan` skips hidden entries, `node_modules`, `_build` and `target`, and checks the real path of each folder against the real path of the scope root before it reads in it. It reads `index.md` with `ReadFile` (1 MiB cap) and parses the frontmatter with `@okf.split_header` and `@okf.scan_entries`. It reads only `index.md` files.

`legacy` keeps today's behavior of `OkfSourceAdapter`, so workspaces with older bundles show the same folders as before. It uses `Look`, as today, and the composer reads `index.md` later only to set the kind.

In the example, `declared` gives `glossary` in the workspace scope and the root in the `org-kb` scope. `okf-scan` gives `kb/finance` (not `kb/finance/fx`, not `node_modules/x`) and `bundles/fx` in `org-kb`. `legacy` gives `notes` in the workspace scope.

### DISC-3. Merge and kind

The composer groups the candidates by `(container, location)`. Each group becomes one bundle with the ids of the strategies that gave it, in registry order. The composer then reads the `index.md` of each bundle folder (when the folder is contained) and sets the kind:

- `Okf(version)` when the frontmatter has `okf_version`. The version is the text as written, kept as `@okf.OkfVersion`'s string form, so unknown versions such as `0.4` stay visible.
- `Folder` otherwise, also when the folder has no `index.md` or the frontmatter does not parse.

**One bundle for one real folder.** A Project or Local mount points at a folder inside the workspace, for example `shared/kb`. Then the workspace scope and the mount scope can both report the same real folder, such as `shared/kb/finance`. Two bundles for one folder would show twice in the UI and load the same files into two Data Dictionary graphs. Thus, after the kind step, the composer groups contained bundles by real path. When a group has more than one bundle, the composer keeps the bundle in the mount scope, because the mount is the explicit configuration and carries the access mode. The kept bundle gets the strategy ids of the whole group, in registry order. Bundles with the status `EscapesContainer` or `Unavailable` have no real path to compare, so they stay as they are.

Bundles at different locations can overlap, for example a declared `docs/` that contains the OKF bundle `docs/kb/`. Both stay in the list. Bundle discovery does not decide file ownership. Features that read files, such as the Data Dictionary, give each file to the innermost bundle that contains it. The `okf-scan` rule "no OKF bundle inside an OKF bundle" is a rule of that strategy only, because it matches `@okf.discover`.

Alternatives considered: let each strategy set the kind. Two strategies could then give two kinds for one folder. Rejected.

### DISC-4. Configuration

Two new configuration tables. The server reads them from the same files and in the same trust passes as `workspace.mounts` in `load_workspace_mounts` (System, User, then the workspace files Project and Local). It does not read environment variables for them, as for mounts:

```toml
[workspace.bundles.glossary]
path = "glossary"            # relative TreePath inside the workspace

[workspace.discovery]
okf-scan = true              # default true
legacy = true                # default true
```

- `workspace.bundles.<name>`: valid only in the Project and Local layers, because it names a folder of one workspace. An entry in the System or User layer gives `InvalidBundleEntry` with the reason "use a mount for a folder outside the workspace", and the server drops it. Thus a user setting cannot add an `Unavailable` bundle to each workspace on the machine. The name follows the rules of mount names. `path` must parse as a `TreePath`. An entry with an absolute path, an invalid path or an invalid name gives `InvalidBundleEntry(name, origin, reason)`, and the server drops the entry. When Project and Local both declare a name, the Local entry replaces the Project entry.
- `workspace.discovery`: each key is a boolean. A value of another type gives `InvalidDiscoverySetting(key, origin)`, and the value of the next lower layer, or the default, stays. The precedence is Local over Project over User over System.
- `mission-control config show` already lists keys outside `workspace.mounts`, so the new keys show there with no change.

The server builds a `DiscoveryPlan` value (enabled strategies and declared roots) from the configuration once, before the strategies run.

### DISC-5. Identity, access and status

- Id: `source_id_bundle(workspace_id, container, location)` with the same `urn:mc:src:<slug>-<fnv1a32hex>` form as other sources. The hash input has the container key (`in-tree` or the mount id) and the location key, so a bundle in a mount and a bundle at the same path in the workspace get different ids.
- Name: the slug of the last location segment, or of the mount name for a mount root, or `kb-root` for the workspace root.
- Access: `read-write` in the workspace scope, the access of the mount in a mount scope.
- Status: `Available`, `EscapesContainer` (real path outside the scope root, lexical location only), or `Unavailable(reason)` (for example a declared folder that is missing, or a real path that cannot be resolved).

### DISC-6. Composition order

`compose_workspace_sources` keeps its signature for adapters and mounts and gets the strategy registry and the plan as new parameters. The steps:

1. Resolve the workspace root (unchanged).
2. Run the in-tree adapters (`openspec`, `dictionary`). The server removes `OkfSourceAdapter` and the `okf` adapter id. The `legacy` strategy does its rule.
3. Resolve the mounts (unchanged).
4. Build the scopes: the workspace root when present, and each `Resolved` mount with the knowledge base role and status `Available`.
5. Run the strategies in each scope, merge, set kinds, ids and status.
6. Give `DomainWorkspaceSources` with the in-tree sources, the mounted sources, and the bundle sources, in this order. The bundles are sorted by container and location.

In the example, the reply has `openspec` (intent), the `org-kb` mount, and the bundles `glossary` (folder, declared), `kb/finance` (OKF 0.3, okf-scan), `notes` (folder, legacy), `org-kb` root (folder, declared) and `org-kb:bundles/fx` (OKF 0.3, okf-scan).

### CON-1. Wire contract

`pkgs/contracts/app/sources.mbt` gets:

- `WorkspaceSource::Bundle(BundleSource)`, a new variant.
- `BundleSource { id, name, kind : BundleKind, container : BundleContainer, location : BundleLocation, path : String, access, status : BundleStatus, found_by : ReadOnlyArray[StrategyId] }`.
- `BundleKind` (`Okf(version~ : String)`, `Folder`), `BundleContainer` (`Workspace`, `Mount(SourceId)`), `BundleLocation` (`Root`, `Subpath(TreePath)`), `BundleStatus` (`Available`, `EscapesContainer`, `Unavailable(String)`), and `StrategyId`.
- `SourceProblem::InvalidBundleEntry`, `SourceProblem::InvalidDiscoverySetting`, `SourceProblem::DiscoveryLimitReached(strategy, container, limit : DiscoveryLimit)` and `SourceProblem::DiscoveryScopeUnreadable(strategy, container, reason)`. The JSON form of a limit problem has `limit` (the number) and `limit_kind` (`folders`, `depth` or `names`). The doc comment of `SourceProblem` changes from "configuration problems" to "configuration and discovery problems".

The JSON forms follow the style of the existing source types. The server domain gets `DomainBundleSource` with a `FolderPath` and a `to_wire` projection, as for the other sources.

This is a breaking change for consumers that match on `WorkspaceSource` or that look for `role = knowledge-base` on in-tree sources. Each consumer in the repository changes in this change (DISC-7).

### DISC-7. Consumers

- **Web UI**: the Knowledge Base source cards read bundle sources. Each card shows the kind (`OKF 0.3` or `Folder`) and the strategies. Settings → `Mounts & Workspaces` lists bundles under their container. Follow `apps/web/AGENTS.md` and `.agents/skills/ui-design/SKILL.md`.
- **CLI**: `mission-control workspace sources` writes a `workspace.source` record for each bundle with `origin_kind = "bundle"` and the bundle fields. The new schema `apps/cli/schemas/workspace.source/0.2.json` adds `bundle` to `origin_kind` and the bundle fields with `x-since: "0.2.0"`. The `workspace.source.problem` schema also goes to `0.2`, because its closed `kind` enum gets `invalid_bundle_entry`, `invalid_discovery_setting`, `discovery_limit_reached` and `discovery_scope_unreadable`. The CLI schema rules make a new enum value a minor (breaking) change before 1.0. The human table output gets a kind column.
- **Data Dictionary**: no change in this change. Today it reads only dictionary sources. The next change, `rdf-dictionary-discovery`, reads bundle sources.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| `okf-scan` walks a large repository (for example a monorepo with many folders). | Skip hidden and build folders, stop at depth 32 and 8,192 folders with one problem, and read only `index.md`. A workspace can turn the scan off. |
| The source list changes shape, so external scripts that read `workspace.source/0.1` records break. | The schema goes to `0.2` as the CLI rules require, and the CHANGELOG names the change. |
| Overlapping bundles (a declared folder that contains an OKF bundle) can confuse users. | The UI shows the strategies of each bundle. File ownership rules belong to each feature and are written in its spec (see `rdf-dictionary-discovery`). |
| More `ReadFile` calls at each `list_workspace_sources`. | One read of `index.md` for each found folder, with the 1 MiB cap. |

## Migration Plan

- Workspaces with bundles at the root or in a top-level folder see the same folders as before, now as bundle sources. Bundles with `okf_version` show their version.
- No configuration change is necessary. `[workspace.bundles]` and `[workspace.discovery]` are optional.
- The server and the web bundle ship together. Run `mise run web:bundle` and commit `pkgs/server/ui/bundle.mbt`.
- To roll back, revert the change. No files on disk change.
