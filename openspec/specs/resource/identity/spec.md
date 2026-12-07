# resource/identity Specification

## Purpose

Gives each annotated workspace document a stable identifier that does not come from its path, normalizes decoded document text for fingerprints and ranges, records resource locations in an append-only binding log, and resolves bindings after a document moves.

Example: Ana comments on a sentence in `openspec/changes/add-thing/proposal.md`. The resource gets `urn:mc:res:01jf2k00000000000000000001`. A different part of the proposal is edited, and the change is archived to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`. Binding resolution binds the same resource identifier to the archived file without changing any note.

## Requirements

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

### Requirement: Document text normalization and fingerprints
WHEN `moonrockz/resource/text` computes `document_text` from decoded document text, the text package SHALL remove a leading UTF-8 byte order mark when present and SHALL replace each `CRLF` sequence with `LF`. WHEN `moonrockz/resource/text` computes a fingerprint, the text package SHALL format the 64-bit FNV-1a digest of `document_text` as `fnv1a64:<16-char-lower-hex>`.

#### Scenario: Leading byte order mark and CRLF normalize to identical text and fingerprint
- **WHEN** a caller passes `\uFEFF# Proposal\r\n\r\nThe score SHALL be at least 80.\r\n` and `# Proposal\n\nThe score SHALL be at least 80.\n` to `document_text` and then fingerprints both
- **THEN** both calls to `document_text` return `# Proposal\n\nThe score SHALL be at least 80.\n` and both produce the same `fnv1a64:` fingerprint

### Requirement: Append-only resource binding log
The binding log SHALL encode each record as one JSON line with single outer key `ResourceBound`, fields `event`, `v` (`1`), `at`, `by`, `resource`, union `location` (`{"InWorkspace":{"path":"..."}}`), `fingerprint`, and optional `excluded`. The binding log SHALL take a resource's current binding from the `ResourceBound` with the largest `event` identifier.

#### Scenario: Binding record uses union encoding and optional excluded list
- **WHEN** a caller encodes a binding for `urn:mc:res:01jf2k00000000000000000001` at `openspec/changes/add-thing/proposal.md` with fingerprint `fnv1a64:9f3c0a17b2d44e01` and `excluded` `["openspec/changes/archive/2026-12-06-add-thing/proposal.md"]`
- **THEN** the JSON line has single outer key `ResourceBound`, `location` equals `{"InWorkspace":{"path":"openspec/changes/add-thing/proposal.md"}}`, and `excluded` contains `"openspec/changes/archive/2026-12-06-add-thing/proposal.md"`

### Requirement: Excluded path fold
The binding log SHALL compute a resource's excluded paths by folding its binding events in the order of their `event` identifiers, adding each event's `excluded` paths and removing that event's own `location.path`. The binding writer SHALL write unselected candidate paths into `excluded` only for `attach_resource`.

#### Scenario: Excluded paths fold in event order and reattaching clears a prior exclusion
- **WHEN** the binding log contains event `urn:mc:event:01jf2p00000000000000000001` binding `urn:mc:res:01jf2k00000000000000000001` to `openspec/changes/add-thing/proposal.md` with `excluded` `["openspec/changes/archive/2026-12-06-add-thing/proposal.md"]`, followed by event `urn:mc:event:01jf2q00000000000000000001` attaching the resource to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` with `excluded` `["openspec/changes/add-thing/proposal.md"]`
- **THEN** the current binding comes from `urn:mc:event:01jf2q00000000000000000001`, `openspec/changes/archive/2026-12-06-add-thing/proposal.md` is no longer excluded, and `openspec/changes/add-thing/proposal.md` is excluded

### Requirement: BindingLog trait and in-memory implementation
The `moonrockz/resource/store` package SHALL define a `BindingLog` trait with read and append operations and SHALL provide an in-memory `BindingLog` implementation separate from the comment store registry.

#### Scenario: In-memory BindingLog supports append and read without I/O
- **WHEN** a test appends a `ResourceBound` record to an in-memory `BindingLog` and then reads it
- **THEN** the read returns that `ResourceBound` record with no problems

### Requirement: Bound path file states and exact spelling
The binding resolver SHALL model the state of the file at bound path `L` as present with a fingerprint, too large (more than 2 MiB), unreadable, or missing, where a file is present at `L` only when the listing of its folder has the exact same spelling. WHEN the file at `L` is too large or unreadable, the binding resolver SHALL keep the resource bound at `L` with its logged fingerprint unchanged, SHALL NOT ask relocators, and SHALL record a problem.

#### Scenario: Bound file larger than 2 MiB stays bound with a problem and skips relocators
- **WHEN** `openspec/changes/add-thing/proposal.md` is larger than 2 MiB and an archive file exists at `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the resource stays bound at `openspec/changes/add-thing/proposal.md` with its logged fingerprint unchanged, the relocators are not asked, and the result contains a problem

