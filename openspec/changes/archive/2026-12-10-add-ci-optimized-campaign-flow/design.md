# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts of the repository shape the flow:

- `.github/workflows/ci.yml` runs for `pull_request` to `main`, for `push` to `main`, for `merge_group` and for `workflow_dispatch`. Of the other workflows, `copilot-setup-steps.yml` runs for a push or a pull request only when its own file changes, `release.yml` runs for a push to `main` that changes `moon.mod` and for a pull request to any branch that changes a release file, and `site.yml` and `release-tools.yml` run only for `main`. So a push of a branch other than `main` starts no workflow unless it changes `copilot-setup-steps.yml`, but a pull request to the integration branch can start the release dry run. The flow therefore opens no pull request to the integration branch.
- The pre-push hook of `lefthook.yml` runs lint, validate and test before each push.
- `mise run check` runs lint, validate, test, test:launch, test:rego-wasm, test:extension-kits and build (`scripts/ci-local.mbtx`, check level). `ci-ok` needs more jobs: the browser tests, the script tests, the native zig tests, the site, the binaries, the cross builds and the smoke tests. Only the CI of the final pull request runs all of them.
- git-cliff makes the changelog (`cliff.toml`). It reads Conventional Commits and drops each other commit (`filter_unconventional = true`). A scratch test recorded in the campaign issue showed one line for each squash commit and no line for a merge commit.
- The repository allows merge commits. The ruleset of `main` needs only `ci-ok`, with no rule for a linear history.
- `mise run release:prepare` starts from a detached `origin/main` (`scripts/release.mbtx`), so a release comes after the final merge, in its own pull request.

## Goals / Non-Goals

**Goals:**

- One full CI run for a campaign before its merge, on the complete result.
- Parallel workers in their own worktrees, with branches as the means of coordination.
- One commit and one changelog line for each change on the target branch.
- A record of the reviews and the evidence of each squash wave, without pull requests.

**Non-Goals:**

- A tool that does the squash merges or the orchestration. The orchestrator follows the guide.
- A replacement for `ci-ok`. The final pull request keeps the CI gate of the repository.
- A record of squash waves in the situation ledger. Its summary is for one change and one tree, so it cannot describe several waves; a later change can add that.

## Decisions

