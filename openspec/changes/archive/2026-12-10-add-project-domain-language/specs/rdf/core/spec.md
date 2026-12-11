# Spec Delta

## ADDED Requirements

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
