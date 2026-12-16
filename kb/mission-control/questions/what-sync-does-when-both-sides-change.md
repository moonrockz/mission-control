---
type: Question
title: What sync does when both sides change
state: Answered
asked: 2026-12-09
tags: [sync, intent, openspec]
status: stable
description: The owner answered that a flag and a draft update for approval are sufficient.
---

# What sync does when both sides change

The owner answered this question on 2026-12-09. The answer is in [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md#when-both-sides-change).

## The case

A product manager makes the scope of a product intent item smaller after its OpenSpec change exists. At the same time, an engineer adds two requirements to that change.

What does Mission Control do?

## The proposed answer

Mission Control shows on the dashboard that the two are out of step. It writes the draft of an update to the OpenSpec change. A person approves the draft or rejects it.

## The answer

The question was if that is sufficient as sync, or if an edit on one side must go to the other side automatically. The owner said that the proposed answer is sufficient.

## Related

- [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md)
- [Intent starts in the bundle or in a framework](/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md)
