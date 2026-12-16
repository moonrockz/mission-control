---
type: Decision Record
title: Sync is adopt, materialize and reconcile
state: Accepted
decided: 2026-12-09
tags: [sync, intent, openspec, superpowers, adapter]
status: stable
description: Three operations with one authoritative form at a time replace a two-way merge between product intent and a framework.
---

# Sync is adopt, materialize and reconcile

An agent proposed this record in the design conversation of 2026-12-09, and the owner accepted it on the same day.

Mission Control does not promise a two-way merge between product intent and the artifacts of a framework. It has three operations.

- [Adopt](/glossary.md#adopt) goes from the framework to the product. An artifact of a framework with no product intent becomes a product intent item with a link to its source. This is the migration into the product.
- [Materialize](/glossary.md#materialize) goes from the product to the framework. A product intent item produces the artifacts of the framework at the hand-off. Mission Control records the link and a fingerprint of the intent at that time.
- [Reconcile](/glossary.md#reconcile) keeps the two in step. Mission Control sees when one side changed after the link, and proposes an update for a person to approve. It does not change either side silently.

One form is authoritative at a time. The product intent owns the purpose and the scope. After the hand-off, the artifact of the framework owns the detailed requirements and the tasks.

Mission Control keeps the link. The files of a framework stay as the tools of that framework expect them.

## When both sides change

A product manager makes the scope of a product intent item smaller after its OpenSpec change exists. At the same time, an engineer adds two requirements to that change.

Mission Control shows on the dashboard that the two are out of step. It writes the draft of an update to the OpenSpec change for the smaller scope. A person approves the draft or rejects it.

The two new requirements stay in the change. If they are outside the smaller scope, the draft says so, and a person decides.

The owner accepted this behavior as sufficient for sync. An edit on one side does not go to the other side automatically.

## Why not a two-way merge

The four frameworks divide intent in different ways. OpenSpec has a proposal, a design, spec deltas and tasks. Superpowers has a spec and a plan. No shared model keeps all of that through a round trip. When two people edit the two sides, the result is a conflict in prose, and nobody merges prose well.

## Cost

Each reconcile needs an approval. Each framework needs a reader and a writer.

## Order

This part is a proposal, and the owner has not confirmed it. OpenSpec first and Superpowers second, because this repository uses both. BMAD and SpecKit come later through the same trait. Nobody checked their file formats, so their effort is not known.

## Today

These facts are from 2026-12-15.

- The commands `mission-control intent status`, `adopt`, `materialize` and `reconcile` exist for OpenSpec and Superpowers (`openspec/specs/cli/intent/spec.md`).
- A reconcile changes a file only with an explicit approval of the exact draft.

## Related

- [Intent starts in the bundle or in a framework](/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md)
- [What sync does when both sides change](/questions/what-sync-does-when-both-sides-change.md)
