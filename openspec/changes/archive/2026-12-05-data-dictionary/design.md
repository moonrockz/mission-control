# Design: Live RDF Data Dictionary & Prose Term Audit (`data-dictionary`)

## Architecture

```mermaid
flowchart LR
  LOCAL[".mission-control/dictionary/*.ttl,*.jsonld\n(ReadWrite local graph)"] --> LOAD["inspect_workspace_dictionary"]
  MOUNT["Mounted role=dictionary sources\n(ReadOnly org graphs)"] --> LOAD
  LOAD --> RDF["moonrockz/rdf\nparse_turtle / parse_jsonld\nextract_skos_concepts"]
  RDF --> AUDIT["audit_intent_prose\n(against live WorkspaceIntent)"]
  AUDIT --> RPC["list_workspace_dictionary\nadd_dictionary_concept"]
  RPC --> WEB["apps/web Knowledge -> Data Dictionary"]
```

## Key Design Decisions

1. **Named Graph Access Boundaries**:
   - Local `.mission-control/dictionary/` loads into the writable local named graph (`urn:mc:dict:local`, `SourceAccess::ReadWrite`).
   - Mounted dictionary sources (resolved via `compose_workspace_sources` with `role == Dictionary` and `status == Available`) load into named graphs `urn:mc:dict:mount:<name>` preserving their configured access mode (always `ReadOnly` for project/local mounts).
   - `add_dictionary_concept` writes ONLY to `<workspace_root>/.mission-control/dictionary/local.ttl` after verifying symlink containment, never mutating any mounted graph.

2. **Pure RDF Round-Trip Persistence**:
   - `merge_local_concept_turtle(existing_ttl, pref_label, definition, alt_labels)` parses `existing_ttl` (if non-empty) into `@rdf.Dataset`, constructs a new `@rdf.SkosConcept` with deterministic IRI `https://mission-control.local/dict/<slug>` in the local named graph, merges its quads into the dataset, and serializes canonical Turtle via `@rdf.serialize_turtle`.
   - Each concept DTO carries its own canonical Turtle and JSON-LD snippets rendered by `@rdf.serialize_turtle` and `@rdf.serialize_jsonld`.

3. **Prose Term Audit**:
   - `audit_intent_prose(concepts, intent)` inspects each live `WireIntentItem`'s reading packet source lines:
     - Flags occurrences of deprecated concepts (or their `alt_labels`) as `deprecated_synonym` findings pointing to the preferred term.
     - Flags occurrences of active concepts' `alt_labels` as `synonym_normalization` findings suggesting the canonical `pref_label`.
   - All matching is deterministic, case-insensitive, and pure across all 4 MoonBit targets.
