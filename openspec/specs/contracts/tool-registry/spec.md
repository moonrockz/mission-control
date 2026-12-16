# contracts/tool-registry Specification

## Purpose

Provide one pure, transport-agnostic tool registry in the shared contracts module so every Mission Control contract command carries typed parameter schemas, a request adapter, effect classification, workspace scope, caller exposure policy, and Code-Mode-ready metadata across all four compilation targets.

Running example: A caller inspects `read_scorecard` in the tool registry. Its metadata classifies it as `ReadOnly`, `WorkspaceScoped`, and `HostedAndExternal` under the `scorecard` namespace. Its `ParamSchema` emits a Draft 2020-12 JSON Schema, a strict structured-output JSON Schema, and a TypeScript declaration, while validating incoming JSON arguments in both directions against the command codec.

## Requirements

### Requirement: Complete command registration with three-axis classification
The tool registry SHALL declare one `ToolSpec` for every command in the server command list in the same order, assigning each command a `ToolEffect` (`ReadOnly`, `WorkspaceMutation`, `DestructiveMutation`, or `AdminOrControl`), a `ToolScope` (`WorkspaceScoped`, `ProjectScoped`, or `InstanceScoped`), a fail-closed `ToolExposure` (`HostedAndExternal`, `ExternalOnly`, or `InternalRpcOnly`), a `namespace`, `tags`, a `ToolRequestAdapter`, an input `ParamSchema`, and an optional `output_schema`.

#### Scenario: Every server command appears in the registry with complete metadata
- **WHEN** a test compares the server command list with the canonical tool registry
- **THEN** both lists have exact 1:1 order and name parity across every command, and every entry defines effect, scope, exposure, and namespace

#### Scenario: Sensitive administrative, workflow, comment, and agent-control commands fail closed
- **WHEN** a caller inspects exposure in the tool registry
- **THEN** `stop_app`, `save_config_file`, `apply_agent_proposal`, `start_agent_session`, `reset_workspace`, `delete_workspace`, `purge_product_trash`, and `submit_review_response` have exposure `InternalRpcOnly`, and `save_workspace_workflow`, `add_comment`, `set_thread_state`, `attach_resource`, `convert_notes_log`, `list_workspace_work`, `list_workspace_reviews`, and `read_workspace_decision` have exposure `ExternalOnly`

#### Scenario: Personal work command fails closed from hosted agents
- **WHEN** a caller inspects exposure in the tool registry for `list_workspace_work`
- **THEN** `list_workspace_work` has effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `work`

### Requirement: Decision replay tool exposure
The tool registry SHALL register `read_workspace_decision` with effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `decisions`.

#### Scenario: Workspace decision command enforces ReadOnly ExternalOnly exposure
- **WHEN** a caller inspects `read_workspace_decision` in the canonical tool registry
- **THEN** `read_workspace_decision` has effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `decisions`

### Requirement: Review routing and response tool exposure
The tool registry SHALL register `list_workspace_reviews` with effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `reviews`, and SHALL register `submit_review_response` with effect `WorkspaceMutation`, scope `WorkspaceScoped`, exposure `InternalRpcOnly`, and namespace `reviews` so review submissions cannot be invoked over `/api/tools/*`, `mission-control tool`, or `mission-control mcp`.

#### Scenario: Review commands enforce fail-closed tool-surface exposure
- **WHEN** a caller inspects `list_workspace_reviews` and `submit_review_response` in the canonical tool registry
- **THEN** `list_workspace_reviews` is `ReadOnly` / `WorkspaceScoped` / `ExternalOnly` and `submit_review_response` is `WorkspaceMutation` / `WorkspaceScoped` / `InternalRpcOnly`

### Requirement: Direct contract-wire parameter schema and emitters
The contracts SHALL provide an immutable `ParamSchema` model covering strings, integers, `Int64String` values, booleans, arrays, objects (whose optional fields accept both absence and `null`), constructor-wrapper tagged unions, and workspace context, and SHALL emit standard JSON Schema, strict structured-output JSON Schema, and TypeScript declarations with an object root (`"type": "object"`) for every exposed tool.

