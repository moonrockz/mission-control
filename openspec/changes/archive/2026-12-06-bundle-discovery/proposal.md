# Proposal

## Why

Mission Control finds knowledge bundles with one fixed rule: an `index.md` at the workspace root or in a top-level folder. The rule does not find OKF bundles deeper in the tree, such as `kb/finance/index.md` or `kb/bundles/morphir/morphir-cli/index.md`. It does not read `okf_version`, so it cannot tell an OKF bundle from an older folder with an `index.md`. A team also cannot name a folder as a bundle. Other features, such as the RDF Data Dictionary in `rdf-dictionary-discovery`, need a correct list of bundles.

Example: a workspace has `kb/finance/index.md` with `okf_version: "0.3"`, an older `notes/index.md` without `okf_version`, and a `glossary/` folder with no `index.md`. After this change, the workspace source list shows three bundles: `kb/finance` (OKF 0.3, found by the OKF scan), `notes` (folder bundle, found by the legacy rule) and `glossary` (folder bundle, declared in `mission-control.toml`).

## What Changes

- Bundle discovery becomes a capability with a contract. A discovery strategy is an implementation of one trait. The server runs an ordered list of strategies and merges their results.
- Three built-in strategies:
  - **Declared roots**: folders that `[workspace.bundles.<name>]` entries in `mission-control.toml` name. A declared folder is a bundle also when it has no `index.md`.
  - **OKF scan**: each folder at each depth whose `index.md` frontmatter declares `okf_version`. The scan does not report an OKF bundle inside another OKF bundle.
  - **Legacy**: today's rule, an `index.md` at the root or in a top-level folder.
- Each bundle has a kind: an **OKF bundle** (with its OKF version) or a **folder bundle**. The content of the folder sets the kind, not the strategy.
- Each bundle records each strategy that found it.
- `[workspace.discovery]` in `mission-control.toml` can turn the OKF scan or the legacy rule off. All strategies are on by default.
- The strategies run in the workspace tree and in each mount with the knowledge base role. The root of such a mount is always a bundle, because the mount declares it.
- **BREAKING**: the workspace source list reports knowledge bundles as a new source variant, with kind, container, location and strategies. In-tree knowledge base sources from the `okf` adapter go away. Mounts with the knowledge base role stay in the list as the containers of their bundles.
- Out of scope: discovery strategies from plugins (a later strategy can implement the trait and call a moon-lander plugin); changes to the OKF library's own `discover`; changes to the Knowledge Base browser beyond the use of the new source variant.

## Capabilities

### New Capabilities

- `app/bundle-discovery`: Find knowledge bundles in the workspace tree and in knowledge base mounts with pluggable strategies, set each bundle's kind, merge the results, and report them in the workspace source list.

### Modified Capabilities

- `app/workspace-sources`: In-tree source discovery no longer finds OKF folders itself. The workspace source list includes the bundles that bundle discovery finds.
- `cli/jsonl-output`: `mission-control workspace sources` writes a record for each bundle. The `workspace.source` and `workspace.source.problem` schemas go to version `0.2`, because their closed enums get new values.

## Tracking

The local Beads database is not available on this machine, so this proposal links no Beads issue. Create Beads issues from `tasks.md` when the database is available.

## Impact

- Published modules:
  - `moonrockz/mission-control-contracts`: new `WorkspaceSource` variant for bundles and its types (`BundleKind`, `BundleContainer`, `StrategyId`, `BundleStatus`), new `SourceProblem` cases for bundle configuration, and the removal of the `okf` adapter id from in-tree sources.
  - `moonrockz/mission-control-server`: the `BundleDiscoveryStrategy` trait, the strategy list, the three strategies, the composer, the configuration for bundles and discovery, and a new dependency on `moonrockz/okf` to read `index.md` frontmatter.
- Code: `pkgs/contracts/app/sources.mbt`, `pkgs/server/core/workspace_sources.mbt`, a new `pkgs/server/core/bundle_discovery.mbt`, `pkgs/server/core/mount_config.mbt`, `apps/web/knowledge/` and `apps/web/state/`, `apps/cli` output and the `workspace.source` schema, and the regenerated `pkgs/server/ui/bundle.mbt`.
- Tests: `pkgs/server/core` tests, `tests/workspace-acceptance/`, `tests/workspace-laws/`, `tests/cli-acceptance/`, `tests/cli-laws/` and `tests/launch-browser/`.
- Order: this change lands before `rdf-dictionary-discovery` on the same branch. That change loads dictionaries from the bundles that this change finds.
