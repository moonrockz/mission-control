# Spec Delta

## MODIFIED Requirements

### Requirement: Fact keys and types
The library SHALL give each fact key the IRI `urn:mc:fact:` followed by the key in percent encoding. The library SHALL hold a fact with the key `type` as an `rdf:type` statement whose object is the IRI `urn:mc:type:` followed by the type name in percent encoding. The library SHALL hold the value of each other fact as a plain literal.

#### Scenario: Type name with a space
- **WHEN** a fact has the key `type` and the value `Requirements Specification`
- **THEN** its statement has the predicate `rdf:type` and the object `urn:mc:type:Requirements%20Specification`

#### Scenario: Name of a requirement
- **WHEN** a fact has the key `name` and the value `Score floor`
- **THEN** its statement has the predicate `urn:mc:fact:name` and the literal `Score floor`

### Requirement: Classification of one text
A classification SHALL hold the subject, the fingerprint of the text and the digest of the outline that its facts are about. The digest of an outline SHALL be a fingerprint of the key, the kind, the title and the selector of each part, in the order of the outline.

#### Scenario: Classification of a spec delta
- **WHEN** a caller makes the empty classification for a subject, for the fingerprint of the text of a requirements specification and for its outline
- **THEN** the classification gives that subject, that fingerprint and the digest of that outline, and it has no fact
