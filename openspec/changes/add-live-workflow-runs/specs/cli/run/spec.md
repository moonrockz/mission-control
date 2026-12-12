# Spec Delta

## MODIFIED Requirements

### Requirement: Run list in JSONL
WHEN a user runs `mission-control run list --format jsonl`, the command SHALL write one `delivery.run` record for each run (including its optional `live` overlay when matched), in the order of runs of the contracts, then one `delivery.parked_run` record for each parked run, in the order of parked runs of the contracts, and then one `delivery.live_run` record for each project live run that is not overlaid on a derived run.

#### Scenario: JSONL record
- **WHEN** a user runs `mission-control run list --format jsonl` for a project with one run
- **THEN** standard output has one `delivery.run` record with the project ID, the run name, kind, health, branch, tasks, size, time of the last commit and pull request state

#### Scenario: JSONL parked record
- **WHEN** a user runs `mission-control run list --format jsonl` for a project with one run and one parked run
- **THEN** standard output has one `delivery.run` record and then one `delivery.parked_run` record with the project ID, the name, the branch, the time of the last commit and the reason

#### Scenario: JSONL enriched run and live-only container run
- **WHEN** a user runs `mission-control run list --format jsonl` for a project with one branch run matched to a live `Change` run and one live `Campaign` run with no branch
- **THEN** standard output has one `delivery.run` record carrying the `live` overlay and then one `delivery.live_run` record for the `Campaign` run

## ADDED Requirements

### Requirement: Live workflow overlays in run list
WHERE a project has live workflow runs, the `mission-control run list` text table SHALL show the workflow, stage, and live status for each matched run and SHALL print any live-only runs after parked runs. WHERE live run state is unavailable, the command SHALL still print the derived Git runs, write the reason to standard error, and exit with 0.

#### Scenario: Text table with live workflow overlay
- **WHEN** a user runs `mission-control run list` for a project where branch `feat/live-runs` has an active live run on workflow `standard-flow` in stage `implement`
- **THEN** the table prints the derived columns of `feat/live-runs` together with its workflow `standard-flow`, stage `implement`, and live status

#### Scenario: Degraded live run store in run list
- **WHEN** the server reports derived Git runs together with an unavailable live run store
- **THEN** the command prints the Git runs, writes the live-run store reason to standard error, and exits with 0

### Requirement: Run start command
WHEN a user runs `mission-control run start [<project>] --workflow <name> --stage <id>` with a level, valid target or parent bindings (`Campaign` requires an explicit target; `SubWorkflow` requires `--parent` and `--parent-stage`), and optional `PolicyLayer` flags, the command SHALL call `start_live_run`, SHALL print the created live run summary (or one `delivery.live_run` record in `--format jsonl`), and SHALL exit with 0.

#### Scenario: Start a child run with structured policy narrowing
- **WHEN** a user runs `mission-control run start --workflow standard-flow --stage propose --level change --branch feat/live-runs --parent lr-wave-a --exclude-model "*-preview*"`
- **THEN** the command prints the created live run identifier, workflow, pinned digest, stage, parent link, and policy summary and exits with 0

#### Scenario: Start a sub-workflow with parent and parent stage
- **WHEN** a user runs `mission-control run start --workflow standard-flow --stage propose --level sub-workflow --parent lr-campaign-1 --parent-stage deliver`
- **THEN** the command binds the nested sub-workflow without requiring an explicit branch target and exits with 0

#### Scenario: Refuse missing target on campaign or policy widening on start
- **WHEN** a user runs `mission-control run start --level campaign` without any target binding, or runs `mission-control run start` with a `PolicyLayer` that widens its parent or references an undeclared sub-workflow
- **THEN** the command prints the server refusal to standard error and exits with 1

### Requirement: Run advance command
WHEN a user runs `mission-control run advance <run-id> [<project>]` with a stage or step transition (and optional `--gate-satisfied <gate-id>` for gated transitions), a `PolicyLayer` narrowing update, a blocked-action resolution, `--complete`, or `--cancel`, the command SHALL call `advance_live_run` and SHALL print the updated live run state in text or JSONL.

#### Scenario: Advance stage across a gated transition from CLI
- **WHEN** a user runs `mission-control run advance lr-campaign-1 --stage deliver --gate-satisfied ready`
- **THEN** the command prints the updated stage `deliver` and exits with 0

#### Scenario: Resolve a blocked action item from CLI
- **WHEN** a user runs `mission-control run advance lr-change-3 --resolve-block blk-1 --resolution "Made codex/gpt-5.4 available"`
- **THEN** the command prints the run with status `Active` and exits with 0

#### Scenario: Fail on invalid transition, policy widening, or open children
- **WHEN** a user runs `mission-control run advance` for an undeclared stage jump, an unsatisfied `ready` gate, a widening policy update, or completing a parent with active children
- **THEN** the command prints the refusal reason to standard error and exits with 1

### Requirement: Run record-step command
WHEN a user runs `mission-control run record-step <run-id> [<project>] --stage <id> --step <id>` supplying step and candidate context (`--actor`, optional `--available-model`, and `--outcome`), the command SHALL send only that context to `record_run_step` (accepting no client-supplied model resolution or audit trace), SHALL let the server run `evaluate_model_policy`, and SHALL print the server-computed `ModelAuditRecord` or `BlockedActionItem` in text or JSONL.

#### Scenario: Record a step with server-evaluated model selection
- **WHEN** a user runs `mission-control run record-step lr-change-3 --stage propose --step design --actor role:architect --available-model claude/claude-sonnet-4.6 --outcome succeeded`
- **THEN** the server evaluates the composed policy stack, records the authoritative `ModelAuditRecord`, prints the resolved provider and model, and exits with 0

#### Scenario: Server blocks step fail-closed on unavailable default or policy denial
- **WHEN** a user runs `mission-control run record-step lr-change-3 --stage review --step check --available-model claude/claude-sonnet-4.6` and the server policy evaluation fails closed
- **THEN** the server records the authoritative `BlockedActionItem`, the command prints status `Blocked` with the blocking reason and suggested actions, and exits with 0

### Requirement: Run show command
WHEN a user runs `mission-control run show <run-id> [<project>]`, the command SHALL call `show_live_run` and SHALL print the live run binding, pinned workflow digest, status, current stage and step, parent and child hierarchy, active `PolicyLayer`, open blocked action items, and audit summary in text or `--format jsonl`.

#### Scenario: Show a campaign run with nested children
- **WHEN** a user runs `mission-control run show lr-campaign-1` for a campaign that has child wave and change runs
- **THEN** the command prints the campaign details and its child hierarchy tree and exits with 0

#### Scenario: Unknown live run identifier
- **WHEN** a user runs `mission-control run show lr-missing`
- **THEN** the command prints that the live run does not exist to standard error and exits with 1

### Requirement: Run audit command
WHEN a user runs `mission-control run audit <run-id> [<project>]`, the command SHALL call `list_run_audit` and SHALL print every audit event of the live run in sequence order as text rows or `delivery.run_audit` JSONL records.

#### Scenario: Audit trail in JSONL
- **WHEN** a user runs `mission-control run audit lr-change-3 --format jsonl` for a run with a start event, a step-execution event, and a blocked-action event
- **THEN** standard output has three `delivery.run_audit` records in ascending sequence order and the command exits with 0