#### Scenario: Bound file that cannot be read is not missing
- **WHEN** the folder listing has `openspec/changes/add-thing/proposal.md`, the server cannot read it, and a copy with fingerprint `fnv1a64:9f3c0a17b2d44e01` exists at `docs/copy.md`
- **THEN** the resource stays bound at `openspec/changes/add-thing/proposal.md` with its logged fingerprint unchanged, the copy is not a candidate, and the result contains a problem

#### Scenario: Case-only rename treats old spelling as missing and finds new spelling
- **WHEN** a resource is bound to `docs/Guide.md` with fingerprint `fnv1a64:9f3c0a17b2d44e01`, the folder listing contains `guide.md` instead of `Guide.md`, and the moved-file search finds `docs/guide.md` with fingerprint `fnv1a64:9f3c0a17b2d44e01`
- **THEN** the file at `docs/Guide.md` is missing on every platform and `resolve_bindings` resolves the resource as bound at `docs/guide.md` with a repair pending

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

### Requirement: Candidate resolution for missing bound files
WHEN a resource's file at `L` is missing, the binding resolver SHALL form candidates as the unique union of fingerprint-`F` search matches and existing relocator files of at most 2 MiB, minus excluded paths. WHEN the search is complete with one candidate, the binding resolver SHALL bind that file with repair pending. WHEN zero or multiple candidates exist or the search is incomplete, the binding resolver SHALL detach with those candidates and SHALL record a problem when the search is incomplete.

#### Scenario: Missing file matched by both search and relocator counts as one candidate
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing, the moved-file search is complete, and both the fingerprint search and the OpenSpec relocator return `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the candidate set contains that path once and the resource resolves as bound at `openspec/changes/archive/2026-12-06-add-thing/proposal.md` with a repair pending

#### Scenario: Missing file with zero or two candidates resolves as detached
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing, no relocator matches, and either zero files or two files match fingerprint `fnv1a64:9f3c0a17b2d44e01`
- **THEN** the resource resolves as detached with those candidates

#### Scenario: Relocator file larger than 2 MiB is excluded from missing-file candidates
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing, the moved-file search finds no match, and the OpenSpec relocator returns `openspec/changes/archive/2026-12-06-add-thing/proposal.md` whose size is larger than 2 MiB
- **THEN** the oversized file is not a candidate and the resource resolves as detached with no candidates

#### Scenario: Incomplete moved-file search forces detached resolution with partial candidates and problem
- **WHEN** `openspec/changes/add-thing/proposal.md` is missing, the moved-file search stops at a limit after finding `docs/copy.md`, and the OpenSpec relocator returns `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the resource resolves as detached with `docs/copy.md` and `openspec/changes/archive/2026-12-06-add-thing/proposal.md` as candidates, does not resolve as an automatic move, and records a problem

