# app/trigger-sources Specification

## Purpose

Detect changes for a run while the server is available and recover outstanding work when it starts again.

## Requirements

### Requirement: Run and branch signals
WHILE the server runs, the server SHALL consume committed run events in sequence and check branch health, budget crossings and pull request results at bounded intervals without an open UI. The server SHALL associate each observation with its project, run, source and stable occurrence ID.

#### Scenario: Budget crossing
- **WHEN** a bound branch with known health below both budgets moves from five to six commits after delivery and stays there through three polls
- **THEN** the source reports one entry into Off plan for that run

#### Scenario: Second budget crossed
- **WHEN** a branch already Off plan with 2,001 requirement lines moves from five to six commits after delivery
- **THEN** the source reports the commit budget crossing without a second health transition

#### Scenario: Service unavailable
- **WHEN** the pull request source fails and later returns the last known successful result
- **THEN** the server shows the interruption, backs off and emits no false change

#### Scenario: Multiple worktrees
- **WHEN** two worktrees have the same relative file name
- **THEN** a save in one reaches only runs bound to that worktree

### Requirement: File observation boundaries
WHEN a rule observes a folder, the server SHALL limit observation to a bound worktree or an explicitly permitted external root and apply relative include and exclude patterns. The server SHALL refuse traversal outside that root and stop observation on permit loss.

#### Scenario: External report
- **WHEN** an owner permits the reports folder and a matching file arrives
- **THEN** the observation gives the root reference, relative path and change kind without file contents

#### Scenario: Redirected link
- **WHEN** a watched directory becomes a link to an unapproved folder
- **THEN** the server stops that observation and reports the refusal without reading the target

#### Scenario: Missing drive
- **WHEN** an external root goes offline
- **THEN** the server retains its last complete baseline and reports no mass deletion

### Requirement: Stable file changes
WHEN a matching path settles after the configured debounce period, the server SHALL report a create, content change, deletion or rename relative to its last complete observation. The server SHALL use deletion and creation if a move cannot be identified uniquely.

#### Scenario: Editor save
- **WHEN** a save replaces a file twice within the debounce period
- **THEN** one modification describes the final content change

#### Scenario: Rename
- **WHEN** one included path disappears and its unique content moves to another included path
- **THEN** one rename identifies both paths

#### Scenario: Exclusion
- **WHEN** a generated file matches an include and an exclude pattern
- **THEN** the source emits no change

### Requirement: Elapsed and recurring time
The server SHALL evaluate continuous elapsed conditions from their recorded start and recurring schedules in their declared time zone. The server SHALL skip a nonexistent local time and use the first occurrence of a repeated local time. WHEN observation resumes after a gap, the server SHALL restart an elapsed timer at the first confirmed sample unless a complete event history proves continuity.

#### Scenario: Review overdue
- **WHEN** a review ends at hour 23 and another starts an hour later
- **THEN** the second review has its own 24 hour deadline

#### Scenario: Unknown interval
- **WHEN** a polled condition holds at hour 23, the server goes offline and the condition still holds at hour 25 without intervening evidence
- **THEN** the timer starts again at hour 25 and the server requests no overdue action at restart

#### Scenario: Repeated hour
- **WHEN** the clock repeats a scheduled local time
- **THEN** the rule has one occurrence for that time

### Requirement: Recovery of observations
WHEN observation starts or resumes, the server SHALL establish a first baseline without replaying old files, replay unseen committed events, compare complete file snapshots, and report at most the latest missed recurring occurrence per rule and run. The server SHALL retain a due elapsed condition only while it still holds.

#### Scenario: Restart
- **WHEN** a report appeared and three weekday runs were missed while offline
- **THEN** the server reports the new report once and the latest scheduled time with a count of two skipped occurrences

#### Scenario: Incomplete scan
- **WHEN** the scan stops at its resource limit
- **THEN** the server reports incomplete coverage and does not advance the baseline
