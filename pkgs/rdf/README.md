# `moonrockz/rdf`

Pure, zero-I/O, four-target (`wasm`, `wasm-gc`, `js`, `native`) RDF 1.1 dataset, SKOS/SHACL and RDFS/OWL vocabulary projection, readers for Turtle, TriG, N-Triples, N-Quads, JSON-LD 1.1 and RDF/XML, and Turtle and JSON-LD writers for Mission Control.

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

The RDF/XML reader uses the XML parser `Milky2018/xml`. Before the XML parser reads a document, the reader expands each reference to a simple internal entity. A simple internal entity has a declaration in the internal DTD subset and a replacement text with no markup, no references, no quotes and no line ends. OWL tools declare one such entity for each namespace (for example `<!ENTITY owl "http://www.w3.org/2002/07/owl#">`) and use it in each IRI. The XML parser has a budget of 262,144 characters for all entity expansions in one document, and a large ontology file uses more than this budget. The expansion of the reader can add at most 16,777,216 UTF-16 code units to a document. If it must add more, the XML parser reads the document without changes, and the budget of the XML parser applies. The reader expands references only in content and in attribute values. References in element names, attribute names, comments, CDATA sections and processing instructions do not change, so the XML parser refuses a reference in a name. The expansion is off for the whole document when the internal subset has a parameter entity declaration or reference, an external or unparsed entity, or a declaration that the reader does not know. Then the XML parser reads the document without changes.

## Use

```mbt nocheck
fn read_terms(text : String) -> @rdf.Dataset raise {
  let base = @rdf.Iri("https://example.org/terms.ttl")
  @rdf.parse_rdf(
    text,
    @rdf.RdfFormat::Turtle,
    graph=@rdf.GraphName::DefaultGraph,
    base~,
  ) catch {
    e => fail("line \{e.line()}: \{e.message()}")
  }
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
- The readers are recursive, so each reader has a nesting limit of 128 levels: `[ ]` and `( )` in the Turtle family (`TurtleParseError::TooDeep`), elements in RDF/XML (`RdfXmlParseError::Xml`), arrays and objects in JSON-LD (`JsonLdParseError::InvalidJson`), and nested remote and scoped contexts in JSON-LD (`context overflow`, or `invalid scoped context` in a scoped context). A deeper document gives the parse error with its line, not a stack overflow. A JSON-LD term definition that uses a later term of the same context does not recurse: the reader keeps the waiting terms on a list, so a chain of terms such as `{"a0": "a1", "a1": "a2", ...}` has no length limit.
- The JSON-LD reader has a processing budget of 1,000,000 units of context work: one unit for each context that it processes and one for each term definition. More work gives `JsonLdParseError::Processing(code="processing budget exceeded", line~)`.
- `Dataset::filter(pred)` returns a dataset with only the quads that match `pred`, keeping canonical order without re-sorting, and returns the original dataset unchanged when every quad matches.
- `Dataset::relabel_blank_nodes(prefix)` puts `prefix` in front of each blank node label. The prefix must give labels that the Turtle family reads: one or more of `A-Z a-z 0-9 _ - .`, with a letter, a digit or `_` first. Another prefix raises `BlankNodeIdError::InvalidBlankNodeId`.
- `BlankNodeId` accepts the same labels: one or more of `A-Z a-z 0-9 _ - .`, not `.` or `-` first, and not `.` last. A label that starts with `-` raises `InvalidBlankNodeId`, because Turtle and N-Triples cannot write it.

## Turtle text

`serialize_turtle(triples, prefixes~)` writes one text for one set of triples and one list of prefixes. A tool can thus compare the bytes of a file with the text of its triples.

- The order of the triples does not change the text, and a triple that the caller gives more than one time is in the text one time.
- The text has a declaration only for a prefix that a triple uses. The declarations are in the order of `prefixes`, not in the order of first use, so a new triple does not move a declaration.
- When `prefixes` has one prefix name more than one time, the writer uses the first entry of that name.
- A term gets the first prefix of the list whose namespace starts its IRI, when the rest of the IRI has only `A-Z a-z 0-9 _ -` and does not start with `-`. Each other IRI is written in full.
- The subjects are in the order of the characters of their IRIs, with each IRI before each blank node. For one subject, `rdf:type` is first, as `a`, and the other predicates are in the order of the characters of their IRIs. For one predicate, the objects are the IRIs, then the blank nodes, then the literals, each in the order of its characters. This is not the order of `Triple`, which compares two texts by length first.
- An `xsd:boolean` literal with the text `true` or `false` is the word `true` or `false`. A boolean with a different text, such as `"1"^^xsd:boolean`, keeps its quoted form.
- An `xsd:string` literal is the same statement as the plain literal with its text. The text has it one time, as a plain string, in the place of the plain literal.
- The text is a fixed point: when you parse it and serialize the result with the same prefixes, you get the same text.
- The line ends are LF on each system.

`turtle_prefixes(text, base?)` gives the prefix declarations of a Turtle document, in the order of the first declaration of each prefix. A prefix that the document declares again has its last namespace IRI. The empty prefix has the name `""`. The function reads the whole document, so it raises `TurtleParseError` for a document that `parse_turtle` refuses.

`parse_turtle(text, graph~, base?)` and `turtle_prefixes(text, base?)` resolve relative references against the same `base`. Give both the same value, and the triples serialize with the declarations to a text with no relative reference:

```mbt nocheck
fn canonical_text(text : String, base : @rdf.Iri) -> String raise {
  let triples = @rdf.parse_turtle(text, base~)
    .quads()
    .iter()
    .map(q => q.triple())
    .collect()
  @rdf.serialize_turtle(
    ReadOnlyArray::from_array(triples),
    prefixes=@rdf.turtle_prefixes(text, base~),
  )
}
```

## Vocabulary terms

`extract_vocabulary_terms(dataset)` projects SKOS, RDFS and OWL terms. It gives one `VocabularyTerm` for each IRI subject in each graph. A blank node subject gives no term. The result is ordered by graph, then by IRI, in character order.

- A subject is a term when it has the type `skos:Concept`, `owl:Class`, `rdfs:Class`, `rdf:Property`, `owl:ObjectProperty`, `owl:DatatypeProperty` or `owl:AnnotationProperty`, or when it has a `skos:prefLabel`.
- The `kind` is `Concept`, `Class` or `Property`. When a subject has types of more than one kind, `Concept` wins over `Class`, and `Class` wins over `Property`. A subject with only a `skos:prefLabel` is a `Concept`.
- The label comes from `skos:prefLabel`, then `rdfs:label`, then the local name of the IRI. The local name is the part after the last `#`, or else after the last `/`.
- The definition comes from `skos:definition`, then `rdfs:comment`.
- When a field has values in more than one language, the projection takes the `en` value, then the value with no language tag, then the first value in dataset order.
- `broader` has the IRI objects of `skos:broader`, `rdfs:subClassOf` and `rdfs:subPropertyOf`, in first-seen order. It has no duplicates and no blank node objects.
- `narrower`, `related`, `alt_labels`, `hidden_labels`, `deprecated` and `constraints` follow `SkosConcept`.
- `replaced_by` has the IRI objects of `dcterms:isReplacedBy`, in dataset order. A literal or a blank node object is not a replacement.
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
| RDF/XML | RDF 1.1 XML Syntax |
| XML documents, namespaces, entities | XML 1.0, Namespaces in XML 1.0 |
| IRIs and relative references | RFC 3987, RFC 3986 section 5 |
| JSON-LD | JSON-LD 1.1, JSON-LD 1.1 Processing Algorithms and API |
| Implementation report | Evaluation and Report Language (EARL) 1.0 Schema |
| JSON literals (`rdf:JSON`) | RFC 8785 JSON Canonicalization Scheme |
| Language tags | BCP 47 |

