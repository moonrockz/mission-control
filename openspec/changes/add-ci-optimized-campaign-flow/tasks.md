# Tasks

Tracking: https://github.com/moonrockz/mission-control/issues/141

## 1. Facts for the final merge

- [ ] 1.1 Read the rules of `main` with `gh api repos/moonrockz/mission-control/rules/branches/main` and the merge settings with `gh api repos/moonrockz/mission-control`, and record in the campaign issue if `main` allows a merge commit. Verify: the issue has the output; the ruleset has no `required_linear_history` rule and `allow_merge_commit` is true. If `main` needs a linear history, change LAND-1 and the requirement `Final pull request` to a rebase merge before group 2 starts.
- [ ] 1.2 Make a scratch repository under `.dev/` with two squash commits on a branch, a merge commit of `main` into that branch and a merge commit of the branch into `main`, and run git-cliff with `cliff.toml` on it. Verify: the output, recorded in the campaign issue, has one line for each squash commit and no line for a merge commit (LAND-1).

## 2. Guide

- [ ] 2.1 Rename the existing campaign flow in `SOFTWARE_FACTORY.md` to "campaign flow with landing waves" where a rule belongs only to it, and add the rule of names (FLOW-2). Verify: each rule of `### Campaign flow` names its flow, and the requirement `Names of the campaign flows` has a rule in the guide.
- [ ] 2.2 Add the section `### CI-optimized campaign flow` to `Delivery flows` in `SOFTWARE_FACTORY.md`, with the squash waves and their generated files (FLOW-1), the branches (FLOW-2), the roles (FLOW-3), the gate and its recovery (GATE-1), the checks and ticks (GATE-2), the delivery checks (GATE-3), the record (REC-1), the target branch (SYNC-1), the dependent branches (SYNC-2), the cleanup with its three commands (CLEAN-1), the requirements wave, the archive wave, the final pull request and the release (LAND-1), with a Mermaid diagram of the branches. Verify: each ADDED requirement of `specs/tooling/software-factory/spec.md` has a rule in the section, by a check of each requirement name against the section.
- [ ] 2.3 Add the selection of a campaign flow (SEL-1) to `Delivery flows`, and change `Start of a campaign` so that the question offers the two campaign flows with the CI-optimized campaign flow as the default. Verify: the question in the guide has the text of the requirement `Question at the start of a campaign`.
- [ ] 2.4 Change the rule for an agent without a user in `Metrics` so that it says "a campaign flow" where it says "the campaign flow". Verify: the text agrees with the requirement `Flow for an agent without a user`.
- [ ] 2.5 Add a line to `Execution environments` that, in the CI-optimized campaign flow, the gate of a squash wave is the platform that runs the work and each other platform is optional unless the user asks for strict checks on each system (GATE-1). Verify: by reading, the line agrees with the requirement `Gate of a squash wave` and names no machine.

## 3. Entry guidance and skills

- [ ] 3.1 Change the campaign rule in `Software factory` of `AGENTS.md` so that the question offers the two campaign flows, and change the sentence on the campaign exception in `Test director agent` so that it names both flows. Verify: the texts agree with the guide, and `mise run test:scripts` passes, which checks the `Read on demand` link to `SOFTWARE_FACTORY.md`.
- [ ] 3.2 Add the exception of the CI-optimized campaign flow to section 6 of `.agents/skills/test-director/references/non-negotiables.md` and to `.agents/skills/test-director/references/strict-mode.md`: `Focused` on a working branch, no `Strict` for a squash wave, the gate of a squash wave on the platform that runs the work, `Strict` before the final pull request, and ticks after `Strict` in the first push of the final pull request. Verify: by reading, the guide and the skill give the same exception (scenario `Skill and guide agree on the CI-optimized flow`).
- [ ] 3.3 Add the delivery checks of a CI-optimized campaign (GATE-3) to `.agents/skills/delivery-manager/SKILL.md` and to `.agents/skills/delivery-manager/references/signals.md`: the bases of a working branch and of the integration branch, the budget of the requirements wave, and the final pull request as a checkpoint. Verify: run `moonx checks/drafts/delivery-convergence/check.mbtx` (with the options its README gives) on the integration branch with the target branch as the base and the budget for the requirements wave, and confirm that it exits with code 0 after the requirements wave of this campaign.

## 4. Verification

- [ ] 4.1 Run `openspec validate add-ci-optimized-campaign-flow --strict` and `mise run validate:openspec`. Verify: both pass.
- [ ] 4.2 Run `mise run lint` and `mise run validate`. Verify: both pass.
- [ ] 4.3 Read the guide as an orchestrator of the worked example of `design.md` (three changes, one dependent change, three workers) and confirm that the guide gives each step without a different file. Verify: the campaign issue records the walk through and each gap it found.

## Workflow follow-up

- The terms of the flow go into the project data dictionary with the change `add-project-domain-language`.
- Archive the change in the archive wave of the campaign.
