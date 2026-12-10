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
- `moonrockz/mission-control-agents`
- `moonrockz/mission-control-contracts`
- `moonrockz/intent`
- `moonrockz/rdf`
- `moonrockz/resource`
- `moonrockz/resource-extism`
- `moonrockz/rego`
- `moonrockz/mdc`
- `moonrockz/ears`
- `moonrockz/okf`
- `moonrockz/mission-control-server`
- `moonrockz/mission-control-desktop`
- `moonrockz/mission-control-cli`
- `moonrockz/openspec-ext`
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
2. Replace the highlights comment in `CHANGELOG.md` with a few sentences. Push,
   then run `mise run release:refresh`.
3. Merge the pull request. Do not bump the version in another pull request.

## Release workflow

The merge changes `moon.mod` on `main`, so the Release workflow
(`.github/workflows/release.yml`) runs. The jobs are `plan`, `validate`,
`binaries`, `build-desktop`, `build`, `smoke`, `smoke-desktop`,
`smoke-engine`, `smoke-tests`, `publish` and `release`.

- `binaries` (`.github/workflows/binaries.yml`, which CI calls too) builds each
  native binary in its own job, at the same time, with
  `moonx scripts/dist.mbtx build-binary TARGET`. Five are built on Linux with
  `moonx moonrockz/zig-cross@0.4.1`. Windows is built on a Windows runner,
  because a cross-built Windows binary reads its arguments wrongly. `build`
  downloads the binaries into `_build/binaries/` and packs them. Add a new
  native target to the matrix of `binaries.yml` and to `scripts/dist.mbtx`
  together.
- `build-desktop` builds the app on a machine of each platform, and
  `mise run release:desktop` adds the files to `dist/` with one `desktop.json`.
  `smoke-desktop` installs the app from `dist/` with the command of the release
  and starts its server.
- `build` also makes `rego-engine-vX.Y.Z.wasm`. `smoke-engine` checks the
  checksums of `dist/` and runs Rego policy modules with this engine in the OPA
  SDK for npm.
- `smoke-tests` runs the launch scenarios and the desktop checks on macOS and
  Windows, because a pull request can be merged without the macOS result.
- `publish` needs the `MOONCAKES_USER_TOKEN` org secret. It runs after `smoke`,
  `smoke-desktop`, `smoke-engine` and `smoke-tests`. A mooncakes.io version is
  permanent.

### Dry runs, cancellation, and retries

- A pull request that changes a release file, and a manual run with `dry_run`,
  run the jobs before `publish` only. They never publish and never create a
  release. A pull request does not run them again for the same code after they
  passed.
- A new push to a pull request cancels its older CI and Release runs. Runs on
  `main`, manual runs and releases are never cancelled this way.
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
  attests and smoke checks all five platforms.
- `mise run release:tools-status` checks the tag, the release and the latest
  release. The steps are in
  [apps/tools/README.md](../../apps/tools/README.md).
