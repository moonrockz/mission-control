---
title: Insiders builds
summary: Try new Mission Control changes early with insiders and dev fast-track builds alongside your stable installation.
order: 4
---
# Insiders builds

A **fast-track build** lets you try merged changes on `main` (`insiders`) or a
development branch (`dev`) without waiting for a full stable release. Each
platform publishes as soon as its binary starts and passes its checksum check,
and the remaining checks run afterwards on the same release page.

> [!WARNING]
> **Shared workspace files:** Your `insiders` instance keeps its own port
> (`3091`), private records, and login separate from `stable` (`3090`; see
> [Instances](instances.md#files)). However, files inside your repositories and
> the `__mission-control__` Git branch are shared across installations. An
> insiders build can write a newer format to shared workspace files, so test new
> builds on a branch or a backup when you cannot risk format changes.

## Stable vs. fast-track channels

| Property | `stable` | `insiders` | `dev` |
| --- | --- | --- | --- |
| Source | Tagged `vX.Y.Z` release on `main` | Tip of `main` | Any repository branch |
| Application version | Released version | Next release version calculated from the pinned commit | Version in the source branch |
| Tag format | `v0.19.0` | `insiders-1`, `insiders-2`, … | `dev-1`, `dev-2`, … |
| Default instance and port | `stable` (`3090`) | `insiders` (`3091`) | `dev` (`3093`) |
| Checks before publish | Full release gate | Startup and SHA-256 only; full checks run after | Startup and SHA-256 only; full checks run after |
| Promotable to stable | Already stable | Never | Never |

## Install the insiders desktop app alongside stable

Installing `insiders` leaves your `stable` app untouched. Before downloading,
the command prints the build tag, commit, shared-file warning, and every check
that has not passed yet.

```shell
mission-control desktop install --channel insiders
mission-control desktop --instance insiders
```

If the newest insiders build is not ready for your platform yet (for example,
macOS is still waiting for a runner), the command tells you and installs the
newest earlier build that has files for your platform.

To keep your insiders app up to date:

```shell
mission-control desktop update --channel insiders
```

When you run `mission-control desktop update` with no `--channel` option on a
stable installation, it checks only `stable` releases. On an insiders
installation (`--instance insiders`, or from an insiders CLI binary), it stays
on `insiders` and compares build numbers even when two builds share the same
application version.

If a check fails after publication, the release page shows a warning at the top
and the `insiders` channel list moves back to the newest earlier good build.
Running `mission-control desktop update --channel insiders` then rolls back to
that good build automatically.

## Download and verify the insiders CLI directly

Each fast-track release publishes per-target archives and `.sha256` checksum
lists. For example, to download and verify the first `linux-x64` insiders build
(`insiders-1`):

```shell
gh release download insiders-1 \
  --repo moonrockz/mission-control \
  --pattern 'mission-control-linux-x64.tar.gz' \
  --pattern 'cli-linux-x64.sha256'
sha256sum -c cli-linux-x64.sha256
tar -xzf mission-control-linux-x64.tar.gz
./mission-control version
```

`./mission-control version` prints the application version, build tag and full
Git commit. For example, a build targeting the next minor release might print

```text
mission-control 0.20.0 insiders-42 d4fe18a90aa725dc6a84b3b60e3e72f0c7f32944
```

Here `0.20.0` is the release target at build time. Later changes on `main`
can move that target. The tag `insiders-42` identifies this particular
prerelease. Build numbers continue across stable releases. Earlier builds
such as `insiders-2` keep the version they shipped with.

## Check build identity for problem reports

Include your build identity when reporting a problem:

- **Command line:** Run `mission-control version`.
- **Web UI or desktop window:** Open **Settings** and read the **Build** section
  at the bottom of the Settings navigation rail. Stable builds show the version
  and channel; fast-track builds also show the build tag, number, and full Git
  commit.

## Mirrors

If your team mirrors releases with `desktop.source` (see
[Desktop window](desktop.md#download-through-a-proxy-or-from-a-mirror)), mirror
the channel index at `<mirror>/insiders/desktop.json` and each referenced
build's archives under `<mirror>/insiders-<number>/` (or `<mirror>/insiders/`).
