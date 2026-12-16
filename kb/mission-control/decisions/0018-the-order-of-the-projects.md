---
type: Decision Record
title: The order of the projects
state: Accepted
decided: 2026-12-09
tags: [plan, order, projects]
status: stable
description: Five projects, from a read-only shell and Home to the improvement loop.
---

# The order of the projects

The model is too large for one project. It divides into five projects, in this order.

1. The shell with the left strip, and a read-only Home on the data of today
2. The vocabulary, the product, the component and the charter
3. The definition of the workflow, with the stages of intent before delivery, the runs, and its CLI
4. The triggers
5. The improvement loop

## How the order changed

An agent first proposed this order, and the owner did not confirm it:

1. The vocabulary, the product, the component and the charter
2. The definition of the workflow, with the stages of intent before delivery, and its CLI
3. The runs and the dashboard
4. The triggers
5. The improvement loop

An early mockup of the shell showed that each value of Home exists today, in the OpenSpec changes, the ticks of their tasks, the Git branches, the pull requests and the delivery-convergence check. The three delivery flows are in `SOFTWARE_FACTORY.md`, so a run can be derived from a branch and its change. No product, charter or declared workflow was necessary.

The agent then proposed to move a read-only shell and Home to the first place, and the owner accepted it on 2026-12-09.

## Why this order

The work started because an agent was off its plan for two hours, and the owner had no place to see it. The first project gives that place, and this repository uses it at once.

After it, each project needs the one before it. A workflow belongs to a product. A run is intent that goes through a workflow. A trigger acts on a run. The improvement loop tunes all of them.

The decisions 0001 to 0007 belong to the projects 3 to 5. They do not change.

## The cost

The first Home derives its runs from Git and OpenSpec. It does not read declared runs. When the projects 2 and 3 arrive, Home changes to group the runs by product and by stage, and a part of the first Home is replaced.

## Not in the list

The work on the UI for each persona goes with each project. See [The personas and their home views](/questions/the-personas-and-their-home-views.md).

## Today

These facts are from 2026-12-15.

All five projects are complete: issues [#114](https://github.com/moonrockz/mission-control/issues/114), [#116](https://github.com/moonrockz/mission-control/issues/116), [#117](https://github.com/moonrockz/mission-control/issues/117), [#118](https://github.com/moonrockz/mission-control/issues/118) and [#119](https://github.com/moonrockz/mission-control/issues/119). The last one closed on 2026-12-15.

## Related

- [The main items are in a left strip of icons](/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md)
- [Home opens on Today](/decisions/0021-home-opens-on-today.md)
- [The delivery flow for this work](/questions/the-delivery-flow-for-this-work.md)
