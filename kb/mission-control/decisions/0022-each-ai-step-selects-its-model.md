---
type: Decision Record
title: Each AI step selects its model
state: Accepted
decided: 2026-12-09
tags: [agents, models, workflow, process, rules]
status: draft
description: Each stage or step that an AI agent does has a default model, and lists of allowed and excluded models limit the choice.
---

# Each AI step selects its model

The owner decided this on 2026-12-09.

- Each stage or step of a flow that an AI agent does has a default model. That model is selected when the step starts.
- Lists of allowed models and of excluded models limit the choice. For example, an owner can exclude each Codex 6.2 model.

## Why

The owner asked for it. The rules of this repository already select models by hand:

- `AGENTS.md` asks for an adversarial reviewer on a different model from the model that wrote the work.
- The extensions campaign of issue #106 does not use Codex reviews. That is a rule for one run.

## What follows

An agent proposed this part. The owner has not confirmed it.

- The default model and the lists are part of the definition of the workflow, in reviewed files. See [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md).
- A rule names models by a pattern over the provider, the family and the version, such as all models of the family Codex at version 6.2. A list of exact model names breaks when a provider adds a model.
- An excluded model wins over an allowed model.
- When no allowed model is available, the step does not start with another model. It becomes an action item for the owner. See [Triggers act within the rules of the owner](/decisions/0003-triggers-act-within-the-rules-of-the-owner.md).
- A rule can relate two steps, such as a review on a model of a different family from the model that wrote the work. A fixed list cannot state that rule.
- The audit record of a step names the model that did it.

## The levels

The owner accepted these levels on 2026-12-09. An agent proposed them.

1. The workspace
2. The workflow
3. The stage
4. The step
5. The run

Each level can only narrow the choice of the level above it. A model that a higher level excludes stays excluded. Each level can name a default model, and the default of the narrowest level wins.

Thus a rule such as "no Codex 6.2 model" in the workspace holds for each step and each run. The cost: an exception for one step is a reviewed change of the higher level.

## Today

These facts are from 2026-12-15.

- The model policy has the five levels, the lists and the relations between steps (`openspec/specs/agents/model-policy/spec.md`).
- A live run can narrow the policy (`openspec/specs/app/runs/spec.md`).

## Related

- [Delivery flows are workflows nested in a stage](/decisions/0002-delivery-flows-are-workflows-nested-in-a-stage.md)
- [A tune is a trial before it is a promotion](/decisions/0006-a-tune-is-a-trial-before-it-is-a-promotion.md)
