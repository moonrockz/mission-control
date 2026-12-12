# Spec Delta

## MODIFIED Requirements

### Requirement: Change packs
A pack with the key `extends` SHALL be a change pack of the named workflow. A change pack SHALL accept a score floor, an optional `model` policy hook, and, per stage by identifier, `requires`, `produces`, `waive: true`, `enabled`, `overridable`, `steps`, `roles`, `remove-roles`, `workflows`, `remove-workflows`, and `model`. IF a change pack has `initial`, `transitions`, or a stage `label`, THEN the parse SHALL raise a typed error that names the key.

#### Scenario: Change pack that adds a requirement
- **WHEN** a caller parses a pack with `workflow: team-strict`, `extends: team-delivery` and the stage `propose` with the entry `kind: owner-approval` in `requires`
- **THEN** the result is a change pack of `team-delivery` with one added entry for `propose`

#### Scenario: Change pack with transitions
- **WHEN** a caller parses a pack with the keys `extends` and `transitions`
- **THEN** the parse raises a typed error that names `transitions`

#### Scenario: Waiver in a definition
- **WHEN** a caller parses a definition with an entry that has `waive: true`
- **THEN** the parse raises a typed error that names the entry

#### Scenario: Change pack that adds a role and a nested workflow
- **WHEN** a caller parses a change pack that extends `product-lifecycle-v1` and adds `security-reviewer` in `roles` and `standard-flow` in `workflows` on stage `deliver`
- **THEN** the result is a change pack of `product-lifecycle-v1` with the added role and nested workflow for stage `deliver`

### Requirement: Built-in workflow packs
The library SHALL have the built-in workflow packs `openspec-sdlc-v1`, `regulated-bpmn-v1`, `lightweight-rfc-v1`, `lid-v1`, and `product-lifecycle-v1`. Each built-in pack SHALL parse as a definition, SHALL merge with no problem, and SHALL have tests that pass.

#### Scenario: Tests of each built-in pack
- **WHEN** a caller runs the tests of each built-in pack
- **THEN** each pack has at least one test, and no test reports a difference

## ADDED Requirements

### Requirement: Overarching product lifecycle workflow pack
The built-in pack `product-lifecycle-v1` SHALL define the six stages `intake`, `explore`, `refine`, `deliver`, `release`, and `improve` in that order, with one transition from each stage to the next stage. The transition from `refine` to `deliver` SHALL declare the exit gate `ready`, and the stage `deliver` SHALL reference built-in delivery sub-workflows.

#### Scenario: Product lifecycle stages and ready exit gate
- **WHEN** a caller merges `product-lifecycle-v1` with no other layer
- **THEN** the effective workflow has the six stages `intake`, `explore`, `refine`, `deliver`, `release`, and `improve`, the transition from `refine` to `deliver` has the gate `ready`, and the merge reports no problem

#### Scenario: Deliver stage nests built-in delivery workflows
- **WHEN** a caller inspects stage `deliver` and the normalized `children` table of `product-lifecycle-v1`
- **THEN** stage `deliver` references the built-in delivery presets in order and `children` holds each resolved built-in delivery workflow once

### Requirement: Transition exit gates
The library SHALL read the optional key `gate` of a transition as a gate identifier with the same syntax as a stage identifier. IF the text of `gate` does not match that syntax, THEN the parse SHALL raise a typed error that names the text. WHEN a stage is on, the effective workflow SHALL preserve the gate on each non-bypassed transition.

#### Scenario: Transition with an exit gate
- **WHEN** a caller parses a definition with a transition `{ from: refine, to: deliver, gate: ready }`
- **THEN** the transition has the gate `ready`

#### Scenario: Transition with an invalid gate identifier
- **WHEN** a caller parses a definition with a transition `{ from: refine, to: deliver, gate: "Ready Gate" }`
- **THEN** the parse raises a typed error that names `Ready Gate`

### Requirement: Nested sub-workflows in a stage
The library SHALL read the optional key `workflows` of a stage as a list of workflow names, defaulting to an empty list when absent. IF an item is not a valid workflow name, a stage lists one workflow name two times, or a definition stage lists its own workflow name, THEN the parse SHALL raise a typed error that names the stage and the workflow name.

#### Scenario: Stage with nested delivery workflows
- **WHEN** a caller parses a definition whose stage `deliver` has `workflows: [standard-flow, ci-optimized-campaign-flow, campaign-flow-with-landing-waves, spike-flow]`
- **THEN** stage `deliver` holds those four nested workflow names in order

#### Scenario: Stage without nested workflows
- **WHEN** a caller parses an existing workflow pack that omits the key `workflows`
- **THEN** each stage has an empty nested workflow list and the parse raises no error

