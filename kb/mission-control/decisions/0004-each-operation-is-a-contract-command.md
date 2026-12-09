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

The workflow commands do not obey the rule. `save_workspace_workflow` and `evaluate_workspace_sdlc` are in `pkgs/contracts/app/sdlc.mbt`, and `apps/cli` has no workflow command. New work must close this gap and must not make it larger.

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
