# cli/workflow Specification

## Purpose

Let a user, script, or agent list, show, validate, and inspect effective merged workflows (including normalized nested sub-workflows, stage steps, transition gates, and RDF-backed stage and step roles) from the command line through the same shared server contract commands that other clients use.

```console
$ mission-control workflow list
NAME                 TITLE                 KIND        LAYER      ACTIVE  STAGES  NESTED
product-lifecycle-v1 Product Lifecycle v1  definition  preset     yes     6       4
standard-flow        Standard flow         definition  workspace  no      8       0

$ mission-control workflow effective --format jsonl
{"v":"0.1.0","workflow.effective":{"name":"product-lifecycle-v1","title":"Product Lifecycle v1",...}}
```

## Requirements

### Requirement: Workflow command tree
The shared contracts SHALL register the `workflow` noun with the verbs `list`, `show`, `validate`, and `effective`, each with its CLI path `workflow <verb>` and Proton ID `mission-control.workflow.<verb>`. IF a user runs `mission-control workflow` with no verb, THEN the command SHALL print noun usage to standard error and SHALL exit with 2.

#### Scenario: Workflow command paths and Proton IDs
- **WHEN** a caller parses `workflow list`, `workflow show`, `workflow validate`, and `workflow effective`
- **THEN** each parses to the corresponding `Workflow` command with its `mission-control.workflow.<verb>` Proton ID

#### Scenario: Workflow noun without a verb
- **WHEN** a user runs `mission-control workflow` with no verb
- **THEN** the command prints usage for `workflow` to standard error and exits with 2

### Requirement: Workflow list command
WHEN a user runs `mission-control workflow list [<project>]`, the command SHALL connect to or start the server, SHALL call the shared `list_workflows` contract command for the project's default workspace, and SHALL print each available workflow pack in text or JSONL (`workflow.pack` records) without opening a view. WHERE `<project>` is omitted, the command SHALL use the project that contains the current folder.

#### Scenario: List workflows as text
- **WHEN** a user runs `mission-control workflow list` inside a project with built-in and workspace workflow packs
- **THEN** the command prints a table with `NAME`, `TITLE`, `KIND`, `LAYER`, `ACTIVE`, `STAGES`, and `NESTED`, and exits with 0

#### Scenario: List workflows as JSONL
- **WHEN** a user runs `mission-control workflow list --format jsonl`
- **THEN** standard output contains one versioned `workflow.pack` JSONL record per available pack in contract order and the command exits with 0

#### Scenario: Unknown project
- **WHEN** a user runs `mission-control workflow list nope` and no project has that name
- **THEN** the command prints that the project is not in the list and exits with 1

### Requirement: Workflow show command
WHEN a user runs `mission-control workflow show <name> [<project>]`, the command SHALL call the shared `show_workflow` contract command and SHALL output the workflow's metadata, score floor, stages, stage steps, stage and step roles, nested workflow references, contracts, transitions, and exit gates. IF no workflow pack matches `<name>`, THEN the command SHALL report an error naming `<name>` and SHALL exit with 1.

#### Scenario: Show product lifecycle workflow
- **WHEN** a user runs `mission-control workflow show product-lifecycle-v1`
- **THEN** standard output shows its six stages, the `ready` exit gate from `refine` to `deliver`, any stage steps and roles, and the nested workflow references of `deliver`, and exits with 0

#### Scenario: Show workflow in JSONL format
- **WHEN** a user runs `mission-control workflow show product-lifecycle-v1 --format jsonl`
- **THEN** standard output contains one `workflow.pack` record with stages, steps, roles, nested workflow references, contracts, and transitions, and exits with 0

#### Scenario: Unknown workflow name
- **WHEN** a user runs `mission-control workflow show no-such-flow`
- **THEN** the command reports that `no-such-flow` was not found, writes an `error` record in JSONL mode, and exits with 1

### Requirement: Workflow validate command
WHEN a user runs `mission-control workflow validate [<project>]`, the command SHALL call `validate_workflows` to check YAML syntax, roles, steps, `model` hook keys, nested references, cycles, nesting caps, merge problems, and pack tests. IF any finding exists, THEN the command SHALL print each finding and SHALL exit with 1; otherwise it SHALL report zero findings and SHALL exit with 0.

