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

### Requirement: Prefix declarations of a Turtle document
WHEN a caller asks for the prefix declarations of a Turtle document, the RDF library SHALL give each prefix of an `@prefix` or a `PREFIX` declaration with its namespace IRI, in the order of the first declaration of each prefix. IF the document declares a prefix more than one time, THEN the RDF library SHALL give the namespace IRI of the last declaration. IF the document has a syntax error, THEN the RDF library SHALL raise `TurtleParseError` with the 1-based line number.

#### Scenario: Two declarations
- **WHEN** a document has `@prefix skos: <http://www.w3.org/2004/02/skos/core#> .` and then `PREFIX kind: <https://mission-control.local/ns/artifact-kind#>`
- **THEN** the result is `skos` with its namespace IRI and then `kind` with its namespace IRI

#### Scenario: Prefix declared again
- **WHEN** a document declares `ex:` as `<https://a.example/>` and later as `<https://b.example/>`
- **THEN** the result has one entry for `ex`, with `https://b.example/`

#### Scenario: Empty prefix
- **WHEN** a document has `@prefix : <https://mission-control.local/dict/> .`
- **THEN** the result has the empty prefix with `https://mission-control.local/dict/`

### Requirement: Base IRI of the prefix declarations
WHEN a caller gives a base IRI with the request for the prefix declarations, the RDF library SHALL resolve a relative namespace IRI of a declaration against that base IRI, or against the base of the document after an `@base` or a `BASE` declaration. IF a declaration has a relative namespace IRI and no base applies, THEN the RDF library SHALL raise `TurtleParseError` with the line number.

#### Scenario: Relative namespace with the base of the caller
- **WHEN** a document has `@prefix : <#> .` and the caller gives the base IRI `https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl`
- **THEN** the empty prefix has the namespace IRI `https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#`

#### Scenario: Relative namespace without a base
- **WHEN** a document has `@prefix : <#> .` in line 1 and the caller gives no base IRI
- **THEN** the RDF library raises `TurtleParseError` for line 1

#### Scenario: Same triples as the parser
- **WHEN** a caller parses a Turtle document with a base IRI, and serializes the triples with the prefix declarations that the RDF library gives for the same text and the same base IRI
- **THEN** a parse of the new text without a base IRI gives the same triples

### Requirement: Stable Turtle text
WHEN a caller serializes one set of triples with one list of prefixes, the RDF library SHALL give the same text for each order in which the caller gives the triples, with LF line ends on each system. The RDF library SHALL write a declaration only for a prefix that a triple of the text uses, and SHALL write the declarations in the order of the list of prefixes, not in the order of first use.

#### Scenario: Two orders of the same triples
- **WHEN** a caller serializes the triples of a concept in one order and then in the opposite order, with the same prefixes
- **THEN** the two texts have the same bytes

#### Scenario: Prefix that no triple uses
- **WHEN** the list of prefixes has `owl` and no triple has an IRI in the namespace of `owl`
- **THEN** the text has no declaration of `owl`

#### Scenario: Order of the declarations
- **WHEN** the list of prefixes has `skos` and then `kind`, and the first triple of the text uses `kind` before a later triple uses `skos`
- **THEN** the declaration of `skos` is before the declaration of `kind`

### Requirement: Order of the statements of a Turtle text
WHEN `serialize_turtle` writes the triples, the RDF library SHALL write the subjects, the predicates of one subject and the objects of one predicate in the order of their characters, and not in the order of their length. The RDF library SHALL write a subject that is an IRI before a subject that is a blank node, the `rdf:type` statements of a subject first as `a`, and the objects of one predicate as the IRIs, then the blank nodes, then the literals.

#### Scenario: Short IRI after a long IRI
- **WHEN** a caller serializes the subjects `kind:spec` and `kind:proposal`
- **THEN** the block of `kind:proposal` is before the block of `kind:spec`, because `p` is before `s`

#### Scenario: Type first
- **WHEN** a subject has the predicates `skos:prefLabel`, `rdfs:comment` and `rdf:type`
- **THEN** the text has `a` first, then `rdfs:comment`, then `skos:prefLabel`

#### Scenario: Two labels of one predicate
- **WHEN** a subject has `skos:altLabel "change proposal"@en` and `skos:altLabel "RFC"@en`
- **THEN** the text has `"RFC"@en, "change proposal"@en`, because `R` is before `c` in the order of the characters

#### Scenario: Blank node subject
- **WHEN** a caller serializes a subject that is an IRI and a subject that is a blank node
- **THEN** the block of the blank node is the last block of the text

