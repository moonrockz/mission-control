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

### Requirement: RDF format selection by file extension
WHEN a caller gives a file extension, the RDF library SHALL select Turtle for `.ttl`, TriG for `.trig`, N-Triples for `.nt`, N-Quads for `.nq`, JSON-LD for `.jsonld`, and RDF/XML for `.rdf` and `.owl`, without regard to letter case. IF the extension is not in this list, THEN the RDF library SHALL select no format.

#### Scenario: Upper-case OWL extension selects RDF/XML
- **WHEN** a caller asks for the format of `FIBO-Accounting.OWL`
- **THEN** the RDF library selects RDF/XML

#### Scenario: Unknown extension selects no format
- **WHEN** a caller asks for the format of `notes.md`
- **THEN** the RDF library selects no format

### Requirement: Full Turtle 1.1 reading
WHEN a caller parses a Turtle document that conforms to the W3C RDF 1.1 Turtle specification, the RDF library SHALL return a dataset with all triples of the document. The Turtle reader SHALL accept blank node property lists, collections, `@base` and `BASE`, relative IRIs, single-quoted strings, and integer, decimal, double and boolean literals.

#### Scenario: OWL restriction in Turtle
- **WHEN** a caller parses `ex:Loan rdfs:subClassOf [ a owl:Restriction ; owl:onProperty ex:hasLender ; owl:someValuesFrom ex:Lender ] .` with the prefixes declared
- **THEN** the dataset contains a blank node typed `owl:Restriction` with its two property triples, and the `rdfs:subClassOf` triple refers to that blank node

#### Scenario: Collection and relative IRI
- **WHEN** a caller parses `@base <https://example.org/> . <A> owl:unionOf ( <B> <C> ) .` with the `owl:` prefix declared
- **THEN** the dataset contains `<https://example.org/A>` with an `rdf:first`/`rdf:rest` list of `<https://example.org/B>` and `<https://example.org/C>` that ends with `rdf:nil`

### Requirement: TriG reading
WHEN a caller parses a TriG document, the RDF library SHALL put triples outside graph blocks into the target graph of the call, and SHALL put the triples of each graph block into the named graph of that block.

#### Scenario: Default and named graph blocks
- **WHEN** a caller parses a TriG document with one triple outside a block and one triple inside `<https://example.org/g1> { ... }`
- **THEN** the dataset contains the first triple in the target graph and the second triple in the named graph `<https://example.org/g1>`

### Requirement: N-Triples and N-Quads reading
WHEN a caller parses an N-Triples document, the RDF library SHALL put each triple into the target graph of the call. WHEN a caller parses an N-Quads document, the RDF library SHALL put each statement with a graph label into that named graph and each statement without a graph label into the target graph.

#### Scenario: N-Quads statement with a graph label
- **WHEN** a caller parses `<https://example.org/s> <https://example.org/p> "o" <https://example.org/g> .` as N-Quads
- **THEN** the dataset contains that triple in the named graph `<https://example.org/g>`

### Requirement: JSON-LD 1.1 reading with local contexts
WHEN a caller parses a JSON-LD document, the RDF library SHALL return the dataset that the W3C JSON-LD 1.1 expansion and RDF serialization algorithms produce. The RDF library SHALL get each remote context from the context documents that the caller gives, and SHALL NOT download a document. IF the caller gives no document for a remote context, THEN the RDF library SHALL raise a JSON-LD parse error that names the context URL.

#### Scenario: Vocabulary mapping and list
- **WHEN** a caller parses a JSON-LD document with `"@vocab": "https://example.org/"` in its context and a node with `"members": {"@list": ["a", "b"]}`
- **THEN** the dataset contains the predicate `<https://example.org/members>` with an RDF list of the two literals

#### Scenario: Remote context is refused
- **WHEN** a caller parses a JSON-LD document with `"@context": "https://schema.org/"`
- **THEN** the RDF library raises a JSON-LD parse error that names `https://schema.org/`

