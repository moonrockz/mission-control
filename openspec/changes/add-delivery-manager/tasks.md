# Tasks

## 1. Review

Tracking: GitHub issue #109.

- [x] 1.1 Run one adversarial review of this change before task 2.1, record its findings in issue #109, and correct the change for each finding that holds; verify that each correction in the table of the review comment in issue #109 is in the change, and run `mise exec -- openspec validate add-delivery-manager --strict`.

## 2. Check `delivery-convergence`

- [x] 2.1 Add `checks/drafts/delivery-convergence/check.mbtx` with the pure report, task count and budgets, Gherkin fixtures in `fixtures/` for each scenario of `tooling/delivery-convergence` that needs no Git, and tests with real Git in a temporary repository for `Merge from the base`, `Binary or moved delivery file`, `Branch at its base` and `Unknown base reference`; verify with `mise run checks -- draft delivery-convergence`.
- [x] 2.2 Add the `README.md` of the check with its purpose, its inputs, the estimate status of its budgets and its limits; verify that the runner accepts the directory with `mise run checks -- draft delivery-convergence`.
- [x] 2.3 In a temporary detached worktree of `origin/t3/explore-scala-integration`, run `moonx <this worktree>/checks/drafts/delivery-convergence/check.mbtx --base 2c6ee14b` and record the report in issue #109; verify that it names the line budget and the commit budget and exits with code 1, then remove the worktree.

## 3. Skill and agent `delivery-manager`

- [x] 3.1 Add `.agents/skills/delivery-manager/SKILL.md` with the checkpoints, the method, the call of the check and the verdict, and `references/signals.md` with the signals and the budgets; verify that each checkpoint of the requirement `Delivery checkpoints` is in the skill.
- [x] 3.2 Add the agent table in `AGENTS.md` and these wrappers: `.claude/agents/delivery-manager.md`, `.codex/agents/delivery-manager.toml`, `.cursor/agents/delivery-manager.md`, `.github/agents/delivery-manager.agent.md`, `.opencode/agents/delivery-manager.md`, and `SKILL.md` in `.claude`, `.cursor`, `.gemini`, `.github`, `.grok` and `.opencode` under `skills/delivery-manager/`; verify that each listed file exists and that `mise run validate:factory` passes.

## 4. Guidance

- [x] 4.1 Change `SOFTWARE_FACTORY.md`: the contents of the requirements and the integration pull requests, the requirements of a later wave, the work during a wait, the checkpoints in "Stages of a change", and the parts table; verify that no sentence of the guide still puts the OpenSpec changes of a later wave into the requirements pull request, and that `mise run validate` passes.
- [x] 4.2 Add the row for the skill to `Read on demand` in `AGENTS.md`; verify that the row links to `.agents/skills/delivery-manager/SKILL.md` and that `mise run validate:factory` passes, which reads that file through the agent table.

## 5. Integration

- [x] 5.1 Run the `delivery-manager` agent at the checkpoint before the pull request opens, record its verdict in issue #109, and verify that `mise run lint` and `mise run validate` pass.

## Workflow follow-up

- Archive the change after it merges, as AGENTS.md says.
- Trial the check on the next campaign and record each failure with its verdict in the issue of that campaign before a change promotes it.
