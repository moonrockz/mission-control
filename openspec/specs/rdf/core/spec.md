# rdf/core Specification

## Purpose

Provide a pure four-target MoonBit RDF 1.1 dataset model, SKOS/SHACL concept projections, and lossless Turtle and JSON-LD serialization and parsing.

## Requirements

### Requirement: Validated RDF 1.1 terms and immutable dataset
The RDF library SHALL validate `Iri`, `BlankNodeId`, and `LangTag` through smart constructors with typed errors, and SHALL store `Quad` values in an immutable, deduplicated, deterministically ordered `Dataset` whose `merge` operation is commutative and idempotent.

#### Scenario: Invalid IRI rejected with typed rule
- **WHEN** a caller parses `"not an iri"` or `"https://example.org/a b"` as an `Iri`
- **THEN** parsing raises `IriError` naming the invalid input and broken rule

#### Scenario: Dataset merge deduplicates quads regardless of order
- **WHEN** a caller merges datasets `A` and `B` containing overlapping quads
- **THEN** `merge(A, B)` equals `merge(B, A)` and contains each unique quad once

### Requirement: Turtle parsing and serialization round-trip
WHEN a caller serializes RDF triples with `serialize_turtle` and parses the output with `parse_turtle`, the RDF library SHALL produce an equal `Dataset` for the target graph. IF Turtle input has invalid syntax or an undeclared prefix, THEN the RDF library SHALL raise `TurtleParseError` with the 1-based line number.

#### Scenario: Turtle round-trip preserves SKOS triples
- **WHEN** a caller serializes SKOS triples containing IRIs, language-tagged literals, typed booleans, and escaped quotes to Turtle and parses them back
- **THEN** the parsed dataset equals the original triples

#### Scenario: Undeclared Turtle prefix fails with line number
- **WHEN** a caller parses `unknown:Foo a skos:Concept .` without declaring `unknown:`
- **THEN** `parse_turtle` raises `TurtleParseError` naming the undeclared prefix and line `1`

### Requirement: JSON-LD parsing and serialization round-trip
WHEN a caller serializes RDF triples with `serialize_jsonld` and parses the output with `parse_jsonld`, the RDF library SHALL produce an equal `Dataset`. IF JSON-LD input is malformed JSON or lacks valid node structure, THEN the RDF library SHALL raise `JsonLdParseError`.

#### Scenario: JSON-LD round-trip preserves concept graph
- **WHEN** a caller serializes a SKOS concept graph to JSON-LD and parses it back
- **THEN** the parsed dataset equals the original triples

### Requirement: SKOS concept and SHACL constraint projection
WHEN a caller runs `extract_skos_concepts` on a dataset containing named and default graphs, the RDF library SHALL project each SKOS concept with its graph name, preferred label, definition, alternative and hidden labels, deprecation flag, semantic relations (`broader`, `narrower`, `related`), and SHACL constraints. WHEN a caller converts a `SkosConcept` back with `concept_to_quads`, the RDF library SHALL preserve all concept fields on re-extraction.

#### Scenario: Named graph SKOS concept round-trips through quads
- **WHEN** a caller converts a deprecated `SkosConcept` with alt labels, broader link, and SHACL pattern constraint into quads, serializes to Turtle, parses back, and runs `extract_skos_concepts`
- **THEN** the extracted concept matches the original IRI, labels, deprecation state, links, and constraints
