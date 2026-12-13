# Spec Delta

## ADDED Requirements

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
