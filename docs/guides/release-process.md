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

- `validate` checks that every module, sibling import, and contract version matches
  the release version (`moonx scripts/versions.mbtx check`). When `plan` verifies
  that a full Linux `ci.yml` (`ci-ok`) run on a direct commit checkout (`push`,
  `merge_group`, `workflow_dispatch` or `schedule`) already passed for the exact candidate
  commit SHA (including native/portable builds and tests, task scripts, Rego
  policy modules, and Linux smoke tests — never preparation or guide-only runs).
  `Test (native)` runs in parts, and `plan` needs a pass of each part. Then
  `validate` skips the redundant serial `mise run check` and
  `mise run test:scripts` run. Otherwise it runs the full validation suite.
- `test-browser` runs Chromium, WebKit and Firefox against the release
  candidate on Linux, including for dry runs, unless `plan` verified that
  `ci.yml` already passed each part of `Test browser (chromium, webkit, firefox)`
  on the exact same commit/tree or a repository administrator explicitly skipped it
  pre-1.0 with an `attestation_reason`. A skipped or failed engine blocks
  publication. Local deferrals and PR scope do not apply here.
- `binaries` (`.github/workflows/binaries.yml`, which CI calls only when the
  `ci:binaries` or `ci:full` label is present) builds each native binary in its
  own job, at the same time, with `moonx scripts/dist.mbtx build-binary TARGET`.
  Five are built on Linux with `moonx moonrockz/zig-cross@0.4.1`. The compiler
  can need more memory than the machine has, so `mise run ci:swap` adds a swap
  file first. Windows is
  built on a Windows runner, because a cross-built Windows binary reads its
  arguments wrongly. `build` downloads the binaries into `_build/binaries/` and
  packs them. Add a new native target to the matrix of `binaries.yml` and to
  `scripts/dist.mbtx` together.
- `build-desktop` builds the app on a machine of each platform, and
  `mise run release:desktop` adds the files to `dist/` with one `desktop.json`.
- `build` also makes `rego-engine-vX.Y.Z.wasm` and runs `sha256sum --strict -c checksums.txt`
  plus `moonx scripts/release.mbtx verify-dist` to verify all release assets and
  `desktop.json` version alignment. `smoke-engine` verifies `dist/` checksums
  and runs Rego policy modules with this engine in the OPA SDK for npm.
- After `build` finishes, Wave 2 verifies each platform's built artifacts on a
  clean runner (~90 seconds per OS, with no source checkout or rebuild):
  `smoke-linux` and `smoke-desktop-linux` check Linux; `verify-macos` runs
  `darwin-arm64` archive version, extension classifier, and desktop
  install/HTTPS/server start-stop checks on one `macos-latest` runner;
  `verify-windows` does the same for `windows-x64` on one `windows-latest`
  runner; `smoke-darwin-x64` (`macos-15-intel`) and `smoke-windows-arm64`
  (`windows-11-arm`) verify the secondary architectures. Full source platform
  smoke tests (`.github/actions/smoke-tests`) run on PR opt-in (`ci:macos`,
  `ci:windows`) and on a daily schedule in `.github/workflows/nightly-smoke.yml`.
  Keeping `build-desktop` in Wave 1 and `verify-macos` in Wave 2 limits peak
  `macos-latest` concurrency to one runner.
- `release-ok` gates `publish` and `release`. It requires every verification
  job to succeed unless an administrator explicitly skipped checks via
  `workflow_dispatch` with an `attestation_reason`, supplied a verified
  `Commit`-targeted SSH-signed Mission Control attestation, ran a
  `NonProduction` channel that defers cross-OS verification asynchronously,
  `ci.yml` already qualified all three browser engines on the exact commit/tree,
  or `reuse_run_id` reused verified `dist` and `site-asset` artifacts from a
  prior `release.yml` run. A promotion publishes files that an earlier run
  verified, so the gate then requires each verification job to be skipped.
- `verify-promotion`, `publish`, `release`, and `promote` run inside the
  protected `release-production` GitHub Environment (restricted to `main` and
  `v*` refs) holding `MOONCAKES_USER_TOKEN`. `checks/baseline/release-environment/`
  checks this boundary in `mise run validate:factory`. `publish` checks out the
  exact attested `commit-sha` and publishes idempotently to `mooncakes.io`; a
  `mooncakes.io` version is permanent.

### Pull request pass

When no direct run of `ci.yml` passed for the candidate, `plan` asks
`moonx scripts/ci-scope.mbtx --pull-request-pass <commit>` for a pull request run
that tested the same files. With a proof, `validate` and `test-browser` use that
run, and the audit record names it. There is no proof when:

