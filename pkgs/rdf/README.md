# `moonrockz/rdf`

Pure, zero-I/O, four-target (`wasm`, `wasm-gc`, `js`, `native`) RDF 1.1 dataset, SKOS/SHACL domain projection, and Turtle / JSON-LD codecs for Mission Control.

## Formats

`parse_rdf` reads a document in one of the formats of `RdfFormat`. `RdfFormat::of_extension` and `RdfFormat::of_path` select the format from a file extension. The letter case of the extension does not matter. An unknown extension gives `None`.

| Format | Extension | Status |
| --- | --- | --- |
| Turtle | `.ttl` | Supported |
| TriG | `.trig` | Supported |
| N-Triples | `.nt` | Supported |
| N-Quads | `.nq` | Supported |
| JSON-LD | `.jsonld` | Supported (JSON-LD 1.1, see below) |
| RDF/XML | `.rdf`, `.owl` | Supported (RDF 1.1 XML Syntax, see below) |

The JSON-LD reader applies the JSON-LD 1.1 Processing Algorithms and API: context processing, expansion, node map generation and the deserialization to RDF. The processing mode is `json-ld-1.1`. The reader does not use `rdfDirection`, so `@direction` gives no special literals. The reader does not make generalized RDF, so it drops triples with a blank node predicate. `parse_jsonld_full` is the same reader with all of its inputs. Its optional `expand_context` is the text of the `expandContext` option of the API: the reader applies it as the first local context, before the context of the document. `parse_rdf` takes the same `expand_context`.

The RDF/XML reader uses the XML parser `Milky2018/xml`. Before the XML parser reads a document, the reader expands each reference to a simple internal entity. A simple internal entity has a declaration in the internal DTD subset and a replacement text with no markup, no references, no quotes and no line ends. OWL tools declare one such entity for each namespace (for example `<!ENTITY owl "http://www.w3.org/2002/07/owl#">`) and use it in each IRI. The XML parser has a budget of 262,144 characters for all entity expansions in one document, and a large ontology file uses more than this budget. The expansion of the reader can add at most 16,777,216 UTF-16 code units to a document. If it must add more, the XML parser reads the document without changes, and the budget of the XML parser applies. The reader expands references only in content and in attribute values. References in element names, attribute names, comments, CDATA sections and processing instructions do not change, so the XML parser refuses a reference in a name.

## Use

```mbt nocheck
let dataset = @rdf.parse_rdf(
  text,
  Turtle,
  graph=@rdf.GraphName::DefaultGraph,
  base=@rdf.Iri("https://example.org/terms.ttl"),
) catch {
  e => fail("line \{e.line()}: \{e.message()}")
}
```

- `graph` is the target graph. Triples that the document does not put into a named graph go into this graph.
- `base` is the base IRI for relative references. A document can set its own base. If a relative reference has no base, the reader raises a parse error. For JSON-LD this error is `JsonLdParseError::NoBase(line~, reference~)`. After `"@base": null` in a JSON-LD document, the reader does not raise this error: as JSON-LD 1.1 specifies, it drops a triple that has an IRI that is not absolute.
- `contexts` is a `ContextDocuments` value: pairs of an absolute URL and the JSON text of the document at that URL. The JSON-LD reader gets each remote context (`"@context": "<url>"` and `@import`) from this map, after it resolves the URL against the base. The readers never do I/O. If the map does not have a URL, the reader raises `JsonLdParseError::RemoteContext(url~)`. The default map is empty, so each remote context gives this error.
- A JSON-LD error that is not a remote context error has a line: `InvalidJson` for text that is not JSON, `NoBase` for a relative reference with no base, and `Processing` with the error code of the JSON-LD 1.1 API (for example `invalid @id value`) for an error of the algorithms. An error in a context that `@import` gives has the line of the `@import` entry.
- A parse error is an `RdfParseError`. Its `line()` is the line number of the error, counted from 1.
- The Turtle family readers accept RDF 1.1 syntax only. They refuse RDF 1.2 syntax.
- A UTF-8 byte order mark (U+FEFF) at the start of a Turtle-family or JSON-LD document has no effect.
- A TriG, N-Quads or JSON-LD graph name can be a blank node. The dataset keeps it as `GraphName::BlankGraph`.

