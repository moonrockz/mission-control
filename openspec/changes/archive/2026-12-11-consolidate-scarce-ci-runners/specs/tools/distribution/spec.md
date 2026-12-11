# Spec Delta

## ADDED Requirements

### Requirement: Single macOS smoke runner for tools
WHEN the tools release workflow checks the macOS archives, the `smoke-macos` job SHALL verify the attestation and run `scripts/smoke-tools.mbtx` for both `darwin-arm64` and `darwin-x64` (under Rosetta 2) in one job on one `macos-latest` runner.

#### Scenario: macOS smoke in one runner acquisition
- **WHEN** the tools release workflow runs smoke checks for a release or dry run
- **THEN** `smoke-macos` acquires one `macos-latest` runner that verifies and runs `mission-control-tools-darwin-arm64.tar.gz` natively and `mission-control-tools-darwin-x64.tar.gz` under Rosetta 2

### Requirement: Admin smoke override for tools release
WHERE a person starts the tools release workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true`, the tools release script and `release-tools-ok` (`if: always()`) SHALL verify via the GitHub collaborator permission API that `GITHUB_TRIGGERING_ACTOR` (falling back to `GITHUB_ACTOR`) holds `admin`, and `release` SHALL use `!cancelled()` with `needs.release-tools-ok.result == 'success'` so intentional skips do not block publication.

#### Scenario: Administrator skips macOS smoke for tools release
- **WHEN** a triggering actor with repository permission `admin` starts `release-tools.yml` via `workflow_dispatch` on `main` with `skip_macos_smoke=true`
- **THEN** the tools release plan writes `skip-macos-smoke=true`, `smoke-macos` is skipped, `release-tools-ok` succeeds after Linux and Windows checks pass, and `release` publishes the tools release

#### Scenario: Non-administrator attempts tools smoke override
- **WHEN** a triggering actor with repository permission `write` starts or re-runs `release-tools.yml` via `workflow_dispatch` with `skip_windows_smoke=true`
- **THEN** the tools release script stops with a typed error before any build starts

## MODIFIED Requirements

### Requirement: Smoke check on each platform
WHEN the tools release workflow builds the archives, the workflow SHALL run `mission-control-tools version` and `mission-control-tools openspec check --bundle` in `smoke-linux`, `smoke-macos`, and `smoke-windows`, and SHALL NOT release on failure. WHERE an administrator starts the workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true`, the workflow SHALL skip that platform while always running `smoke-linux`.

#### Scenario: Broken platform build
- **WHEN** the linux-arm64 executable fails the bundle check of the Mission Control repository
- **THEN** `smoke-linux` fails, `release-tools-ok` fails, and the workflow stops before it creates a tag or a release

#### Scenario: Admin skips macOS smoke on tools release
- **WHEN** an administrator starts `release-tools.yml` via `workflow_dispatch` on `main` with `skip_macos_smoke=true`
- **THEN** `smoke-macos` is skipped, `smoke-linux` and `smoke-windows` pass, `release-tools-ok` succeeds, and `release` creates the tools release

### Requirement: Bundle smoke check on each platform
WHEN the tools release workflow runs a platform smoke job, the smoke check SHALL install and check the `moonrockz-design` and `factory` bundles in a temporary Git repository using a `PATH` without any MoonBit command. WHERE an administrator starts the workflow by hand with `skip_macos_smoke` or `skip_windows_smoke` set to `true`, the workflow SHALL skip that platform while always running `smoke-linux`.

#### Scenario: Windows smoke check
- **WHEN** `smoke-windows` runs the Windows binary
- **THEN** `openspec install --schema moonrockz-design`, `openspec check --bundle`, `factory install --agents all` and `factory check --bundle` exit with 0 in the temporary repository

#### Scenario: No MoonBit on the path of the binary
- **WHEN** the smoke check makes the path for the binary on Linux, macOS or Windows
- **THEN** no directory of that path has `moon`, `moon.exe`, `moonx` or `moonx.exe`, and `git --version` exits with 0 with that path
