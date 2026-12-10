# Spec Delta

## MODIFIED Requirements

### Requirement: Question at the start of a campaign
The guide SHALL tell an agent to ask the user, at the start of a campaign, if the campaign uses a campaign flow and which one: the CI-optimized campaign flow, which is the default, or the campaign flow with landing waves. The guide SHALL tell an agent to record the answer in the issue that tracks the campaign, and not to select a campaign flow before the user answers.

#### Scenario: Campaign with a user
- **WHEN** an agent starts work that has three changes, and a user is available
- **THEN** the agent asks the question of the guide before the first task, and does not select a campaign flow before the answer

#### Scenario: Record of the answer
- **WHEN** the user answers that the campaign uses the CI-optimized campaign flow
- **THEN** the issue that tracks the campaign has the answer and the name of the flow

### Requirement: Flow for an agent without a user
The guide SHALL tell an agent that works without a user to select the flow with the measurements of the metrics script. IF the guide has no threshold for the measurements, THEN the guide SHALL tell an agent that works without a user to use the standard flow, unless the owner already selected a campaign flow for the campaign.

#### Scenario: Agent alone and no thresholds
- **WHEN** an agent starts a campaign without a user, the owner selected no flow, and the guide has no thresholds
- **THEN** the agent uses the standard flow and records the report of the metrics script in the issue that tracks the campaign

#### Scenario: Owner selected the flow before
- **WHEN** the issue of a campaign records that the owner selected the CI-optimized campaign flow, and an agent continues the campaign without a user
- **THEN** the agent uses the CI-optimized campaign flow

### Requirement: Checks in the campaign flow
The guide SHALL state that, in the campaign flow, a merge of a working branch into the integration branch of its wave does not need the `Strict` gate, and that the gate applies to each later push to an integration pull request. The testing skill SHALL state the same exception. The guide SHALL state that a push of a working branch to a remote runs the pre-push hook.

#### Scenario: Merge of a working branch
- **WHEN** the user selected the campaign flow, and a working branch in `Focused` mode has a complete and reviewed change
- **THEN** the agent merges the branch into the integration branch of its wave without `mise run check`, and reports each check that it deferred

#### Scenario: Integration branch
- **WHEN** each working branch of a wave is in the integration branch
- **THEN** the integration branch passes the pre-push and pre-PR gate of `Strict` mode before its pull request opens, and no deferred check stays open

#### Scenario: Push of a working branch
- **WHEN** an agent pushes a working branch of a campaign to a remote
- **THEN** the pre-push hook of `lefthook.yml` runs lint, validate and test, and no CI run starts for the push

#### Scenario: Skill and guide agree
- **WHEN** a reader compares the `Checks` part of the campaign flow in the guide with section 6 of `.agents/skills/test-director/references/non-negotiables.md`
- **THEN** the two texts give the same exception, and the skill keeps each other invariant

#### Scenario: No campaign flow
- **WHEN** the user did not select a campaign flow
- **THEN** each merge needs the `Strict` gate

## ADDED Requirements

### Requirement: CI-optimized campaign flow
The guide SHALL define the CI-optimized campaign flow, which integrates the changes of a campaign on an integration branch in squash waves without pull requests, and delivers them in one final pull request to the target branch. A squash wave SHALL be one squash commit on the integration branch.

#### Scenario: CI-optimized campaign with four changes
- **WHEN** an agent reads the CI-optimized campaign flow for a campaign with four changes
- **THEN** it finds a squash wave for the requirements, a squash wave for each change, an archive wave and one final pull request from the integration branch to the target branch

### Requirement: Names of the campaign flows
The guide SHALL name the two campaign flows "campaign flow with landing waves" and "CI-optimized campaign flow". The guide SHALL state that a rule that names "the campaign flow", "a landing wave" or "a wave" without the word "squash" applies only to the campaign flow with landing waves.

#### Scenario: Rule of the landing waves
- **WHEN** an orchestrator of a CI-optimized campaign reads the rule that ticks go into the first push of the integration pull request of a wave
- **THEN** the guide makes clear that the rule belongs to the campaign flow with landing waves, and the CI-optimized campaign flow has its own rule for ticks