### Requirement: Open relocator trait and OpenSpec archive relocator
The resource module SHALL expose an open `Relocator` trait taking a bound path and its last binding time. WHEN the OpenSpec relocator checks `openspec/changes/<name>/<rest>` with `<name>` starting with `YYYY-MM-DD-`, it SHALL return `openspec/changes/archive/<name>/<rest>` with no date check. Otherwise it SHALL match `openspec/changes/archive/<YYYY-MM-DD>-<name>/<rest>` and SHALL ignore folders dated more than one day before the UTC binding day.

#### Scenario: Edited proposal archived on local day matching UTC day
- **WHEN** `openspec/changes/add-thing/proposal.md` was last bound on `2026-12-06T14:03:11.250Z`, edited, and moved to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the OpenSpec relocator returns `openspec/changes/archive/2026-12-06-add-thing/proposal.md`

#### Scenario: Archive folder one day before UTC binding day matches local timezone archive
- **WHEN** `openspec/changes/add-thing/proposal.md` was last bound at `2026-12-07T04:36:00.000Z` and archived on a UTC-6 machine to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the OpenSpec relocator returns `openspec/changes/archive/2026-12-06-add-thing/proposal.md`

#### Scenario: Change name starting with YYYY-MM-DD- matches with no date check
- **WHEN** `openspec/changes/2025-11-01-add-thing/proposal.md` was last bound on `2026-12-06T14:03:11.250Z` and archived to `openspec/changes/archive/2025-11-01-add-thing/proposal.md`
- **THEN** the OpenSpec relocator returns `openspec/changes/archive/2025-11-01-add-thing/proposal.md` without checking the date in the change name against the binding date

#### Scenario: Bare date change name without trailing hyphen gets an archive date prefix
- **WHEN** `openspec/changes/2025-11-01/proposal.md` was last bound on `2026-12-06T14:03:11.250Z` and archived to `openspec/changes/archive/2026-12-06-2025-11-01/proposal.md`
- **THEN** the OpenSpec relocator returns `openspec/changes/archive/2026-12-06-2025-11-01/proposal.md` and does not match an unprefixed `openspec/changes/archive/2025-11-01/proposal.md`

#### Scenario: Archive older than one day before UTC binding day is ignored for non-dated change names
- **WHEN** `openspec/changes/add-thing/proposal.md` was last bound on `2026-12-06T14:03:11.250Z` and `openspec/changes/archive/2025-11-01-add-thing/proposal.md` exists
- **THEN** the OpenSpec relocator ignores `openspec/changes/archive/2025-11-01-add-thing/proposal.md`

### Requirement: Multiple resources bound to one file
WHEN more than one resource resolves to the same workspace file, the binding resolver SHALL associate all of those resources with that file so all their comments appear on the document, and SHALL select the resource with the smallest identifier for any new comment on that file.

#### Scenario: Two branches bind different identifiers to one proposal
- **WHEN** branch A binds `urn:mc:res:01jf2k00000000000000000001` and branch B binds `urn:mc:res:01jf2m00000000000000000009` to `openspec/changes/add-thing/proposal.md`
- **THEN** comments from both resources appear on `openspec/changes/add-thing/proposal.md` and the next new comment targets `urn:mc:res:01jf2k00000000000000000001`

### Requirement: Read-only binding resolution and deferred repair writes
WHEN a caller reads workspace bindings, the binding resolver SHALL compute resolved locations and pending repairs in memory without writing to the binding log. WHEN a caller performs a write command, the writer SHALL append a `ResourceBound` event for each workspace resource whose resolved location or fingerprint differs from the log.

#### Scenario: Reading after an archive writes no binding event
- **WHEN** a caller resolves bindings after `openspec/changes/add-thing/proposal.md` moves to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`
- **THEN** the binding log does not change

#### Scenario: Next write flushes pending repairs and fingerprint updates
- **WHEN** a resource has a pending move repair to `openspec/changes/archive/2026-12-06-add-thing/proposal.md` and a caller runs a write command in that workspace
- **THEN** the writer appends a `ResourceBound` event with the new path and current fingerprint alongside the write
