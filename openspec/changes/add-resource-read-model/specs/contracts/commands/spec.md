# Spec Delta

## ADDED Requirements

### Requirement: Resource view command
The contracts SHALL give one typed definition of the command `read_resource_view`, of its request with a workspace and the path of a document, and of its reply with the subject, the fingerprint, the parts, the facts and the problems of a resource view. The contracts SHALL write each union of these types in the union encoding of the coding standards.

#### Scenario: Resource view reply round-trip
- **WHEN** the server encodes a reply with a bound subject, three parts and facts about the full resource, a part and a range, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Part key that is not valid
- **WHEN** a caller decodes a reply in which a part has the key `0..1`
- **THEN** JSON decoding fails with a validation error

### Requirement: Fact origin on the wire
The contracts SHALL give each fact of a resource view reply one time, with the list of the origins of the fact. IF a fact of a reply has an empty list of origins or an origin that is not valid, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Origins round-trip
- **WHEN** the server encodes a reply with a fact that has the built-in origin and a fact that has the origins of the policy root and of the bundle layer of `team-x`, and the UI decodes it
- **THEN** each decoded fact has the origins that the server gave

#### Scenario: Fact without an origin
- **WHEN** a caller decodes a reply in which a fact has `"origins": []`
- **THEN** JSON decoding fails with a validation error

### Requirement: Asserted origins on the wire
The contracts SHALL give each fact about the full resource in a resource view reply the list of the origins under which a classifier or a caller asserted it, which is empty for a fact only from the metadata. IF that list has an origin that is not an origin of the fact, or a fact that is not about the full resource has it, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Metadata and an equal assertion
- **WHEN** the server encodes a reply with the derived field `bundle: design` only, and a reply with that field and an equal fact of a caller with the built-in origin, and the UI decodes the two
- **THEN** the first fact has no asserted origin, the second has the asserted origin `BuiltIn`, and the asserted values of the two decoded views after the trust filter of the policy root are equal to those of the server

#### Scenario: Asserted origin that the fact does not have
- **WHEN** a caller decodes a reply in which a fact has `"origins": ["BuiltIn"]` and `"asserted": ["PolicyRoot"]`
- **THEN** JSON decoding fails with a validation error

### Requirement: Problem kinds of a resource view reply
The contracts SHALL give each problem of a resource view reply one kind: no outline, with a reason, or an input that the server did not use, with the path of the input and a reason. IF a problem of a reply has a kind that is not one of these, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Problems round-trip
- **WHEN** the server encodes a reply with a problem of the kind no outline, and a reply with a problem of an input that the server did not use with the path `openspec/ears.yaml`, and the UI decodes them
- **THEN** each decoded problem has the kind, the path and the reason that the server gave

#### Scenario: Problem kind that is not known
- **WHEN** a caller decodes a reply in which a problem has the kind `Other`
- **THEN** JSON decoding fails with a validation error
