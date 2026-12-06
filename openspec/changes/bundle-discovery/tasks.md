# Tasks

## 1. Contract types (CON-1)

<!-- Beads: create an issue for this group when the database is available. -->

- [x] 1.1 Add `StrategyId`, `BundleKind`, `BundleContainer`, `BundleLocation`, `BundleStatus`, `BundleSource`, `WorkspaceSource::Bundle`, `SourceProblem::InvalidBundleEntry`, `SourceProblem::InvalidDiscoverySetting`, `SourceProblem::DiscoveryLimitReached` and `SourceProblem::DiscoveryScopeUnreadable` to `pkgs/contracts/app/sources.mbt`. Verify with JSON round trip tests and smart constructor tests in `pkgs/contracts/app/app_test.mbt`, and with `moon info` for `pkgs/contracts`.

## 2. Discovery contract and strategies (DISC-1, DISC-2)

<!-- Beads: create an issue for this group when the database is available. -->

- [x] 2.1 Add `moonrockz/okf` to `pkgs/server/moon.mod` and `pkgs/server/core/moon.pkg` (and to `apps/desktop-host/moon.work` if that workspace needs the path), and add `BundleDiscoveryStrategy`, `DiscoveryScope`, `BundleCandidate`, `DiscoveryResult`, `DiscoveryProblem`, `BundleDiscoveryStrategies` with `DuplicateStrategy`, and `default_bundle_strategies()` in `pkgs/server/core/bundle_discovery.mbt`. Verify with tests for the default order and the duplicate refusal.
- [x] 2.2 Implement `DeclaredRootsStrategy`, `OkfScanStrategy` and `LegacyStrategy`, each with fake tree tests in `pkgs/server/core/bundle_discovery_test.mbt` for each `app/bundle-discovery` strategy scenario: nested OKF bundles, OKF inside OKF, skipped folders, depth and folder limits, link out of the scope, legacy root and top-level folders, and the `openspec` skip.

## 3. Configuration, composer and source list (DISC-3 to DISC-6)

<!-- Beads: create an issue for this group when the database is available. -->

- [x] 3.1 Read `[workspace.bundles]` and `[workspace.discovery]` into a `DiscoveryPlan` in `pkgs/server/core/mount_config.mbt` (or a new `bundle_config.mbt`), in the same trust passes as `workspace.mounts`, with the new problems for invalid entries and values. Verify with tests for a valid entry, an absolute path, an invalid name, an entry in the User layer, a Local entry that replaces a Project entry, a non-boolean setting, and the precedence of `[workspace.discovery]`.
- [x] 3.2 Implement the merge, the kind from `index.md` frontmatter, the real path de-duplication across scopes (mount wins), the mapping of strategy problems to `SourceProblem`, ids, names, access and status, and extend `compose_workspace_sources` with the strategy registry and the plan. Remove `OkfSourceAdapter` from `default_source_adapters()`. Verify with `pkgs/server/core/workspace_sources_test.mbt` tests for the worked example of the design and for each merge, kind, identity and containment scenario.
- [ ] 3.3 Update `list_workspace_sources` in `pkgs/server/operations.mbt` and its tests in `pkgs/server/operations_wbtest.mbt`, update `tests/workspace-acceptance/` (feature file and steps) for the changed and new `app/workspace-sources` scenarios and the `app/bundle-discovery` scenarios, and add laws to `tests/workspace-laws/`: merge is independent of the order of candidates, and bundle ids are stable and distinct across containers. Verify with `mise run test`.
- [ ] 3.4 Update `pkgs/server/README.md` and `docs/guides/` pages that describe knowledge base discovery or `mission-control.toml` keys. Verify that `mise run validate` passes.

## 4. CLI output (DISC-7)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 4.1 Write bundle records from `mission-control workspace sources`, add `apps/cli/schemas/workspace.source/0.2.json` and `apps/cli/schemas/workspace.source.problem/0.2.json`, write the new problem kinds, and add a kind column to the table output. Update `tests/cli-acceptance/features/workspace-sources.feature` and `tests/cli-laws` schema checks. Verify with `mise run test`.

## 5. Web UI (DISC-7)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 5.1 Decode bundle sources in `apps/web/state`, show kind and strategies on the Knowledge Base source cards, and list bundles under their container in Settings → `Mounts & Workspaces`. Verify with `apps/web` tests and `mise exec -- moon test apps/web --target js`.
- [ ] 5.2 Run `mise run web:bundle`, commit `pkgs/server/ui/bundle.mbt`, and update `tests/launch-browser/launch.spec.cjs` for a workspace with an OKF bundle at depth and a declared folder bundle. Verify with `mise run test:browser`.

## 6. Integration checks

- [ ] 6.1 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test`, `mise run test:launch` and `mise run test:browser`, and verify that all pass.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
- Push a tick in `tasks.md` only after the checks of the code pass.
- Archive this change before `rdf-dictionary-discovery`, because that change depends on the bundle sources.
