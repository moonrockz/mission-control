---
type: Decision Record
title: Triggers act within the rules of the owner
state: Accepted
decided: 2026-12-09
tags: [triggers, automation, agents, audit]
status: stable
description: A trigger can do work, a risky action asks first, and each action has an audit record.
---

# Triggers act within the rules of the owner

A trigger can do work. It can resume or start an agent, run a check, or open an issue. It does this within rules that the owner sets.

A risky action asks the owner first. Each action of a trigger has an audit record.

## Why

The owner asked for "alerts and triggers to keep things moving forward". A trigger that only sends an alert keeps the owner as the person that each blocked run waits for.

On 2026-12-09 an agent ended its turn when CI started on a pull request. Nothing started the next task, and the owner did not know.

## Cost

The process definition must say which actor can do which action. Mission Control must keep the audit records.

## Not decided

Which actions are risky.

## Today

Mission Control has an agent runtime with CLI providers, so it can start an agent. It has no triggers.

## Related

- [Delivery flows are workflows nested in a stage](/decisions/0002-delivery-flows-are-workflows-nested-in-a-stage.md)
- [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md)
