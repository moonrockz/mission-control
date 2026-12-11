# Proposal

## Why

The Mission Control software factory has no structured way to track a cross-language port campaign. For example, `moonrockz/eventing-scala` ports `moonrockz/eventing` (MoonBit, tag `v0.5.0`, commit `1b9a565a75929469951b1a0e41ad7e5273023b37`, 24 OpenSpec capabilities) to Scala 3, and today its source pin, capability map, and parity status live in free-text Markdown (`PORTING.md`). Nothing checks that every source capability at the pinned commit is mapped, nothing verifies that `ported` or `partial` capabilities have target specs, and nothing detects when upstream source specs change after the pinned commit.

Now that Waves A and B (`tools-v0.3.0` and `tools-v0.4.0`) give consumer repositories portable OpenSpec bundles, language-neutral factory skills, and language profiles, adding a committed port manifest (`openspec/port.yaml`) and a `mission-control-tools port` command group closes the last planned consumer-factory gap (#147).

## What Changes

- Define a committed YAML port manifest at `openspec/port.yaml` (`format: 1`) recording the upstream `source` repository, optional `tag`, immutable `commit` SHA, and one `capabilities` entry per source OpenSpec capability (`source`, optional `target`, `status` in `not-started | in-progress | ported | partial | out-of-scope`, and optional/required `note`).
- Add a top-level `port` command group to `mission-control-tools` (`port help`, `port status`, `port check`) backed by a pure core package (`apps/tools/port`) and a thin isolated-Git/filesystem shell (`apps/tools/port/git`):
  - `mission-control-tools port status [--repo PATH] [--manifest PATH] [--json]`: parses and validates `openspec/port.yaml`, verifies target `openspec/specs/<target>/spec.md` files for `ported` and `partial` entries, and reports parity counts in text or `--json` format without needing a source checkout.
  - `mission-control-tools port check --source PATH [--compare REV] [--repo PATH] [--manifest PATH] [--json]`: runs all manifest and target checks, reads the local source Git repository at `--source PATH` at the pinned commit to verify every source capability under `openspec/specs/**/spec.md` is mapped (and no unknown source capability is listed), and when `--compare REV` is supplied fails and names every source capability whose spec changed between the pinned commit and `REV`.
- Add property-based laws (`tests/port-parity-laws/`), real-Git acceptance scenarios (`tests/port-parity-acceptance/`), real-binary smoke checks in `scripts/smoke-tools.mbtx`, and documentation in `apps/tools/README.md`, `apps/tools/CHANGELOG.md`, and `apps/tools/factory_bundle/files/skills/mission-control/SKILL.md`.
- Add domain terms (`Port manifest`, `Source pin`, `Capability parity`, `Source drift`) to `.mission-control/dictionary/software-factory.ttl`.

### Out of scope

- Recording port status transitions as events in the factory situation ledger (`pkgs/factory`); `openspec/port.yaml` is already version-controlled in Git, keeping `port` decoupled from the ledger event schema in this wave.
- Cloning or fetching remote Git repositories over the network; `port check` reads only local Git repositories and files.
- Mutating `openspec/port.yaml` or generating `PORTING.md` tables automatically.
- Requirement-level or line-level semantic diffing inside `spec.md` files; drift detection operates at the OpenSpec capability level under `openspec/specs/<capability>/`.

## Capabilities

### New Capabilities
- `tools/port-parity`: Port manifest schema (`openspec/port.yaml`), `mission-control-tools port` commands (`help`, `status`, `check`), capability coverage and target-spec validation, parity count reporting (text and `--json`), source spec drift detection against a newer revision, isolated Git execution, and real-binary smoke checks.

### Modified Capabilities
- `tools/consumer-skill`: Add `mission-control-tools port` commands (`port help`, `port status`, `port check`) to the `mission-control` consumer skill topics.

## Tracking

- Issue: #147
- Campaign: #149, Wave C (CI-optimized campaign flow on `campaign/consumer-factory-c/integration`)

## Impact

- **Published modules affected:** `moonrockz/mission-control-tools` (`apps/tools`, tools release family `tools-v0.5.0`). No main-family workspace module (`moonrockz/openspec-ext`, `moonrockz/mission-control-contracts`, `moonrockz/mission-control-factory`, etc.) changes its public API.
- **New packages and suites:** `apps/tools/port` (pure core), `apps/tools/port/git` (isolated Git/FS shell), `tests/port-parity-laws/` (property-based laws on `wasm` and `native`), `tests/port-parity-acceptance/` (real-Git acceptance scenarios on `wasm` and `native`).
- **Updated files:** `apps/tools/commands/table.mbt`, `apps/tools/cli.mbt`, `apps/tools/main.mbt`, `apps/tools/README.md`, `apps/tools/CHANGELOG.md`, `apps/tools/factory_bundle/files/skills/mission-control/SKILL.md`, `scripts/smoke-tools.mbtx`, `.mission-control/dictionary/software-factory.ttl`, `tests/cli-acceptance/project_dictionary_wbtest.mbt`.
