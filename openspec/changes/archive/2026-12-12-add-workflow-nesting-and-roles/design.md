# Design

## Context

See [proposal.md](proposal.md) for motivation, scope, and affected published modules.

Today, `pkgs/okf/workflows/` parses flat workflow packs (`Definition` and `ChangePack`), merges three layers (`Preset`, `PolicyRoot`, `Workspace`) in `merge()` (`pkgs/okf/workflows/merge.mbt`), and projects effective workflows to OKF registers and RDF datasets (`pkgs/okf/workflows/projections.mbt`). Four built-in presets exist (`openspec-sdlc-v1`, `regulated-bpmn-v1`, `lightweight-rfc-v1`, `lid-v1`), and `.mission-control/workflows/` holds `standard-flow.yaml` and `ci-optimized-campaign-flow.yaml`.

Existing code constrains how we extend the model:

- `EffectiveStage` (`pkgs/okf/workflows/effective.mbt`) and `WireWorkflowStage` (`pkgs/contracts/app/sdlc_workflow.mbt`) already have a field named `steps` that holds merge provenance (`ReadOnlyArray[MergeStep]` / `ReadOnlyArray[WireWorkflowStep]`).
- `WireWorkflowProblemCode` (`pkgs/contracts/app/sdlc_workflow.mbt:741`) currently uses a closed JSON decoder that raises `"unknown WireWorkflowProblemCode"` on any unrecognized string.
- `merge()` (`pkgs/okf/workflows/merge.mbt:872`) enforces top-level policy pinning by requiring a workspace root selection to equal or extend the pinned preset.
- `pkgs/contracts/app` does not import `moonrockz/okf`; it owns wire-side smart constructors (`WireWorkflowName`, `WireStageId`, `WireIri`) verified against `pkgs/okf/workflows` by laws in `tests/server-laws/`.
- `pkgs/okf/workflows` and `pkgs/contracts` must compile and pass tests on `wasm`, `wasm-gc`, `js`, and `native` targets without I/O.

### Cross-Change Integration Seam (Changes 1, 2, and 3)

Project 3 (`#117`) splits workflow definition, model policy, and live execution cleanly across three changes:

1. **Change 1 (`add-workflow-nesting-and-roles`)** and **Change 2 (`add-workflow-model-policy`)** can be developed and verified in parallel because `moonrockz/okf` does not import `moonrockz/mission-control-agents`:
   - Change 1 owns declarative workflow packs (`WorkflowPack`, `Stage`, `Step`), bounded normalized nested resolution (`EffectiveWorkflow` with `children`), RDF roles and projections, and `mission-control workflow` CLI inspection.
   - Change 1 accepts an optional `model:` YAML policy hook on `WorkflowPack`, `Stage`, and `Step` with allowed keys `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`, preserving the raw YAML mapping text (`model_policy_yaml : String?`) after structural key checks.
   - Change 2 owns the parsed schema (`parse_level_policy_yaml`) and authoritative five-level monotonic narrowing evaluator (`workspace -> workflow -> stage -> step -> run`).
2. **Change 3 (`add-live-workflow-runs`)** integrates Change 1 and Change 2 at execution time:
   - Live runs bind to Change 1's resolved `EffectiveWorkflow`, enforcing declared transitions, the `ready` exit gate, and declared `SubWorkflow` children from `EffectiveWorkflow.children`.
   - Server-side step execution passes the preserved workflow, stage, and step `model:` hooks into Change 2's authoritative evaluator before recording step audit events or fail-closed blocked action items.
3. **Standalone boundary**: Change 1 alone provides declarative workflow packs, static resolution, RDF projection, and CLI inspection; runtime enforcement on live runs is delivered by Change 3.

## Goals / Non-Goals

**Goals:**

- Represent the six-stage overarching product lifecycle (`intake -> explore -> refine -> deliver -> release -> improve`) with a `ready` exit gate on `refine -> deliver`.
- Allow stages to declare ordered sub-stage `steps:`, RDF-backed `roles:`, nested child `workflows:`, and optional `model:` policy hooks while keeping all existing packs valid with zero edits.
- Guarantee acyclic, finite, bounded nested workflow resolution with a normalized `children` table, hard resource caps, policy-pin-safe child resolution, and typed parse and merge errors.
- Expose `mission-control workflow {list, show, validate, effective}` over shared contract commands (`pkgs/contracts/app`) with explicit wire compatibility guarantees.