### Requirement: Selection of a campaign flow
WHEN a user selects a campaign flow without a name, the guide SHALL give the CI-optimized campaign flow. The guide SHALL give the campaign flow with landing waves when other changes need a change on the target branch early, or when the diff of the campaign is too large for one review.

#### Scenario: Changes that land together
- **WHEN** a campaign has three changes, no change needs a different change on `main` early, and one review can read the diff of the campaign
- **THEN** the guide gives the CI-optimized campaign flow

#### Scenario: Base change needed early on main
- **WHEN** other work outside the campaign needs one change of the campaign on `main` before the campaign ends
- **THEN** the guide gives the campaign flow with landing waves

### Requirement: Branches of the CI-optimized campaign flow
WHEN the user selects the CI-optimized campaign flow, the guide SHALL tell the orchestrator to make the integration branch `campaign/<name>/integration` from the target branch, and to make one working branch `campaign/<name>/<change>` in its own worktree for each change.

#### Scenario: Names of the branches
- **WHEN** the orchestrator starts the campaign `extensions` with the change `add-kits`
- **THEN** the integration branch is `campaign/extensions/integration` and the working branch is `campaign/extensions/add-kits`

#### Scenario: Branch shared with a different machine
- **WHEN** a worker pushes its working branch to a remote, so that a worker on a different machine can use it
- **THEN** the pre-push hook of `lefthook.yml` runs, and no CI workflow starts unless the push changes the file of a workflow that has a path trigger

### Requirement: Roles in the CI-optimized campaign flow
The guide SHALL state that one orchestrator owns the integration branch and that each worker owns one change in its own worktree. The guide SHALL tell a worker not to push to the integration branch. The guide SHALL name the orchestrated environments only as examples, such as a T3 Code thread or an Orca workspace.

#### Scenario: Workers in parallel
- **WHEN** an orchestrator starts three workers for three changes of a campaign
- **THEN** each worker has its own worktree and working branch, and only the orchestrator changes the integration branch

#### Scenario: Environment without orchestration
- **WHEN** one agent does each change of a campaign in sequence
- **THEN** the agent has the role of the orchestrator and of each worker, and the rules of the flow do not change

### Requirement: Squash waves without a pull request
WHEN a change of a CI-optimized campaign is complete and reviewed, the guide SHALL tell the orchestrator to integrate it as one squash wave without a pull request. The squash commit SHALL have a Conventional Commits title, which is the changelog line of the wave, and SHALL include each generated file that the wave changes.

#### Scenario: Squash wave of one change
- **WHEN** the orchestrator integrates the change `add-kits`, and the change edits `apps/web`
- **THEN** the integration branch gets one commit with the change and the result of `mise run web:bundle`, no pull request opens, and no CI run starts

### Requirement: Gate of a squash wave
WHEN the orchestrator integrates a squash wave, the guide SHALL require that the integration branch with the wave passes lint, validate and test on the platform that runs the work. The guide SHALL state that runs on other platforms are optional unless the user asks for strict checks on each system, and SHALL tell the orchestrator to record the platform and the commit of each run.

#### Scenario: Squash wave tested on one platform
- **WHEN** the orchestrator runs on Windows, the user did not ask for strict checks on each system, and the wave passes lint, validate and test there
- **THEN** the orchestrator keeps the wave, records Windows and the commit, and does not wait for a run on a different platform

#### Scenario: Strict checks on each system
- **WHEN** the user asks for strict checks on each system
- **THEN** each squash wave also passes on each system that the user names, before the orchestrator pushes it

#### Scenario: Optional run on a different platform
- **WHEN** a squash wave changes code that is different on each system, and the user has a macOS machine
- **THEN** the orchestrator can run the steps of `.github/workflows/smoke-tests.yml` on that machine, and records the system and the commit

### Requirement: Recovery of a squash wave
IF a squash wave fails its gate or its squash merge has a conflict, THEN the guide SHALL tell the orchestrator to reset the local integration branch to its last pushed commit and to give the change back to its worker. The worker SHALL merge the integration branch into the working branch, correct the change, and report it again.