### Requirement: RDF/XML reading
WHEN a caller parses an RDF/XML document that conforms to the W3C RDF 1.1 XML Syntax specification, the RDF library SHALL return a dataset with all triples of the document. The RDF/XML reader SHALL accept typed node elements, property attributes, `rdf:ID`, `rdf:nodeID`, `rdf:resource`, `rdf:datatype`, `rdf:li`, `xml:lang`, `xml:base` and the `parseType` values `Resource`, `Collection` and `Literal`.

#### Scenario: OWL class in RDF/XML
- **WHEN** a caller parses an RDF/XML document with `<owl:Class rdf:about="https://example.org/Loan"><rdfs:label xml:lang="en">loan</rdfs:label><rdfs:subClassOf rdf:resource="https://example.org/Contract"/></owl:Class>`
- **THEN** the dataset contains the `rdf:type owl:Class` triple, the language-tagged `rdfs:label` triple and the `rdfs:subClassOf` triple for `<https://example.org/Loan>`

#### Scenario: Malformed XML is refused
- **WHEN** a caller parses an RDF/XML document with an element that is not closed
- **THEN** the RDF library raises an RDF/XML parse error with the 1-based line number

### Requirement: Base IRI for relative references
WHEN a caller parses a document with a base IRI, the RDF library SHALL resolve each relative IRI reference of the document against the base IRI with the RFC 3986 algorithm, unless the document sets its own base. IF a document has a relative IRI reference and no base applies, THEN the RDF library SHALL raise a parse error for that format with the line number.

#### Scenario: Fragment reference resolved against the caller base
- **WHEN** a caller parses an RDF/XML document with `rdf:about="#Loan"` and no `xml:base`, with the base IRI `https://example.org/terms.rdf`
- **THEN** the dataset has the subject `<https://example.org/terms.rdf#Loan>`

#### Scenario: Relative reference without a base
- **WHEN** a caller parses the Turtle document `<Loan> a <https://example.org/Class> .` with no base IRI
- **THEN** the RDF library raises a Turtle parse error with line `1`

### Requirement: Blank node graph names
WHEN a TriG, N-Quads or JSON-LD document puts statements into a graph whose name is a blank node, the RDF library SHALL keep that graph as a named graph with a blank node name, distinct from the default graph and from graphs with IRI names.

#### Scenario: TriG graph block with a blank node name
- **WHEN** a caller parses the TriG document `_:g { <https://example.org/s> <https://example.org/p> "o" . }`
- **THEN** the dataset contains that triple in a graph whose name is a blank node

### Requirement: Reader conformance to the W3C test suites
The RDF library SHALL pass each positive and negative syntax test and each evaluation test of the W3C RDF 1.1 test suites for N-Triples, N-Quads, Turtle, TriG and RDF/XML, and of the W3C JSON-LD 1.1 `toRdf` test suite. WHEN an evaluation test parses, the RDF library SHALL produce a dataset that is isomorphic, as RDF 1.1 Concepts defines, to the expected result.

#### Scenario: Negative Turtle syntax test is refused
- **WHEN** the conformance suite parses a negative Turtle syntax test document
- **THEN** the Turtle reader raises a Turtle parse error

#### Scenario: Turtle evaluation test gives an isomorphic dataset
- **WHEN** the conformance suite parses the action document of a Turtle evaluation test with its base IRI
- **THEN** the dataset is isomorphic to the dataset of the expected N-Triples result

### Requirement: Pinned and recorded conformance suites
The conformance suite SHALL use test files from recorded commits of the W3C test repositories, with their license, and SHALL name each excluded test with the specification feature and the reason. IF an excluded test passes, THEN the conformance suite SHALL fail.

#### Scenario: Excluded test has a reason
- **WHEN** the conformance suite excludes a W3C test, for example an RDF/XML test that needs Exclusive XML Canonicalization
- **THEN** the suite lists the test name with the feature and the reason for the exclusion

#### Scenario: Excluded test that passes
- **WHEN** a change makes an excluded test pass
- **THEN** the conformance suite fails and names that test

### Requirement: Writer round trip on the conformance datasets
WHEN the conformance suite writes the expected dataset of an evaluation test with `serialize_turtle` or `serialize_jsonld` and reads the output again, the RDF library SHALL produce a dataset that is isomorphic to the expected dataset for the graphs that the writer supports.

