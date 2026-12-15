---
type: Decision Record
title: The definition is files and the state is live
state: Accepted
decided: 2026-12-09
tags: [definition, state, review, version-control]
status: stable
description: A process definition is reviewed files, and runs, health and audit records are live state outside Git.
---

# The definition is files and the state is live

The definition of a process is files under version control. It has the stages, the workflows that they hold, the expectations and the trigger rules. A change to the definition goes through review.

The state is live and is not in Git. It has the runs, their health, the firings of triggers and the audit trail.

## Why

The definition is policy. A bad edit can let an agent skip a gate, so a person must review each change.

The state changes each minute. Git is the wrong place for it.

## What follows

- The definition files are in the home of the product. See [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md).
- Review alone is slow, so a change can start as a trial. See [A tune is a trial before it is a promotion](/decisions/0006-a-tune-is-a-trial-before-it-is-a-promotion.md).

## Not decided

Where the live state is when a team shares it. See [Shared state for a team](/questions/shared-state-for-a-team.md).

## Today

These facts are from 2026-12-15.

- The definition is in `.mission-control/workflows/` and `.mission-control/workflow.toml`.
- The live runs, the ledger and the audit records are outside Git. See `openspec/specs/app/runs/spec.md` and `openspec/specs/app/workflow-ledger/spec.md`.
