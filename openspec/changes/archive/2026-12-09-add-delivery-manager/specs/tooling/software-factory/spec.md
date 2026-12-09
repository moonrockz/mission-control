# Spec Delta

## MODIFIED Requirements

### Requirement: Delivery flows
The guide SHALL define the standard flow, with one pull request for one change, as the default flow. The guide SHALL define the campaign flow, which delivers a group of related changes in one requirements pull request with the OpenSpec changes of the first wave, one integration pull request for each landing wave, and one release pull request. The guide SHALL state that the integration branch of a wave passes the `Strict` gate before its pull request opens.

#### Scenario: Single fix
- **WHEN** an agent has one fix that is not a part of a campaign
- **THEN** the guide gives the standard flow for it

#### Scenario: Campaign with one wave
- **WHEN** an agent reads the campaign flow for a campaign with one wave
- **THEN** it finds three pull requests: the OpenSpec changes, the code with the archive of each complete change, and the release with the document updates and the remaining archives

#### Scenario: Campaign with two waves
- **WHEN** a campaign has two landing waves
- **THEN** the guide gives one integration pull request for each wave, the second wave starts from `main` after the first wave merges, and the integration pull request of the second wave has the OpenSpec changes of that wave

## ADDED Requirements

### Requirement: Requirements of a later wave
WHEN the user selects the campaign flow, the guide SHALL tell the agent to put into the requirements pull request the OpenSpec changes of the first wave only, and to record a scope note for each change of a later wave in the issue of the campaign. The guide SHALL tell the agent to write the OpenSpec changes of a later wave on its integration branch after the wave before it merges, and to review each of them before its first task.

#### Scenario: Campaign with two waves
- **WHEN** the owner approves a plan with three changes in wave A and three changes in wave B
- **THEN** the requirements pull request has the three OpenSpec changes of wave A, and the issue of the campaign has a scope note for each change of wave B

#### Scenario: Requirements of the second wave
- **WHEN** the integration pull request of wave A merges
- **THEN** the agent makes the integration branch of wave B from `main`, writes the OpenSpec changes of wave B on it, and runs the adversarial review of each of them before its first task

#### Scenario: Review finding in the first wave
- **WHEN** the adversarial review of a change of wave A changes the model of the extension host
- **THEN** the agent corrects the changes of wave A, and no OpenSpec change of wave B exists to correct

### Requirement: Work during a wait
WHILE a step of the work waits for CI, for a review or for a merge, the guide SHALL tell the agent to start the next task that does not need that step. IF an agent works without a user and no task can start, THEN the guide SHALL tell the agent to end its turn and to name the step that blocks each remaining task.

#### Scenario: CI of the requirements pull request
- **WHEN** CI runs for the requirements pull request, and the first change of wave A has a task that needs only its requirements
- **THEN** the agent starts the integration branch of wave A from the requirements branch and the working branch of that change from the integration branch, and rebases the integration branch on `main` after the merge

#### Scenario: No task can start
- **WHEN** an agent works without a user, and each remaining task needs a merge that waits for the owner
- **THEN** the agent ends its turn and names that merge as the blocker of each remaining task

### Requirement: Delivery checkpoints
The guide SHALL tell an agent to run the agent `delivery-manager` at each delivery checkpoint: after the agent writes the requirements of a change, after the agent corrects a change for a review, before the agent opens a pull request, and before an agent that works without a user ends its turn. The entry guidance SHALL send an agent to the skill `delivery-manager` for a run without a user and for a campaign.

#### Scenario: Requirements written
- **WHEN** an agent finishes the proposal, specs, design and tasks of a change
- **THEN** the agent runs the agent `delivery-manager` and follows its verdict before the next step

#### Scenario: Agent finds the skill
- **WHEN** an agent starts a run without a user and reads the table `Read on demand` in `AGENTS.md`
- **THEN** the table has a link to `.agents/skills/delivery-manager/SKILL.md`, and the file exists
