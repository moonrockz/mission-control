---
type: Decision Record
title: Each operation is a contract command
state: Accepted
decided: 2026-12-09
tags: [cli, contracts, server]
status: stable
description: The CLI and the UI call the same command for each piece of information and each operation.
---

# Each operation is a contract command

Each piece of information and each command of Mission Control is available from the `mission-control` command and through the server. The CLI and the UI call the same contract command.

## Why

This is a principle of the owner, and it is point 9 of [the product model](/product-model.md). The requirement "One operation for the UI and the CLI" in `openspec/specs/contracts/commands/spec.md` already states it.

## Today

These facts are from 2026-12-15.

- The CLI has commands for the workflow, the runs, the intent, the triggers, the improvements and the products. Each one calls the operation that the UI calls.
- A gap is still there: `save_workspace_workflow` and `evaluate_workspace_sdlc` have no command of their own in `apps/cli`. They are in the tool registry, which `mission-control tool` uses. New work must close this gap and must not make it larger.

## What follows

An agent can ask the CLI for the rules of the stage that it works in. It does not need text that a tool generates from the definition.

These command names are examples. They are not decided.

```text
mission-control process show --stage deliver --json
mission-control process tune --trial --runs <id>
mission-control process promote
mission-control run list --stalled
mission-control trigger audit
```

## Related

- [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md)
