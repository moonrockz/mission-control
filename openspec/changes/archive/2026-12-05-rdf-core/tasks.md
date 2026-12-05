# Tasks: rdf-core

## 1. Module, Terms, and Dataset

- [x] 1.1 Add `pkgs/rdf` (`moonrockz/rdf`) to `moon.work`, `tests/moon.mod`, and `docs/guides/product-layout.md`
- [x] 1.2 Implement validated RDF 1.1 terms (`Iri`, `BlankNodeId`, `LangTag`, `Literal`, `Subject`, `ObjectTerm`, `GraphName`, `Triple`, `Quad`), built-in vocabulary IRIs, and immutable `Dataset`

## 2. Codecs & SKOS/SHACL Projection

- [x] 2.1 Implement Turtle 1.1 serializer and parser (`serialize_turtle`, `parse_turtle`) with typed `TurtleParseError`
- [x] 2.2 Implement JSON-LD 1.1 serializer and parser (`serialize_jsonld`, `parse_jsonld`) with typed `JsonLdParseError`
- [x] 2.3 Implement SKOS/SHACL extraction and inverse quad projection (`SkosConcept`, `ShaclConstraint`, `extract_skos_concepts`, `concept_to_quads`)

## 3. Property-Based Laws & Verification

- [x] 3.1 Add 4-target property-based laws under `tests/rdf-laws/` (IRI validation, Dataset commutativity/idempotency, Turtle round-trip, JSON-LD round-trip, SKOS round-trip)
- [x] 3.2 Verify 4-target tests (`wasm`, `wasm-gc`, `js`, `native`), `mise run lint`, and `mise run validate`
