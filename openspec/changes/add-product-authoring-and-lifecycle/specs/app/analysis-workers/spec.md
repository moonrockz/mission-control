# Spec Delta

## MODIFIED Requirements

### Requirement: Hub and worker analysis boundary
The server SHALL dispatch all ten workspace-scaling analysis RPCs (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `read_scorecard`, `read_resource_view`, `read_rule_plan`, `list_workspace_knowledge`, `list_products`, `preview_product_draft`, and `list_workspace_problems`) through `AnalysisExecutor` instead of hub handlers. An executable check under `checks/` SHALL fail if a hub handler calls analysis helpers directly.

#### Scenario: Heavy board load does not stall light hub commands
- **WHEN** a client sends concurrent `list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `list_workspace_knowledge`, and `list_products` calls for a large workspace while another task sends `app_info` and `list_workspace_sources` every 100 milliseconds
- **THEN** the SignalR connection stays open with zero disconnects and every `app_info` and `list_workspace_sources` call completes within the hub responsiveness bound

#### Scenario: Worker and in-process executor agree on list_products
- **WHEN** a workspace has local and mounted product bundles and a client invokes `list_products`
- **THEN** the pooled worker executor and the in-process executor return identical `WorkspaceProducts` replies

#### Scenario: Worker and in-process executor agree on list_workspace_problems
- **WHEN** a workspace has a rule finding, a rule plan problem and a Prose Term Audit finding, and a client invokes `list_workspace_problems`
- **THEN** the pooled worker executor and the in-process executor return identical replies

#### Scenario: Worker and in-process executor agree on preview_product_draft
- **WHEN** a workspace has local product bundles and a client invokes `preview_product_draft` for an edit draft
- **THEN** the pooled worker executor (at `Interactive` priority) and the in-process executor return identical `ProductDraftPreview` replies without modifying disk

### Requirement: Hub write then worker refresh
WHEN a hub mutation modifies workspace files (`add_dictionary_concept`, `save_workspace_workflow`, `apply_agent_proposal`, `reset_workspace`, `save_product_resource`, `archive_product_resource`, `restore_product_resource`, `bin_product_resource`, or `purge_product_trash`), the hub SHALL write or mutate under its lock, SHALL increment the workspace mutation generation, and SHALL pass the updated generation and `force_rehash` flag to the worker on follow-up analysis calls.

#### Scenario: Workflow save refreshes through the worker
- **WHEN** a client invokes `save_workspace_workflow` with updated gate settings
- **THEN** the hub writes `.mission-control/workflow.toml` under its lock, bumps the workspace generation, and returns the refreshed `WorkspaceSdlc` evaluated by the worker with the new settings

#### Scenario: Product save refreshes through the worker
- **WHEN** a client invokes `save_product_resource` to update a product version
- **THEN** the hub writes the file under its lock, bumps the workspace generation, and returns the refreshed `ProductsReport` evaluated by the worker with the new version and fingerprint
