# Spec Delta

## MODIFIED Requirements

### Requirement: Hub and worker analysis boundary
The server SHALL dispatch all nine workspace-scaling analysis RPCs (`list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `read_scorecard`, `read_resource_view`, `read_rule_plan`, `list_workspace_knowledge`, `list_products`, and `list_workspace_problems`) through the `AnalysisExecutor` boundary rather than calling analysis helpers directly in hub handlers. An executable check under `checks/` SHALL fail if a hub handler calls analysis helpers directly.

#### Scenario: Heavy board load does not stall light hub commands
- **WHEN** a client sends concurrent `list_workspace_intent`, `list_workspace_dictionary`, `evaluate_workspace_sdlc`, `list_workspace_knowledge`, and `list_products` calls for a large workspace while another task sends `app_info` and `list_workspace_sources` every 100 milliseconds
- **THEN** the SignalR connection stays open with zero disconnects and every `app_info` and `list_workspace_sources` call completes within the hub responsiveness bound

#### Scenario: Worker and in-process executor agree on list_products
- **WHEN** a workspace has local and mounted product bundles and a client invokes `list_products`
- **THEN** the pooled worker executor and the in-process executor return identical `WorkspaceProducts` replies

#### Scenario: Worker and in-process executor agree on list_workspace_problems
- **WHEN** a workspace has a rule finding, a rule plan problem and a Prose Term Audit finding, and a client invokes `list_workspace_problems`
- **THEN** the pooled worker executor and the in-process executor return identical replies
