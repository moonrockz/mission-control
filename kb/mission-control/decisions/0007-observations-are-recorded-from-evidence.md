---
type: Decision Record
title: Observations are recorded from evidence
state: Accepted
decided: 2026-12-09
tags: [observation, learning, improvement, evidence]
status: stable
description: Mission Control records observations automatically, and they go through learnings and an improvement plan to a trial and a promotion.
---

# Observations are recorded from evidence

Mission Control records [observations](/glossary.md#observation) automatically from evidence. The owner can add observations.

Observations go to learnings. Learnings go to an improvement plan. The plan gives a trial tune, and the trial can become a promotion.

The owner approves each trial and each promotion. An agent can write the draft of an improvement plan.

## Why

If only people record observations, the record misses the events that no person watched. The run of 2026-12-09 was such an event.

## Cost

Each source of evidence needs an adapter into the stream of observations. Mission Control must also remove duplicates, so that one blocked run does not give 40 observations.

## Sources of evidence

An agent proposed this list. It is not complete and not decided.

- The verdicts of the delivery manager
- The escalations of the factory ledger
- The firings of triggers
- The failures of checks
- The CI measurements of `scripts/factory-metrics.mbtx`

## Today

These facts are from 2026-12-15.

Mission Control captures observations, and a person reviews the learnings and the plans. See `openspec/specs/app/improvement-evidence/spec.md` and `openspec/specs/app/improvement-plans/spec.md`.

## Related

- [A tune is a trial before it is a promotion](/decisions/0006-a-tune-is-a-trial-before-it-is-a-promotion.md)
- [The improvement loop is a workflow](/decisions/0013-the-improvement-loop-is-a-workflow.md)
