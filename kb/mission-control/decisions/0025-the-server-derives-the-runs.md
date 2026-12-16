---
type: Decision Record
title: The server derives the runs
state: Accepted
decided: 2026-12-09
tags: [server, home, runs, performance]
status: draft
description: The server derives the runs of Home from Git, the OpenSpec changes and GitHub in parallel, and calculates the convergence numbers itself.
---

# The server derives the runs

The server derives the runs of Home from Git, from `openspec/changes/` and from GitHub. It reads the sources in parallel. It calculates the numbers of the delivery-convergence check itself, from `git log --numstat`, and does not run `check.mbtx`.

The owner accepted this on 2026-12-09, after the spike of the shell ([issue #115](https://github.com/moonrockz/mission-control/issues/115)).

## What the spike measured

On this repository, with 55 local branches, 21 worktrees and 8 open changes, on macOS:

| Source | Wall time |
| --- | --- |
| The branches, the worktrees, the tasks of all changes | about 40 ms each |
| The commits and the added lines of one branch | 38 ms and 69 ms |
| All 55 branches, one after the other | 1.77 s |
| `gh pr list` | 0.55 to 1.1 s |
| `git fetch` | 0.41 s |
| `check.mbtx`, first run and later runs | 0.72 s, then 0.1 to 0.26 s |
| The whole derivation, one source after the other | 4.3 to 4.7 s |
| The whole derivation, in parallel | 0.49 to 0.64 s |

## Why

- In parallel, the derivation is fast enough for a page that refreshes. One source after the other, it is not.
- `check.mbtx` reads only `HEAD` of its folder, so it cannot measure a branch without a worktree. One process for each run also costs about 100 ms.

## What follows

- The server reads `gh` on a timer and serves the last value, because `gh` needs the network and is the slowest source.
- The server runs `git fetch` on a timer, not at each refresh.
- The rules of the convergence check have one implementation that the check and the server share.

## Today

These facts are from 2026-12-15.

The server derives the runs, and `mission-control run list` shows the same values (`openspec/specs/app/runs/spec.md`, `openspec/specs/cli/run/spec.md`).

## Related

- [Home opens on Today](/decisions/0021-home-opens-on-today.md)