The package `tests/rdf-conformance` runs this implementation against test files that are copied from two W3C repositories:

- `w3c/rdf-tests` at commit `5d724d7c47aa213e62d396e914093b80c734fb34`: folders `rdf/rdf11/rdf-n-triples`, `rdf-n-quads`, `rdf-turtle`, `rdf-trig` and `rdf-xml`.
- `w3c/json-ld-api` at commit `fd4f7eb41f679fb73a54923143c473c3a1d06093`: `tests/toRdf-manifest.jsonld`, `tests/toRdf/` and the context files that those tests load.

The file `tests/rdf-conformance/w3c/LOCK.toml` records the commits and the licenses. The results of the last run:

| Test files | Passed | Failed | Excluded |
| --- | --- | --- | --- |
| `rdf-n-triples` | 70 | 0 | 0 |
| `rdf-n-quads` | 87 | 0 | 0 |
| `rdf-turtle` | 313 | 0 | 0 |
| `rdf-trig` | 357 | 0 | 0 |
| `rdf-xml` | 164 | 0 | 2 |
| JSON-LD `toRdf` | 446 | 0 | 22 |

The excluded RDF/XML tests are the two `xml-canon` tests, because the reader does not apply Exclusive XML Canonicalization to `parseType="Literal"`. The excluded JSON-LD tests need options outside JSON-LD 1.1 toRdf processing: `rdfDirection`, `produceGeneralizedRdf`, or the `json-ld-1.0` processing mode or specification version. `tests/rdf-conformance/exclusions_wbtest.mbt` gives the reason for each excluded test.

These are results of this implementation against those copied files at the pinned commits. They are not an official W3C implementation report, and the W3C does not certify this implementation.

## Tests

- `tests/rdf-laws` has the property laws. Two of them check the Turtle family readers: the output of `serialize_turtle` gives an isomorphic dataset when it is read as Turtle or as TriG, and N-Triples lines give the same dataset in all four formats. Eight of them check the Turtle text (`turtle_text_laws_wbtest.mbt`): one text for each order of the triples, no effect of a repeated triple or prefix name, the declarations in the order of the list, the fixed point, each blank node label that the constructor accepts, the declarations with a base IRI, the subjects in the order of their characters with `rdf:type` first, and an `xsd:string` literal as the plain literal with its text.
- `tests/rdf-acceptance` has the Gherkin scenarios: format selection, the Turtle family, RDF/XML and JSON-LD readers (`features/formats.feature`), the vocabulary term projection of an OWL ontology in RDF/XML (`features/vocabulary.feature`), and the prefix declarations and the stable Turtle text (`features/turtle_text.feature`).
- `tests/rdf-conformance` has the conformance suites. `mise run test:rdf-conformance` runs them on the native target. `mise run test:rdf-conformance -- --earl <file>` also writes the EARL implementation report to `<file>`.
