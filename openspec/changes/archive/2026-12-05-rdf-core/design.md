# Design: Pure MoonBit RDF/SKOS/SHACL Core

## Overview

`pkgs/rdf` (`moonrockz/rdf`) provides a zero-I/O, four-target (`wasm`, `wasm-gc`, `js`, `native`) RDF 1.1 dataset model, Turtle and JSON-LD codecs, and SKOS/SHACL projections tailored for Mission Control's Data Dictionary.

```text
  Turtle (.ttl) / JSON-LD (.jsonld)
        |                     ^
        v parse               | serialize
              Dataset (Quad[])
          (Default + Named Graphs)
        |                     ^
        v extract             | project
        SkosConcept + ShaclConstraint
```

## Decisions

### 1. Validated RDF 1.1 Terms
- `Iri` requires an absolute scheme (`[A-Za-z][A-Za-z0-9+.-]*:`) and forbids whitespace, control characters, and illegal IRI delimiters (`<`, `>`, `"`, `{`, `}`, `|`, `^`, `` ` ``, `\`).
- `BlankNodeId` requires a non-empty `[A-Za-z0-9_.-]+` label.
- `LangTag` validates BCP-47 primary/subtag format and normalizes to lowercase.
- `Dataset` stores quads as a deduplicated, deterministically sorted `ReadOnlyArray[Quad]` so `Dataset::merge` is commutative, associative, and idempotent.

### 2. Turtle 1.1 & JSON-LD 1.1 Codecs
- `parse_turtle` supports `@prefix`/`PREFIX`, `#` comments, `<iri>`, CURIEs (`prefix:local`), `a` (`rdf:type`), `_:blank`, single and triple-quoted strings with escapes, `@lang`, `^^datatype`, booleans, integers, `;` predicate lists, `,` object lists, and `.` terminators, returning `TurtleParseError` with 1-based line numbers.
- `serialize_turtle` groups triples by subject and predicate using readable `@prefix` declarations and standard string escaping.
- `serialize_jsonld` and `parse_jsonld` emit and parse compact JSON-LD with `@context`, `@graph`, `@id`, `@type`, `@value`, and `@language`, using `moonbitlang/core/json`.

### 3. SKOS & SHACL Projection
- `extract_skos_concepts` groups triples per graph for subjects typed `skos:Concept` (or carrying `skos:prefLabel`), projecting labels, alt/hidden labels, definitions, deprecation (`owl:deprecated`), `broader`/`narrower`/`related` links, and SHACL property constraints (`sh:minLength`, `sh:maxLength`, `sh:pattern`, `sh:datatype`, `sh:message`).
- `concept_to_quads` converts any `SkosConcept` back into RDF quads for deterministic Turtle/JSON-LD export and local graph authoring.