The worked example is the campaign `extensions` with three changes: `add-kits`, `add-host-limits` and `add-kit-docs`. `add-kit-docs` builds on `add-kits`. Three workers run in parallel, each in a T3 Code thread with its own worktree. The orchestrator runs on Windows. The [flow of a campaign](#flow-of-a-campaign) diagram shows the branches.

#### Flow of a campaign

```mermaid
flowchart LR
  T["main"] --> I["campaign/extensions/integration"]
  I --> A["campaign/extensions/add-kits"]
  I --> B["campaign/extensions/add-host-limits"]
  A --> C["campaign/extensions/add-kit-docs"]
  A -- "squash wave 2" --> I
  B -- "squash wave 3" --> I
  C -- "rebase --onto, then squash wave 4" --> I
  I -- "final pull request, merge commit" --> T
```

Squash wave 1 has the OpenSpec changes of the three changes, and the archive wave comes last. They are not in the diagram.

### FLOW-1. Squash waves without pull requests

The orchestrator integrates each complete change with `git merge --squash` into the integration branch, runs the tasks that make generated files, such as `mise run web:bundle`, and commits once with a Conventional Commits title, for example `feat(extensions): add guest kits`. The generated files are in the same commit, so the changelog has one line for the wave and no extra `chore` line. No pull request opens, so no CI run starts and no reviewer waits on GitHub.

Alternative: a squash merged pull request for each change into the integration branch. It gives a record on GitHub, but it adds the wait of each pull request and starts the release dry run for each one that changes a release file. The commit body and the campaign issue give the record instead (REC-1).

### FLOW-2. Names

The integration branch is `campaign/extensions/integration`, not `campaign/extensions`. Git stores a branch as a file under `refs/heads/`, so a branch `campaign/extensions` and a branch `campaign/extensions/add-kits` cannot both exist.

The guide already uses "wave" for a landing wave of the other campaign flow. This flow says "squash wave", and the guide renames the other flow "campaign flow with landing waves". A rule that says "the campaign flow" or "a wave" without "squash" stays a rule of the landing waves.

### FLOW-3. Roles

The orchestrator owns the integration branch. It makes the branches, starts the workers, integrates the waves in the order of their dependencies, merges the target branch and opens the final pull request. A worker owns one change in its own worktree. It pushes its working branch only to share it with a different machine. It never pushes to the integration branch. When one agent does each change in sequence, it has both roles.

### GATE-1. Gate of a squash wave on the platform that runs the work

Before the orchestrator pushes a wave, the integration branch with the wave passes lint, validate and test on the platform of the orchestrator, here Windows. A run on Linux or macOS is optional, unless the user asks for strict checks on each system. The orchestrator can run the steps of `.github/workflows/smoke-tests.yml` on a different machine of the user when the wave changes code that is different on each system. The record names each platform and commit (REC-1).

The [life of a squash wave](#life-of-a-squash-wave) diagram shows the order, with the recovery paths.

Alternative: a gate on each platform for each wave. It finds a platform fault early, but it makes the slowest machine the speed of the campaign. The user selected speed: the final pull request runs CI on each platform one time.

The change `add-local-ci-proxy` later adds one task for the local run of the CI checks and a container for Linux.

#### Life of a squash wave

```mermaid
stateDiagram-v2
  [*] --> InProgress: worker starts the change
  InProgress --> Reviewed: code review has no blocking finding
  Reviewed --> InProgress: blocking finding
  Reviewed --> Merged: orchestrator squash merges locally
  Merged --> InProgress: conflict or failed gate, orchestrator resets the local integration branch
  Merged --> Integrated: gate passes, record written, orchestrator pushes
  Integrated --> [*]
```

On a conflict or a failed gate, the orchestrator runs `git reset --hard origin/campaign/extensions/integration` and gives the change back. The worker merges the integration branch into its working branch, corrects the change there and reports it again.

### GATE-2. Checks and ticks

A worker can use `Focused` mode, and a squash wave does not need `Strict`. Before the final pull request opens, the integration branch passes the `Strict` gate, and the orchestrator runs the agent `delivery-manager`. Section 6 of `.agents/skills/test-director/references/non-negotiables.md` gets the same exception, so the guide and the skill agree.

The orchestrator ticks the tasks after the `Strict` gate, in the first push of the final pull request. This keeps the rule that a tick follows `Strict` (`Evidence of a task`, section 6 of the invariants, and the CI rule of `AGENTS.md`).

### GATE-3. Delivery checks

The check `checks/drafts/delivery-convergence/` compares a branch with a base. On a working branch the base is the integration branch, so the check reads only that change. On the integration branch the base is the target branch. The requirements wave of a campaign has the requirements of each change, so the orchestrator gives a line budget of 2,000 lines for each change of the wave. Without that, the check would ask to cut a campaign only because it has more than one change.

### REC-1. Record of a squash wave

Each wave has a code review of its diff before the squash merge. The body of the squash commit names the change, the verdict and the platforms and commit of the gate. The orchestrator writes the same facts in a comment on the issue of the campaign. The description of the final pull request lists each wave from those comments.

Alternative: the situation ledger. Its summary (`pkgs/factory/views.mbt`) is for one change, keeps one latest result for each check, and marks evidence of an earlier tree as stale, so it cannot describe several waves without a code change. The issue comments need no code.

### SYNC-1. Integration branch and the target branch

When `main` moves, the orchestrator merges `main` into the integration branch, runs the tasks that make generated files and adds their result to the merge commit. It never rebases or force pushes the integration branch, because each working branch starts from it.

### SYNC-2. Dependent working branches

When the worker of `add-kit-docs` starts its branch from `add-kits`, it records the fork commit F, the commit of `add-kits` at that time, in the campaign issue. After the squash wave of `add-kits`, it runs `git rebase --onto campaign/extensions/integration F campaign/extensions/add-kit-docs`. The recorded F stays correct when `add-kits` is amended later or its branch is deleted, which a `git merge-base` at the time of the rebase does not guarantee.

### CLEAN-1. Cleanup of worktrees and branches

Stale worktrees and branches hide the state of a campaign and fill the disk of each machine. After each squash wave, the orchestrator removes the worktree of the change and deletes the working branch on each machine and on the remote, after each dependent branch recorded its fork commit. After the final pull request merges, or when the owner stops the campaign, it deletes the integration branch and each remaining working branch, removes each remaining worktree, and runs `git worktree prune` and `git fetch --prune`. For a stopped campaign, it records the last commit of the integration branch first.

When a T3 Code thread or an Orca workspace made a worktree, the orchestrator removes it with the tool of that environment, because a worktree removed only with `git worktree remove` can leave a stale record there.

The check is three commands: `git worktree list`, `git branch --list "campaign/<name>/*"` and `git ls-remote --heads origin "campaign/<name>/*"`.

### LAND-1. Archive, final pull request and release

After the `Strict` gate, the orchestrator archives each complete OpenSpec change of the campaign in one squash wave, ticks the tasks, and opens the final pull request. The reviewer checks the integration of the waves; each wave already had its code review. A failed CI job gets a correction as a new squash wave.

The final pull request merges with a merge commit. `main` then has each wave commit, and git-cliff gives one changelog line for each wave and none for the merge commits. A squash merge would give one line for the whole campaign. A wave has no pull request, so its changelog line has no link to a pull request.

When the owner wants a release, the orchestrator runs `mise run release:prepare` on `main` after the merge. The release pull request is the second and last pull request of the campaign.

### SEL-1. Default campaign flow

The CI-optimized campaign flow is the default flow for a campaign. The campaign flow with landing waves stays for two cases: other work needs a change of the campaign on `main` early, or the diff of the campaign is too large for one review.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A fault on a platform that no gate ran shows only in the CI of the final pull request, where it is harder to connect to a wave. | Each wave is one commit, so `git bisect` on the integration branch finds it. A wave that changes code that is different on each system can get an optional run on that system (GATE-1). |
| The final pull request is large. | Each wave had its code review. The review of the final pull request checks the integration, and its description lists the record of each wave (REC-1). |
| `main` moves during a long campaign, and the final merge gets conflicts. | The orchestrator merges `main` into the integration branch at each checkpoint (SYNC-1). Keep a campaign short. |
| The final pull request runs the release dry run too, because it changes release files. | That run checks the release before the release pull request. It is part of the one CI run of the campaign. |

## Migration Plan

The change adds a flow and keeps the campaign flow with landing waves. An open campaign keeps the flow that its owner selected. To roll back, revert the change.
