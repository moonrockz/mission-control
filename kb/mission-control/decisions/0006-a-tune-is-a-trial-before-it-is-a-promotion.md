---
type: Decision Record
title: A tune is a trial before it is a promotion
state: Accepted
decided: 2026-12-09
tags: [tune, trial, promotion, improvement]
status: stable
description: A change to a workflow applies to selected runs first, and a reviewed promotion makes it permanent.
---

# A tune is a trial before it is a promotion

A [tune](/glossary.md#tune) is a change to a workflow or to a stage. It has two steps.

1. A trial applies the tune immediately to the runs that the owner selects. Mission Control records the trial in the live state with an end date, and the dashboard marks those runs.
2. A promotion writes the tune into the definition files as a change that a person reviews and merges. After the merge, the tune applies to each run.

## Why

Review alone is slow. The owner sees a problem now, and the correction waits for a pull request. A change without review is not safe, because the definition is policy.

The factory already uses this pattern for its checks, which go from a draft to a trial to the baseline. The owner called the idea of promotion "perfect".

## The addition of the owner

Observations, learnings and feedback go into an improvement plan. The plan gives a change. The owner tries the change and then promotes it. See [Observations are recorded from evidence](/decisions/0007-observations-are-recorded-from-evidence.md).

## What follows

A linked bundle is read-only. Thus a promotion changes the files in the home of the product, and the process changes in one place only. See [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md).

## Today

These facts are from 2026-12-15.

Trials and promotions exist. See `openspec/specs/app/workflow-trials/spec.md` and `openspec/specs/app/workflow-promotion/spec.md`.

## Related

- [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md)
- [The product model](/product-model.md#the-improvement-loop)
