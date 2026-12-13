# Spec Delta

## ADDED Requirements

### Requirement: Shared review routing and response commands
The shared app commands SHALL declare `list_workspace_reviews` (returning workspace review requests, informed notices, decision history, resolved actor authority, and problems) and `submit_review_response` (accepting workspace reference, request ID, expected revision, idempotency key, response kind, and note, and returning `Accepted`, `Duplicate`, `StaleRevision`, `AuthorityDenied`, or `Unavailable`) with deterministic constructor-wrapper JSON codecs across all four compilation targets.

#### Scenario: Review contract commands round-trip JSON deterministically
- **WHEN** a caller serializes and deserializes `WorkspaceReviewsReport` and every variant of `SubmitReviewResponseReply`
- **THEN** every field, role, status, and history entry round-trips identically across all compilation targets
