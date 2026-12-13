# Spec Delta

## ADDED Requirements

### Requirement: Session provenance and reasoning-free review evidence
The agent core SHALL record structured `SessionProvenance` (session, provider, optional `ModelDescriptor`, `ContextPreparation`, supervisor, authored revisions, and restricted evidence references) via additive `ProvenanceRecorded` (`agent.provenance.recorded`). The agent core SHALL require an explicit non-empty proof reference for `FreshContext` and SHALL exclude every `ReasoningChunkRecorded` chunk from `AgentReviewEvidence`.

#### Scenario: Fresh context proof is captured without leaking private reasoning
- **WHEN** a session records `ProvenanceRecorded` with `FreshContext(proof_ref="isolation-proof-1")` alongside `ReasoningChunkRecorded("private chain of thought")` and completes its turn
- **THEN** `review_evidence_packet()` returns `AgentReviewEvidence` preserving session, provider, model, fresh-context proof, supervisor, and restricted references while its fields and serialized JSON contain zero text from `ReasoningChunkRecorded`

#### Scenario: Inherited and unknown context provenance stay distinct from fresh context
- **WHEN** one session records `InheritedContext(parent_session=Some(parent))` and another records `UnknownContext` (or no provenance event)
- **THEN** neither session projects `FreshContext`, and existing sessions without `ProvenanceRecorded` replay cleanly with `UnknownContext`
