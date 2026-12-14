# app/trigger-execution Specification

## Purpose

Turn an observation into a recorded result for a run. Keep the next action clear after a pause or interruption.

## Requirements

### Requirement: Evaluation and suppression
WHEN a source reports an occurrence or a user requests evaluation, the server SHALL check the selected run, current conditions, trigger revision, causal history and cooldown before reserving work. The server SHALL admit at most one attempt for the same project, run, trigger, revision and occurrence unless a safe retry is recorded.

#### Scenario: Two observers
- **WHEN** a sweep and a live event report the same crossing
- **THEN** one attempt owns the crossing and the second evaluation refers to it

#### Scenario: Feedback
- **WHEN** an action changes a watched file and the chain reaches the same trigger again
- **THEN** the server suppresses the loop and records the cause

#### Scenario: Cooldown
- **WHEN** another occurrence arrives before the cooldown ends
- **THEN** the history gives the suppression reason and the next eligible time

### Requirement: Complete delivery to matching rules
The server SHALL advance a shared source cursor only after it can recover the observation and all rule recipients. The server SHALL track a reservation or suppression independently for each recipient.

#### Scenario: Interrupted delivery
- **WHEN** two triggers match a crossing and the server stops after reserving the first
- **THEN** recovery produces one result for each eligible trigger without repeating the first

### Requirement: Durable action outcomes
WHEN an authorized action runs, the server SHALL attach its inputs and outcomes as safe references to the run. The server SHALL distinguish a check result, a role verdict, an open action item and an issue reference. The server SHALL apply the run model policy to new and resumed agent turns.

#### Scenario: Branch exceeds budget
- **WHEN** the delivery manager returns continue, cut the scope or ask the owner one question
- **THEN** the run records the structured verdict and its reason and Home receives the result with any requested decision

#### Scenario: Invalid response
- **WHEN** the agent gives an unknown verdict or omits the requested question
- **THEN** the server reports a failure and keeps the run from advancing automatically

#### Scenario: No executor
- **WHEN** an action has no permitted provider
- **THEN** the server reports that the action is unavailable and performs no external work

### Requirement: Crash recovery and retry
WHEN the server recovers an attempt, the server SHALL reconcile the previous outcome before retry and require a new check of current authority and relevance. The server SHALL retain an uncertain external outcome for human review if it cannot prove that a retry is safe.

#### Scenario: Lost reply
- **WHEN** the server stops after sending an issue request and cannot confirm the result
- **THEN** the run shows an uncertain outcome and no second issue request is sent

#### Scenario: Known result
- **WHEN** a saved result exists when the input is replayed
- **THEN** the run retains one result

### Requirement: Adoption by selected runs
WHEN a new run starts, the server SHALL bind the current trigger set to it. The server SHALL retain each prior run's set until authorized adoption of a reviewed change for that run. The server SHALL refuse stale adoption and invalidate queued requests for replaced rules.

#### Scenario: Two active runs
- **WHEN** a user previews the impact and adopts revision B only for the first of two runs on A
- **THEN** the first uses B, the second keeps A and a new run starts with B

#### Scenario: Changed selection
- **WHEN** a run changes revision after the preview
- **THEN** the affected run keeps its revision and the server requests a new preview

### Requirement: Immediate pause
WHEN an authorized user pauses a trigger, the server SHALL prevent new dispatches for its scope across pinned revisions until an authorized resume, including queued work and work recovered after restart. The server SHALL preserve history and report work that already started.

#### Scenario: Paused after approval
- **WHEN** a worker dequeues an approved action after a pause
- **THEN** the worker performs no effect and the approval does not override the pause

#### Scenario: Resume
- **WHEN** the original condition has cleared before resume
- **THEN** the server records the obsolete request without executing it
