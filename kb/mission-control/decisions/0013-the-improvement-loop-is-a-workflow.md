---
type: Decision Record
title: The improvement loop is a workflow
state: Proposed
tags: [improvement, workflow, run]
status: draft
description: Improve is a stage, so an improvement plan is a run that the dashboard and the triggers see.
---

# The improvement loop is a workflow

An agent proposed this record in the design conversation of 2026-12-09. The owner has not confirmed it.

Improve is a stage of the workflow of a product, and it holds its own workflow. Each improvement plan is a run of that workflow.

## Why

The loop then needs no separate system.

- The dashboard shows each improvement plan, because it shows runs.
- A trigger can act on the loop. An example is a learning that has three observations and no plan after one week.
- The owner can tune the loop in the same way as each other stage.

## Today

These facts are from 2026-12-15.

The owner has not confirmed this record, but the code follows it. `.mission-control/workflows/product-lifecycle.yaml` has the stage `improve`, which holds the workflow `improvement-v1`.

## Related

- [Observations are recorded from evidence](/decisions/0007-observations-are-recorded-from-evidence.md)
- [Delivery flows are workflows nested in a stage](/decisions/0002-delivery-flows-are-workflows-nested-in-a-stage.md)
