# Tasks

## 1. Review

Tracking: GitHub issue #109.

- [ ] 1.1 Run one adversarial review of this change before task 2.1, record its findings in issue #109, and correct the change for each finding that holds; verify with `mise exec -- openspec validate add-delivery-manager --strict`.

## 2. Check `delivery-convergence`

- [ ] 2.1 Add `checks/drafts/delivery-convergence/check.mbtx` with the pure report, task count and budgets, and Gherkin fixtures for each scenario of `tooling/delivery-convergence` except the verdict; verify with `mise run checks -- draft delivery-convergence`.
- [ ] 2.2 Add the `README.md` of the check with its purpose, its inputs, the estimate status of its budgets and its limits; verify that the runner accepts the directory with `mise run checks -- draft delivery-convergence`.
- [ ] 2.3 Run the check on the branch `t3/explore-scala-integration` with `--base 2c6ee14b` and record the report in issue #109; verify that it names the line budget and exits with code 1.

## 3. Skill and agent `delivery-manager`

- [ ] 3.1 Add `.agents/skills/delivery-manager/SKILL.md` with the checkpoints, the method and the verdict, and `references/signals.md` with the signals and the budgets; verify that each checkpoint of the requirement `Delivery checkpoints` is in the skill.
- [ ] 3.2 Add the agent and skill wrappers for each tool and the agent table in `AGENTS.md`; verify with `mise run validate:factory`.

## 4. Guidance

- [ ] 4.1 Change `SOFTWARE_FACTORY.md`: the requirements of a later wave, the work during a wait, the checkpoints in "Stages of a change", and the parts table; verify with `mise run validate`.
- [ ] 4.2 Add the row for the skill to `Read on demand` in `AGENTS.md`; verify that the link resolves with `mise run lint`.

## 5. Integration

- [ ] 5.1 Run the `delivery-manager` agent at the checkpoint before the pull request opens, record its verdict in issue #109, and verify that `mise run lint` and `mise run validate` pass.

## Workflow follow-up

- Archive the change after it merges, as AGENTS.md says.
- Trial the check on the next campaign and record each failure with its verdict in the issue of that campaign before a change promotes it.
