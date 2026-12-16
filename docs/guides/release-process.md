---
title: Release process
summary: How Mission Control versions, builds, verifies, and publishes its mooncakes.io modules, GitHub Releases, desktop archives, and tools CLI.
order: 8
---
# Release process

Mission Control publishes to mooncakes.io and GitHub Releases, and records every
release in `CHANGELOG.md`.

The published modules, in the order that the release publishes them, are:

- `moonrockz/numerics`
- `moonrockz/mission-control-contracts`
- `moonrockz/intent`
- `moonrockz/rdf`
- `moonrockz/resource`
- `moonrockz/resource-extism`
- `moonrockz/rego`
- `moonrockz/mission-control-agents`
- `moonrockz/mdc`
- `moonrockz/ears`
- `moonrockz/okf`
- `moonrockz/mission-control-knowledge`
- `moonrockz/openspec-ext`
- `moonrockz/mission-control-server`
- `moonrockz/mission-control-desktop`
- `moonrockz/mission-control-cli`
- `moonrockz/mission-control-web`

The GitHub release also has the desktop app for three platforms.

> [!IMPORTANT]
> The two copies of the publish list, in `scripts/publish.mbtx` and
> `scripts/release.mbtx`, must stay equal. A script test checks that.

## Versioning and status

- `mise run release:status` checks that `main`, the tags, the GitHub release and
  mooncakes.io agree. Each problem it prints names the command that fixes it.
- All modules except `apps/tools` share one version, also `apps/desktop-host`.
  The root `moon.mod` is the source of truth.
- `mise run validate:versions` fails when a module, a sibling import or the
  contract version text (`current_version` in `pkgs/contracts`) has another
  version.
- `moonx scripts/versions.mbtx set X.Y.Z` rewrites them. The first release is
  `0.0.1`.
- Write commit and pull request titles for the changelog: the squash-merge title
  is the changelog line.

## Preparing and merging a release

1. Run `mise run release:prepare [X.Y.Z]` on a clean working tree. It computes
   the next version with git-cliff (`cliff.toml`), sets the version everywhere,
   writes the UI bundle and the extension guest modules (they have the contract
   version), prepends the section to `CHANGELOG.md`, commits
   `chore(release): vX.Y.Z` on `release/vX.Y.Z`, pushes it and opens a draft
   pull request. `--local` stops before the push.
2. Replace the highlights comment in `CHANGELOG.md` with a few sentences.
   Commit, run `mise run verify:landing` and push. Run `mise run release:refresh`.
   It checks the pushed draft against your commit and the latest target before
   marking it ready. If they differ, integrate the target, recheck the affected
   files, repeat the landing check and push the update before refreshing.
3. Merge the pull request. Do not bump the version in another pull request.

### Which checks run during preparation?

CI compares the proposed files with the changes the version writer would make
to the base commit. It checks the release notes, sibling imports, tutorial tags,
desktop metadata, generated guests, web bundle and version reports. Editing the
new highlights keeps this shorter path. Changing a dependency or a tutorial
command brings back the ordinary program checks.

The site and requested platform checks still run. A preparation pass applies to
the PR only. Publication runs its own checks on the release candidate.

## Release workflow

The merge changes `moon.mod` on `main`, so the Release workflow
(`.github/workflows/release.yml`) runs. The jobs are `plan`, `validate`, `test-browser`,
`binaries`, `build-desktop`, `build`, `smoke-linux`, `smoke-desktop-linux`,
`smoke-engine`, `verify-macos`, `smoke-darwin-x64`, `verify-windows`,
`smoke-windows-arm64`, `site`, `release-ok`, `publish` and `release`.

- `test-browser` runs Chromium, WebKit and Firefox against the release
  candidate on Linux, including for dry runs. A skipped or failed engine
  blocks publication. Local deferrals and PR scope do not apply here.
- `binaries` (`.github/workflows/binaries.yml`, which CI calls only when the
  `ci:binaries` or `ci:full` label is present) builds each native binary in its
  own job, at the same time, with `moonx scripts/dist.mbtx build-binary TARGET`.
  Five are built on Linux with `moonx moonrockz/zig-cross@0.4.1`. Windows is
  built on a Windows runner, because a cross-built Windows binary reads its
  arguments wrongly. `build` downloads the binaries into `_build/binaries/` and
  packs them. Add a new native target to the matrix of `binaries.yml` and to
  `scripts/dist.mbtx` together.
- `build-desktop` builds the app on a machine of each platform, and
  `mise run release:desktop` adds the files to `dist/` with one `desktop.json`.
- `build` also makes `rego-engine-vX.Y.Z.wasm`. `smoke-engine` checks the
  checksums of `dist/` and runs Rego policy modules with this engine in the OPA
  SDK for npm.
- After `build` finishes, Wave 2 verifies each platform on a clean runner:
  `smoke-linux` and `smoke-desktop-linux` check Linux; `verify-macos` runs
  archive smoke, desktop install smoke (before checkout) and the platform smoke
  tests on one `macos-latest` runner; `verify-windows` does the same on one
  `windows-latest` runner; `smoke-darwin-x64` (`macos-15-intel`) and
  `smoke-windows-arm64` (`windows-11-arm`) verify the secondary architectures.
  Keeping `build-desktop` in Wave 1 and `verify-macos` in Wave 2 limits peak
  `macos-latest` concurrency to one runner.
