# Tasks

## 1. Shared Factory Bundle Engine and Repair Policies

- [x] 1.1 Move canonical factory bundle sources (`files/`, `agents.mbt`, `profiles.mbt`, `bundle.mbt`, `messages.mbt`, `content.generated.mbt`) into `apps/openspec-ext/factory_bundle` (pure 4-target), align `SKILL.md` `.gitattributes` and check guidance, and add the pure `.gitattributes` LF rule planner (`gitattributes.mbt`).
- [x] 1.2 Keep `apps/tools/factory_bundle` re-exporting `moonrockz/openspec-ext/factory_bundle` (keeping `skill_text_wbtest.mbt` in `apps/tools/factory_bundle`), and update `apps/desktop-host/moon.work`, `pkgs/server/moon.mod`, `apps/cli/moon.mod`, `.gitattributes`, `.github/workflows/release-tools.yml`, `scripts/publish.mbtx`, `scripts/release.mbtx`, `scripts/tools-bundles.mbtx`, `scripts/versions.mbtx`, `scripts/features/versions.feature`, `tests/bundle-fixtures/factory/`, and `docs/guides/release-process.md`.
- [x] 1.3 Add `InstallPolicy` (`Strict`, `SafeRepair` including CRLF retired files, `ForceRepair`) to `apps/openspec-ext/bundle/install.mbt`; keep `ManagedPath` rejecting `.gitattributes`; add dedicated symlink-guarded `.gitattributes` host helper, multi-bundle preflight/preview/inspect/repair helpers, and server-safe captured/timed selected-agent `openspec init` helper in `apps/openspec-ext/host`.
- [x] 1.4 Add unit and property-based law tests covering `InstallPolicy`, CRLF retired files, `.gitattributes` pattern coverage and idempotence, symlink refusals on `.gitattributes`, pre-profile locks, and lock-writer compatibility between `moonrockz/mission-control` and `moonrockz/mission-control-tools`.

## 2. Contracts and Server Guided Setup

- [x] 2.1 Add typed repository factory setup DTOs (`FactoryAgentId`, `FactoryProfileId`, `OpenSpecSchemaId`, `RepoFactorySelection`, `RepoFactoryPreview`, `RepoFactoryApply` with `target` and `preview_digest`, `RepoFactoryStatus`), `SetupAction::PreviewFactorySetup`, `SetupAction::ApplyFactorySetup`, and optional `repo_setup` / `factory_preview` fields on `SetupReport` in `pkgs/contracts/app/setup.mbt`.
- [x] 2.2 Allow `"factory"` as a skippable step in `pkgs/server/core/setup.mbt` and add server-side read-only inspection, workspace-guarded preview, and digest-verified all-or-nothing preflight apply (factory bundle, optional OpenSpec schema + server-safe non-fatal `openspec init`, `.gitattributes` LF rules) in `pkgs/server/setup.mbt`.
- [x] 2.3 Add server white-box/integration tests in `pkgs/server/setup_wbtest.mbt` covering inspection, workspace guard refusals, TOCTOU digest mismatch refusal, cross-bundle preflight atomicity, clean apply, non-fatal `openspec init` degradation (`OpenSpecVersion` and `SetupFailed`), and skip/resume state.

## 3. CLI Setup and Doctor Check/Fix

- [x] 3.1 Add the `Skills & factory` step (preserving existing menu numbers 1–5) and repository factory/OpenSpec status reporting to `apps/cli/command/setup.mbt` with interactive selection, review-before-write preview, and `[y/N]` confirmation.
- [x] 3.2 Add `--force` option parsing to `DoctorRequest` (refusing `--force` without `--fix` with exit code 2), add `RepoSetupHost` port on `apps/cli/command/host.mbt`, implement it in `apps/cli/shell/`, and update all `Host` struct literal construction sites.
- [x] 3.3 Implement `setup.factory`, `setup.openspec`, and `setup.gitattributes` checks (passing cleanly on uninitialized or hand-authored repos without locks, including Mission Control's own repo) and safe/forced `--fix` repair flow in `apps/cli/command/doctor.mbt`; update `doctor_test.mbt` counts and add unit + real-filesystem shell tests covering missing files, CRLF, local edits with/without `--force`, corrupt locks, pre-profile locks, and symlinks.

## 4. Web UI Setup Checklist and Bundle

- [x] 4.1 Add `SetupStep::Factory` state, events, and pure transitions in `apps/web/state/setup.mbt` (updating `Register` flow, dynamic step count, and `account_view` reset) and accessible `Skills & factory` UI in `apps/web/home/setup.mbt` and `apps/web/home/setup_steps.mbt`.
- [x] 4.2 Add `apps/web` unit tests, update `tests/launch-browser/launch.spec.cjs` (both Web UI and CLI setup scenarios + new `Skills & factory` coverage), and regenerate `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.

## 5. Verification, Documentation, and Reviews

- [x] 5.1 Update user documentation (`docs/guides/home.md`, `docs/guides/project-commands.md`, `docs/guides/web-ui.md`) and verify with `mise run build:site -- --main && mise run check:site`.
- [x] 5.2 Run `Strict` verification (`mise run lint`, `mise run validate`, affected `moon test` suites across targets, `mise run test:scripts`, `mise run test:launch`, `mise run test:browser`) and complete `code-review` and `delivery-manager` checkpoints.
