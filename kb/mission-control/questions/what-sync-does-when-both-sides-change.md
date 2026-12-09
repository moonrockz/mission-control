---
type: Question
title: What sync does when both sides change
state: Open
asked: 2026-12-09
tags: [sync, intent, openspec]
status: draft
description: The owner has not answered this question.
---

# What sync does when both sides change

This is the first question to answer. The conversation stopped here.

## The case

A product manager makes the scope of a product intent item smaller after its OpenSpec change exists. At the same time, an engineer adds two requirements to that change.

What does Mission Control do?

## The proposed answer

Mission Control shows on the dashboard that the two are out of step. It writes the draft of an update to the OpenSpec change. A person approves the draft or rejects it.

## What the owner must say

Is that sufficient as sync, or must an edit on one side go to the other side automatically?

## Related

- [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md)
- [Intent starts in the bundle or in a framework](/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md)
