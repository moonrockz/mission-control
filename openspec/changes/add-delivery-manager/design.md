# Design

## Context

See [proposal.md](proposal.md) for the run that caused this change. The factory has rules for each stage of a change, and each skill states its own gate. No part compares the work with the approved plan while the work runs. The situation ledger (`pkgs/factory`) has a loop breaker for repeated failed attempts, but the agent must open it, and it does not see requirement work that grows without code.

A subagent runs only when an agent calls it. An agent that is off track does not know that it is off track. So the watch must start from a fixed checkpoint and a fact that a script measures, and not from the judgment of the agent that does the work.

## Goals / Non-Goals

**Goals:**

- Stop the batch of requirements that caused the rework: the requirements of a later wave wait until the wave before it lands.
- Keep work moving while CI or a review runs.
- Give each checkpoint a measured fact and a verdict from a new context.

**Non-Goals:**

- Hooks of each tool, ledger input, GitHub input, and baseline promotion. See proposal.md, "Out of scope".
- Budgets from measurement. The first budgets are estimates (DM-3).

## Decisions

The worked example is the run of 2026-12-09. The branch `t3/explore-scala-integration` had five commits after `main`, all under `openspec/changes/`, and the first commit added 3,698 lines.

### DM-1. Requirements of a later wave stay out of the requirements pull request

With the new rule, the requirements pull request of that campaign has the three changes of wave A, about 2,100 lines. The review finding that changed the host model then changes three changes, not six. The three changes of wave B get a scope note in the issue of the campaign, and the agent writes their OpenSpec changes on the integration branch of wave B, with the facts of the code of wave A.

A scope note is not an OpenSpec change directory. `openspec validate` rejects a change with no delta spec, so a change directory with a proposal only would fail `mise run validate`.

Alternative: one requirements pull request for each wave. It gives the same effect, but each wave then adds one pull request and two light CI runs. The requirements of wave B go into the integration pull request of wave B instead, which already gets a full run.

### DM-2. A script measures, an agent decides

The check `delivery-convergence` measures the branch with `git log --no-merges --numstat <merge-base>..HEAD`. It classifies each file by its path: a requirement file is under `openspec/changes/`, and each other file is a delivery file. Guidance and scripts are delivery files, because a change to the factory delivers them. The check is a draft in `checks/drafts/`, so `mise run checks -- draft delivery-convergence` runs it, and `mise run validate` does not.

The pure part (parse the Git output, classify the paths, count the tasks, apply the budgets) has tests on fixtures that the runner runs on wasm. Only `main` calls Git.

The agent `delivery-manager` reads the report and the approved plan in a new context. It does not read the argument of the agent that did the work. It gives one of three verdicts (continue, cut the scope, ask the owner) and changes no file, as the reviewer agents do.

Alternative: one agent that watches the run. No tool starts a subagent on a timer, and the agent that is off track does not call it. A script at a fixed checkpoint does not depend on that agent's judgment.

#### Checkpoint flow

```mermaid
flowchart LR
  step["Checkpoint: requirements written, review corrected, pull request, end of turn"] --> check["delivery-convergence check"]
  check -->|report| dm["delivery-manager agent, new context"]
  plan["Approved plan in the issue"] --> dm
  dm -->|continue: next task| work["Next task"]
  dm -->|cut: smaller step| work
  dm -->|ask: one question| owner["Owner"]
```

The [checkpoint flow](#checkpoint-flow) is the same for each checkpoint. The agent that does the work follows the verdict before its next step.

### DM-3. First budgets are estimates

The line budget is 2,000 requirement lines after the last delivery commit, and the commit budget is 5 commits. In the worked example, the first commit exceeds the line budget, so the checkpoint after the requirements of the first change would show a fact before the other five changes were written. A first wave of three changes of the size of the extensions campaign is near 2,100 lines, so the check fails for it and the delivery manager decides. That is the intended result: a large batch needs a decision.

These numbers are estimates. `SOFTWARE_FACTORY.md` says that thresholds come from measurement, so the check stays a draft and takes `--max-lines` and `--max-commits`, and its README says that the values are estimates.

### DM-4. Routing by progressive disclosure

`AGENTS.md` gets one row in `Read on demand` and one agent table. `SOFTWARE_FACTORY.md` gets the rules of DM-1 and the wait rule in the campaign flow, the checkpoints in "Stages of a change", and the new part in the table of parts. The skill holds the method, and `references/` holds the signals and the verdict form, which an agent reads only when it runs the skill. The baseline check `agent-routing` verifies the wrappers.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The budgets fail for normal work, and agents learn to ignore the check | The check is a draft; the trial records each failure and its verdict in the issue, and a later change sets the budgets from those records |
| An agent skips the checkpoint | The skill and the guide name the checkpoints; a later change adds a hook for each tool that supports one |
| A requirement file outside `openspec/changes/`, such as a scratch plan in `.dev/`, is not counted | `.dev/` is never committed, so Git never sees it; the check counts only committed work |
| The base reference `origin/main` is old | The skill tells the agent to fetch before it runs the check |

## Migration Plan

The rules apply to a campaign that starts after this change merges. The extensions campaign already has its requirements pull request; its owner decides if wave B moves out of it.
