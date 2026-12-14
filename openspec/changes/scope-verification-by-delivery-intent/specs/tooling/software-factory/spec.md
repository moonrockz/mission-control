## MODIFIED Requirements

### Requirement: Checks in the campaign flow

The guide SHALL align the testing skill to allow a reviewed working branch to enter its wave without the Strict landing gate and SHALL require that gate before opening the integration pull request and each later push to it. The guide SHALL retain the pre-push hook for working branches.

#### Scenario: Merge of a working branch
- **WHEN** the user selected the campaign flow and a working branch in Focused mode has a complete reviewed change
- **THEN** the author can merge it into its wave and reports each deferred check

#### Scenario: Integration branch
- **WHEN** all changes have entered the wave and one required check belongs to a named CI job
- **THEN** the author can open the PR with that job pending, but cannot merge until it passes

#### Scenario: Missing evidence
- **WHEN** a required check has no passing evidence and no selected CI job covers it
- **THEN** the author runs it before the merge-ready push or selects a job that will cover it

#### Scenario: Push of a working branch
- **WHEN** an agent pushes a working branch to a remote
- **THEN** the pre-push hook still runs lint and validation

#### Scenario: Skill and guide agree
- **WHEN** a reader compares the campaign flow in the guide with section 6 of `.agents/skills/test-director/references/non-negotiables.md`
- **THEN** the two texts give the same exception and retain all other invariants

#### Scenario: No campaign flow
- **WHEN** the user did not select a campaign flow
- **THEN** each merge needs the Strict landing gate

### Requirement: Integration branch and the target branch

The guide SHALL require a successful target fetch and proof that the candidate contains its tip immediately before a merge-ready push or draft readiness. The guide SHALL require the pushed head for readiness even without a new push. The guide SHALL limit CI-optimized integration branches to squash waves and target merges with regenerated files and forbid rebases and force pushes.

#### Scenario: Target advances after the draft push
- **WHEN** the local branch includes the new target but the remote draft head is behind
- **THEN** readiness is withheld until the updated candidate passes its checks and is pushed

#### Scenario: Target branch moved
- **WHEN** several unrelated changes land during development
- **THEN** the author batches them into one update before the merge-ready push and rechecks only invalidated evidence

#### Scenario: Earlier update is necessary
- **WHEN** a dependency, conflict or required branch rule needs an earlier integration
- **THEN** the author updates at that point and fetches again before the merge-ready push

#### Scenario: Target advances during checks
- **WHEN** the last fetch finds another target commit after the local checks
- **THEN** the author brings it in, refreshes generated files and affected checks and repeats the pre-push comparison

#### Scenario: Target advances after pushing
- **WHEN** the pull request is already in CI and unrelated work lands on the target
- **THEN** the author relies on the merge result and branch protection unless a conflict, dependency, required update or another merge-ready push calls for synchronization

### Requirement: Gate of a squash wave

WHEN the orchestrator integrates a squash wave, the guide SHALL require lint, validation and applicable checks for affected behavior on the integration branch. The guide SHALL require a record of the platform, revision and verification scope, and additional systems requested by the owner.

#### Scenario: Squash wave tested on one platform
- **WHEN** an author verifies a wave on Windows with no other platform requested or affected
- **THEN** the author records that result and does not wait for other machines

#### Scenario: Strict checks on each system
- **WHEN** the user requests strict checks on named systems
- **THEN** the author obtains those results before pushing the wave

#### Scenario: Optional run on a different platform
- **WHEN** the author also runs a smoke test on another system
- **THEN** the author retains the evidence without treating it as required CI

### Requirement: Gate of a squash wave with the local CI proxy

WHEN the orchestrator verifies a squash wave, the guide SHALL allow targeted evidence in place of a complete local proxy run and require the report in the squash commit and campaign issue. The guide SHALL keep Linux container verification optional unless explicitly requested.

#### Scenario: Squash wave on Windows
- **WHEN** the author selects affected checks on Windows
- **THEN** the report includes revision, platform, architecture, checks, outcomes and reasons for reuse or deferral

#### Scenario: No container runtime
- **WHEN** an optional container run is unavailable and required checks pass
- **THEN** the report names the limitation and the wave can proceed

### Requirement: Full level as optional evidence

The guide SHALL distinguish the Strict landing decision from running the full local suite and SHALL describe `mise run check` and `mise run ci:local -- --level full` as available for explicit verification.

#### Scenario: Final pull request of a campaign
- **WHEN** the orchestrator prepares the final pull request after verified waves
- **THEN** the orchestrator checks the combined behavior, reuses valid wave evidence and leaves the required shared jobs to CI

## ADDED Requirements

### Requirement: Delivery intent and verification record

WHEN an author uses a delivery workflow, the guide SHALL associate the intended outcome, change, branch and candidate with the required checks, recorded evidence, remaining work and next decision. The guide SHALL distinguish development, pull request landing, release preparation and publication.

#### Scenario: The factory change uses its own workflow
- **WHEN** the change advances from proposal review to verification
- **THEN** the author can trace the run to its OpenSpec change and branch, identify checks run or reused and see that landing still requires the current pull request result

#### Scenario: A release is prepared
- **WHEN** a version change lands with passing preparation checks
- **THEN** the run records preparation as complete without representing a published release or satisfying its verification gate
