# Proposal

## Why

A change on `main` reaches a user only with a stable release, and a stable release takes a long time. The release run of v0.18.0 took 2 hours and 25 minutes. The run of v0.19.0 published nothing: GitHub gave no macOS machine for one build, so all other finished files stayed unpublished.

The channels `dev`, `nightly`, `insiders` and `preview` exist, but no release used one of them. Such a release still waits for the validation, three browser engines, each build and the Linux checks. It also uses the version number of the next stable release, so one version can have only one build on a channel. The program always says that its channel is `stable`.

An example: a person merges a correction at 10:00 and wants to use it in the real app on the same morning. They accept that nobody ran the browser checks. Today they must build it from the source or wait for a full release.

## What Changes

- A new workflow publishes a **fast-track build** for the channel `insiders` or `dev`. It publishes the files of each platform when they are ready and does not wait for another platform or for a check.
- The person who starts it knows what is skipped. The run shows the list before the first build, and the release page has the list `Not checked`.
- The checks still run after the publication. Their results go to the same release page. A build with a failed check gets a warning, and an update no longer offers it.
- Each build has its own number and tag, such as `insiders-42`. The program shows its version, channel, number and commit.
- `mission-control desktop install --channel insiders` installs the newest insiders build next to the stable app. It has its own data, so it does not change the stable app.
- A fast-track build never becomes a stable release. The stable release keeps all of its checks.

### Concepts

`Fast-track build` is a new term, and this change adds it to the project dictionary. The considered terms are `Channel`, which is the track and not one build, and `Release promotion`, which a fast-track build can never have. The term is about the delivery of Mission Control and not a type of document, so a workspace has no class to extend.

### Out of scope

- A skip of a check for a stable release. The administrator flags of `release.yml` stay as they are.
- `mooncakes.io`. A version there is permanent, so a fast-track build never goes there.
- Automatic builds after each merge. The workflow can get this start later.
- The channels `nightly` and `preview`. They keep the path of `release.yml`, and `preview` is still the one to promote.

## Capabilities

### New Capabilities

- `tooling/fast-track`: Publish a build of `insiders` or `dev` before its checks, and report the checks afterwards.
- `app/build-identity`: Show which build runs: version, channel, number and commit.

### Modified Capabilities

- `app/release-channels`: The path of `release.yml` is for `nightly` and `preview`.
- `tooling/release`: The same limit, and `release.yml` refuses `insiders` and `dev`.
- `app/desktop-releases`: Install and update the app from a channel.

## Impact

- A new workflow `.github/workflows/fast-track.yml` and a command in `scripts/`. The workflows for the binaries and for the desktop app are used again.
- A new GitHub environment `release-insiders` without the secret for `mooncakes.io`. An administrator creates it one time.
- `pkgs/contracts`, `apps/cli`, `apps/desktop` and the guides for releases and for the desktop app.
- Add build metadata for fast-track installs. Existing stable records remain readable. The change `scope-verification-by-delivery-intent` also edits `tooling/release`, but not the same requirements.
