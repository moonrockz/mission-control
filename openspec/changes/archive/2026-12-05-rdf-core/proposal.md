# Proposal: Pure MoonBit RDF/SKOS/SHACL Core

## Why

Mission Control's Knowledge perspective currently generates hardcoded preview Turtle and JSON-LD strings for SKOS Data Dictionary concepts. To load real mounted organization glossaries and writable local `.mission-control/dictionary/*.ttl` graphs without external JS/C libraries, the workspace needs a pure, four-target MoonBit RDF/SKOS/SHACL dataset and codec module.

## What Changes

- Add a 4-target pure MoonBit library module `pkgs/rdf` (`moonrockz/rdf`) in `moon.work` and `tests/moon.mod`.
- Define validated RDF 1.1 terms (`Iri`, `BlankNodeId`, `LangTag`, `Literal`, `Subject`, `ObjectTerm`, `GraphName`, `Triple`, `Quad`) and immutable set-semantic `Dataset`.
- Implement SKOS and SHACL concept extraction and inverse quad projection (`SkosConcept`, `ShaclConstraint`, `extract_skos_concepts`, `concept_to_quads`).
- Implement pure Turtle 1.1 and JSON-LD 1.1 serializers and parsers with typed errors.
- Add four-target property-based laws under `tests/rdf-laws/`.

## Capabilities

### New Capabilities
- `rdf/core`: Four-target pure RDF 1.1 dataset, SKOS/SHACL projection, and Turtle/JSON-LD codecs.

### Modified Capabilities
- None.

## Impact

- New module `pkgs/rdf` added to `moon.work`, `tests/moon.mod`, and `docs/guides/product-layout.md`.
- Unblocks `data-dictionary` (`moonbase-149.6`) and `scorecards-and-sdlc` (`moonbase-149.7`).
