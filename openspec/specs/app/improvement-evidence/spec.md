# app/improvement-evidence Specification

## Purpose

Keep traceable improvement observations from runs, delivery, checks and people so a reviewer can test a claim against its evidence.

## Requirements

### Requirement: Automatic capture

WHEN an authorized source reports workflow execution, delivery health, automation or CI evidence, the server SHALL record an observation with its project, source, occurrence, time, relevant run or work, and evidence reference.

#### Scenario: Events from several runs

- **WHEN** a step blocks, a delivery budget is exceeded and a triggered check fails
- **THEN** each fact is available for review with its own source and time

#### Scenario: Completed work

- **WHEN** a delivery manager verdict arrives after a run ends
- **THEN** the observation links to that run without reopening it

### Requirement: Feedback from people

WHEN an authorized person records feedback, the server SHALL retain the author, text, time and subject as evidence with any permitted supporting references.

#### Scenario: Feedback outside a run

- **WHEN** an owner records a retrospective finding about a product
- **THEN** the observation can support an independent plan

#### Scenario: Review input

- **WHEN** a reviewer attaches feedback to a step
- **THEN** the record identifies the reviewer and step

### Requirement: Stable identity

WHEN the same occurrence returns within its project and source scope, the server SHALL keep one observation and preserve distinct occurrences even if the messages match.

#### Scenario: Replay after restart

- **WHEN** a failed check is delivered twice and a second attempt fails with identical text
- **THEN** the reviewer sees two failures

#### Scenario: Related signals

- **WHEN** the trigger log and CI both identify the same check attempt
- **THEN** both references remain available and that attempt counts once in a check failure count

#### Scenario: Conflicting replay

- **WHEN** the same identity arrives with incompatible evidence
- **THEN** the server reports the conflict and preserves the first record

### Requirement: Access to supporting facts

WHEN a caller requests observations or their evidence, the server SHALL check current project and source permissions before disclosing facts, references or derived details.

#### Scenario: Lost access

- **WHEN** a previously authorized reader loses source access
- **THEN** the reader cannot recover restricted content through summaries, exports or an agent

#### Scenario: Project isolation

- **WHEN** two projects report the same external identifier
- **THEN** each project retains its own observation

### Requirement: Trial evidence

WHEN a trial action reports an outcome, the server SHALL link the observation to its trial, participant and action even after rollback.

#### Scenario: Late result

- **WHEN** a check already in progress finishes after expiry
- **THEN** its result remains attributable to the trial and cannot reactivate it

### Requirement: Subject and capture context

The server SHALL preserve original wording, author, time, available build and environment and separate the observed context from the affected subject.

#### Scenario: A moonbase user reports Mission Control friction

- **WHEN** a moonbase user reports Mission Control friction
- **THEN** general reports and links to projects, products, components, capabilities, journeys, workflows, practices, work items, runs, steps and intents use only permitted references. Current access applies to each scope and evidence item.