#### Scenario: Squash wave that fails its gate
- **WHEN** the integration branch with a squash wave fails a test
- **THEN** the orchestrator does not push the wave, resets the local integration branch, and the worker corrects the change

#### Scenario: Conflict in a squash merge
- **WHEN** the squash merge of a change has a conflict with an earlier wave
- **THEN** the worker merges the integration branch into its working branch, resolves the conflict there, and the orchestrator tries the squash merge again

### Requirement: Checks in the CI-optimized campaign flow
The guide SHALL state that, in the CI-optimized campaign flow, a working branch can use `Focused` mode and a squash wave does not need the `Strict` gate. The guide SHALL state that the integration branch passes the `Strict` gate before the final pull request opens and before each later push to it. The testing skill SHALL state the same exception.

#### Scenario: Skill and guide agree on the CI-optimized flow
- **WHEN** a reader compares the checks of the CI-optimized campaign flow in the guide with section 6 of `.agents/skills/test-director/references/non-negotiables.md`
- **THEN** the two texts give the same exception, and the skill keeps each other invariant

### Requirement: Ticks in the CI-optimized campaign flow
The guide SHALL tell the orchestrator to tick the tasks of each complete change of a CI-optimized campaign on the integration branch after the integration branch passes the `Strict` gate, in the first push of the final pull request.

#### Scenario: Ticks after the Strict gate
- **WHEN** the integration branch with each squash wave passes the `Strict` gate
- **THEN** the first push of the final pull request has the tick of each complete task, and no squash wave before it has a tick

### Requirement: Record of a squash wave
WHEN a squash wave is ready for its squash merge, the guide SHALL tell the orchestrator to get the code review of the diff of the wave first. The guide SHALL tell the orchestrator to record the change, the review verdict, the platforms and the commit of the gate in the body of the squash commit and in a comment on the issue of the campaign.

#### Scenario: Reviewed squash wave
- **WHEN** the code review of a squash wave gives no blocking finding, and the gate passes
- **THEN** the body of the squash commit and a comment on the issue of the campaign name the change, the verdict and the platforms and commit of the gate

#### Scenario: Squash wave with a blocking finding
- **WHEN** the code review of a squash wave gives a blocking finding
- **THEN** the orchestrator does not integrate the wave until the worker closes the finding

### Requirement: Requirements in the first wave
WHEN a CI-optimized campaign starts, the guide SHALL tell the orchestrator to integrate the OpenSpec changes of the campaign as the first squash wave. The guide SHALL require the adversarial review of each change before its first code task.

#### Scenario: Requirements before code
- **WHEN** a campaign has three changes
- **THEN** the first squash wave has the three OpenSpec changes, and each change has its adversarial review before a squash wave with its code

### Requirement: Delivery checks of a CI-optimized campaign
WHEN an agent runs the agent `delivery-manager` in a CI-optimized campaign, the guide SHALL tell it to use the integration branch as the base for a working branch, and the target branch as the base for the integration branch. The guide SHALL give a line budget of 2,000 lines for each change of the requirements wave.

#### Scenario: Requirements wave of five changes
- **WHEN** the orchestrator runs the delivery check after the requirements wave of five changes
- **THEN** the check runs with the target branch as the base and a line budget of 10,000 lines

### Requirement: Integration branch and the target branch
WHILE a CI-optimized campaign is open, the guide SHALL tell the orchestrator to merge the target branch into the integration branch, with the regenerated files in the same merge commit, and SHALL NOT allow a rebase or a force push of the integration branch. The orchestrator SHALL push to it only squash waves and merges from the target branch.

#### Scenario: Target branch moved
- **WHEN** other work merges into `main` while the campaign is open
- **THEN** the orchestrator merges `main` into the integration branch, runs the tasks that make generated files, adds their result to the merge commit, and does not rebase the integration branch