#### Scenario: Direct self-nesting at parse time
- **WHEN** a caller parses a definition `product-a` whose stage `deliver` lists `product-a` in `workflows`
- **THEN** the parse raises a typed error that names `deliver` and `product-a`

#### Scenario: Duplicate nested workflow in one stage
- **WHEN** a caller parses a stage whose `workflows` list contains `standard-flow` two times
- **THEN** the parse raises a typed error that names the stage and `standard-flow`

### Requirement: Normalized resolution of nested sub-workflows
WHEN merging a workflow, the library SHALL resolve each nested workflow referenced by an enabled stage into a normalized root table `children` (`ReadOnlyArray[(WorkflowName, EffectiveWorkflow)]`), resolving each distinct child one time in deterministic pre-order while keeping child workflow names on each stage instead of cloning subgraphs inline. IF a child does not exist or is unusable, THEN the library SHALL report `workflow-nested-unknown`.

#### Scenario: Unknown nested workflow reference
- **WHEN** a workspace definition references `missing-flow` in stage `deliver` and no pack has that name
- **THEN** the merge omits `missing-flow` from `children` and reports a `workflow-nested-unknown` problem naming `deliver` and `missing-flow`

#### Scenario: Wide acyclic DAG resolves each distinct child once in bounded deterministic order
- **WHEN** a root workflow forms an 8-level acyclic diamond DAG where each level references two shared children at the next level (17 distinct workflows across 256 paths)
- **THEN** the merge resolves each distinct child workflow one time in `children` (16 child entries in deterministic pre-order, with empty `children` on each child entry) and reports no problem

#### Scenario: Nested workflows resolved across repository packs
- **WHEN** a caller merges `product-lifecycle` together with `standard-flow`, `ci-optimized-campaign-flow`, `campaign-flow-with-landing-waves`, and `spike-flow`
- **THEN** stage `deliver` lists those four workflow names in order, `children` holds all four resolved workflows once each, and the merge reports no problem

### Requirement: Cycle and resource cap checks for nested sub-workflows
IF nested workflows form a cycle on the active ancestor stack, THEN the library SHALL reject the cycle and SHALL report a `workflow-nested-cycle` problem naming the cycle path. IF resolution exceeds nesting depth 8, 64 distinct resolved workflows, 512 total stages, or 2048 total steps, THEN the library SHALL stop expanding further children and SHALL report a `workflow-nested-limit-exceeded` problem naming the cap and workflow.

#### Scenario: Indirect cyclic workflow nesting
- **WHEN** workflow `flow-a` nests `flow-b` in stage `deliver` and `flow-b` nests `flow-a` in stage `implement`
- **THEN** the merge terminates without infinite recursion and reports a `workflow-nested-cycle` problem naming `flow-a` and `flow-b`

#### Scenario: Exceeding nested workflow cap stops expansion
- **WHEN** a workflow graph references more than 64 distinct workflows, nests deeper than depth 8, or exceeds 512 total stages or 2048 total steps
- **THEN** the merge stops expanding further children within the cap and reports a `workflow-nested-limit-exceeded` problem naming the exceeded cap and workflow

### Requirement: Nested child resolution under a policy pin
WHERE the policy root pins a workflow, the pin SHALL govern root selection only. The library SHALL resolve each nested child of an enabled stage by its own name from built-ins, policy-root packs, and eligible workspace packs without requiring the child to extend the pinned root. The library SHALL enforce built-in and policy-root name precedence to prevent shadowing, and SHALL apply eligible policy-root change packs to matching child chains without reporting `workflow-policy-not-applied`.

#### Scenario: Pinned parent with built-in child and policy-root change pack
- **WHEN** the policy root pins `product-lifecycle-v1` and gives a policy-root change pack `org-openspec-strict` that extends `openspec-sdlc-v1`
- **THEN** the merge selects `product-lifecycle-v1`, resolves built-in child `openspec-sdlc-v1` by its own name in `children`, applies `org-openspec-strict` to `openspec-sdlc-v1` with policy-root permits, and reports no `workflow-override-refused` or `workflow-policy-not-applied` problem

#### Scenario: Pinned parent with workspace extension root adding a workspace child
- **WHEN** the policy root pins `product-lifecycle-v1`, a workspace change pack `team-lifecycle` extends `product-lifecycle-v1` and adds workspace workflow `team-flow` to stage `deliver`, and the workspace selects `team-lifecycle`
- **THEN** the merge accepts `team-lifecycle` as the root, resolves `team-flow` by its own name in `children` with workspace permits on its workspace packs, and reports no problem

