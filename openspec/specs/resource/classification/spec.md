# resource/classification Specification

## Purpose

Hold what Mission Control knows about a resource as facts: statements about the full resource, about one of its parts, or about a range of text in a part. The resource view puts the outline and the facts of one text of a resource together, and it is the one read model for rules, scores and the web UI.

Example, for the requirement `Score floor` in a proposed requirements specification whose resource has the identifier `urn:mc:res:01jf2k…`:

| Target | Fact |
| --- | --- |
| The full resource | `type: Requirements Specification`, `baseline: proposed` |
| The part `0.0` | `type: Requirement`, `name: Score floor`, `requirement-change: added` |
| The range of the words `WHEN a score is below the floor` in the part `0.0.0` | `ears-role: trigger` |

Each fact has an origin: the resource itself, built-in code, or a rule layer. A rule or a classifier of a layer reads only the facts that the layer trusts, so a lower layer cannot change what a higher layer reads.

| A rule or a classifier of | Trusts a fact of |
| --- | --- |
| The policy root | The resource itself, built-in code, the policy root |
| The bundle layer of `team-x` | The resource itself, built-in code, the policy root, the bundle layer of `team-x` |
| The command line | Each origin |
| Built-in code | The resource itself, built-in code |

## Requirements

### Requirement: Fact targets
A fact SHALL be about one target. The target SHALL be the full resource, one part of the resource, or a range of text inside one part. A range SHALL be in code points of the text of the resource.

#### Scenario: Fact about a range
- **WHEN** a classifier marks the words `WHEN a score is below the floor` of the paragraph part `0.0.0`
- **THEN** the target of the fact is the part `0.0.0` with the range of those words in the text of the resource

### Requirement: Facts as statements
The classification SHALL hold each fact as one RDF statement for each origin of the fact. The subject of each statement SHALL be the IRI of the target of the fact. The classification SHALL use no blank node.

#### Scenario: Dataset of a classification
- **WHEN** a caller reads the dataset of a classification with a fact about the part `0.0` that has one origin
- **THEN** the dataset has one statement for that fact, and its subject is an IRI that ends with `#part=0.0`

### Requirement: Target IRIs
The IRI of the full resource SHALL be the IRI of the subject. The IRI of a part SHALL be the IRI of the subject with the fragment `part=` and the part key. The IRI of a range SHALL be the IRI of its part with `&char=`, the start of the range, a comma and the end of the range.

#### Scenario: Range in a part
- **WHEN** the subject has the IRI `urn:mc:res:01jf2k00000000000000000000` and a fact is about the range 66 to 97 in the part `0.0.0.0`
- **THEN** the subject of its statement is `urn:mc:res:01jf2k00000000000000000000#part=0.0.0.0&char=66,97`

### Requirement: Fact keys and types
The library SHALL give each fact key the IRI `urn:mc:fact:` followed by the key in percent encoding. The library SHALL hold a fact with the key `type` as an `rdf:type` statement whose object is the IRI `urn:mc:type:` followed by the type name in percent encoding. The library SHALL hold the value of each other fact as a plain literal.

#### Scenario: Type name with a space
- **WHEN** a fact has the key `type` and the value `Requirements Specification`
- **THEN** its statement has the predicate `rdf:type` and the object `urn:mc:type:Requirements%20Specification`

#### Scenario: Name of a requirement
- **WHEN** a fact has the key `name` and the value `Score floor`
- **THEN** its statement has the predicate `urn:mc:fact:name` and the literal `Score floor`

### Requirement: Fact origin
The classification SHALL hold one or more origins for each fact. An origin SHALL be the resource itself, built-in code, the policy root, the bundle layer of one bundle, or the command line.

#### Scenario: Fact of a bundle classifier
- **WHEN** a classifier with the origin of the bundle layer of `team-x` gives the fact `type: Scenario` about the part `0.0.1`
- **THEN** the fact has one origin, the bundle layer of `team-x`

### Requirement: Fact origin graphs
The classification SHALL hold each statement of a fact in the named graph of one origin of the fact, and SHALL hold no statement in the default graph. The IRI of the graph SHALL be `urn:mc:origin:resource` for the resource itself, `urn:mc:origin:built-in` for built-in code, `urn:mc:origin:policy-root` for the policy root, and `urn:mc:origin:command-line` for the command line.

