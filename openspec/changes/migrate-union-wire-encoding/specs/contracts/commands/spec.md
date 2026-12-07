# Spec Delta

## ADDED Requirements

### Requirement: Discriminated union JSON wire encoding
WHEN the contracts encode a discriminated union to JSON, the contracts SHALL encode a payload variant as a single-key object using the exact MoonBit constructor name, and SHALL encode a payloadless variant as a string with that exact constructor name. The contracts SHALL NOT add a `kind`, `type`, or `state` discriminator field unless an external format requires it and its doc comment names that format.

#### Scenario: Payload variant uses wrapper object with constructor name
- **WHEN** the contracts encode `Position::OnLine(line="main", revision=rev)` as JSON
- **THEN** the JSON is `{"OnLine":{"line":"main","revision":"<rev>"}}` with no `kind` field

#### Scenario: Payloadless variant uses constructor name string
- **WHEN** the contracts encode `Position::Unversioned`, `WireIntentStatus::Archived`, and `Surface::Desktop` as JSON
- **THEN** the JSON values are `"Unversioned"`, `"Archived"`, and `"Desktop"`

#### Scenario: Single positional payload variant wraps the payload value
- **WHEN** the contracts encode `ProjectWorkspaces::Populated(set)` or `BundleLocation::Subpath(path)` as JSON
- **THEN** the JSON values are `{"Populated":<set>}` and `{"Subpath":"<path>"}`

#### Scenario: Ordinary data field named kind stays unchanged
- **WHEN** the contracts encode a `WireDictionaryConcept` or `BundleSource` struct with a `kind` field
- **THEN** the struct keeps its `"kind"` property and encodes the field's enum value in wrapper form

#### Scenario: Contract error union uses wrapper form
- **WHEN** the contracts encode `UnixMillisError::BelowZero(-1L)` or `WorkspaceSetError::NoWorkspace` as JSON
- **THEN** the JSON values are `{"BelowZero":"-1"}` and `"NoWorkspace"`

### Requirement: Legacy union wire encoding refused
WHEN a contract JSON decoder receives a discriminated union encoded with a legacy discriminator field (`kind`, `state`, or `limit_kind`), a legacy lower-case or snake-case tag name, or a derived array tag (`["Ctor", ...]`), the contracts SHALL refuse the value with a JSON decode error.

#### Scenario: Legacy kind-tagged object refused on decode
- **WHEN** a caller decodes `{"kind":"on_line","line":"main","revision":"<rev>"}` as `Position`
- **THEN** decoding fails with a JSON decode error

#### Scenario: Legacy state-tagged object refused on decode
- **WHEN** a caller decodes `{"state":"silent"}` as `InstanceRuntimeState`
- **THEN** decoding fails with a JSON decode error

#### Scenario: Legacy lower-case unit enum string refused on decode
- **WHEN** a caller decodes `"desktop"` as `Surface` or `"present"` as `FolderState`
- **THEN** decoding fails with a JSON decode error

#### Scenario: Legacy derived array error refused on decode
- **WHEN** a caller decodes `["BelowZero","-1"]` as `UnixMillisError`
- **THEN** decoding fails with a JSON decode error
