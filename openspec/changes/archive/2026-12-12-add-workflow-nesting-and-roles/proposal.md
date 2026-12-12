# Proposal

## Why

Mission Control models individual delivery flows (such as `openspec-sdlc-v1` and `standard-flow`) as flat stage graphs, but teams deliver products through a higher-level product lifecycle whose stages hold delivery sub-workflows, ordered execution steps, and participant roles. Teams also need dedicated `mission-control workflow` CLI commands to list, show, validate, and inspect effective merged workflows without opening the web UI.

This change is Change 1 of the Project 3 (`#117`) campaign. The campaign follows a clear dependency order across Changes 1, 2, and 3:

- Change 1 (`add-workflow-nesting-and-roles`) and Change 2 (`add-workflow-model-policy`) define the declarative workflow structure and the model-policy engine independently, without adding a dependency from `moonrockz/okf` to `moonrockz/mission-control-agents`.
- Workflow packs (`WorkflowPack`, `Stage`, `Step`) declare an optional `model:` YAML policy hook (`default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, `rego`), whose parsed schema and evaluation are owned by sibling `add-workflow-model-policy` (Change 2) and wired at execution time by sibling `add-live-workflow-runs` (Change 3).
- Change 3 (`add-live-workflow-runs`) binds live runs to Change 1's resolved `EffectiveWorkflow` (enforcing declared transitions, the `ready` exit gate, and declared `SubWorkflow` children) and invokes Change 2's authoritative evaluator server-side.

Change 1 alone provides the declarative workflow pack format, bounded static resolution, RDF projections, and CLI inspection; runtime enforcement on live runs is delivered by `add-live-workflow-runs`.

## What Changes

- Add an overarching product lifecycle workflow pack (`product-lifecycle-v1` built-in, plus repository workflow packs under `.mission-control/workflows/`) with six stages (`intake`, `explore`, `refine`, `deliver`, `release`, `improve`) and `ready` as the exit gate on the transition from `refine` to `deliver`.
- Add optional nested sub-workflow references (`workflows:`) on workflow stages so a stage such as `deliver` can hold one or more child workflows (for example, `standard-flow`, `ci-optimized-campaign-flow`, `campaign-flow-with-landing-waves`, and `spike-flow`). Resolve nested children into a normalized reference table (`children`) so each distinct child workflow resolves once, enforce hard caps on nesting depth (`8`), distinct resolved workflows (`64`), and total serialized stages (`512`) and steps (`2048`), reject unknown references and cycles, and resolve nested children by their own `WorkflowName` separately from top-level policy pins.
- Add optional ordered, named execution steps (`steps:`) inside a stage, and accept the optional `model:` YAML policy hook (`default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, `rego`) on `WorkflowPack`, `Stage`, and `Step` as a preserved raw YAML hook for Change 2 and Change 3 without changing existing packs.
- Add optional transition exit gates (`gate:`) on workflow transitions and project them with `delivery:Gate` and `delivery:hasGate` in RDF.
- Add RDF-backed `Role` values (`https://mission-control.local/ns/role#` by default, or any absolute IRI) modelled like `ArtifactKind`, distinct from `Producer`, defined in `.mission-control/dictionary/delivery-model.ttl` and `.mission-control/dictionary/roles.ttl`, attachable to stages and steps via optional `roles:` lists, and projected with `delivery:hasRole` on enabled stage and enabled step subjects (excluding disabled stages and disabled steps).
- Add `mission-control workflow` CLI commands (`list`, `show`, `validate`, `effective`) backed by shared server contract commands (`list_workflows`, `show_workflow`, `validate_workflows`, `inspect_effective_workflow`) with text and versioned JSONL output, backward-compatible old-JSON decoding, forward-compatible `Unknown(String)` problem-code fallback, and a synchronized-version deployment contract between CLI, server, and bundled web UI.

### Out of Scope

