# Proposal

## Why

A collection of observations cannot explain a recurring problem by itself. A person needs to review a claim before anyone uses it in a plan.

## What Changes

- Let a rule, agent or person propose a learning with citations. Let a reviewer refine, merge, dismiss or accept it.
- Make the plan a live workflow run under Improve or a separate run. Support manual, assisted and trigger drafts in both paths.
- Expose progress to the dashboard and triggers. Keep approval separate from drafting.

## Capabilities

### New Capabilities

- `app/improvement-plans` — Review learnings and draft improvement runs from accepted evidence.

### Modified Capabilities

- `okf/workflow-packs` — Add the built-in improvement workflow, declare it under Improve and support a typed draft action.
- `app/runs` — Keep the verified workflow definition available for active runs across source changes.

## Tracking

[Mission Control #119](https://github.com/moonrockz/mission-control/issues/119), Project 5 of #113. Change 2 of 5 in the improvement loop campaign.

## Impact

Affected modules include `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-agents`, `moonrockz/mission-control-knowledge`.

Depends on add-improvement-evidence. Trial execution and promotion belong to later changes.