- The trees are different, for example because other code merged first.
- The pull request run was light, or a job or a browser engine did not pass.
- A direct run of the commit failed, for example the nightly run of `ci.yml`.
- The mode in `scripts/ci-scope.mbtx` is `report`. This is the mode now.

A release preparation pull request has a light run, so it never gives a proof.
Without a proof, the release runs its own checks. See
[Pull request pass on main](https://github.com/moonrockz/mission-control/blob/main/SOFTWARE_FACTORY.md#pull-request-pass-on-main)
for the modes.

## Channel grades, attestations, and no-rebuild promotion

Mission Control classifies release channels into two grades:

- **Non-production on `release.yml` (`nightly`, `preview`):** runs Linux
  validation (`mise run check`), all three browser engines (`test-browser`),
  cross-platform builds (`binaries`, `build-desktop`, `build`), and Linux smoke
  checks, publishes a GitHub `prerelease`, defers `mooncakes.io` publication by
  default, and dispatches `.github/workflows/post-release-verify.yml` with
  `--ref vX.Y.Z` so clean macOS and Windows verification runs asynchronously
  against the exact release commit and appends `CiRunJobRef` attestations
  (`attest/<YYYY>`) and `PostReleaseVerificationRecorded` events
  (`release/ledger`) to `__mission-control__` via
  `mise run release:record-post-release`. `mise run release:status` reports this
  state as `PrereleaseDeferred` without error. `release.yml` refuses `insiders`
  and `dev` and directs administrators to `.github/workflows/fast-track.yml`.
- **Fast-track (`insiders`, `dev`):** published via
  `.github/workflows/fast-track.yml` with per-target upload before full checks
  complete (see [Fast-track builds](#fast-track-builds-insiders-and-dev)).
- **Production (`stable`):** requires cross-OS smoke verification (or a
  verified signed `Commit`-targeted smoke waiver / pre-1.0 admin override),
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

### What a run does, and why

`plan` makes one release plan from the inputs of the run. For a release or a dry
run, the plan has one decision for each check:

| Decision | Meaning |
| --- | --- |
| Run | The jobs of the check run |
| Covered by CI | `ci.yml` already passed the browser checks for the same commit |
| Waived | A verified administrator or a signed attestation allows the run to leave out the check |
| Deferred | The channel runs the macOS or Windows checks after the release |

Each job of `release.yml` runs only when the plan selects it. Before anything is
published, `release-ok` compares the plan with the inputs again, verifies each
waiver and the reused run again, and checks that each job has the result that the
plan expects. This also applies to a promotion.

To see why a check did not run, open the summary of the run. It lists each check
that did not run, with its reason and the person who allowed it. A waiver that
turned out not to be necessary has its own list.

If `release-ok` fails, its log names the first value that is wrong:

- **"the plan has … and this run permits …"**: the inputs do not permit the plan.
  Start a new run.
- **"has been revoked" or "expired"**: the signed attestation stopped being valid
  after `plan`. Record a new one, or start a new run without the skip flag.
- **"Release verification gate failed"**: the jobs in the list did not pass. After
  a transient failure, use "Re-run failed jobs".

### Dry runs, overrides, artifact reuse, cancellation, and retries

- `.github/workflows/release.yml` has no `pull_request` trigger. For a branch
  dry run, run `gh workflow run release.yml --ref <branch> -f dry_run=true`; it
  runs the jobs before `publish` only and never creates a release.
- **Signed attestations and admin-audited attestation skips.** When runners are
  starved or an urgent pre-1.0 recovery is needed, a repository administrator can
  waive macOS or Windows smoke checks on a direct `stable` release via a signed
  `Commit`-targeted Mission Control attestation (`attestation_id=<id>`) verified
  against `origin/main:.config/mission-control-signers`, or start `release.yml`
  via `workflow_dispatch` with granular skip flags (`skip_macos_smoke`,
  `skip_windows_smoke`, and — for pre-1.0 `0.x.y` releases — `skip_linux_smoke`,
  `skip_validate`, `skip_browser`) paired with a mandatory `attestation_reason`
  (one line of 8 to 1000 characters). Both `plan` and `release-ok` verify via
  the GitHub collaborator permission API that `GITHUB_TRIGGERING_ACTOR` holds
  `admin`, reject missing/invalid reasons or post-1.0 unsigned overrides, and
  record the actor, skipped checks, and reason in the step summary audit trail.
- **Resumable artifact reuse (`reuse_run_id`).** If a release is interrupted or
  starved after Wave 1 finishes, an operator can run `workflow_dispatch` with
  `-f reuse_run_id=<PRIOR_RUN_ID>` on the same commit. Both `plan` and
  `release-ok` verify that `<PRIOR_RUN_ID>` is a `.github/workflows/release.yml`
  run from this repository (not a fork) for the exact same commit SHA whose
  `Build` and `Build site asset` jobs succeeded with unexpired `dist` and
  `site-asset` artifacts. `build` downloads those artifacts, verifies
  `sha256sum --strict -c checksums.txt`, asset completeness, and `desktop.json`
  version alignment (`verify-dist`), and re-uploads them. The Wave 2 smoke and
  verify jobs then test the reused files before `release-ok -> publish -> release`,
  without rebuilding Wave 1 binaries or desktop apps.
  `checks/baseline/release-dependency-guards/` checks the condition of each job
  of `release.yml`, so the jobs after `build` also run when reuse skips the
  builders.
- Runs on `main`, manual runs and releases are never cancelled by new pushes.
- **Re-run failed jobs.** After a transient failure, use "Re-run failed jobs" on
  the run. When the plan has an administrator waiver, the person who does this
  must also be an administrator, and the summary names both. `publish` skips a version that is already published. `release`
  uploads only the missing assets.

## Fast-track builds (`insiders` and `dev`)

Fast-track builds ship testable binaries and desktop apps in under 30 minutes on
Linux and Windows without waiting on starved runners or full CI gates. See
[Insiders builds](insiders.md) for the user-facing installation guide.

### One-time environment setup

Create a GitHub Environment named `release-insiders` with:

- A custom deployment branch policy restricted to `main` only.
- **Zero secrets** (never add `MOONCAKES_USER_TOKEN` or reuse
  `release-production`).

### Starting a fast-track build

Only repository administrators can dispatch or rerun
`.github/workflows/fast-track.yml`, and it always runs from `main`:

```shell
# Publish an insiders build from main for all platforms
gh workflow run fast-track.yml --ref main \
  -f channel=insiders -f source=main -f platforms=all

# Publish a dev build from a topic branch for Linux and Windows only
gh workflow run fast-track.yml --ref main \
  -f channel=dev -f source=fix/today -f platforms=linux-x64,windows-x64
```

### How the fast-track version is chosen

For `insiders`, the workflow calculates the next application version once,
using the same Git history, stable tags and git-cliff rules as
`release:prepare`. To preview it, run `mise run release:insiders-version`
on an up-to-date, full checkout of `main` with all release tags.

The workflow stops before reserving a number if history is shallow, stable
tags are missing, the version fails to advance, or `main` moves between
checkout and source selection. For a moved branch, dispatch again on
the new `main`. If the latest stable tag is at the tip, wait for a change
that advances the release version.

The planning job rebuilds the embedded web app once. Each target uses that
bundle and sets the same application version in its temporary checkout.
The workflow checks the contract before compiling, the desktop manifest
before upload and the version, tag and commit on every native startup.
The source branch and stable tags stay unchanged. A `dev` build keeps
its branch's application version. Each channel has its own build counter.

### Publication and checks

1. **`plan`** verifies admin permissions for both the original actor and
   `GITHUB_TRIGGERING_ACTOR`, pins the source branch to a single commit SHA,
   inspects existing `ci.yml` runs on that commit, reserves the next monotonic
   `<channel>-<number>` tag, and creates a GitHub prerelease (`make_latest: false`)
   listing every unpassed check under `## Not checked`. For an Insiders build it
   also counts a [proven pull request pass](#pull-request-pass), and links that
   run. A failed job in a direct run of the commit, such as the nightly run,
   removes this proof, and the page shows the failure.
2. **`target`** builds each CLI and desktop target independently with
   `contents: read` (keeping branch code away from release credentials). A
   wrong checksum or failed startup check stops only that target; every passing
   target publishes its archive, `.sha256`, and per-target `desktop-<target>.json`
   immediately without waiting for other platforms. Each published desktop target
   refreshes the `<channel>` prerelease (`insiders/desktop.json` or
   `dev/desktop.json`) immediately.
3. **Post-publication checks** run after builds finish: `check-ci` waits for any
   in-progress `ci.yml` run on the same commit instead of duplicating work, and
   defers macOS checks whenever a `release.yml` run is active. Remaining Linux,
   browser, Windows, and macOS checks run with `contents: read`.
4. **`report`** updates the `<channel>-<number>` release page with passed,
   failed, and unavailable checks. Any failed check prepends a `> [!WARNING]`
   banner and automatically rolls the `<channel>` channel index back to the
   newest earlier build without a failed check.
5. **Retention cleanup** removes assets from old `<channel>-<number>` releases
   while keeping the newest 10 builds, every build currently referenced by the
   channel index, and every Git tag (so build numbers are never reused).

Fast-track builds never publish to `mooncakes.io`, never move `releases/latest`,
and are refused by `release:promote`.

### Verify an Insiders macOS failure on a trusted Mac

Use this procedure only when the fast-track run has finished, **Smoke tests
(macOS)** is its only failed check and **Not checked** says **None**. The
published archive checks must already have passed. A local pass leaves the
failed GitHub run visible. It can restore the existing build to desktop updates.

1. **Register the Mac once.** An administrator checks the Ed25519 public key
   fingerprint on the trusted Mac with `ssh-keygen -lf "$key.pub"`. Set
   `INSIDERS_MACOS_SMOKE_PUBLIC_KEY` in the `release-insiders` GitHub environment
   to the public key's first two fields (`ssh-ed25519` and the base64 value).
   Keep the private key on the Mac. The signature proves possession of the key.
   The operator is responsible for the machine and the test run.
2. **Check the original report.** Save the release with
   `gh api repos/moonrockz/mission-control/releases/tags/insiders-2 > release.json`.
   Substitute your tag. Compare the tag commit with the source SHA on the
   release page and check out that exact commit in a clean folder.
3. **Run the full suite on Apple silicon.** Follow every applicable step in
   `.github/actions/smoke-tests/action.yml` at that commit. Use the pinned
   tools and the same time limits. Save the complete log privately. Stop if
   any check fails or is skipped. A retry of one scenario is insufficient.
4. **Sign the result.** Set `key` to the registered key path, `log` to the
   complete log and `completed` to the UTC completion time of the successful
   run, for example `2026-12-20T14:00:00Z`. Run these commands from the tested
   source directory. The JSON field order and the absence of a trailing newline
   matter. Only the signed statement, signature and key fingerprint become public.

   ```sh
   jq -cj --arg commit "$(git rev-parse HEAD)" --arg os "macOS $(sw_vers -productVersion)" \
     --arg arch "$(uname -m)" --arg completed "$completed" \
     --arg action "$(shasum -a 256 .github/actions/smoke-tests/action.yml | cut -d' ' -f1)" \
     --arg log "$(shasum -a 256 "$log" | cut -d' ' -f1)" \
     --arg report "$(jq -j .body release.json | shasum -a 256 | cut -d' ' -f1)" \
     '{format:1,repository:"moonrockz/mission-control",tag:.tag_name,commit:$commit,
       check:"Smoke tests (macOS)",result:"passed",os:$os,arch:$arch,action_sha256:$action,
       log_sha256:$log,completed_at:$completed,release_id:.id,report_sha256:$report}' \
     release.json > evidence.json
   ssh-keygen -Y sign -n mission-control-fast-track-v1 -f "$key" evidence.json
   ```

5. **Optionally check the evidence locally.** From a checkout of current
   `main`, point `proof` at the folder with the signed files. With `gh` signed
   in as an administrator, run the read-only check. It reads the release and
   hosted jobs from GitHub. The workflow uses the registered public key again
   before it publishes anything.

   ```sh
   actor="$(gh api user --jq .login)"
   GITHUB_REPOSITORY=moonrockz/mission-control GITHUB_REF=refs/heads/main \
     GITHUB_ACTOR="$actor" GITHUB_TRIGGERING_ACTOR="$actor" \
     TRUSTED_KEY="$(cut -d' ' -f1,2 "$key.pub")" \
     EVIDENCE="$(cat "$proof/evidence.json")" \
     SIGNATURE="$(cat "$proof/evidence.json.sig")" \
     mise run release:fast-track-attest
   ```

6. **Submit as an administrator** from the folder with the signed files in
   the repository. Check the workflow result, the numbered release and the
   `insiders` channel page.

   ```sh
   gh workflow run fast-track-attest.yml --ref main \
     -F evidence=@evidence.json -F signature=@evidence.json.sig
   ```

The verifier rejects a changed report or a newer hosted run attempt. If only
the index refresh fails, resubmit the same two files. The workflow preserves
the original failure, records the local pass once and repeats the normal
checksum and platform selection. It does not rebuild or prune files.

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