#### Scenario: Fact of built-in code
- **WHEN** a fact has the built-in origin
- **THEN** its statement is in the graph `urn:mc:origin:built-in`, and the default graph of the dataset is empty

### Requirement: Fact origin graph of a bundle layer
The IRI of the graph of a bundle layer SHALL be `urn:mc:origin:bundle:` followed by the label of the bundle in percent encoding. IF the label of a bundle layer is empty or has a line break, THEN the library SHALL return a typed error and SHALL make no origin.

#### Scenario: Bundle with two segments in its label
- **WHEN** a fact has the origin of the bundle layer of `design/api`
- **THEN** its statement is in the graph `urn:mc:origin:bundle:design%2Fapi`

#### Scenario: Empty label
- **WHEN** a caller makes the origin of a bundle layer with an empty label
- **THEN** the library returns an error and makes no origin

### Requirement: Trusted facts of a layer
The library SHALL say that an origin trusts a fact only when the origin trusts one or more origins of the fact. Each origin SHALL trust the resource itself and built-in code. The policy root SHALL trust the policy root. The bundle layer of a bundle SHALL trust the policy root and the bundle layer of the same bundle. The command line SHALL trust each origin. The built-in origin SHALL trust no rule layer.

#### Scenario: Policy root and a fact of a bundle
- **WHEN** a fact has only the origin of the bundle layer of `team-x`
- **THEN** the policy root does not trust the fact, and the bundle layer of `team-x` and the command line trust it

#### Scenario: Two bundles
- **WHEN** a fact has only the origin of the bundle layer of `team-x`
- **THEN** the bundle layer of `team-y` does not trust the fact

#### Scenario: Fact with two origins
- **WHEN** a fact has the origin of the policy root and the origin of the bundle layer of `team-x`
- **THEN** the policy root trusts the fact

#### Scenario: Fact from frontmatter
- **WHEN** a fact has only the origin of the resource itself
- **THEN** the policy root, each bundle layer and the command line trust the fact

### Requirement: Bound and unbound subjects
The subject of a view SHALL be bound, with a resource identifier and a location, or unbound, with a location only. The IRI of a bound subject SHALL be its resource identifier. The IRI of an unbound subject in a workspace SHALL be `https://mission-control.local/files/workspace/` followed by the path of the location, with each segment in percent encoding.

#### Scenario: Document without a comment
- **WHEN** a caller makes a view of `docs/run book.md`, which has no binding
- **THEN** the subject is unbound and its IRI is `https://mission-control.local/files/workspace/docs/run%20book.md`

#### Scenario: Document with a binding
- **WHEN** a caller makes a view of a document whose current binding has the identifier `urn:mc:res:01jf2k00000000000000000000`
- **THEN** the subject is bound and its IRI is that identifier

### Requirement: No binding from a read
The library SHALL make no resource identifier and no binding event when it makes a view. The view SHALL give a resource identifier only when its subject is bound.

#### Scenario: View of an unbound document
- **WHEN** a caller makes a view of a document that has no binding and then asks the view for its resource identifier
- **THEN** the view gives no identifier, and the caller has no binding event to append

### Requirement: Classification of one text
A classification SHALL hold the subject, the fingerprint of the text and the digest of the outline that its facts are about. The digest of an outline SHALL be a fingerprint of the key, the kind, the title and the selector of each part, in the order of the outline.

#### Scenario: Classification of a spec delta
- **WHEN** a caller makes the empty classification for a subject, for the fingerprint of the text of a requirements specification and for its outline
- **THEN** the classification gives that subject, that fingerprint and the digest of that outline, and it has no fact

### Requirement: Classification merge
The library SHALL merge two classifications of one subject, one fingerprint and one outline digest into the set of the facts of both, and SHALL keep each origin of each fact. The merge SHALL be associative, commutative and idempotent, and the empty classification of that subject, fingerprint and outline SHALL be its identity. IF two classifications have different subjects, fingerprints or outline digests, THEN the merge SHALL return a typed error.

#### Scenario: Same fact from two classifiers
- **WHEN** two classifications of one subject each have the fact `type: Requirement` about the part `0.0`, with the built-in origin
- **THEN** the merged classification has that fact one time, with one origin

#### Scenario: Same fact from two origins
- **WHEN** one classification has the fact `type: Scenario` about the part `0.0.1` with the origin of the policy root, and a second classification of the same subject has that fact with the origin of the bundle layer of `team-x`
- **THEN** the merged classification has that fact one time, with the two origins