#### Scenario: Clean workflow packs pass validation
- **WHEN** a user runs `mission-control workflow validate` on a project whose workflow packs parse, resolve nested workflows within limits without cycles, merge cleanly, and pass their embedded tests
- **THEN** the command prints a clean summary and exits with 0

#### Scenario: Cyclic, unknown, or over-limit nested workflow fails validation
- **WHEN** a workspace pack references an unknown nested workflow, forms a nesting cycle, or exceeds nesting limits and a user runs `mission-control workflow validate`
- **THEN** the command prints each finding naming the pack, stage, and problem code and exits with 1

#### Scenario: Validation output in JSONL format
- **WHEN** a user runs `mission-control workflow validate --format jsonl` on a workspace with one validation finding
- **THEN** standard output contains one `workflow.finding` record followed by a final `workflow.validation` summary record with no `error` record, and exits with 1

### Requirement: Workflow effective command
WHEN a user runs `mission-control workflow effective [<project>] [--preset <name>]`, the command SHALL call the shared `inspect_effective_workflow` contract command and SHALL output the effective merged workflow including score floor, enabled and disabled stages, stage steps, stage and step roles, ordered stage nested workflow references, the normalized `children` table of resolved nested sub-workflows, transitions with exit gates, layer provenance, and merge problems.

#### Scenario: Inspect effective merged workflow as text
- **WHEN** a user runs `mission-control workflow effective` for a workspace using `product-lifecycle-v1` with a workspace change pack
- **THEN** standard output shows the merged stages, steps, roles, nested sub-workflows, transitions, exit gates, applied packs, and merge problems, and exits with 0

#### Scenario: Inspect effective workflow for a specific preset in JSONL
- **WHEN** a user runs `mission-control workflow effective --preset product-lifecycle-v1 --format jsonl`
- **THEN** standard output contains one `workflow.effective` record carrying the merged workflow, stage nested workflow references, normalized `children` table, steps, roles, layer provenance, and problems, and exits with 0

### Requirement: Synchronized wire version and backward-compatible decoding
The shared workflow wire DTOs SHALL operate under a synchronized-version deployment contract where `apps/web` is bundled in `pkgs/server/ui/bundle.mbt` and the CLI verifies `app_info` against its contract version. The decoder SHALL accept pre-change JSON omitting `stage_steps`, `roles`, `nested_workflows`, `children`, or `gate` using empty or `None` defaults, and SHALL enforce caps of 64 workflows, 512 stages, and 2048 steps.

#### Scenario: Pre-change workflow JSON decoded by new reader
- **WHEN** a caller decodes a pre-change `WireEffectiveWorkflow` JSON object that omits `stage_steps`, `roles`, `nested_workflows`, `children`, and transition `gate`
- **THEN** the decoder succeeds with empty lists for `stage_steps`, `roles`, `nested_workflows`, and `children`, and `None` for transition `gate`

#### Scenario: CLI rejects mismatched server contract version
- **WHEN** the CLI checks `app_info` for a `mission-control workflow` command and the server version differs from the CLI contract version
- **THEN** the command reports the version mismatch, writes an `error` record in JSONL mode, and exits with 1

### Requirement: Forward-compatible workflow problem codes
The decoder SHALL decode any unrecognized non-empty `WireWorkflowProblemCode` JSON string as `Unknown(raw)` and SHALL serialize `Unknown(raw)` back to `raw`. IF the JSON value is empty or is not a string, THEN the decoder SHALL raise a decode error.

#### Scenario: Unrecognized workflow problem code decoded forward-compatibly
- **WHEN** a caller decodes a `WireWorkflowProblem` JSON object whose `code` is `"FutureWorkflowProblem"`
- **THEN** the decoder produces `WireWorkflowProblemCode::Unknown("FutureWorkflowProblem")` and re-encoding produces `"FutureWorkflowProblem"`

### Requirement: Unavailable workflow reply
IF the server returns an unavailable reply for a `mission-control workflow` command, THEN the command SHALL print the reason to standard error, SHALL write an `error` record to standard output in JSONL mode, and SHALL exit with 1.

#### Scenario: Unavailable workspace
- **WHEN** the server returns an unavailable reply for `list_workflows`
- **THEN** the command prints the reason, writes an `error` record when `--format jsonl` is set, and exits with 1
