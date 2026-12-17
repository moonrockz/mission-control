---
type: Glossary
title: Glossary
status: draft
tags: [glossary, vocabulary]
description: The words of the product model, and which of them the specifications use today.
---

# Glossary

The words of [the product model](/product-model.md). A word that the specifications in `openspec/specs/` use today has the note "in the specifications". Each other word is new. A word from a proposal has the note "proposed".

The data dictionary in `.mission-control/dictionary/` is the single source of the domain terms of this repository. When a word there has a different definition, the dictionary wins. The notes about the specifications are from 2026-12-09.

## Knowledge

The documents, the dictionary, the schemas, the relationships and the rules of a workspace. It is the foundation of the model.

## Knowledge bundle

A folder of knowledge documents with a root `index.md`. In the specifications. A product lives in one. See [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md).

## Resource

A document with a stable identifier that holds facts. In the specifications. The specifications do not use the word "entity".

## Concept

A term of the data dictionary. In the specifications.

## Project

A repository or folder registered in an instance. Its ProjectId URN identifies it across checkouts. You can browse it and return to setup at any time.

## Product association

A direct link that you confirm from a Project to a Product, Product Suite or Component. Config DB keeps this choice. It grants no ownership or permissions. A Studio link identifies the workspace, bundle and document, even if the title changes.

## Product Suite

A group of Products. Setup follows each current member and counts each active Product once. If the last member leaves, the Suite link stays. The Project needs another path to a Product to remain complete.

## Product

A piece of knowledge that gets the full SDLC. It has components, a charter, a workflow and intent.

## Component

A named part of a Product or Product Suite, such as a service or library. Setup follows the Component to its owner. A legacy Component label alone cannot identify a Studio document.

## Charter

The document that says why a product or a component exists.

## Intent

Something that a product must do or become. It starts as an idea and goes through the workflow. In the specifications, an intent item comes from an OpenSpec change.

## Ready

The state of intent that a team or an engineer can take. It is the hand-off from the stakeholders to the team.

## Workflow

The stages that intent goes through. A product has one overarching workflow.

## Stage

One step of a workflow. A stage can hold a workflow.

## Delivery flow

A workflow inside the delivery stage. The three flows are the standard flow, the campaign flow and the spike flow.

## Work item

One thing that goes through a workflow, such as a change or a wave of a campaign.

## Run

The record of the work on a work item. A run is not a work item. In the specifications since then.

## Expectation

What a stage requires of a run, such as a budget, a wait limit or a check that must pass. Proposed.

## Trigger

A rule that sees a condition of a run and acts on it.

## Tune

A change to a workflow or to a stage.

## Trial

A tune that applies only to the runs that the owner selects, for a limited time.

## Promotion

The reviewed change that writes a tune into the definition files.

## Observation

A fact or a piece of feedback about how the process performed.

## Learning

A claim that groups related observations.

## Improvement plan

The tunes that a set of learnings proposes.

## Adopt

To make a product intent item from an artifact of a framework.

## Materialize

To make the artifacts of a framework from a product intent item.

## Reconcile

To find that product intent and its framework artifacts are out of step, and to propose an update.
