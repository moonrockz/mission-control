---
type: Question
title: The delivery flow for this work
state: Answered
asked: 2026-12-09
answered: 2026-12-09
tags: [delivery, campaign, spike, factory]
status: stable
description: Each project selects its delivery flow when its design is approved, and the first project is a spike and then the standard flow.
---

# The delivery flow for this work

[The order of the projects](/decisions/0018-the-order-of-the-projects.md) has five projects. That is a group of related changes, which `SOFTWARE_FACTORY.md` calls a campaign.

`AGENTS.md` says that an agent asks the owner at the start of a campaign if it uses the campaign flow. An agent must not select that flow without an answer.

Does this work use the campaign flow, or does each project go through the standard flow?

## The answer

The owner answered on 2026-12-09.

- Each project selects its delivery flow when its design is approved. The size of the work decides.
- The first project, the read-only shell and Home, is a spike and then the standard flow.
- The third project, the workflow definition, the runs and the CLI, is the most likely campaign.
- The product keeps the three flows: standard, campaign with its waves and integration branch, and spike. See [Delivery flows are workflows nested in a stage](/decisions/0002-delivery-flows-are-workflows-nested-in-a-stage.md).

## A gap

`SOFTWARE_FACTORY.md` has the standard flow and the campaign flow. It does not have the spike flow. The spike of the first project is the first use of that flow. Its rules go into `SOFTWARE_FACTORY.md` after the spike, from what the spike taught.