- Parsed schema and evaluation of `model:` policies per workspace, workflow, stage, step, or run (owned by `add-workflow-model-policy`, Change 2).
- Live workflow run persistence, runtime enforcement of declared transitions, `ready` gate, declared `SubWorkflow` children, server-side model-policy evaluation, and audit logs (owned by `add-live-workflow-runs`, Change 3).
- SDD intent sync and artifact auto-progression (owned by `add-intent-sync`, Change 4).
- UI persona layouts, Home-view redesign, and role-editor UI (deferred until personas are settled; this change leaves UI layouts untouched and updates web compilation and problem-code mapping for extended wire DTOs).
- Runtime RDF-fact mutation governance enforcement (this change defines `Role` IRIs and documents the extension hook only).

## Capabilities

### New Capabilities

- `cli/workflow`: List, show, validate, and inspect effective merged workflows (including normalized nested sub-workflows, stage steps, transition gates, and stage and step roles) from `mission-control workflow` via shared server contract commands in text and JSONL formats, with versioned wire compatibility.

### Modified Capabilities

- `okf/workflow-packs`: Add the overarching product lifecycle pack, bounded normalized stage nested sub-workflows with policy-pin child resolution and unknown-reference/cycle/limit checks, optional sub-stage steps, optional `model:` YAML hook preservation, transition exit gates, RDF-backed stage and step roles, and updated RDF dataset projections.

## Tracking

- Campaign: Project 3 (`#117`), Change 1 (`add-workflow-nesting-and-roles`).
- Beads issue IDs will be attached to story groups in `tasks.md` when implementation begins.

## Impact

### Affected Published Modules

- `moonrockz/okf`: New `Role`, `StepId`, and `GateId` values; extended pack structs with optional `model:` YAML hook preservation; YAML parser; layer merge with normalized `children` resolution, caps, cycle/reference checks, and policy-pin child resolution; built-in `product-lifecycle-v1` pack; and RDF projection in `pkgs/okf/workflows/`.
- `moonrockz/mission-control-contracts`: New `Workflow` noun and verbs (`list`, `show`, `validate`, `effective`) in `pkgs/contracts/`; extended wire DTOs (`WireWorkflowStage`, `WireStageTransition`, `WireWorkflowProblemCode` with `Unknown(String)` fallback, `WireEffectiveWorkflow` with normalized `children`) and shared app commands (`list_workflows`, `show_workflow`, `validate_workflows`, `inspect_effective_workflow`) in `pkgs/contracts/app/`.
- `moonrockz/mission-control-server`: Extended workflow core mapping in `pkgs/server/core/workflows.mbt`, problem severity mapping in `pkgs/server/core/problems.mbt`, and command handlers in `pkgs/server/` for the four shared workflow contract commands.
- `moonrockz/mission-control-cli`: New `workflow` request parser, command execution with `app_info` version verification, text/JSONL renderers, and JSONL record schemas under `apps/cli/`.
- `moonrockz/mission-control-web`: Compile-only updates to wire test fixtures (`apps/web/plan/workflow_test.mbt`, `apps/web/state/workflow_wbtest.mbt`), problem-code label mapping (`apps/web/state/problems.mbt`), and bundle rebuild (`pkgs/server/ui/bundle.mbt`); no UI layout changes.

### Repository Data and Test Suites

- Dictionary files: `.mission-control/dictionary/delivery-model.ttl` and `.mission-control/dictionary/roles.ttl`, plus updates to `tests/cli-acceptance/project_dictionary_wbtest.mbt`.
- Repository workflow packs: `.mission-control/workflows/product-lifecycle.yaml`, `campaign-flow-with-landing-waves.yaml`, and `spike-flow.yaml`.
- Tests: `pkgs/okf/workflows`, `pkgs/contracts`, `pkgs/contracts/app`, `pkgs/server/core`, `pkgs/server`, `apps/web/plan`, `apps/web/state`, `apps/cli/{request,command,output}`, `tests/okf-acceptance/`, `tests/okf-laws/`, `tests/server-laws/`, `tests/cli-acceptance/`, and `tests/cli-laws/`.