### Requirement: Unusable nested child policy chain
IF a nested child workflow chain contains a policy-root pack that extends a workspace pack while the policy root pins a workflow, THEN the library SHALL omit that child from `children` and SHALL report a `workflow-nested-unknown` problem naming the stage, child workflow, and conflicting pack sources.

#### Scenario: Pinned parent with unusable child policy chain
- **WHEN** the policy root pins `product-lifecycle-v1`, a stage nests `org-bad-child`, and policy-root pack `org-bad-child` extends workspace pack `team-base`
- **THEN** the merge omits `org-bad-child` from `children` and reports a `workflow-nested-unknown` problem naming the stage, `org-bad-child`, and the sources of `org-bad-child` and `team-base`

### Requirement: Layer rules for nested sub-workflows
WHEN a change pack names `workflows` on a stage, the library SHALL append each new workflow name in both the policy root and the workspace layer. WHEN a change pack names `remove-workflows`, the library SHALL remove each listed workflow only in the policy root or when the stage has `overridable: true`; otherwise the library SHALL keep it and SHALL report a `workflow-override-refused` problem.

#### Scenario: Workspace change pack adds a nested workflow
- **WHEN** a workspace change pack adds `spike-flow` to `workflows` of stage `deliver`
- **THEN** the effective stage `deliver` includes `spike-flow` and the merge reports no problem

#### Scenario: Workspace change pack removes a nested workflow without overridable
- **WHEN** a definition stage `deliver` without `overridable` nests `standard-flow`, and a workspace change pack lists `standard-flow` in `remove-workflows`
- **THEN** `standard-flow` remains on stage `deliver` and the merge reports a `workflow-override-refused` problem

### Requirement: Stage steps
The library SHALL read the optional key `steps` of a stage as an ordered list, defaulting to empty. Each step SHALL have an `id` with stage-identifier syntax, optional `label` (defaulting to `id`), `description`, `enabled` (default `true`), `overridable` (default `false`), `roles`, and `model`. IF two steps in one stage share an `id` or an `id` is invalid, THEN the parse SHALL raise a typed error.

#### Scenario: Stage with ordered steps
- **WHEN** a caller parses a stage `refine` with steps `draft-proposal` and `adversarial-review`
- **THEN** stage `refine` holds those two steps in order with their labels and defaults

#### Scenario: Duplicate step identifier in one stage
- **WHEN** a caller parses a stage whose `steps` list has two entries with `id: review`
- **THEN** the parse raises a typed error that names the stage and `review`

#### Scenario: Existing pack without steps
- **WHEN** a caller parses a workflow pack that omits `steps`
- **THEN** each stage has an empty step list and the parse raises no error

### Requirement: Optional model policy hook
A workflow pack, stage, or step SHALL accept an optional `model` YAML mapping whose keys are within `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`, preserving its raw YAML text for `add-workflow-model-policy` and `add-live-workflow-runs`. IF `model` is not a mapping or has an unknown key, THEN the parse SHALL raise a typed error naming the key and line.

#### Scenario: Valid model hook preserved on pack, stage, and step
- **WHEN** a caller parses a definition with `model:` mappings on the pack, on stage `refine`, and on step `adversarial-review` using keys from `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`
- **THEN** the parse succeeds and preserves each raw `model` hook on its corresponding pack, stage, and step

#### Scenario: Unknown key inside model hook
- **WHEN** a caller parses a stage with `model: { provider-fallback: true }`
- **THEN** the parse raises a typed error that names `provider-fallback` and its line

### Requirement: Layer rules for stage steps
WHEN a change pack lists a step on a stage, the library SHALL add a new step or update an existing step by identifier. The workspace layer SHALL be able to add a step or turn a step on without `overridable`. IF the workspace layer turns off a step without `overridable: true` or states `overridable` on a step, THEN the library SHALL keep the current value and SHALL report a `workflow-override-refused` problem.

#### Scenario: Workspace change pack adds a step
- **WHEN** a workspace change pack adds step `threat-model` to stage `refine`
- **THEN** effective stage `refine` contains `threat-model` and the merge reports no problem

#### Scenario: Workspace change pack disables a non-overridable step
- **WHEN** a definition defines step `adversarial-review` without `overridable`, and a workspace change pack sets `enabled: false` on `adversarial-review`
- **THEN** step `adversarial-review` stays enabled and the merge reports a `workflow-override-refused` problem

