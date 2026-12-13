# Spec Delta

## ADDED Requirements

### Requirement: Review routing and response tool exposure
The tool registry SHALL register `list_workspace_reviews` with effect `ReadOnly`, scope `WorkspaceScoped`, exposure `ExternalOnly`, and namespace `reviews`, and SHALL register `submit_review_response` with effect `WorkspaceMutation`, scope `WorkspaceScoped`, exposure `InternalRpcOnly`, and namespace `reviews` so hosted or external callers cannot forge human approvals.

#### Scenario: Review commands enforce fail-closed exposure
- **WHEN** a caller inspects `list_workspace_reviews` and `submit_review_response` in the canonical tool registry
- **THEN** `list_workspace_reviews` is `ReadOnly` / `WorkspaceScoped` / `ExternalOnly` and `submit_review_response` is `WorkspaceMutation` / `WorkspaceScoped` / `InternalRpcOnly`