- `release-ok` gates `publish` and `release`. It requires every verification
  job to succeed unless an administrator explicitly skipped macOS or Windows
  smoke checks via `workflow_dispatch`, supplied a verified `Commit`-targeted
  SSH-signed Mission Control attestation, or ran a `NonProduction` channel that
  defers cross-OS verification asynchronously.
- `verify-promotion`, `publish`, `release`, and `promote` run inside the
  protected `release-production` GitHub Environment (restricted to `main` and
  `v*` refs) holding `MOONCAKES_USER_TOKEN`. `checks/baseline/release-environment/`
  checks this boundary in `mise run validate:factory`. `publish` checks out the
  exact attested `commit-sha` and publishes idempotently to `mooncakes.io`; a
  `mooncakes.io` version is permanent.

## Channel grades, attestations, and no-rebuild promotion

Mission Control classifies release channels into two grades:

- **Non-production (`dev`, `nightly`, `insiders`, `preview`):** runs Linux
  validation (`mise run check`), all three browser engines (`test-browser`),
  cross-platform builds (`binaries`, `build-desktop`, `build`), and Linux smoke
  checks, publishes a GitHub `prerelease`, defers `mooncakes.io` publication by
  default, and dispatches `.github/workflows/post-release-verify.yml` with
  `--ref vX.Y.Z` so clean macOS and Windows verification runs asynchronously
  against the exact release commit and appends `CiRunJobRef` attestations
  (`attest/<YYYY>`) and `PostReleaseVerificationRecorded` events
  (`release/ledger`) to `__mission-control__` via
  `mise run release:record-post-release`. `mise run release:status` reports this
  state as `PrereleaseDeferred` without error.
- **Production (`stable`):** requires cross-OS smoke verification (or a
  verified signed `Commit`-targeted smoke waiver under pre-1.0 policy),
  publishes to `mooncakes.io`, and marks the GitHub Release `latest`.

Set `[release] default_channel` in `mission-control.toml` (default `stable`), or
pass the `channel` input on `workflow_dispatch`.

### Promoting a non-production release without rebuilding

1. Record and sign a `Release`-targeted `channel:stable` attestation bound to
   `(version, commit_sha, sha256(checksums.txt))` with
   `mission-control attest record` and publish it to `__mission-control__`.
2. Dispatch `.github/workflows/release.yml` with `promote_version=X.Y.Z` and
   `attestation_id=<id>`.
3. `plan` and `promote` download `checksums.txt` and every asset from GitHub
   Release `vX.Y.Z`, verify `sha256(checksums.txt)` and every asset hash,
   verify the SSH signature against `origin/main:.config/mission-control-signers`
   plus live GitHub `admin` permission, check out the exact release commit in
   `publish` to publish unpublished `mooncakes.io` modules, and flip the GitHub
   Release from prerelease to `latest` without running `binaries` or
   `build-desktop`.
4. Running binaries resolve their effective channel dynamically from
   `release/ledger` for their own version, so the promoted binary moves from
   `NonProduction` to `Production` without rebuilding.

### Dry runs, overrides, cancellation, and retries

- `.github/workflows/release.yml` has no `pull_request` trigger. For a branch
  dry run, run `gh workflow run release.yml --ref <branch> -f dry_run=true`; it
  runs the jobs before `publish` only and never creates a release.
- **Signed attestations and administrator smoke overrides.** Under pre-1.0
  policy, a repository administrator can waive macOS or Windows smoke checks on
  a direct `stable` release either via a signed `Commit`-targeted Mission
  Control attestation (`attestation_id=<id>`) verified against
  `origin/main:.config/mission-control-signers`, or via `workflow_dispatch`
  `-f skip_macos_smoke=true` / `-f skip_windows_smoke=true` (always running
  Linux and browser checks). Under production (`>= 1.0.0`) policy, unsigned
  `workflow_dispatch` smoke overrides are refused.
- Runs on `main`, manual runs and releases are never cancelled by new pushes.
- **Re-run failed jobs.** After a transient failure, use "Re-run failed jobs" on
  the run. `publish` skips a version that is already published. `release`
  uploads only the missing assets.

## Tools CLI releases (`apps/tools`)

The tools CLI (`apps/tools`) has its own GitHub releases. They include native
binaries and the `moonrockz-design.zip` schema archive:

- Its version is in `apps/tools/moon.mod`, not the root.
  `mise run validate:versions` checks both families;
  `moonx scripts/versions.mbtx set` does not change the tools family, and
  `set-tools X.Y.Z` changes only that family.
- Its tags are `tools-vX.Y.Z` and its changelog is `apps/tools/CHANGELOG.md`. A
  merge that changes either file on `main` runs
  `.github/workflows/release-tools.yml`, which releases a version that has a
  changelog section with highlights and no complete release. A tools release is
  never marked latest.
- The workflow has no pull request trigger. Use
  `gh workflow run release-tools.yml -f dry_run=true` for a dry run; it builds,
  attests and smoke checks all five platforms (`smoke-linux`, one consolidated
  `smoke-macos` job covering both `darwin-arm64` and `darwin-x64` under Rosetta
  2, and `smoke-windows`) through `release-tools-ok`. A repository administrator
  can pass `-f skip_macos_smoke=true` or `-f skip_windows_smoke=true` via
  `workflow_dispatch` when scarce runners are unavailable.
- `mise run release:tools-status` checks the tag, the release and the latest
  release. The steps are in
  [apps/tools/README.md](../../apps/tools/README.md).