**Non-Goals:**

- Parsing or evaluating `model:` policy rules (Change 2: `add-workflow-model-policy`).
- Persisted live workflow runs, runtime transition/gate/child enforcement, or audit logs (Change 3: `add-live-workflow-runs`).
- SDD intent sync (Change 4: `add-intent-sync`).
- Persona Home layouts, role-editor UI, or runtime Rego enforcement over RDF fact mutations.

## Decisions

We follow one worked example across the decisions below: the overarching product lifecycle workflow (`product-lifecycle-v1` built-in, and `.mission-control/workflows/product-lifecycle.yaml` in this repository). In this workflow, stage `refine` carries roles `[product-owner, architect]` and ordered steps `[draft-proposal, adversarial-review]`, exits to `deliver` through transition gate `ready`, and stage `deliver` nests the four repository delivery flows (`standard-flow`, `ci-optimized-campaign-flow`, `campaign-flow-with-landing-waves`, `spike-flow`).

#### Product lifecycle nesting overview

```mermaid
flowchart LR
  intake["Intake"] --> explore["Explore"]
  explore --> refine["Refine (roles, steps)"]
  refine -->|"gate: ready"| deliver["Deliver"]
  deliver --> release["Release"]
  release --> improve["Improve"]
  deliver -. "nests" .-> sf["standard-flow"]
  deliver -. "nests" .-> cic["ci-optimized-campaign-flow"]
  deliver -. "nests" .-> clw["campaign-flow-with-landing-waves"]
  deliver -. "nests" .-> spk["spike-flow"]
```

### PACK-1. Overarching product lifecycle pack and transition exit gates

