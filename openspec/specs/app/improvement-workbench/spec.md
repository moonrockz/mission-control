# app/improvement-workbench Specification

## Purpose

Give owners and reviewers a consistent view of improvement work and its decisions in the browser and at the command line.

## Requirements

### Requirement: Find pending work

WHEN a person opens Home or the run view, the application SHALL identify accessible improvement work, the responsible person or role, required inputs, produced artifacts, decisions pending and work waiting on others.

#### Scenario: Two start paths

- **WHEN** a child plan awaits owner approval and an independent plan needs evidence
- **THEN** both appear with their next action, links and distinct parent context

#### Scenario: Trial status

- **WHEN** A and B participate in a trial and C does not
- **THEN** A and B show the trial, deadline and comparison and C shows no trial marker

### Requirement: Review and draft

WHEN an authorized person uses Automation or the CLI, the application SHALL support feedback, evidence inspection, detection configuration, all three learning proposal paths, human review and all three draft paths for either start mode.

#### Scenario: Inspect a claim

- **WHEN** a reviewer opens an agent proposal
- **THEN** the reviewer can follow citations, refine, merge, dismiss or accept the current revision

#### Scenario: Trigger draft

- **WHEN** an operator configures a trigger for an independent plan
- **THEN** the resulting draft links to the trigger and asks for separate owner approval

### Requirement: Explicit decisions

WHEN a person acts on a trial, compensation, promotion or selective adoption in the browser or CLI, the application SHALL show the relevant impact and require the corresponding explicit decision against that preview.

#### Scenario: Trial decision

- **WHEN** the owner opens a proposed trial
- **THEN** the change, participants, duration, end time and baseline appear before approval

#### Scenario: Immediate stop

- **WHEN** an owner cancels an active trial
- **THEN** the view shows restored runs, suppressed work, ongoing actions and effects needing separate authorization

#### Scenario: Promotion

- **WHEN** a person inspects a merged promotion
- **THEN** the view distinguishes automatic transitions, skipped and pinned runs and allows a fresh selective preview

### Requirement: Consistent history and errors

WHEN either client displays a result, the application SHALL use current server permissions and show durable outcomes, safe refusal reasons and permitted next steps without exposing restricted evidence.

#### Scenario: Stale selection

- **WHEN** a CLI adoption uses a preview made before a run changed
- **THEN** the CLI reports the skipped run and the browser shows the same outcome and need for a new preview

#### Scenario: Removed access

- **WHEN** a reviewer loses access while inspecting a proposal
- **THEN** refresh removes restricted details and a stale action cannot succeed

### Requirement: Shared feedback operations

The application SHALL use the same durable records and access decisions for the CLI, web and agent feedback paths.

#### Scenario: An agent contributes a report

- **WHEN** an agent contributes a report
- **THEN** an authorized human can inspect it in the workbench. Agent contribution grants no human decision, trial, promotion or merge authority.

### Requirement: Collect and revisit in Process

The UI SHALL offer contextual capture with editable suggestions, an evidence preview and a return to the task.

#### Scenario: A user opens Improvements from a linked subject or intent

- **WHEN** a user opens Improvements from a linked subject or intent
- **THEN** the user can follow linked records, filter by wave, review, preview a handoff, track delivery and inspect history. Existing trial and adoption actions remain available.