#### Scenario: Different subjects
- **WHEN** a caller merges the classifications of two different subjects
- **THEN** the merge returns an error that names the two subjects

#### Scenario: Two texts of one document
- **WHEN** a classification has the fact `type: Note` about the part `0.0` of a document, the document gets a new paragraph before that part, and a caller merges that classification with a classification of the new text
- **THEN** the merge returns an error that names the two fingerprints, and no fact moves to the new paragraph

#### Scenario: Two outlines of one text
- **WHEN** two providers give the key `0` to different paragraphs of the text `A`, an empty line and `B`, and a caller merges a classification with a fact about the part `0` of the first outline and a classification of the second outline
- **THEN** the merge returns an error that names the two outline digests

### Requirement: Resource view
The resource view SHALL hold the subject, the fingerprint of the text, the outline and the classification of one resource. The library SHALL give two resource views the same identity only when their subjects are equal and their fingerprints are equal.

#### Scenario: Text changes
- **WHEN** a document gets a new line and a caller makes a second view of it
- **THEN** the two views have the same subject and different fingerprints, so they have different identities

#### Scenario: Same text and a different classifier
- **WHEN** two callers make a view of one text of one document, and only the second caller gives a classifier
- **THEN** the two views have the same identity, and the second view has facts that the first view does not have

### Requirement: Classification of a view
IF a caller makes a resource view from a classification whose subject, fingerprint or outline digest is not the subject, the fingerprint or the digest of the outline of the view, THEN the library SHALL return a typed error and SHALL make no view.

#### Scenario: Classification of an earlier text
- **WHEN** a caller makes a view of the edited text of a document with the classification of the text before the edit
- **THEN** the library returns an error that names the two fingerprints

#### Scenario: Classification of a different outline
- **WHEN** a caller makes a view from an outline and a classification of the same text with the digest of a different outline
- **THEN** the library returns an error that names the two outline digests

### Requirement: Asserted facts about the full resource
The view builder SHALL take the facts from the metadata of a document apart from the other facts of the caller. The classification SHALL hold the set of the statements about the full resource that a classifier or the caller asserts, and no statement from the metadata in that set. The merge SHALL keep the union of the asserted sets, and the trusted facts of a view SHALL filter the asserted set with the rule for each other statement.

#### Scenario: Derived field and an equal fact of the caller
- **WHEN** a profile derives the field `bundle: design` for a document, and the caller gives the fact `bundle: design` about the full resource, each with the built-in origin
- **THEN** the view has one fact `bundle: design`, and the asserted facts of the view have the value `design` for the key `bundle`

#### Scenario: Derived field only
- **WHEN** a profile derives the field `bundle: design` for a document, and no classifier and no caller gives a fact about the full resource
- **THEN** the asserted facts of the view have no value for the key `bundle`

### Requirement: Current view
WHEN a caller gives the fingerprint of a text to a resource view, the resource view SHALL say that it is current only when that fingerprint is equal to its own fingerprint.

#### Scenario: Old view
- **WHEN** a caller has a view of a document and gives it the fingerprint of the edited document
- **THEN** the view says that it is not current

### Requirement: Facts fit the outline
IF a classification has a fact about a part key that the outline does not have, or about a range that is not inside the range of its part, THEN the library SHALL return a typed error that names the target and SHALL make no view.

#### Scenario: Unknown part key
- **WHEN** a caller makes a view from an outline with the parts `0` and `1` and a fact about the part `2`
- **THEN** the library returns an error that names the part `2`

### Requirement: View queries
The resource view SHALL give the parts that have a given type, in the order of the outline. The resource view SHALL give the values of a fact key for a target. The resource view SHALL give the ranges inside a part that have a given fact key, in the order of the text. The resource view SHALL give each fact one time, also when the fact has more than one origin. The resource view SHALL give the origins of a fact.

#### Scenario: Requirements of a spec delta
- **WHEN** a view has two parts with the fact `type: Requirement`, at the keys `0.1` and `0.0`
- **THEN** a caller that asks for the parts of the type `Requirement` gets the part `0.0` and then the part `0.1`

#### Scenario: Part with a fact of two origins
- **WHEN** the part `0.0.1` has the fact `type: Scenario` with the origin of the policy root and with the origin of the bundle layer of `team-x`, and a caller asks for the parts of the type `Scenario`
- **THEN** the caller gets the part `0.0.1` one time, and the origins of the fact are the policy root and the bundle layer of `team-x`

