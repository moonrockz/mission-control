---
type: Decision Record
title: Delivery flows are workflows nested in a stage
state: Accepted
decided: 2026-12-09
tags: [workflow, stage, campaign, spike, delivery]
status: stable
description: A stage can hold a workflow, and the standard, campaign and spike flows are workflows inside the delivery stage.
---

# Delivery flows are workflows nested in a stage

A product has one overarching workflow. A stage of a workflow can hold a workflow.

The standard flow, the campaign flow and the spike flow are workflows inside the delivery stage. Each piece of work uses one of them.

## Why

The owner said that campaigns and spikes are "various forms of sub stages or workflows within the delivery stage of our overarching workflow". They are not separate kinds of object beside the workflow.

## What follows

An agent proposed these consequences, and the owner did not object.

- A piece of work is a [run](/glossary.md#run) of a workflow. A campaign is a run of the campaign flow, and each wave is a run inside it.
- The dashboard shows runs. The health of a run is how it compares with the [expectations](/glossary.md#expectation) of its stage.
- A [trigger](/glossary.md#trigger) attaches to a stage or to an expectation.
- To tune the workflow is to change a stage, its expectations or the workflow that it holds.

## Today

These facts are from 2026-12-15.

- The workflow packs in `.mission-control/workflows/` hold the flows. `product-lifecycle.yaml` is the overarching workflow, and its stage `deliver` holds the standard flow, two campaign flows and the spike flow.
- `SOFTWARE_FACTORY.md` describes the same flows, and it wins when a pack disagrees.
- The server derives runs of changes, campaigns and spikes (`openspec/specs/app/runs/spec.md`).

## Related

- [The product model](/product-model.md#the-workflow)
- [The stage names of the workflow](/questions/the-stage-names-of-the-workflow.md)
