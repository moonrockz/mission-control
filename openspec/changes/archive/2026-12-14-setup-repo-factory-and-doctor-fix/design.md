# Design

## Context

Mission Control already separates pure managed-bundle planning (`apps/openspec-ext/bundle`) from guarded filesystem installation (`apps/openspec-ext/host`) and drives both `mission-control setup` and the Home setup checklist through one shared server command (`@app.guided_setup` in `pkgs/contracts/app/setup.mbt` and `pkgs/server/setup.mbt`). However, the embedded factory bundle (`apps/tools/factory_bundle`) currently lives only inside `apps/tools` (`mission-control-tools`), and `mission-control doctor` checks host configuration and agent providers without inspecting repository managed bundles or performing repairs on `--fix`. See [proposal.md](proposal.md) for motivation.

## Goals / Non-Goals

**Goals:**
- Provide one offline, deterministic bundle engine shared by `mission-control`, `mission-control-server`, and `mission-control-tools`.
- Expose a workspace-bound, digest-verified review-before-write **Skills & factory** step in both the Web UI setup checklist and `mission-control setup`.
- Enable `mission-control doctor` to diagnose broken repository factory, OpenSpec, and `.gitattributes` setup without breaking uninitialized or hand-authored repos (including Mission Control's own checkout), and enable `mission-control doctor --fix [--force]` to repair it safely.
- Keep all planning, `.gitattributes` merging, and diagnostics pure and multi-target, with all filesystem and process I/O isolated in boundary host adapters.

**Non-Goals:**
- Changing the lock file JSON schema, weakening `ManagedPath`'s `.git*` exclusion, or breaking `mission-control-tools` CLI options, output, or independent `tools-vX.Y.Z` releases.
- Auto-generating unlocked repository prose (`SOFTWARE_FACTORY.md`, `AGENTS.md`, `mission-control.toml`, `.agents/factory/local.md`).
- Automatically downloading external CLIs.

## Decisions

### ENG-1. Share `factory_bundle` from `moonrockz/openspec-ext`

Move the canonical factory bundle sources (`files/`, `agents.mbt`, `profiles.mbt`, `bundle.mbt`, `messages.mbt`, `content.generated.mbt`, and pure `.gitattributes` planner) into `apps/openspec-ext/factory_bundle` (a pure 4-target sub-package of `moonrockz/openspec-ext`, versioned with the main workspace).

- **Why**: `moonrockz/openspec-ext` already owns the pure `bundle` engine, the guarded `host` installer, and the embedded OpenSpec schemas (`moonrockz-design`, `html-design`). `pkgs/server`, `apps/cli`, and `apps/tools` can all import `moonrockz/openspec-ext` without circular dependencies.
- **Re-exports and tests**: Keep `apps/tools/factory_bundle` as a thin compatibility re-export package (plus the tools-CLI-specific `skill_text_wbtest.mbt` that validates against `apps/tools/commands`) so existing `apps/tools` callers and tests remain intact without duplicating embedded content.
- **Complete migration inventory**:
  - Add `"moonrockz/openspec-ext@<version>"` to `pkgs/server/moon.mod` and `apps/cli/moon.mod`.
  - Add `"../../apps/openspec-ext"` to `apps/desktop-host/moon.work` (required by `scripts/validate-packages.mbtx`).
  - Move `("apps/openspec-ext", "moonrockz/openspec-ext")` ahead of `("pkgs/server", "moonrockz/mission-control-server")` in `scripts/publish.mbtx` and `scripts/release.mbtx`, and update `docs/guides/release-process.md`.
  - Update `.gitattributes` to pin `apps/openspec-ext/factory_bundle/files/** text eol=lf` and `apps/openspec-ext/factory_bundle/content.generated.mbt text eol=lf linguist-generated -whitespace`.
  - Update `.github/workflows/release-tools.yml` to include `apps/openspec-ext/factory_bundle` (enforced by `scripts/versions.mbtx`).
  - Update `scripts/tools-bundles.mbtx`, `scripts/versions.mbtx` (`consumer_skill_file` and the `set-tools` bump test list), and `scripts/features/versions.feature` to reference `apps/openspec-ext/factory_bundle/...`.
  - **Coupling trade-off**: `scripts/versions.mbtx`'s `set-tools` continues rewriting the release line and tag links in `apps/openspec-ext/factory_bundle/files/skills/mission-control/SKILL.md` and regenerating `content.generated.mbt` on `tools-vX.Y.Z` releases; this is explicit and verified by `mise run validate:versions` and `mise run test:scripts`.
- **Alternatives considered**:
  - *Delegate to `mission-control-tools` on `PATH`*: Rejected because setup and `doctor --fix` would fail whenever `mission-control-tools` is not separately installed.

### ENG-2. Explicit `InstallPolicy` and lock-writer compatibility

Extend `apps/openspec-ext/bundle` with a closed enum:

```moonbit
pub(all) enum InstallPolicy {
  Strict
  SafeRepair
  ForceRepair
}
```

- `plan_install(..., policy~ : InstallPolicy = Strict)` keeps `Strict` as the default so all existing `mission-control-tools` callers preserve identical behavior (refuse `LineEndings`, `LocalEdit`, `EditedRetired` before any write).
- `SafeRepair` schedules writes for missing files, CRLF-only files (normalizing to LF), and files matching their recorded digest when upgrading to newer bundle bytes; deletes retired files whose bytes match either the recorded digest or its CRLF-only form (`only_line_endings_of_digest`); still raises `LocalEdit` or `EditedRetired` before any write if non-CRLF user edits exist.
- `ForceRepair` additionally overwrites `LocalEdit` managed files and deletes `EditedRetired` files.
- **Lock-writer compatibility**:
  - When `mission-control` (CLI, server, or `doctor --fix`) writes `.config/factory.lock.json` or `openspec/extensions.lock.json`, it records `Tool("moonrockz/mission-control", @contracts.current_version)` — matching the binary that wrote the bytes.
  - Because `bundle/lock.mbt` accepts any valid `owner/name` tool module and `SnapshotLevel` checks only recorded digests, `mission-control-tools factory check` and `mission-control-tools openspec check` pass cleanly on locks written by `mission-control`.
  - Update `SKILL.md` to clarify that `mission-control doctor` checks locks written by either binary while `mission-control-tools ... check --bundle` verifies against the pinned `mission-control-tools` binary version (and snapshot check without `--bundle` is tool-neutral). Regenerate `content.generated.mbt` and `tests/bundle-fixtures/factory/` when `SKILL.md` changes.
  - Pre-profile factory locks (locks omitting `"profile"` or with invalid cardinality) are detected explicitly before `LockTarget` construction and reported as structured problems with clear remediation (`mission-control setup` or `mission-control-tools factory install --profile <profile>`) without aborting.

### ENG-3. Pure `.gitattributes` LF rule planner and dedicated guarded host helper

`pkgs/contracts/managed/path.mbt` intentionally rejects `.gitattributes` with `PathError::GitMetadata` so untrusted lock files can never read, write, or delete Git metadata. **Keep `ManagedPath` unchanged.**

- **Pure planner (`apps/openspec-ext/factory_bundle/gitattributes.mbt`)**:
  - Compute canonical LF patterns for installed bundles:
    - Factory: `.agents/skills/** text eol=lf`, `.agents/factory/** text eol=lf`, `.config/factory.lock.json text eol=lf`, plus `<wrapper_folder>/skills/** text eol=lf` for each selected agent with a wrapper folder.
    - OpenSpec: `openspec/schemas/<schema>/** text eol=lf` (matching `SKILL.md` and Mission Control's own `.gitattributes`, while also recognizing `openspec/schemas/**`) and `openspec/extensions.lock.json text eol=lf`.
  - `missing_lf_rules(existing : String?, required : Array[String])` evaluates `.gitattributes` lines in order (last matching rule wins, respecting `-text` or `eol=crlf` overrides and recognizing global `* ... eol=lf` or broader `openspec/schemas/**` coverage) so repos following `SKILL.md` or using `* text=auto eol=lf` produce zero false warnings.
  - `merge_lf_rules(existing : String?, required : Array[String]) -> String?` preserves all existing lines untouched, appends only missing LF lines with LF line endings and a trailing newline, and returns `None` if already satisfied.
  - Align `SKILL.md`'s `.gitattributes` snippet with the canonical rule set (including lock files).
- **Dedicated host helper (`apps/openspec-ext/host/gitattributes_host.mbt`)**:
  - Mirrors `checkout_rule` in `standards_install.mbt`: resolves `realpath(root)`, joins `".gitattributes"` directly under `root`, checks `inspect_path` (`follow_symlink=false`) to refuse symlinks and directories, reads bytes, and writes updates atomically via a guarded sibling temp file (`CreateNew`) + rename.

### SETUP-1. Shared `Skills & factory` step in guided setup (Contracts, Server, CLI, Web UI)

```mermaid
sequenceDiagram
  participant Client as Web UI / CLI setup
  participant Server as pkgs/server (guided_setup)
  participant Host as openspec-ext/host
  Client->>Server: SetupAction::Status (selected workspace)
  Server->>Host: inspect_repo_setup(workspace_root)
  Server-->>Client: SetupReport (with repo_setup status)
  Client->>Server: SetupAction::PreviewFactorySetup(selection)
  Server->>Host: preview_repo_setup(workspace_root, selection)
  Server-->>Client: SetupReport (with factory_preview: target, digest, changes, refusals)
  Client->>Server: SetupAction::ApplyFactorySetup(reviewed)
  Server->>Host: preflight all + verify digest + apply_repo_setup
  Server-->>Client: SetupReport (updated repo_setup + notice)
```

- **Contracts (`pkgs/contracts/app/setup.mbt`)**:
  - Add typed wire DTOs (`FactoryAgentId`, `FactoryProfileId`, `OpenSpecSchemaId`, `RepoFactorySelection`, `RepoFactoryChangeKind`, `RepoFactoryFileChange`, `RepoFactoryPreview`, `RepoFactoryApply`, `RepoFactoryStatus`) and two `SetupAction` variants:
    - `PreviewFactorySetup(RepoFactorySelection)`
    - `ApplyFactorySetup(RepoFactoryApply)` where `RepoFactoryApply` carries `target : WorkspaceRef`, `selection : RepoFactorySelection`, and `preview_digest : String` (matching `ReviewedCreation` in `pkgs/contracts/app/setup.mbt`).
  - Add optional `repo_setup : RepoFactoryStatus?` and `factory_preview : RepoFactoryPreview?` fields to `SetupReport`.
  - Allow `"factory"` in `SetupSkip` step validation in `pkgs/server/core/setup.mbt`.
- **Server (`pkgs/server/setup.mbt`)**:
  - When a workspace is selected, inspect its repository factory/OpenSpec/`.gitattributes` status read-only (never following symlinks) and attach `repo_setup` to `SetupReport`.
  - For both `PreviewFactorySetup` and `ApplyFactorySetup`, require explicit workspace binding: `project is Some(p) && selected is Some(ws) && request.project == Some(p.id) && request.workspace == Some(ws.id)` (never falling back to `last_opened` or `default_workspace()`), and for `ApplyFactorySetup` also require `apply.target == target`.
  - **All-or-nothing preflight & TOCTOU protection**: Before writing ANY file on `ApplyFactorySetup`, recompute the full preview across factory bundle, optional OpenSpec schema (`plan_install` + `configure_schema`), and `.gitattributes` (symlink guard + merge). Refuse before any write if any component has a refusal or if the recomputed `preview_digest` differs from `apply.preview_digest`.
  - **Server-safe optional `openspec init`**: Add a helper in `apps/openspec-ext/host` that filters `--tools` to the user's selected agents, captures child stdout/stderr via `@process.collect_output` (never inheriting server `@stdio`), and enforces a bounded timeout (e.g. 30 s). In `pkgs/server/setup.mbt`, treat `OpenSpecVersion`, `SetupFailed(_)`, spawn errors, and timeouts as non-fatal notices on `SetupReport` so committed managed files and locks remain reported as installed. Preview notes when `openspec init` will run for selected agents.
- **CLI (`apps/cli/command/setup.mbt`)**:
  - Add `"Skills & factory"` to the interactive setup checklist (at index 7, after `"My teams"`, so existing menu choices `1`–`5` including `3` = `"Product catalog"` remain stable!) and include current repository factory/OpenSpec status in `setup --status`.
  - Guide the user through agents, language profile, optional OpenSpec schema, `.gitattributes` LF rules, and optional `openspec init`, display the exact preview (creates/updates/deletes or refusals), and send `ApplyFactorySetup` with the preview digest only after `[y/N]` confirmation.
- **Web UI (`apps/web/state/setup.mbt`, `apps/web/home/setup.mbt`, `apps/web/home/setup_steps.mbt`)**:
  - Add `SetupStep::Factory` ("Skills & factory") in `SetupStep::steps()` immediately after `Repository`.
  - Make the progress counter dynamic in `apps/web/home/setup.mbt` (replacing the hardcoded `of 6 saved`), update `apps/web/state/setup.mbt` transitions (`Register` -> `Factory`, skip order, `account_view` reset), and update `tests/launch-browser/launch.spec.cjs` to cover the new `Skills & factory` step alongside existing setup flows.
  - Keep all UI state pure in `apps/web/state/setup.mbt` (`Start` -> `Confirm` -> `Saved`), render accessible controls with keyboard focus and theme tokens, and regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.

### DOC-1. Repository setup checks and `--fix [--force]` in `mission-control doctor`

- **CLI options (`apps/cli/request/parse.mbt`, `apps/cli/request/request.mbt`)**:
  - Add `force : Bool` to `DoctorRequest`, parsed from `--force`.
  - Reject `--force` without `--fix` via `UsageError::Needs("--force", "--fix")` (exit code 2).
- **Pure/shell boundary (`apps/cli/command/host.mbt`, `apps/cli/shell/`)**:
  - Keep `apps/cli/command` free of direct I/O by adding a `repo_setup : &RepoSetupHost` port on `Host` with `inspect_repo_setup(folder) -> RepoSetupDiagnostic` and `repair_repo_setup(folder, policy) -> RepoSetupRepairResult`.
  - Implement `RepoSetupHost` in `apps/cli/shell/` using `moonrockz/openspec-ext/host` and `moonrockz/openspec-ext/factory_bundle` (symlink-safe, never calling `@fs.exists` through symlinks).
  - Update all `Host` struct literal construction sites across CLI and test suites, and update existing count assertions in `apps/cli/command/doctor_test.mbt` (`lines.length()` `6 -> 9`, `passed` `5/4 -> 8/7`) alongside new tests for every broken state and repair mode.
- **Checks emitted by `doctor`**:
  - `setup/setup.factory`:
    - No `.config/factory.lock.json` and no interrupted `.config/factory.lock.json.next` -> `Pass` ("No managed factory bundle lock found; run `mission-control setup` to configure skills and software factory tooling.") — ensures Mission Control's own checkout and hand-authored repos exit `0`.
    - Interrupted `.config/factory.lock.json.next` without a valid lock, or corrupt/unsupported lock -> `Fail` (restore lock from version control or re-run `mission-control setup`).
    - Pre-profile factory lock (omits `"profile"` or invalid cardinality) -> `Warn` on inspect / structured `Fail` on `--fix` instructing the user to run `mission-control setup` or `mission-control-tools factory install --profile <profile>` (never raising an unhandled `TargetError`).
    - Missing managed files, CRLF line endings, local drift, or same-version bundle drift -> `Fail` naming affected paths and remediation.
    - Intact snapshot matching current embedded bundle (whether written by `moonrockz/mission-control` or `moonrockz/mission-control-tools`) -> `Pass`.
    - Intact snapshot differing from newer embedded bundle -> `Warn` (run `mission-control doctor --fix`).
  - `setup/setup.openspec`:
    - No `openspec/extensions.lock.json` and no interrupted `.next` staging lock -> `Pass`.
    - Existing/corrupt lock -> snapshot, bundle, and `openspec/config.yaml` checks (`Pass`, `Warn`, or `Fail`).
  - `setup/setup.gitattributes`:
    - No managed factory or OpenSpec lock -> `Pass`.
    - Installed lock(s) and all required LF rules covered -> `Pass`.
    - Missing required LF rules -> `Warn` (or `Fail` when CRLF drift is also present).
  - `repair/auto-fix` (when `--fix` is set):
    - Executes `repair_repo_setup` with `SafeRepair` (or `ForceRepair` when `--force` is set) *before* re-inspecting so reported checks reflect post-repair health.
    - Reports exact actions taken (restored/normalized/upgraded/retired files, `.gitattributes` updated) or why repair stopped (e.g. `LocalEdit` refusing without `--force`, corrupt lock requiring VCS restore or `mission-control setup`, config syntax errors requiring manual edits).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Moving `factory_bundle` breaks `apps/tools`, `release-tools.yml`, `.gitattributes`, or `scripts/versions.mbtx` | Keep `apps/tools/factory_bundle` re-exporting from `moonrockz/openspec-ext/factory_bundle`, update all script/workflow/fixture references in ENG-1, and verify with `mise run validate`, `mise run test:scripts`, and `ci:windows`. |
| `set-tools` modifies `SKILL.md` and `content.generated.mbt` inside `moonrockz/openspec-ext` | Documented explicitly in ENG-1 and `docs/guides/release-process.md`; `mise run validate:versions` and `mise run validate:tools-bundles` enforce consistency. |
| `ManagedPath` rejecting `.gitattributes` | Keep `ManagedPath` strict; handle `.gitattributes` via a dedicated root-level symlink-guarded helper in `apps/openspec-ext/host/gitattributes_host.mbt`. |
| TOCTOU or partial multi-bundle writes during setup | Bind `ApplyFactorySetup` to `WorkspaceRef` + recomputed `preview_digest` and preflight factory, OpenSpec, and `.gitattributes` before any write. |
| `doctor` false failures on Mission Control's own repo or hand-authored repos | Treat absent locks (with no `.next` staging file) as `Pass`; only fail on corrupt/broken managed locks or interrupted installs. |
| `doctor --fix` overwriting user edits | Default `SafeRepair` refuses `LocalEdit` and `EditedRetired` before any write; overwriting requires explicit `--fix --force`. |
| Web UI bundle or Playwright E2E drift | Regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` and verify with `mise run validate:web-bundle` and `mise run test:browser`. |

## Migration Plan

No data migration is required. Existing `.config/factory.lock.json`, `openspec/extensions.lock.json`, and `setup.json` files remain valid and readable. Rollback is a standard Git revert.
