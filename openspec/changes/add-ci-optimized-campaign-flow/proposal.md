# Proposal

## Why

The campaign flow opens one pull request for the requirements, one for each landing wave and one for the release. Each pull request to `main` starts CI, and each merge starts one more run. When many agents work in parallel, the changes wait for CI and for each other, and the queue sets the delivery time.

A campaign needs a flow that integrates its changes on branches without CI, and that runs the full CI one time, on the complete result. Example: a campaign with four changes and four agents gets one full CI run for its pull request and one for the merge, not one pair of runs for each wave.

## What Changes

- Add the CI-optimized campaign flow to `SOFTWARE_FACTORY.md` as a supported delivery flow:
  - One integration branch for the campaign, `campaign/<name>/integration`, from the target branch.
  - One working branch and one worktree for each change, `campaign/<name>/<change>`. A worker in an orchestrated environment, such as a T3 Code thread or an Orca workspace, does the work of one change.
  - An orchestrator integrates each change as a squash wave: one squash commit on the integration branch, with its generated files. A squash wave has no pull request and starts no CI.
  - The gate of a squash wave is a local run of lint, validate and test on the platform that runs the work. Runs on other platforms are optional unless the user asks for strict checks on each system. A failed gate or a conflict goes back to the worker.
  - The squash commit body and a comment on the campaign issue keep the record of the review and the evidence of each squash wave.
  - Before the final pull request: the `Strict` gate, the delivery check, an archive wave for the complete changes, and the ticks.
  - One final pull request from the integration branch to the target branch. It runs the full CI and merges with a merge commit, so each squash wave keeps its commit and its changelog line. A release follows in its own release pull request.
  - The orchestrator removes the worktree and deletes the branch of each change after its squash wave, and removes each branch and worktree of the campaign after the final merge or a stop.
- Name the existing flow "campaign flow with landing waves", and make the CI-optimized campaign flow the default flow for a campaign. The flow with landing waves stays for a campaign that needs a change on `main` early, or whose diff is too large for one review.
- Change the question at the start of a campaign so that it offers the two campaign flows.
- Add the exception of the CI-optimized campaign flow to the testing skill, and the bases and budgets of its delivery checks to the delivery manager skill.

Out of scope:

- The local CI proxy: one mise task for the CI checks, and containers for runs on Linux. The change `add-local-ci-proxy` adds them. This change names the gates by their mise tasks, which run natively now.
- Automation of the squash merges or of the orchestration. The orchestrator follows the guide.
- Changes to `.github/workflows/`. The flow uses the triggers that CI has now.
- The terms of the flow in the project data dictionary. The change `add-project-domain-language` adds the dictionary, and a later change adds the terms.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/software-factory`: add the CI-optimized campaign flow with its names, roles, branches, squash waves, gates, recovery, ticks, record, delivery checks, cleanup, archive wave, final pull request and release; offer the two campaign flows in the question at the start of a campaign; select a campaign flow for an agent without a user.

## Tracking

Beads tracks the implementation tasks. Make the issue of the change with `bd` when the work starts, and link it here.

## Impact

- Guidance: `SOFTWARE_FACTORY.md`, `AGENTS.md`, `.agents/skills/test-director/references/non-negotiables.md`, `.agents/skills/test-director/references/strict-mode.md`, `.agents/skills/delivery-manager/SKILL.md` and its references.
- Requirements: `openspec/specs/tooling/software-factory/spec.md`.
- Tools: none change. The situation ledger is not the record of a squash wave, because its summary is for one change and one tree.
- Published modules: none. The change has no code.
- CI: the change edits guidance files outside `openspec/`, so its pull request gets a full run.
