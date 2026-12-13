## ADDED Requirements

### Requirement: Session provenance summary contract
The contracts SHALL allow `AgentSessionSummaryDto` to carry an optional `provenance` summary (`model_id`, strict constructor-wrapper `AgentContextPreparationDto`, and optional `supervisor`) with zero private reasoning or restricted evidence fields, and SHALL allow live `AgentSessionEventPayload::ProvenanceRecorded` updates while keeping CLI JSONL `v: "0.1.0"` output unchanged.

#### Scenario: Round trip and strict decoding across all targets
- **WHEN** `AgentSessionSummaryDto`, `AgentSessionDetailDto`, and `ProvenanceRecorded` with `FreshContext`, `InheritedContext(parent_session=Some(_))`, `InheritedContext(parent_session=None)`, and `UnknownContext` encode and decode on native, JS, wasm, and wasm-gc
- **THEN** every decoded value equals its original value using constructor-wrapper or bare string encoding with no `"kind"` or `"type"` discriminator field
- **AND** ambiguous multi-key objects, unknown variants, and blank `proof_ref` strings fail to decode

#### Scenario: Older payloads omit provenance and CLI JSONL stays stable
- **WHEN** a decoder receives an `AgentSessionSummaryDto` JSON payload that omits `"provenance"` or sets it to `null`
- **THEN** decoding succeeds with `provenance: None`
- **AND** `AgentSessionSummaryDto::cli_json` omits `provenance` and `target_label`

#### Scenario: Reasoning text and restricted references excluded
- **WHEN** `AgentSessionProvenanceDto` encodes to JSON
- **THEN** the object contains only `model_id`, `context_preparation`, and optional `supervisor` and never contains private reasoning text or `restricted_evidence_refs`

### Requirement: Form assist target label summary
The contracts SHALL allow `AgentSessionSummaryDto.target_label` to carry a bounded short structural label for `AssistForm` sessions derived solely from create mode and resource kind or from a verified stored edit identity, without including unsaved draft values, placement inputs, or prompt text.

#### Scenario: Legacy form session without label
- **WHEN** a client reads a completed `AssistForm` session started before target labels were recorded
- **THEN** `target_label` decodes as `None` and the client falls back to the action name and session identifier
