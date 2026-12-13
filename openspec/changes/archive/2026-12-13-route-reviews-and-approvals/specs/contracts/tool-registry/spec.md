# Spec Delta

## MODIFIED Requirements

### Requirement: Complete command registration with three-axis classification
The tool registry SHALL declare one `ToolSpec` for every command in the server command list in the same order, assigning each command a `ToolEffect` (`ReadOnly`, `WorkspaceMutation`, `DestructiveMutation`, or `AdminOrControl`), a `ToolScope` (`WorkspaceScoped`, `ProjectScoped`, or `InstanceScoped`), a fail-closed `ToolExposure` (`HostedAndExternal`, `ExternalOnly`, or `InternalRpcOnly`), a `namespace`, `tags`, a `ToolRequestAdapter`, an input `ParamSchema`, and an optional `output_schema`.

#### Scenario: Every server command appears in the registry with complete metadata
- **WHEN** a test compares the server command list with the canonical tool registry
- **THEN** both lists have exact 1:1 order and name parity across every command, and every entry defines effect, scope, exposure, and namespace

#### Scenario: Sensitive administrative, workflow, comment, and agent-control commands fail closed
- **WHEN** a caller inspects exposure in the tool registry
- **THEN** `stop_app`, `save_config_file`, `apply_agent_proposal`, `start_agent_session`, `reset_workspace`, `delete_workspace`, `purge_product_trash`, and `submit_review_response` have exposure `InternalRpcOnly`, and `save_workspace_workflow`, `add_comment`, `set_thread_state`, `attach_resource`, `convert_notes_log`, `list_workspace_work`, and `list_workspace_reviews` have exposure `ExternalOnly`

#### Scenario: Personal work command fails closed from hosted agents
- **WHEN** a caller inspects exposure in the tool registry for `list_workspace_work`
- **THEN** `list_workspace_work` has effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `work`

## ADDED Requirements

### Requirement: Review routing and response tool exposure
The tool registry SHALL register `list_workspace_reviews` with effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `reviews`, and SHALL register `submit_review_response` with effect `WorkspaceMutation`, scope `WorkspaceScoped`, exposure `InternalRpcOnly`, and namespace `reviews` so review submissions cannot be invoked over `/api/tools/*`, `mission-control tool`, or `mission-control mcp`.

#### Scenario: Review commands enforce fail-closed tool-surface exposure
- **WHEN** a caller inspects `list_workspace_reviews` and `submit_review_response` in the canonical tool registry
- **THEN** `list_workspace_reviews` is `ReadOnly` / `WorkspaceScoped` / `ExternalOnly` and `submit_review_response` is `WorkspaceMutation` / `WorkspaceScoped` / `InternalRpcOnly`
