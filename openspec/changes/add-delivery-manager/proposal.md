# Proposal

## Why

On 2026-12-09 the owner approved a campaign of six changes and said "drive this through fully". The agent worked alone for 2 hours and 10 minutes. It wrote about 3,700 lines of requirements for all six changes in six commits, and its single adversarial review round changed the model of all six. About one hour went to rework and to records. The agent wrote no code, and it ended its turn when CI started on the requirements pull request.

The factory has no part that compares the work with the plan while the work runs. The situation ledger can stop a loop, but it is an opt-in trial, and the run did not open it. The campaign flow puts the requirements of every wave into one pull request, so a review finding in an early change causes rework in each later change.

## What Changes

- The requirements pull request of a campaign holds the OpenSpec changes of the first wave only. The issue of the campaign holds a scope note for each change of a later wave. A later wave writes its OpenSpec changes on its own integration branch, after the wave before it merges.
- WHILE a step waits for CI, a review or a merge, the agent starts the next task that does not need that step. An agent that works without a user ends its turn only when no task can start.
- The requirement `Delivery flows` of `tooling/software-factory` changes: the requirements pull request holds the first wave, and the integration pull request of a later wave holds the OpenSpec changes of that wave with their code.
- A new draft factory check, `delivery-convergence`, reads the commits of a branch and the `tasks.md` files of its changes. It reports the requirement lines and the delivery lines, the commits since the last delivery change, and the ticked tasks. It fails when the requirement work since the last delivery change is more than a budget.
- A new skill and agent, `delivery-manager`. The agent runs with a new context at each delivery checkpoint, runs the check, compares the result with the approved plan, and gives one verdict: continue, cut the scope, or ask the owner one question.
- `AGENTS.md` and `SOFTWARE_FACTORY.md` route to the skill (progressive disclosure), and each tool gets a wrapper.

Out of scope:

- A hook that runs the check before an agent ends its turn. Hooks are different for each tool. A later change adds them.
- Input from the situation ledger and from GitHub, such as a pull request that waits with no working branch. A later change adds them.
- Promotion of the check to the baseline. The check stays a draft until a trial gives evidence for its budgets.
- A change to the requirements PR #108 of the extensions campaign, which started before this rule.

## Capabilities

### New Capabilities

- `tooling/delivery-convergence`: the check that measures the work of a branch against the budgets of delivery, and the agent that acts on its report.

### Modified Capabilities

- `tooling/software-factory`: the contents of the requirements pull request of a campaign, the wait rule, and the delivery checkpoints.

## Tracking

GitHub issue [#109](https://github.com/moonrockz/mission-control/issues/109).

## Impact

- Files: `SOFTWARE_FACTORY.md`, `AGENTS.md`, `.agents/skills/delivery-manager/`, the wrappers of each tool, and `checks/drafts/delivery-convergence/`.
- No published module changes. The check is a standalone `.mbtx` script.
- The pull request changes files outside `openspec/`, so it gets a full CI run.