### Requirement: Working branch on a different change
WHEN a worker starts a working branch from the working branch of a different change, the guide SHALL tell the worker to record the fork commit. WHEN that change is squash merged, the guide SHALL tell the worker to move the branch with `git rebase --onto <integration branch> <fork commit>`.

#### Scenario: Dependent change after a squash merge
- **WHEN** the branch of change B starts from the branch of change A at commit F, and change A is later amended and squash merged
- **THEN** the worker of change B runs `git rebase --onto campaign/<name>/integration F`, and no commit of A is in B a second time

### Requirement: Cleanup of a squash wave
WHEN the orchestrator pushes a squash wave, or a change of the campaign stops, the guide SHALL tell the orchestrator to remove the worktree of the change and to delete its working branch on each machine and on each remote, after each dependent working branch has its fork commit recorded.

#### Scenario: Worktree and branch after a squash wave
- **WHEN** the squash wave of `add-kits` is on the integration branch
- **THEN** the worktree of `add-kits` is removed, and `campaign/extensions/add-kits` is not in the local branches or on the remote

#### Scenario: Worktree of an orchestrated environment
- **WHEN** a T3 Code thread or an Orca workspace made the worktree of a change
- **THEN** the orchestrator removes the worktree with the tool of that environment, so that the environment keeps no stale record

### Requirement: Archive wave
WHEN the integration branch passes the `Strict` gate before the final pull request, the guide SHALL tell the orchestrator to archive each complete OpenSpec change of the campaign in one squash wave. The guide SHALL tell the orchestrator to name each change that is not complete in the final pull request and to keep it in `openspec/changes/`.

#### Scenario: Archive of the complete changes
- **WHEN** four of five changes of a campaign are complete
- **THEN** the archive wave archives the four changes, and the description of the final pull request names the fifth change and its open tasks

### Requirement: Final pull request
WHEN each squash wave of a CI-optimized campaign is on the integration branch, the guide SHALL require the `Strict` gate on the integration branch and a run of the agent `delivery-manager` before the final pull request opens, and the `Strict` gate again before each later push to it. The guide SHALL tell the reviewer to check the integration of the waves and not to review each wave again, and SHALL tell the orchestrator to merge it with a merge commit after `ci-ok` passes.

#### Scenario: Merge that keeps each squash wave
- **WHEN** the final pull request of a campaign with four squash waves merges
- **THEN** the target branch has the four wave commits and one merge commit, and the changelog has one line for each wave

#### Scenario: Description of the final pull request
- **WHEN** the orchestrator opens the final pull request
- **THEN** its description lists each squash wave with its change, its review verdict and the platforms of its gate, from the comments on the issue of the campaign

#### Scenario: Failed CI of the final pull request
- **WHEN** a CI job of the final pull request fails
- **THEN** the orchestrator adds a squash wave with the correction to the integration branch, the integration branch passes the `Strict` gate again before the push, and the pull request runs CI again

### Requirement: Release after a campaign
WHEN the final pull request of a CI-optimized campaign merges and the owner wants a release, the guide SHALL tell the orchestrator to cut the release with the release process from the target branch, in its own release pull request.

#### Scenario: Release after the merge
- **WHEN** the final pull request merges into `main`
- **THEN** the orchestrator runs `mise run release:prepare` on `main`, and the release pull request is the second and last pull request of the campaign

### Requirement: Cleanup of a campaign
WHEN the final pull request of a CI-optimized campaign merges or the campaign stops, the guide SHALL tell the orchestrator to delete the integration branch and each remaining working branch of the campaign, on each machine and on each remote, to remove each remaining worktree, and to prune the stale worktree and remote branch records.

#### Scenario: Nothing left after the merge
- **WHEN** the final pull request of the campaign `extensions` merges
- **THEN** `git worktree list` shows no worktree of the campaign, and `git branch --list "campaign/extensions/*"` and `git ls-remote --heads origin "campaign/extensions/*"` show no branch

#### Scenario: Campaign that stops
- **WHEN** the owner stops a campaign before its final pull request
- **THEN** the orchestrator records the last commit of the integration branch in the issue of the campaign, and then deletes the branches and removes the worktrees of the campaign
