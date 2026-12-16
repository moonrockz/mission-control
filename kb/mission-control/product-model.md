---
type: Design Note
title: The product model
status: draft
tags: [product, model, workflow, intent, knowledge]
description: The owner's model of what Mission Control is for, in nine points, with the pictures of the workflow and of the improvement loop.
---

# The product model

The owner gave this model on 2026-12-09. The nine points are the words of the owner. The pictures came from the conversation, and the stage names in them are guesses.

## Where it started

An agent worked alone on a campaign for 2 hours and 10 minutes. It wrote about 3,700 lines of requirements and no code, and it ended its turn when CI started. The owner had no place to see that the work was off its plan, and no way to push it forward.

The owner asked for three things.

1. A dashboard that tracks work, campaigns and spikes, and shows their health.
2. Alerts and triggers that keep the work moving.
3. The ability to change the whole workflow, or one stage of it.

The owner also said that the UI does not serve the different modes, perspectives and personas of a user.

## The nine points

1. Knowledge is the foundation. With it a team defines requirements, relationships, schemas and data dictionaries.
2. A product is a piece of knowledge that gets the full SDLC.
3. A product has components, such as services, databases, UIs and named sub-systems.
4. Intent starts as ideas and intake. It goes through exploration, discovery and refinement with stakeholders until a team or an engineer can take it. The stakeholders are product managers, product owners, engineering leads, directors, architects and business analysts. Some planning happens here, and the team keeps the fine-grained planning.
5. The delivery workflow starts when the team has the intent. It has lower-level design, planning, code and tests.
6. AI agents supplement each of these activities. That automation is the software factory, and Mission Control is its command center.
7. Agents need automation, and automation also helps to create intent. Thus each process needs a scorecard and quality checks.
8. Monitoring and observability are paramount.
9. Each piece of information and each command of Mission Control is available from the CLI and through its server.

## The model in one picture

```text
Knowledge  (dictionary, schemas, relationships, rules, documents)
  +-- Product
        +-- Components  (services, databases, UIs, sub-systems)
        +-- Workflow    (stages, and a stage can hold a workflow)
        +-- Intent      (goes through the workflow, with a score and a gate at each stage)

People and agents do the work of a stage.
Mission Control watches the work, fires triggers and keeps the record.
The CLI, the UI and the server share each operation.
```

## The workflow

```text
Workflow of a product
  Intake -> Explore -> Refine -> Ready  ||  Deliver -> Release -> Improve
                                             |
                                             +-- standard flow  (one change, one pull request)
                                             +-- campaign flow  (waves, integration pull requests, a release)
                                             +-- spike flow     (a time limit, throwaway work, a finding)
```

The line `||` is the hand-off from the stakeholders to the team. Only the delivery stage and its three flows come from the owner. `.mission-control/workflows/product-lifecycle.yaml` now uses the same names, with Ready as a gate and not as a stage. See [the stage names of the workflow](/questions/the-stage-names-of-the-workflow.md).

A piece of work is a run of a workflow. A campaign is a run of the campaign flow, and each wave is a run inside it. See [Delivery flows are workflows nested in a stage](/decisions/0002-delivery-flows-are-workflows-nested-in-a-stage.md).

## The improvement loop

```text
Observation -> Learning -> Improvement plan -> Trial tune -> Promotion
     ^                                             |
     +------- the trial runs give new observations +
```

The owner ran this loop by hand on 2026-12-09. The long run was the observation. The proposal for the delivery manager was the plan. Its draft check is the trial, and a move of that check to the baseline is the promotion. See [A tune is a trial before it is a promotion](/decisions/0006-a-tune-is-a-trial-before-it-is-a-promotion.md) and [Observations are recorded from evidence](/decisions/0007-observations-are-recorded-from-evidence.md).

## What the product has today

[Repository facts](/repository-facts.md) compares each point with the code. On 2026-12-15 each point has a first version. The largest gaps are the types that a team adds in RDF, the charter of Mission Control itself, and state that a team shares.
