# Spec Delta

## MODIFIED Requirements

### Requirement: Complete command registration with three-axis classification
The tool registry SHALL declare one `ToolSpec` for every command in the server command list in the same order, assigning each command a `ToolEffect` (`ReadOnly`, `WorkspaceMutation`, `DestructiveMutation`, or `AdminOrControl`), a `ToolScope` (`WorkspaceScoped`, `ProjectScoped`, or `InstanceScoped`), a fail-closed `ToolExposure` (`HostedAndExternal`, `ExternalOnly`, or `InternalRpcOnly`), a `namespace`, `tags`, a `ToolRequestAdapter`, an input `ParamSchema`, and an optional `output_schema`.

#### Scenario: Every server command appears in the registry with complete metadata
- **WHEN** a test compares the server command list with the canonical tool registry
- **THEN** both lists have the exact same 56 command names in the same order, and every entry defines effect, scope, exposure, and namespace

#### Scenario: Sensitive administrative, workflow, comment, and agent-control commands fail closed
- **WHEN** a caller inspects exposure in the tool registry
- **THEN** `stop_app`, `save_config_file`, `apply_agent_proposal`, `start_agent_session`, `reset_workspace`, `delete_workspace`, and `purge_product_trash` have exposure `InternalRpcOnly`, and `save_workspace_workflow`, `add_comment`, `set_thread_state`, `attach_resource`, `convert_notes_log`, and `list_workspace_work` have exposure `ExternalOnly`

#### Scenario: Personal work command fails closed from hosted agents
- **WHEN** a caller inspects exposure in the tool registry for `list_workspace_work`
- **THEN** `list_workspace_work` has effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `work`
