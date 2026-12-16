# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts are from `main` at commit `d0053184` and from the release runs 49550826786 (v0.18.0) and 49840878625 (v0.19.0).

- `release.yml` accepts the channels `dev`, `nightly`, `insiders`, `preview` and `stable`. A channel that is not `stable` skips only the checks on macOS and Windows and the publication to `mooncakes.io`.
- The job `build` waits for each binary and for the desktop app of each platform. One missing machine thus stops all files.
- `Version` has three numbers and no suffix. The contracts and two scripts have a copy of this rule. The tag and the list of files come from this version.
- `Channel::current()` always gives `Stable`.
- The app gets `latest/download/desktop.json`, which is always the newest stable release.
- An instance has its own folder, port, login and private records. The default instance of a build has the name of its channel, and `insiders` already has the port 3091.
- The GitHub environment `release-production` has the credentials for `mooncakes.io`.
- `release.yml` has one concurrency group, so a second run waits for the first one.

In the run of v0.18.0, these jobs needed this time after the start of the run:

| Files | Ready after |
| --- | --- |
| Commands for Windows, macOS and Linux | 9 to 16 minutes |
| Desktop app for Windows | 9 minutes |
| Desktop app for Linux | 20 minutes |
| Desktop app for macOS | 23 minutes, 10 of them without a machine |
| Full stable release | 145 minutes |

## Goals / Non-Goals

**Goals:**

- A person can use a merged change in the real app in less than 30 minutes on Linux and Windows.
- Nobody uses an unchecked build without knowing it.
- An unchecked build cannot become a stable release by mistake.

**Non-Goals:**

- A faster stable release.
- Proof that a build is good. The checks after the publication give this, and only later.

## Decisions

#### From the start to the checked build

```mermaid
sequenceDiagram
  actor Admin as Administrator
  participant Run as Fast-track workflow
  participant Page as Release page
  participant App as Insiders app
  Admin->>Run: start on main, channel insiders
  Run-->>Admin: list of the checks that did not pass
  Run->>Page: insiders-42, prerelease, Not checked
  Run->>Page: files of each platform when they are ready
  App->>Page: install or update
  Run->>Run: remaining checks
  alt each check passes
    Run->>Page: results
  else a check fails
    Run->>Page: warning, and updates get insiders-41
  end
```

### TRACK-1. A separate workflow

The fast track is `fast-track.yml`, and `release.yml` refuses its two channels. The gate of `release.yml` stays strict, so nobody must prove that a new condition keeps a stable release safe. The two workflows use the same parts for the binaries and for the desktop app.

The alternative was more skip flags in `release.yml`. That file has 1265 lines and a gate that compares each result with each flag. A fast path there would weaken the gate that protects the permanent publication.

### ID-1. The build has its own identity, and the version does not change

A build has the version of its source, its channel, a number and its commit. The tag is `insiders-42`. The workflow writes the identity into the source before the build, as `scripts/versions.mbtx` does for the version.

The alternative was a version such as `0.20.0-insiders.42`. `Version` then needs a suffix in the contracts, in two scripts and in the formats that have a version. Older programs refuse such a version. It also needs the next version number, and nobody knows that number before the release. The tag `insiders-42` does not match `v*`, so it starts no stable release.

The number is the next one after the highest tag of the channel. The creation of the tag on GitHub reserves it. If two runs select one number, the second creation fails and the run takes the next number.

### SKIP-1. Only a file that cannot work stops the publication

Two things stop a file: a wrong checksum, and a program that does not start on the machine that built it. They need seconds and prevent a build that nobody can use. Everything else is in the list `Not checked`.

The macOS command is built on Linux and cannot start there. The page says that nobody started it. The desktop app for macOS comes from a macOS machine, so the workflow starts it.

The administrator confirms nothing more. The start of this workflow is the decision, the summary of the run has the list, and the run has the name of the person. A reason in free text adds work and does not help a user.

### CHECK-1. The checks come after the publication

The same run starts the checks that did not pass for this commit: the CI, three browser engines and the smoke checks of each platform. If the CI of the commit still runs, the workflow uses its result and does not start it again.

### LIST-1. One small list says which build is the newest good one

A release with the tag `insiders` has only the list of the newest build without a failed check, for each platform. The app reads this list as it reads `desktop.json` today. A failed check puts the earlier build back. Thus a user with a bad build gets a good one with the next update, also when its number is lower.

The alternative was a search through the GitHub API. It has a limit for users without a login, and a mirror does not have it.

### STABLE-1. A fast-track build never becomes stable

The promotion of `release.yml` needs a version tag, and the release tools also refuse a build with the identity of a fast track. `preview` stays the channel for a build that can become stable without a new build.

### AUTH-1. Less access than a stable release

The workflow uses the environment `release-insiders`, which has no secret. It can write releases, but not publish modules. An administrator must start it. `insiders` comes only from `main`, so each insiders build has a reviewed source. `dev` can come from a branch, and its page has the name of the branch.

## Risks / Trade-offs

- **[A bad build reaches a user]** → The user selected the channel, the page and the install command name the missing checks, and the next update gives a good build.
- **[An insiders build changes shared files in a new format]** → The private records are separate for each instance. The files of a workspace and the branch `__mission-control__` are not. The install command says this before the download, and the guide has the same warning.
- **[A fast-track build takes the macOS machine that a stable release needs]** → The administrator can select the platforms. The checks on macOS start only when no stable release runs.
- **[Many old builds]** → The workflow keeps the newest ten builds of each channel and removes the files of earlier ones. It keeps the tags, so no number is used again.
- **[The identity is missing after a local build]** → The program then shows `stable` as today, and the fast-track workflow checks the identity when it starts the program.

## Migration Plan

1. Merge the code. Nothing changes for users of a stable release.
2. An administrator creates the environment `release-insiders`.
3. The first insiders build comes from `main`. Install it next to the stable app and run one update.

To go back, remove the workflow and the releases of the channel. Stable releases do not use them.

## Approved operating rules

Run the workflow manually on main. For dev, select a source branch in this repository. Resolve its commit once. For insiders, use the tip of main. Check administrator access for the original and current actors, including reruns. Use the main-only environment for publication. Build with read access in separate jobs and keep branch code away from release credentials. Publish data files from the same run without executing them in the publisher.

Use one manifest and checksum list per platform. Keep tasks for commands and desktop apps independent. An embedded fast-track identity takes priority over version-only ledger entries, including entries for promoted releases.

## Start

An administrator starts each build by hand.
