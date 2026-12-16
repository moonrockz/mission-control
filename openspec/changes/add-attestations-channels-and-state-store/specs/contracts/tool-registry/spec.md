# Spec Delta

## ADDED Requirements

### Requirement: Attestation, release, and feature flag tool exposure
The tool registry SHALL register read-only query commands (`attest_list`, `attest_show`, `attest_verify`, `release_status`, `release_channels`, `flag_list`, `flag_show`, `flag_evaluate`, `state_store_status`) with effect `ReadOnly` and exposure `ExternalOnly`, and SHALL register mutating or signing commands (`attest_record`, `attest_revoke`, `attest_publish`, `release_promote`, `flag_set`, `flag_enable`, `flag_disable`, `flag_publish`) with effect `AdminOrControl` and exposure `InternalRpcOnly`.

#### Scenario: Signing, promotion, and flag mutation commands fail closed on agent tool surfaces
- **WHEN** a caller inspects `attest_record`, `attest_revoke`, `attest_publish`, `release_promote`, `flag_set`, `flag_enable`, `flag_disable`, and `flag_publish` in the canonical tool registry
- **THEN** each command has exposure `InternalRpcOnly` so it cannot be invoked over `/api/tools/*`, `mission-control tool`, or `mission-control mcp`

#### Scenario: Read-only attestation, release, and flag queries use ExternalOnly exposure
- **WHEN** a caller inspects `attest_list`, `attest_verify`, `release_status`, `flag_evaluate`, and `state_store_status` in the canonical tool registry
- **THEN** each command has effect `ReadOnly` and exposure `ExternalOnly`
