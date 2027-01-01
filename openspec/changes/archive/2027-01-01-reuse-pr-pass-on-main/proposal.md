# Proposal

## Why

CI runs all Linux jobs again after a merge, also when `main` then has exactly the files that passed on the pull request. Of the last 30 pushes to `main` before 2027-01-01, 19 repeated a complete Linux pass for an identical Git tree. Those 19 runs used about 2,280 runner minutes. Five of them failed at first, although the same files had passed. One of the five passed on a retry.

A maintainer who merges an up-to-date pull request must see `main` green in minutes. The maintainer must also be able to see which run tested the files.

## What Changes

- On a push to `main`, CI looks for the pull request that made the commit. When CI can prove that a complete Linux pass of that pull request tested the identical tree, it can use that pass and skip the Linux jobs. Lint and validation always run.
- Without a proof, all selected jobs run, as today. This includes a concurrent merge, a fork, missing data and an error of the GitHub API.
- The feature starts in the mode `report`. In this mode CI writes its decision and its reasons, and runs every job. A later one-line pull request changes the mode to `reuse`, after the owner sees the results of at least 10 merges.
- The CI workflow gets a nightly run of all Linux jobs on `main`. It skips them when the commit already has a complete direct Linux pass. It finds the unstable tests that the repeat runs find today.
- The Release workflow and the fast-track workflow can use the same proof, unless a direct run of the same commit failed. A short run on `main` never counts as a complete pass.
- The guides explain the modes, the proof and the nightly run.

Out of scope:

- Reuse for a tree that is different from the tested tree, and targeted checks after `main` moved.
- Reuse of Windows, macOS and binary results on `main`, because a push to `main` does not select them.
- Promotion of built artifacts, a merge queue, and changes to branch protection.
- A change of the smoke tests or of the stable release gates.
- The change of the mode to `reuse`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/ci`: a push to `main` can use the pass of its pull request, with a report mode and a nightly Linux run.
- `tooling/release`: the plan can use the pass of the pull request as evidence for the candidate tree.
- `tooling/fast-track`: an Insiders build shows and uses the pass of the pull request.
- `tooling/software-factory`: the guide states the new cost of a merge.

## Tracking

Beads issue `moonbase-mjo`.

## Impact

- `.github/workflows/ci.yml`: the trigger `schedule`, and the permission `actions: read` for the lint job.
- `.github/workflows/fast-track.yml`: the permission `pull-requests: read` and the token for the job `plan`, and a checkout for the job `check-ci`.
- `scripts/fast-track.mbtx`: the commands `ci-checks` and `check-ci`, which replace two inline scripts of that workflow.
- `scripts/ci-scope.mbtx` with its feature file and tests.
- `scripts/release.mbtx` with the release command fixtures, and `scripts/test-scripts.mbtx` for the shared list of direct events.
- `SOFTWARE_FACTORY.md`, `AGENTS.md` and `docs/guides/release-process.md`.

No published module changes. The change adds no domain concept to the product. It adds the factory terms "Pull request pass" and "Direct run" to the dictionary.