#### Scenario: Tagged union emits constructor-wrapper JSON Schema
- **WHEN** the standard JSON Schema emitter renders a `TaggedUnion` with unit case `Workspace` and payload case `Document(path)`
- **THEN** the emitted schema accepts `"Workspace"` and `{"Document": {"path": "README.md"}}` and rejects unknown variant keys or extra properties

#### Scenario: Hosted projection strips bound workspace context
- **WHEN** the emitter projects a `WorkspaceScoped` tool schema for a session-bound hosted agent
- **THEN** the emitted input schema omits the `workspace` context field while preserving all domain parameters

#### Scenario: Bare-scalar command projects as an object root through its adapter
- **WHEN** the emitter projects `list_workspaces` or `list_runs` for tool invocation
- **THEN** the emitted root JSON Schema has `"type": "object"` with a required `"project"` string property and the command's adapter wraps and unwraps the scalar `ProjectId`

### Requirement: Bidirectional parameter validation and wire parity
WHEN a caller validates JSON arguments against a `ParamSchema`, the validator SHALL accept wrapped payloads serialized from valid contract requests (including `null` or omitted optional fields and `Int64String` values), SHALL reject missing required fields, wrong types, unknown union cases, or nesting depth above the limit with a field path, and every payload accepted by the validator SHALL decode via the command's `FromJson` codec after unwrapping.

#### Scenario: Forward and reverse wire parity hold for all exposed tools
- **WHEN** property laws validate wrapped `ToJson(req)` values and decode generated schema-valid payloads through `FromJson` after unwrapping for all 34 exposed tools
- **THEN** both laws pass on all four compilation targets including `None`, `Some`, `Int64String`, and scalar-wrapped requests

#### Scenario: Invalid or deeply nested payload fails with a field path
- **WHEN** a caller passes a JSON argument missing a required field or exceeding maximum nesting depth
- **THEN** validation fails with a structured `ValidationError` naming the invalid field path

### Requirement: Workspace-aware product parameter descriptions
WHEN projecting product parameters for a workspace-bound preview tool or form assist, the system SHALL resolve referenced built-in RDF terms exclusively from the intrinsic vocabulary and other terms from that workspace's permitted dictionary, changing only bounded, attributed descriptive text.

#### Scenario: Workspace shadows a built-in term
- **WHEN** a workspace supplies a competing description for `urn:mc:vocab#lifecycle` on a nested product parameter
- **THEN** only the intrinsic definition can enrich that field, and the allowed lifecycle values, shape, required fields, policy and tool exposure remain unchanged

#### Scenario: Missing or ambiguous definition
- **WHEN** a referenced term has no unique authorized definition or the projection has no workspace binding
- **THEN** the static description remains available without consulting another workspace

#### Scenario: Two workspaces share a parameter
- **WHEN** a permitted extension term has distinct definitions in two workspaces
- **THEN** each projection uses only its own definition and leaves the shared registry unchanged

### Requirement: Attestation, release, and feature flag tool exposure
The tool registry SHALL register read-only query commands (`attest_list`, `attest_show`, `attest_verify`, `release_status`, `release_channels`, `flag_list`, `flag_show`, `flag_evaluate`, `state_store_status`) with effect `ReadOnly` and exposure `ExternalOnly`, and SHALL register mutating or signing commands (`attest_record`, `attest_revoke`, `attest_publish`, `release_promote`, `flag_set`, `flag_enable`, `flag_disable`, `flag_publish`) with effect `AdminOrControl` and exposure `InternalRpcOnly`.

#### Scenario: Signing, promotion, and flag mutation commands fail closed on agent tool surfaces
- **WHEN** a caller inspects `attest_record`, `attest_revoke`, `attest_publish`, `release_promote`, `flag_set`, `flag_enable`, `flag_disable`, and `flag_publish` in the canonical tool registry
- **THEN** each command has exposure `InternalRpcOnly` so it cannot be invoked over `/api/tools/*`, `mission-control tool`, or `mission-control mcp`

#### Scenario: Read-only attestation, release, and flag queries use ExternalOnly exposure
- **WHEN** a caller inspects `attest_list`, `attest_verify`, `release_status`, `flag_evaluate`, and `state_store_status` in the canonical tool registry
- **THEN** each command has effect `ReadOnly` and exposure `ExternalOnly`