### Requirement: Role values in a pack
The library SHALL parse each item of the optional `roles` list on a stage or step as a `Role` IRI, distinct from `Producer`. WHEN the text has no scheme, the library SHALL resolve it as a local name in `https://mission-control.local/ns/role#`. IF the text is neither an absolute IRI nor a local name of lower-case letters, digits, and hyphens, or if one list names the same role two times, THEN the parse SHALL raise a typed error that names the text.

#### Scenario: Local role name
- **WHEN** a caller parses a stage with `roles: [product-owner]`
- **THEN** the role IRI is `https://mission-control.local/ns/role#product-owner`

#### Scenario: Full role IRI
- **WHEN** a caller parses a stage with `roles: [https://example.org/roles#compliance-officer]`
- **THEN** the role IRI is `https://example.org/roles#compliance-officer`

#### Scenario: Invalid role text
- **WHEN** a caller parses a stage with `roles: ["Product Owner"]`
- **THEN** the parse raises a typed error that names `Product Owner`

#### Scenario: Duplicate role in one stage
- **WHEN** a caller parses a stage with `roles: [architect, architect]`
- **THEN** the parse raises a typed error that names the stage and `architect`

### Requirement: Stage roles and layer rules
The library SHALL default a stage's `roles` list to empty so existing workflow packs remain valid unchanged. WHEN a change pack names `roles` on a stage, the library SHALL append each new role in both the policy root and the workspace layer. IF the workspace layer names `remove-roles` on a stage without `overridable: true`, THEN the library SHALL keep the role and SHALL report a `workflow-override-refused` problem.

#### Scenario: Existing pack without roles
- **WHEN** a caller parses and merges `openspec-sdlc-v1` with no `roles` key
- **THEN** each stage has an empty role list and the merge reports no problem

#### Scenario: Workspace change pack removes a role without overridable
- **WHEN** a definition assigns `product-owner` to stage `refine` without `overridable`, and a workspace change pack lists `product-owner` in `remove-roles`
- **THEN** `product-owner` stays on stage `refine` and the merge reports a `workflow-override-refused` problem

### Requirement: RDF projection of stage roles, step roles, nested workflows, and gates
The library SHALL project `delivery:hasRole` with range `delivery:Role` on `delivery:Stage` or `delivery:Step` subjects. For each enabled stage, the dataset SHALL emit `delivery:hasRole` on the stage, `delivery:hasNestedWorkflow` to each resolved nested workflow, and for each enabled step, `delivery:hasStep` to `delivery:Step` and `delivery:hasRole` on that step. Each gated transition SHALL emit `delivery:hasGate` to `delivery:Gate`.

#### Scenario: Stage roles, enabled step roles, nested workflows, and transition gate in RDF
- **WHEN** a caller asks for the RDF dataset of an effective workflow whose enabled stage `refine` has stage role `product-owner`, enabled step `adversarial-review` with step role `security-reviewer`, and transition to `deliver` with gate `ready`, and whose enabled stage `deliver` nests `openspec-sdlc-v1`
- **THEN** the dataset contains `delivery:hasRole` from stage `refine` to `https://mission-control.local/ns/role#product-owner`, `delivery:hasStep` from stage `refine` to `urn:mc:workflow:<name>:stage:refine:step:adversarial-review` typed as `delivery:Step`, `delivery:hasRole` from that step subject to `https://mission-control.local/ns/role#security-reviewer`, `delivery:hasNestedWorkflow` from stage `deliver` to `urn:mc:workflow:openspec-sdlc-v1`, and `delivery:hasGate` from the transition to the `delivery:Gate` IRI

### Requirement: Disabled stages and disabled steps omitted from RDF projection
WHILE a step of an enabled stage is off (`enabled: false`), the dataset SHALL emit no `delivery:hasStep`, `delivery:Step`, or `delivery:hasRole` statement for that step. WHILE a stage is off, the dataset SHALL emit no `delivery:hasRole`, `delivery:hasStep`, `delivery:hasNestedWorkflow`, or step statement for that stage.

#### Scenario: Disabled step omitted from RDF projection
- **WHEN** an enabled stage `refine` has enabled step `draft-proposal` with role `architect` and disabled step `optional-audit` (`enabled: false`) with role `security-reviewer`
- **THEN** the dataset emits `delivery:hasStep`, `delivery:Step`, and `delivery:hasRole` for `draft-proposal` and emits no `delivery:hasStep`, `delivery:Step`, or `delivery:hasRole` statement for `optional-audit`

#### Scenario: Disabled stage omitted from RDF projection
- **WHEN** a stage with roles, steps, and nested workflows is off in the effective workflow
- **THEN** the dataset emits no `delivery:hasRole`, `delivery:hasStep`, `delivery:hasNestedWorkflow`, or step statement for that stage