#### Scenario: Turtle writer round trip
- **WHEN** the conformance suite writes the expected dataset of each Turtle evaluation test with `serialize_turtle` and parses the output
- **THEN** each parsed dataset is isomorphic to the expected dataset

### Requirement: Conformance report
WHEN the conformance suite runs, the conformance suite SHALL report the number of passed, failed and excluded tests for each manifest. WHEN a caller asks for an implementation report, the conformance suite SHALL write the results in the W3C Evaluation and Report Language (EARL) as Turtle.

#### Scenario: EARL report for the W3C implementation reports
- **WHEN** a maintainer runs the conformance report task with an output file
- **THEN** the task writes an EARL Turtle file with one assertion for each test of each manifest

### Requirement: Parse errors with line numbers
IF a document in any supported format has a syntax error, THEN the RDF library SHALL raise a typed parse error for that format with the 1-based line number of the error. IF JSON-LD input is not valid JSON, THEN the RDF library SHALL give the 1-based line number in the JSON-LD parse error.

#### Scenario: N-Triples error on line three
- **WHEN** a caller parses an N-Triples document whose third line has no closing `.`
- **THEN** the RDF library raises an N-Triples parse error with line `3`

### Requirement: Vocabulary term projection
WHEN a caller projects vocabulary terms from a dataset, the RDF library SHALL give one term for each IRI subject in each graph that has the type `skos:Concept`, `owl:Class`, `rdfs:Class`, `rdf:Property`, `owl:ObjectProperty`, `owl:DatatypeProperty` or `owl:AnnotationProperty`, or that has a `skos:prefLabel`. Each term SHALL have the kind `Concept`, `Class` or `Property`. IF a subject has types of more than one kind, THEN the kind SHALL be `Concept` before `Class`, and `Class` before `Property`.

#### Scenario: Concept and class kinds
- **WHEN** a dataset has `ex:Loan a owl:Class`, `ex:hasLender a owl:ObjectProperty` and `ex:CreditCard a skos:Concept`
- **THEN** the projection gives `ex:Loan` with kind `Class`, `ex:hasLender` with kind `Property` and `ex:CreditCard` with kind `Concept`

#### Scenario: Blank node class is not a term
- **WHEN** a dataset has a blank node with the type `owl:Class`
- **THEN** the projection gives no term for that blank node

### Requirement: Vocabulary term field mapping
WHEN the RDF library projects a term, the RDF library SHALL take the label from `skos:prefLabel`, then `rdfs:label`, then the local name of the IRI. The RDF library SHALL take the definition from `skos:definition`, then `rdfs:comment`. The RDF library SHALL add the IRI objects of `rdfs:subClassOf` and `rdfs:subPropertyOf` to the `broader` links. A term with `owl:deprecated true` SHALL be deprecated.

#### Scenario: RDFS label and comment fill the term
- **WHEN** a dataset has `ex:Loan a owl:Class ; rdfs:label "Darlehen"@de, "loan"@en ; rdfs:comment "A debt contract."@en ; rdfs:subClassOf ex:Contract`
- **THEN** the projected term has the label `loan`, the definition `A debt contract.` and the `broader` link `ex:Contract`

#### Scenario: Label falls back to the IRI local name
- **WHEN** a dataset has `<https://example.org/fibo/InterestRate> a owl:Class` with no label
- **THEN** the projected term has the label `InterestRate`

### Requirement: Language preference for term fields
IF a term field has values in more than one language, THEN the RDF library SHALL select the `en` value, then the value with no language tag, then the first value in dataset order.

#### Scenario: English label wins
- **WHEN** a dataset has `ex:Loan rdfs:label "Darlehen"@de, "loan"@en, "prêt"@fr`
- **THEN** the projected term has the label `loan`

#### Scenario: Untagged label wins over other languages
- **WHEN** a dataset has `ex:Loan rdfs:label "Darlehen"@de, "Loan"`
- **THEN** the projected term has the label `Loan`