## Vocabulary terms

`extract_vocabulary_terms(dataset)` projects SKOS, RDFS and OWL terms. It gives one `VocabularyTerm` for each IRI subject in each graph. A blank node subject gives no term. The result is ordered by graph, then by IRI, in character order.

- A subject is a term when it has the type `skos:Concept`, `owl:Class`, `rdfs:Class`, `rdf:Property`, `owl:ObjectProperty`, `owl:DatatypeProperty` or `owl:AnnotationProperty`, or when it has a `skos:prefLabel`.
- The `kind` is `Concept`, `Class` or `Property`. When a subject has types of more than one kind, `Concept` wins over `Class`, and `Class` wins over `Property`. A subject with only a `skos:prefLabel` is a `Concept`.
- The label comes from `skos:prefLabel`, then `rdfs:label`, then the local name of the IRI. The local name is the part after the last `#`, or else after the last `/`.
- The definition comes from `skos:definition`, then `rdfs:comment`.
- When a field has values in more than one language, the projection takes the `en` value, then the value with no language tag, then the first value in dataset order.
- `broader` has the IRI objects of `skos:broader`, `rdfs:subClassOf` and `rdfs:subPropertyOf`, in first-seen order. It has no duplicates and no blank node objects.
- `narrower`, `related`, `alt_labels`, `hidden_labels`, `deprecated` and `constraints` follow `SkosConcept`.
- `to_quads` gives the quads of the source dataset that have the term as subject, in its graph, with their original predicates.

`extract_skos_concepts` and `SkosConcept` do not change.

## Specifications and conformance

Each reader follows the W3C Recommendation of its format:

| Format | Specification |
| --- | --- |
| Data model, literals, datasets | RDF 1.1 Concepts and Abstract Syntax |
| N-Triples | RDF 1.1 N-Triples |
| N-Quads | RDF 1.1 N-Quads |
| Turtle | RDF 1.1 Turtle |
| TriG | RDF 1.1 TriG |
| IRIs and relative references | RFC 3987, RFC 3986 section 5 |
| JSON-LD | JSON-LD 1.1, JSON-LD 1.1 Processing Algorithms and API |
| JSON literals (`rdf:JSON`) | RFC 8785 JSON Canonicalization Scheme |
| Language tags | BCP 47 |

The package `tests/rdf-conformance` runs this implementation against test files that are copied from the W3C `rdf-tests` repository, at commit `5d724d7c47aa213e62d396e914093b80c734fb34` (folders `rdf/rdf11/rdf-n-triples`, `rdf-n-quads`, `rdf-turtle` and `rdf-trig`). The file `tests/rdf-conformance/w3c/LOCK.toml` records the commit and the license. The results of the last run:

| Test files | Passed | Failed | Excluded |
| --- | --- | --- | --- |
| `rdf-n-triples` | 70 | 0 | 0 |
| `rdf-n-quads` | 87 | 0 | 0 |
| `rdf-turtle` | 313 | 0 | 0 |
| `rdf-trig` | 357 | 0 | 0 |

These are results of this implementation against those copied files. They are not a claim of conformance that the W3C has checked. The W3C does not certify this implementation. The tests of the RDF/XML and JSON-LD readers are not part of these results.

## Tests

- `tests/rdf-laws` has the property laws. Two of them check the Turtle family readers: the output of `serialize_turtle` gives an isomorphic dataset when it is read as Turtle or as TriG, and N-Triples lines give the same dataset in all four formats.
- `tests/rdf-acceptance` has the Gherkin scenarios for format selection and for the Turtle family readers.
- `tests/rdf-conformance` has the conformance suites.