### Requirement: Boolean literal as a word
WHEN `serialize_turtle` writes a literal with the datatype `xsd:boolean` and the text `true` or `false`, the RDF library SHALL write the word `true` or `false` with no quotation marks and no datatype, and SHALL NOT write a declaration of the prefix `xsd` for that literal. The RDF library SHALL write each other literal with the datatype `xsd:boolean` with its text in quotation marks and its datatype.

#### Scenario: Deprecated term
- **WHEN** a concept has `owl:deprecated` with the literal `true` of the datatype `xsd:boolean`
- **THEN** the text has `owl:deprecated true`, and a parse of the text gives the same literal

#### Scenario: Boolean with a different text
- **WHEN** a literal has the datatype `xsd:boolean` and the text `1`
- **THEN** the text has `"1"^^xsd:boolean`

### Requirement: Literal with the datatype xsd:string
WHEN `serialize_turtle` gets a literal with the datatype `xsd:string`, the RDF library SHALL write it as the plain literal with the same text. The RDF library SHALL write that literal and the plain literal with the same text as one statement, in the place of the plain literal, because a reader of the text gets a plain literal.

#### Scenario: Plain literal and xsd:string literal with one text
- **WHEN** a caller serializes one subject with one predicate and the objects `"a"` and `"a"^^xsd:string`
- **THEN** the text has `"a"` one time, and a parse of the text with a second serialization gives the same text

#### Scenario: xsd:string literal and a literal with a language tag
- **WHEN** a caller serializes one subject with one predicate and the objects `"a"@en` and `"a"^^xsd:string`
- **THEN** the text has `"a"` before `"a"@en`, and a parse of the text with a second serialization gives the same text

### Requirement: Repeated triples and prefixes
WHEN a caller gives one triple more than one time to `serialize_turtle`, the RDF library SHALL write that triple one time. WHEN the list of prefixes has one prefix name more than one time, the RDF library SHALL use the first entry of that name and SHALL ignore the later entries.

#### Scenario: Triple two times
- **WHEN** a caller serializes the triples `A`, `B` and `A`
- **THEN** the text is the same as the text of the triples `A` and `B`

#### Scenario: Prefix name two times
- **WHEN** the list of prefixes has `ex` with `https://a.example/` and then `ex` with `https://b.example/`, and a triple has the IRI `https://b.example/term`
- **THEN** the text has one declaration of `ex`, with `https://a.example/`, and writes the IRI as `<https://b.example/term>`

### Requirement: Fixed point of the Turtle text
WHEN a caller parses a text that `serialize_turtle` wrote and serializes the result with the same prefixes, the RDF library SHALL give the same text. This requirement SHALL apply to triples with IRIs, with literals that have a language tag or a datatype, and with blank nodes.

#### Scenario: Text with a blank node
- **WHEN** a caller serializes a triple whose object is a blank node with a label, parses the text, and serializes the result
- **THEN** the second text has the same bytes as the first text

#### Scenario: Literal with characters that need an escape
- **WHEN** a definition has a quotation mark, a backslash and a line break
- **THEN** the text of the second serialization has the same bytes as the text of the first

### Requirement: Blank node label that Turtle can write
IF a caller gives a label that starts with `-` to the constructor of `BlankNodeId`, THEN the RDF library SHALL raise `InvalidBlankNodeId`, because Turtle and N-Triples do not accept that label. WHEN `serialize_turtle` writes a blank node, the RDF library SHALL write a label that `parse_turtle` reads as the same label.

#### Scenario: Label with a leading hyphen
- **WHEN** a caller makes a `BlankNodeId` from the label `-b1`
- **THEN** the constructor raises `InvalidBlankNodeId`

#### Scenario: Hyphen in the label
- **WHEN** a caller makes a `BlankNodeId` from the label `b-1`
- **THEN** the constructor accepts the label

#### Scenario: Each label that the constructor accepts
- **WHEN** a caller serializes a triple with a blank node whose label the constructor accepts, and parses the text
- **THEN** the blank node of the result has the same label

### Requirement: Replacement of a vocabulary term
WHEN the RDF library projects a term that has `dcterms:isReplacedBy` statements, the RDF library SHALL give the IRI objects of these statements as the replacements of the term, in the order of the dataset. The RDF library SHALL ignore a `dcterms:isReplacedBy` object that is a literal or a blank node.

#### Scenario: Deprecated concept with a replacement
- **WHEN** a concept has `owl:deprecated true` and `dcterms:isReplacedBy <https://mission-control.local/ns/artifact-kind#requirements-specification>`
- **THEN** the term is deprecated and has that IRI as its one replacement

#### Scenario: Replacement as text
- **WHEN** a concept has `dcterms:isReplacedBy "Requirements specification"`
- **THEN** the term has no replacement
