# Proposal

## Why

A team adopting Mission Control on a repository must currently run `mission-control setup` for instance setup and separately install and run `mission-control-tools` to add skills, agent wrappers, language profiles, OpenSpec schemas, and `.gitattributes` LF rules. When a managed file goes missing, picks up CRLF line endings, or drifts from its lock, `mission-control doctor` does not detect the broken repository setup and `mission-control doctor --fix` reports that no automatic repair exists.

## What Changes

- Move the canonical factory bundle sources (`files/`, `agents.mbt`, `profiles.mbt`, `bundle.mbt`, `messages.mbt`, `content.generated.mbt`) into `moonrockz/openspec-ext/factory_bundle` and add a pure `.gitattributes` LF rule planner so `mission-control`, `mission-control-server`, and `mission-control-tools` share one offline source of truth.
- Extend `moonrockz/openspec-ext/bundle` and `moonrockz/openspec-ext/host` with a typed install/repair policy (`Strict`, `SafeRepair`, `ForceRepair`), a dedicated symlink-guarded root `.gitattributes` helper (keeping `ManagedPath` forbidding `.git*`), a server-safe captured/timed `openspec init` runner honoring selected agents, and lock-writer compatibility rules between `moonrockz/mission-control` and `moonrockz/mission-control-tools`.
- Add a repository **Skills & factory** step to guided setup across `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `mission-control setup` (CLI), and the Home setup checklist (Web UI), using a workspace-bound, digest-verified review-before-write contract covering factory files, optional OpenSpec schema (`moonrockz-design` or `html-design`, plus optional `openspec init`), and `.gitattributes` LF rules.
- Extend `mission-control doctor` to inspect repository factory bundle, OpenSpec schema, and `.gitattributes` LF health (passing on uninitialized or hand-authored source repos without locks), and implement `mission-control doctor --fix` (safe automatic repair by default; add `--force` to overwrite locally edited managed files or remove edited retired files).
- Update `apps/desktop-host/moon.work`, `apps/cli/moon.mod`, `.gitattributes`, `.github/workflows/release-tools.yml`, `scripts/publish.mbtx`, `scripts/release.mbtx`, `scripts/tools-bundles.mbtx`, `scripts/versions.mbtx`, `scripts/features/versions.feature`, `tests/bundle-fixtures/factory/`, and guides.

### Out of Scope

- Scaffolding unlocked repository-authored files such as `mission-control.toml`, `SOFTWARE_FACTORY.md`, `AGENTS.md`, or `.agents/factory/local.md`.
- Downloading or installing external CLIs (`openspec`, `claude`, `codex`, or `mission-control-tools`) automatically.
- Replacing or deprecating `mission-control-tools`; `mission-control-tools factory` and `mission-control-tools openspec` keep their existing CLI contract and independent `tools-vX.Y.Z` release family.
- Changing user permissions, workspace trust tiers, or adding a standalone repair UI outside the setup checklist.

## Capabilities

### New Capabilities

- `app/repo-factory-setup`: Shared preview-and-apply setup of Mission Control's factory skills, agent wrappers, language profile, optional OpenSpec schema, and `.gitattributes` LF rules in a registered repository from both the Web UI and CLI.

### Modified Capabilities

- `cli/doctor`: Repository factory, OpenSpec schema, and `.gitattributes` diagnostic checks and safe/forced automatic repair via `mission-control doctor --fix [--force]`.
- `tools/managed-bundles`: Explicit install/repair policy (`Strict`, `SafeRepair`, `ForceRepair`) and lock-writer compatibility between `moonrockz/mission-control` and `moonrockz/mission-control-tools`.

## Tracking

Track tasks in [tasks.md](tasks.md). Follow the standard delivery flow in `SOFTWARE_FACTORY.md`.

## Impact

- **Published modules affected**:
  - `moonrockz/openspec-ext` (adds `factory_bundle` package, `InstallPolicy`, `.gitattributes` planner + dedicated guarded host helper, server-safe `openspec init` helper; published before `moonrockz/mission-control-server`)
  - `moonrockz/mission-control-contracts` (adds typed repository factory setup status, digest-bound preview/apply DTOs and `SetupAction` variants in `app`)
  - `moonrockz/mission-control-server` (imports `moonrockz/openspec-ext` to inspect, preview, and apply repository skills, factory bundle, OpenSpec schema, and `.gitattributes`)
  - `moonrockz/mission-control-cli` (imports `moonrockz/openspec-ext`, adds Skills & factory step in `mission-control setup`, adds repository setup diagnostics and `--fix [--force]` repair in `mission-control doctor`)
  - `moonrockz/mission-control-web` (adds `SetupStep::Factory` in the Home setup checklist and updates the embedded server UI bundle)
- **Tools CLI module affected** (independent release family):
  - `moonrockz/mission-control-tools` (reuses `moonrockz/openspec-ext/factory_bundle` as its single source of truth; `set-tools` continues updating `SKILL.md` and `content.generated.mbt` at their new path inside `apps/openspec-ext/factory_bundle/`)
- **Workspace, CI, and documentation files affected**: `apps/desktop-host/moon.work`, `.gitattributes`, `.github/workflows/release-tools.yml`, `scripts/publish.mbtx`, `scripts/release.mbtx`, `scripts/tools-bundles.mbtx`, `scripts/versions.mbtx`, `scripts/features/versions.feature`, `tests/bundle-fixtures/factory/`, `tests/launch-browser/launch.spec.cjs`, `docs/guides/home.md`, `docs/guides/project-commands.md`, `docs/guides/web-ui.md`, and `docs/guides/release-process.md`.
