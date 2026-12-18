---
type: Milestone
title: The plan reads GitHub milestones
id: milestones-from-github
owner: Product owner
workstream: /plans/work-intake.md
tags: [plan, milestone, intake, github]
status: stable
description: A team that plans with GitHub milestones sees them in the roadmap, with no second list to keep up to date.
---

# The plan reads GitHub milestones

## Conditions

- A person links a GitHub milestone to a milestone of the plan, and its issues count as work for it.
- A closed GitHub milestone does not reach a milestone of the plan. A person records that result.
- A change in GitHub is in the view after a refresh.

## Delivery

[Pull request #290](https://github.com/moonrockz/mission-control/pull/290) merged on 2026-12-18.
Roadmaps and Milestones in Delivery show the work from each mapped GitHub milestone.

A read-only check used a public GitHub milestone. Browser tests verified that refresh shows changed work, a failed read keeps the last known counts, and closing the GitHub milestone leaves the plan result unchanged.