We add a typed `GateId` smart constructor in `pkgs/okf/workflows/values.mbt` using the same `1..64` lower-case `a-z0-9-` rule as `StageId`, and an optional `gate : GateId?` field on `StageTransition` (YAML key `gate:`). In [Product lifecycle nesting overview](#product-lifecycle-nesting-overview), the `refine -> deliver` transition declares `gate: ready`.

- **Built-in vs repository packs**: Built-in `product-lifecycle-v1` (in `pkgs/okf/workflows/builtin.mbt`) defines the six stages `intake`, `explore`, `refine`, `deliver`, `release`, and `improve` with `gate: ready` on `refine -> deliver`, and nests the four built-in delivery presets (`openspec-sdlc-v1`, `regulated-bpmn-v1`, `lightweight-rfc-v1`, `lid-v1`) on `deliver`. This keeps every built-in pack standalone with zero merge problems. Separately, `.mission-control/workflows/` adds `campaign-flow-with-landing-waves.yaml`, `spike-flow.yaml`, and `product-lifecycle.yaml` whose `deliver` stage nests all four repository delivery flows.
- **Bypass semantics**: When a stage is disabled and bypassed, direct transitions keep their `gate`; synthesized bypass transitions carry `gate: None` because the bypassed gate belonged to an edge that no longer runs directly.
- **Alternative considered**: Modeling `Ready` as a seventh stage between `refine` and `deliver`. Rejected: `Ready` is an exit gate on the `refine -> deliver` transition, not a work stage, and maps directly to `delivery:Gate` and `delivery:hasGate` in `.mission-control/dictionary/delivery-model.ttl`.

### NEST-1. Bounded normalized nested sub-workflows and policy-pin child resolution

We add optional `workflows:` (YAML list of `WorkflowName`s, empty by default) to `DefinedStage` (`nested_workflows : ReadOnlyArray[WorkflowName]`) and `StageChange` (additive `workflows:` plus optional `remove-workflows:`).

- **Parse-time checks**: `WorkflowPack::parse` rejects invalid workflow names (`InvalidName`), duplicate names within one stage (`DuplicateNestedWorkflow`), and direct self-nesting in a definition (`SelfNestedWorkflow`).
- **Normalized reference table (no inline subgraph cloning)**:
  - Depth limit alone does not bound a wide acyclic DAG (for example, an 8-level diamond DAG where each level references two shared children has `2^8 = 256` paths over only `17` distinct workflows; wider fan-out explodes exponentially if cloned inline).
  - Therefore, `EffectiveStage` stores only ordered references (`nested_workflows : ReadOnlyArray[WorkflowName]`), and the root `EffectiveWorkflow` stores resolved children in a normalized reference table `children : ReadOnlyArray[(WorkflowName, EffectiveWorkflow)]` ordered deterministically by first encounter during pre-order traversal of enabled stages.
  - Each distinct child workflow is resolved **once** and stored once in the root `children` table; child `EffectiveWorkflow` entries carry `children: []` because all transitive descendants live in the root table.
  - When traversal re-encounters a workflow already resolved (and not on the active ancestor stack), it reuses the existing entry without re-resolving and checks `current_depth + cached_subtree_depth <= 8` in `O(1)`.
- **Hard caps and problem codes**:
  - `max_depth = 8` (root at depth `0`; any child placed beyond depth `8` stops expansion).
  - `max_resolved_workflows = 64` (total distinct resolved workflows including root and all entries in `children`).
  - `max_total_stages = 512` and `max_total_steps = 2048` (cumulative stages and stage steps across root and `children`, enforced during merge and wire serialization/decoding).
  - Active ancestor stack (`visited : Array[WorkflowName]`) detects direct and indirect cycles (including through `extends` chains) and emits `ProblemCode::NestedWorkflowCycle` (`workflow-nested-cycle`) naming the cycle path.
  - Exceeding depth `8`, `64` distinct workflows, `512` total stages, or `2048` total steps stops further expansion and emits `ProblemCode::NestedWorkflowLimitExceeded` (`workflow-nested-limit-exceeded`) naming the exceeded cap and workflow.
  - Missing or unusable child chains emit `ProblemCode::NestedWorkflowUnknown` (`workflow-nested-unknown`) naming the parent stage, child workflow, and source(s).
- **Child resolution separate from top-level policy pin (`pkgs/okf/workflows/merge.mbt:872`)**:
  - Top-level policy pin (`policy.preset = Named(pinned)`, such as `product-lifecycle-v1`) governs **root workflow selection only**.
  - Each nested child declared by an enabled stage of the effective root (or transitively by an enabled child stage) is resolved by its own `WorkflowName` via `registry.chain(child_name)` from built-ins, policy-root packs, or eligible workspace packs; it does **not** need to `extends` the pinned parent root.
  - **Policy-root ownership**: `Registry::build` enforces global name precedence (`BuiltInOwner > PolicyOwner > WorkspaceOwner`), so a workspace pack cannot shadow a built-in or policy-root child workflow name.
  - **Workspace-added children**: Workspace change packs may append nested children via `workflows:` (removing a preset or policy-root child via `remove-workflows:` requires `PolicyRoot` or `overridable: true`, else `OverrideRefused`). A workspace-added child resolves by its own `WorkflowName` with `Workspace` permits on its workspace packs and `PolicyRoot` permits on any eligible policy-root change packs.
  - **Eligible policy-root change packs**: For every resolved child chain, `merge()` evaluates `registry.eligibility(change, child_chain)` for each `PolicyOwner` change pack and applies eligible packs with `PolicyRoot` permits. A policy-root change pack emits `PolicyNotApplied` only when it is eligible for neither the root chain nor any resolved child chain (or when it hits `ExtendsWorkspacePack` while `policy.preset` is not `NoPreset`). Top-level `workspace.settings` apply to the root workflow only.
  - **Unusable child chains**: If `registry.chain(child_name)` fails with `NoSuchPack`, `NoSuchBase`, `Cycle`, `ChainTooLong`, or `WorkspaceInPolicyChain(pack~, base~)` (a policy-root pack extending a workspace pack under a policy pin), `merge()` omits the child from `children` and reports `ProblemCode::NestedWorkflowUnknown` (`workflow-nested-unknown`) naming the stage, child workflow, and conflicting pack sources.
- **Alternative considered**: Cloning nested `EffectiveWorkflow` trees inline on every `EffectiveStage`. Rejected because wide acyclic DAGs cause exponential memory and wire-size blow-up even at depth 8.

### STEP-1. Optional ordered stage steps and Change 2 `model:` hook

We add a typed `StepId` smart constructor (`1..64` lower-case `a-z0-9-`, starting with a letter) and structs `DefinedStep`, `StepChange`, and `EffectiveStageStep` (`id`, `label`, `description`, `enabled`, `overridable`, `roles`, `model_policy_yaml`, `steps : ReadOnlyArray[MergeStep]`).

- **Field naming**: In YAML, a stage uses the concise key `steps:`. In MoonBit structs (`DefinedStage`, `StageChange`, `EffectiveStage`, `WireWorkflowStage`), the field is named `stage_steps` so existing `steps : ReadOnlyArray[MergeStep]` (merge provenance) remains untouched and existing JSON payloads stay backward-compatible.
- **Layer monotonicity**: Change packs match existing steps by `StepId` or append new steps in declaration order. Workspace packs may add steps or turn a step on without `overridable`; disabling a step or setting `overridable` follows the same rules as stages.
- **Optional `model:` YAML policy hook (Change 2 / Change 3 seam)**:
  - `WorkflowPack` (definition and change pack), `Stage`, and `Step` accept an optional `model:` YAML mapping whose keys must belong to `{ default, allow, exclude, different-family-from, different-model-from, rego }`.
  - `WorkflowPack::parse` rejects a non-mapping `model:` value or any unknown key inside `model:`, and preserves the raw YAML mapping text as `model_policy_yaml : String?` on the pack, stage, and step (with each step addressable by `(WorkflowName, StageId, StepId)`).
  - Detailed rule parsing and five-level evaluation stay in `add-workflow-model-policy` (Change 2), and execution-time enforcement stays in `add-live-workflow-runs` (Change 3), keeping `moonrockz/okf` free of agent dependencies.
- **Alternative considered**: Renaming existing `EffectiveStage.steps` to `merge_steps`. Rejected because it breaks existing wire JSON (`"steps"`) and callers across `pkgs/server` and `apps/web`.

### ROLE-1. RDF-backed Role definitions, step-role projection, and governance/UI hook

We add `role_namespace = "https://mission-control.local/ns/role#"` and smart constructor `Role` in `pkgs/okf/workflows/values.mbt`, mirroring `ArtifactKind`:

- Local names (`a-z0-9-`) resolve inside `role_namespace`; any other text must be a valid absolute `@rdf.Iri`; invalid text raises `WorkflowValueError::InvalidRole`.
- `Role` is intentionally distinct from `Producer`: `Producer` is an OKF actor (`<scheme>:<id>` or `<producer>/<version>`) who owes an artifact in `requires:` / `produces:`, whereas `Role` is an RDF/SKOS concept describing a stage or step responsibility (`roles:`).
- **Dictionary updates**: `.mission-control/dictionary/delivery-model.ttl` adds classes `delivery:Role` and `delivery:Step`, plus properties `delivery:hasRole`, `delivery:hasStep`, and `delivery:hasNestedWorkflow`.
  - **`delivery:hasRole` domain**: `delivery:hasRole` has `rdfs:range delivery:Role` and applies to a `delivery:Stage` or `delivery:Step` subject. In RDFS, repeating `rdfs:domain` asserts class intersection (`Stage` AND `Step`), not union, so `delivery-model.ttl` omits `rdfs:domain` on `delivery:hasRole` and states its `delivery:Stage` or `delivery:Step` domain in `rdfs:comment`; `EffectiveWorkflow::to_dataset()` and tests enforce that only `delivery:Stage` and `delivery:Step` subjects emit `delivery:hasRole`.
  - `.mission-control/dictionary/roles.ttl` defines `role:scheme` (`skos:ConceptScheme`) with initial concepts (`product-owner`, `architect`, `developer`, `reviewer`, `release-manager`, `security-reviewer`). Update `tests/cli-acceptance/project_dictionary_wbtest.mbt` for the new file, classes, and properties.
- **RDF projection (`pkgs/okf/workflows/projections.mbt`)**:
  - For each enabled stage (`urn:mc:workflow:<name>:stage:<stage>`): emit `delivery:hasRole` to each stage role IRI, `delivery:hasNestedWorkflow` to `urn:mc:workflow:<nested>` for each resolved nested workflow, and for each **enabled** step (`urn:mc:workflow:<name>:stage:<stage>:step:<step>`) emit `delivery:hasStep`, `rdf:type delivery:Step`, and **`delivery:hasRole` on the step subject** to each step role IRI.
  - **Disabled-step exclusion**: A disabled step (`enabled: false`) on an enabled stage emits no `delivery:hasStep`, no `rdf:type delivery:Step`, and no `delivery:hasRole` triple.
  - **Disabled-stage exclusion**: A disabled stage emits no `delivery:hasRole`, `delivery:hasStep`, `delivery:hasNestedWorkflow`, or step triples.
  - For each non-bypassed transition with a gate: emit `delivery:hasGate` to `urn:mc:workflow:<name>:gate:<gate>` typed as `delivery:Gate`.
  - Update `delivery_term_names` to include `"Gate"`, `"Role"`, `"Step"`, `"hasGate"`, `"hasRole"`, `"hasStep"`, and `"hasNestedWorkflow"`.
- **Extension hooks (not built in this change)**:
  - *Future RDF-fact mutation governance*: Stage and step roles project as canonical `@rdf.Iri` values on `delivery:hasRole`, enabling future Rego checks to authorize mutations or approvals by role IRI without changing the pack format.
  - *Future role-management and persona UI*: Clients can read `role:scheme` from `list_workspace_dictionary` and stage/step `roles` from `WireEffectiveWorkflow`.

### WIRE-1. Extended wire DTOs, compatibility strategy, and shared workflow commands

Following decision 0004 (one shared server operation for CLI and UI), we extend `pkgs/contracts/` and `pkgs/contracts/app/`:

- **CLI command enum** (`pkgs/contracts/contract.mbt`): Add `Command::Workflow(WorkflowCommand)` with `List`, `Show`, `Validate`, `Effective` and `Noun::Workflow`, producing Proton IDs `mission-control.workflow.{list,show,validate,effective}`.
- **Wire DTO extensions** (`pkgs/contracts/app/sdlc_workflow.mbt`):
  - Add `WireStepId`, `WireGateId`, `WireStageStep`, `WireWorkflowRole` (`iri : WireIri`, `label : String`), and `WireWorkflowChild` (`name : WireWorkflowName`, `workflow : WireEffectiveWorkflow`).
  - Extend `WireWorkflowStage` with optional `stage_steps : ReadOnlyArray[WireStageStep]`, `roles : ReadOnlyArray[WireWorkflowRole]`, and `nested_workflows : ReadOnlyArray[WireWorkflowName]` (ordered references, not cloned subtrees), defaulting to `[]` when absent from older JSON.
  - Extend `WireStageTransition` with optional `gate : WireGateId?` defaulting to `None`.
  - Extend `WireEffectiveWorkflow` with optional `children : ReadOnlyArray[WireWorkflowChild]` defaulting to `[]`, validating the same serialization caps (`<= 64` distinct workflows, `<= 512` total stages, `<= 2048` total steps) on construction and JSON decode.
- **`WireWorkflowProblemCode` compatibility strategy (`pkgs/contracts/app/sdlc_workflow.mbt:741`)**:
  - Adding variants to the existing closed decoder breaks pre-change readers if they receive new codes over the wire. We close this gap with a three-part compatibility contract:
    1. **Synchronized-version deployment contract**: `apps/web` is compiled and embedded in `pkgs/server/ui/bundle.mbt` for the exact same server release, and `apps/cli` checks `app_info` (`AppInfo.version` against `@contracts.version()`) so CLI, server, and bundled web UI run on one matching contract version.
    2. **Backward compatibility (old JSON -> new reader)**: New fields (`stage_steps`, `roles`, `nested_workflows`, `children`, `gate`) decode to `[]` / `None` when absent from pre-change JSON payloads.
    3. **Forward compatibility (future codes -> new reader)**: Extend `WireWorkflowProblemCode` with `NestedWorkflowUnknown`, `NestedWorkflowCycle`, `NestedWorkflowLimitExceeded`, and a fallback variant `Unknown(String)`. Any unrecognized non-empty JSON string decodes to `Unknown(raw)` and serializes back to `Json::string(raw)` (non-string or empty JSON values still raise a decode error). Map `Unknown(_)` to `Warning` in `pkgs/server/core/problems.mbt` and `"workflow-problem-unknown"` in `apps/web/state/problems.mbt` so future problem codes never crash clients built from this release onward.
  - Explicit tests in `pkgs/contracts/app/sdlc_workflow_test.mbt` and `tests/server-laws/` verify: (a) pre-change workflow JSON decoded by the new reader, (b) unrecognized problem code decoded to `Unknown(raw)` and round-tripped, and (c) `app_info` version verification in CLI workflow commands.
- **Shared app commands** (`pkgs/contracts/app/commands.mbt` and `workflows.mbt`):
  - `list_workflows : Command[WorkspaceRef, WorkspaceWorkflows]`
  - `show_workflow : Command[ShowWorkflowRequest, WorkflowDetailReply]`
  - `validate_workflows : Command[WorkspaceRef, WorkflowValidationReply]`
  - `inspect_effective_workflow : Command[InspectWorkflowRequest, EffectiveWorkflowReply]`
- **Server handlers** (`pkgs/server/` and `pkgs/server/core/`): Load workspace packs (`.mission-control/workflows/*.yaml`), policy-root packs, and built-in packs once per request through existing `WorkflowFiles` plumbing; `validate_workflows` checks parse errors, nested references/cycles/caps, merge problems, and embedded `tests:` across all workspace packs together.

### CLI-1. `mission-control workflow` CLI commands and JSONL output

`apps/cli/` implements `workflow list`, `workflow show <name>`, `workflow validate`, and `workflow effective [--preset <name>]` following the `run` / `product` pattern:

- Resolve `[<project>]` (defaulting to current working directory project), check server version compatibility via `app_info`, resolve the default workspace via `list_workspaces`, and invoke the corresponding shared app command on the server.
- Output `--format text` (columnar tables and indented stage/step/role/nested summaries) or `--format jsonl` (`v: "0.1.0"`) with four versioned record types and JSON Schemas under `apps/cli/schemas/`:
  - `workflow.pack` (`list` and `show`)
  - `workflow.effective` (`effective`, carrying stages with `nested_workflows` references and the normalized `children` table)
  - `workflow.finding` and `workflow.validation` (`validate`, summary record last, exit 1 on findings without trailing `error` record, matching `dictionary audit`).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Wide acyclic DAGs expand exponentially if nested workflows are cloned inline on every stage, even at depth 8. | Store resolved children once in normalized root `children : ReadOnlyArray[(WorkflowName, EffectiveWorkflow)]`, enforce hard caps (`depth <= 8`, `<= 64` distinct workflows, `<= 512` stages, `<= 2048` steps), and add wide-DAG regression tests and QuickCheck laws. |
| Adding `WireWorkflowProblemCode` variants breaks closed decoders on older clients. | Enforce synchronized-version deployment (`apps/web` embedded in `pkgs/server/ui/bundle.mbt` and CLI/server `app_info` version match), add `Unknown(String)` forward-compatible fallback, and test old-JSON decoding and unknown-code round-trips. |
| Extending `WireWorkflowStage`, `WireStageTransition`, and `WireWorkflowProblemCode` breaks compile-time callers in `apps/web`. | Update `apps/web/plan/workflow_test.mbt`, `apps/web/state/workflow_wbtest.mbt`, and `apps/web/state/problems.mbt` and rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` without changing UI layouts. |
| Repository workflow test (`tests/okf-acceptance/repository_workflows_wbtest.mbt`) merged each `.mission-control/workflows/*.yaml` file in isolation. | Pass the full set of repository packs as `WorkspaceLayer.packs` when validating repository workflow packs while still asserting each pack parses and passes its embedded tests. |
| Adding `Role`, `Step`, and `hasRole` RDF terms fails `delivery-model.ttl` consistency tests in `tests/cli-acceptance/project_dictionary_wbtest.mbt`. | Update `.mission-control/dictionary/delivery-model.ttl`, add `.mission-control/dictionary/roles.ttl`, run `dictionary format`, update `project_dictionary_wbtest.mbt`, and test `EffectiveWorkflow::to_dataset()` directly. |

## Migration Plan

1. Backward compatibility: `steps:`, `roles:`, `workflows:`, `remove-roles:`, `remove-workflows:`, `gate:`, and `model:` are all optional with empty/`None` defaults. Every existing workflow pack (built-in, policy, workspace) parses and merges identically with no migration required.
2. Wire compatibility: CLI, server, and bundled `apps/web` (`pkgs/server/ui/bundle.mbt`) deploy together on one contract version checked via `app_info`; new fields decode with `[]`/`None` defaults on pre-change JSON, and `WireWorkflowProblemCode::Unknown(String)` preserves unrecognized future codes forward-compatibly.
3. Rollback: Reverting this change cleanly removes the additive YAML keys, `product-lifecycle-v1`, new dictionary concepts, and `mission-control workflow` commands because no persisted user files or live run stores depend on them yet.