### Requirement: Trusted facts of a view
WHEN a caller asks a resource view for the facts that an origin trusts, the resource view SHALL give a view with the same subject, the same fingerprint and the same outline, with only the facts that the origin trusts, and with only those origins of each fact that the origin trusts. The library SHALL give, for the merge of two classifications, the same trusted facts as the merge of the trusted facts of each classification.

#### Scenario: View for the policy root
- **WHEN** a view has the fact `type: Requirement` with the built-in origin and the fact `type: Scenario` with the origin of the bundle layer of `team-x`, and a caller asks for the facts that the policy root trusts
- **THEN** the result has the `Requirement` fact and does not have the `Scenario` fact, and its outline is equal to the outline of the view

#### Scenario: View for the command line
- **WHEN** a caller asks a view for the facts that the command line trusts
- **THEN** the result has each fact of the view

#### Scenario: Fact with two origins for the policy root
- **WHEN** a view has the fact `type: Scenario` about the part `0.0.1` with the origin of the policy root and with the origin of the bundle layer of `team-x`, and a caller asks for the facts that the policy root trusts
- **THEN** the result has that fact with one origin, the policy root

### Requirement: Classifier contract
The library SHALL define an open classifier contract. A classifier SHALL get the subject, the text, the outline and those facts of the classifiers before it that its origin trusts, and SHALL give facts about that subject.

#### Scenario: Classifier in a different module
- **WHEN** a module outside `moonrockz/resource` implements the contract
- **THEN** the view builder runs that classifier with no change to `moonrockz/resource`

### Requirement: Classifier input without a key
The library SHALL give, for a classifier input and a fact key, a copy with the same subject, the same text, the same outline and each fact of the input except the facts of that key. The operation SHALL NOT change the input.

#### Scenario: Wrapper in a different module
- **WHEN** a module outside `moonrockz/resource` makes the copy of an input without the key `classifier-problem`, and gives the copy to a classifier in code that it does not change
- **THEN** the classifier gets each fact of the input except the facts with the key `classifier-problem`, and the input still has those facts

### Requirement: Classifier order
The view builder SHALL run the classifiers in the order that the caller gives. The view builder SHALL give each classifier only those facts of the caller and of the classifiers before it that the origin of the classifier trusts. The view builder SHALL give equal views for an equal subject, an equal text, equal facts of the caller and equal classifiers with equal origins that each give equal facts for equal inputs.

#### Scenario: Second classifier reads the first
- **WHEN** the first classifier gives the fact `type: Requirement` about the part `0.0`, the second classifier marks sentences only in parts of the type `Requirement`, and the two classifiers have the built-in origin
- **THEN** the second classifier gives facts about ranges in the part `0.0`

#### Scenario: Classifier of the policy root does not read a fact of a bundle
- **WHEN** a classifier with the origin of the bundle layer of `team-x` gives the fact `type: Scenario` about the part `0.0.1`, and a later classifier with the origin of the policy root gives a fact to each part of the type `Scenario`
- **THEN** the later classifier gives no fact about the part `0.0.1`

#### Scenario: Classifier of a lower layer changes nothing for a higher layer
- **WHEN** a caller makes one view with a classifier of the command line and one view without it
- **THEN** the facts that the policy root trusts, with their origins, are equal in the two views

#### Scenario: Classifier that counts its calls
- **WHEN** a caller makes two views of one text with one classifier, and that classifier gives the number of its earlier calls as the value of a fact about the full resource
- **THEN** the two views have different values of that fact, and each other fact of the two views is equal

### Requirement: Fact origin from the view builder
The view builder SHALL take one origin from the caller for each classifier and for each fact that the caller gives. The view builder SHALL give each fact of a classifier the origin of that classifier. A classifier SHALL NOT give an origin to a fact.

#### Scenario: Two facts of a bundle classifier
- **WHEN** the caller gives a classifier with the origin of the bundle layer of `team-x`, and the classifier gives two facts
- **THEN** each of the two facts in the view has the origin of the bundle layer of `team-x`, and no other origin

### Requirement: Classifiers add no part
The view builder SHALL keep the outline of the structure provider unchanged. A classifier SHALL NOT add, remove or change a part.

#### Scenario: Outline after classification
- **WHEN** the view builder runs three classifiers on an outline with five parts
- **THEN** the outline of the view is equal to the outline that the structure provider gave
