# Spec Delta

## MODIFIED Requirements

### Requirement: Stable resource identifiers
The resource module SHALL represent each resource identifier as a URN in the form `urn:mc:res:<ulid>`, where `<ulid>` is a 26-character lower-case ULID whose first character is `0` to `7` (at most `7zzzzzzzzzzzzzzzzzzzzzzzzz`), created once and never derived from a file path. The identifier parser SHALL refuse any text that breaks this form or exceeds `7zzzzzzzzzzzzzzzzzzzzzzzzz`.

#### Scenario: Valid resource identifiers accepted
- **WHEN** a caller parses `urn:mc:res:01jf2k00000000000000000001` and `urn:mc:res:7zzzzzzzzzzzzzzzzzzzzzzzzz`
- **THEN** parsing succeeds and returns those `ResourceId` values

#### Scenario: Path-derived, upper-case, or oversized resource identifier rejected
- **WHEN** a caller parses `urn:mc:res:openspec/changes/add-thing/proposal.md`, `urn:mc:res:01JF2K00000000000000000001`, or `urn:mc:res:80000000000000000000000000`
- **THEN** parsing fails with a typed identifier error for each value

#### Scenario: Document moves without changing its identifier
- **WHEN** `openspec/changes/add-thing/proposal.md` has identifier `urn:mc:res:01jf2k00000000000000000001` and moves to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the resource keeps `urn:mc:res:01jf2k00000000000000000001` and comments about that identifier do not change

### Requirement: BindingLog trait and in-memory implementation
The `moonrockz/resource/store` package SHALL define a `BindingLog` trait with read and append operations and SHALL provide an in-memory `BindingLog` implementation separate from the comment store registry.

#### Scenario: In-memory BindingLog supports append and read without I/O
- **WHEN** a test appends a `ResourceBound` record to an in-memory `BindingLog` and then reads it
- **THEN** the read returns that `ResourceBound` record with no problems

### Requirement: Path-first resolution for present bound files
The binding resolver SHALL accept a relocator file only when it exists, is at most 2 MiB, and is not excluded, also when `L` is present with a different fingerprint. WHEN `L` is present, the binding resolver SHALL bind `L` if its fingerprint is `F`, SHALL bind `L` with a new fingerprint pending if it differs with no eligible relocator file, and SHALL detach with `L` and eligible relocator files otherwise.

#### Scenario: Unchanged file stays bound at its last path
- **WHEN** `openspec/changes/add-thing/proposal.md` is present and has fingerprint `fnv1a64:9f3c0a17b2d44e01`
- **THEN** the resource resolves as bound at `openspec/changes/add-thing/proposal.md` with no repair pending

#### Scenario: Copy of a document does not take notes when the original is edited
- **WHEN** `openspec/changes/add-thing/proposal.md` is copied to `openspec/changes/add-other/proposal.md` with fingerprint `fnv1a64:9f3c0a17b2d44e01`, the original at `openspec/changes/add-thing/proposal.md` is edited so its fingerprint changes, and no relocator matches
- **THEN** the resource stays bound at `openspec/changes/add-thing/proposal.md` with a new fingerprint pending

#### Scenario: New change takes the old path after an archive
- **WHEN** `openspec/changes/add-thing/proposal.md` is present with a new fingerprint and the OpenSpec relocator finds `openspec/changes/archive/2026-12-06-add-thing/proposal.md`, which exists, is at most 2 MiB, and is not excluded
- **THEN** the resource resolves as detached with `openspec/changes/add-thing/proposal.md` and `openspec/changes/archive/2026-12-06-add-thing/proposal.md` as candidates

#### Scenario: Excluded archive path does not detach an in-place edit
- **WHEN** `openspec/changes/add-thing/proposal.md` has `openspec/changes/archive/2026-12-06-add-thing/proposal.md` in its excluded paths, is edited in place, and no other relocator file exists
- **THEN** the resource stays bound at `openspec/changes/add-thing/proposal.md` with a new fingerprint pending

#### Scenario: Oversized relocator file is not a candidate when bound file changes
- **WHEN** `openspec/changes/add-thing/proposal.md` is present with a new fingerprint and the only file the OpenSpec relocator finds at `openspec/changes/archive/2026-12-06-add-thing/proposal.md` is larger than 2 MiB
- **THEN** the oversized archive file is ignored as a candidate and the resource stays bound at `openspec/changes/add-thing/proposal.md` with a new fingerprint pending

#### Scenario: Missing relocator file is not a candidate when bound file changes
- **WHEN** `openspec/changes/add-thing/proposal.md` is present with a new fingerprint and the only path the OpenSpec relocator gives (`openspec/changes/archive/2026-12-06-add-thing/proposal.md`) does not exist
- **THEN** the missing archive file is not a candidate and the resource stays bound at `openspec/changes/add-thing/proposal.md` with a new fingerprint pending

### Requirement: Multiple resources bound to one file
WHEN more than one resource resolves to the same workspace file, the binding resolver SHALL associate all of those resources with that file so all their comments appear on the document, and SHALL select the resource with the smallest identifier for any new comment on that file.

#### Scenario: Two branches bind different identifiers to one proposal
- **WHEN** branch A binds `urn:mc:res:01jf2k00000000000000000001` and branch B binds `urn:mc:res:01jf2m00000000000000000009` to `openspec/changes/add-thing/proposal.md`
- **THEN** comments from both resources appear on `openspec/changes/add-thing/proposal.md` and the next new comment targets `urn:mc:res:01jf2k00000000000000000001`

