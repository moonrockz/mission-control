---
type: Question
title: Shared state for a team
state: Open
asked: 2026-12-09
tags: [state, team, server]
status: draft
description: Mission Control runs on one machine today, and the model has stakeholders and teams.
---

# Shared state for a team

Mission Control is an app on one machine today. Its list of projects is the list of folders on that machine.

[The product model](/product-model.md) has product managers, architects, business analysts and teams who work on the same intent. The runs, the health, the firings of triggers and the audit trail are live state that is not in Git.

Where is that state when more than one person must see it?

## Why it is not answered

The conversation did not get to it. The answer changes the server, so it must come before the project for the runs and the dashboard.

## Today

These facts are from 2026-12-15.

The question is still open. The runs, the ledger and the audit records exist, and each machine has its own.

## Related

- [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md)
- [The order of the projects](/decisions/0018-the-order-of-the-projects.md)
