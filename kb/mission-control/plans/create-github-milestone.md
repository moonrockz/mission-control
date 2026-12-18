---
type: Milestone
title: Create a GitHub milestone from the plan
id: create-github-milestone
owner: Product owner
workstream: /plans/work-intake.md
tags: [plan, milestone, intake, github]
status: stable
description: A person can create a GitHub milestone from an existing milestone and keep the two connected.
---

# Create a GitHub milestone from the plan

## Conditions

- A person can review the repository and the proposed GitHub milestone before confirming creation.
- The new GitHub milestone contributes work to the existing milestone through a mapping.
- A person can keep using the plan without a GitHub connection.

## Delivery

[Pull request #293](https://github.com/moonrockz/mission-control/pull/293) merged on 2026-12-18.
In Delivery and the CLI, a person can review the repository, account, title, description and due date before creating the GitHub milestone.
Saving the mapping is a separate choice.

The CLI and browser tests used an offline GitHub fixture to check the request and confirm that creation alone leaves the plan unchanged.
