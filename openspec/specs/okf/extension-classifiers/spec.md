# okf/extension-classifiers Specification

## Purpose

An extension classifier is a classifier rule of a rule pack that asks an extension for its facts. It lets a team write a classifier in a different programming language, with the libraries of the team. This capability states the key of such a rule, the request and the reply of the extension, the origin and the limits of its facts, and what the library does when the extension fails.

The examples use the rule pack `rules/notes.yaml` of the policy root, with the classifier rule `release-note-fixes`, which names the extension `team-facts`. For a paragraph that names a ticket, the extension gives this reply:

```json
{
  "facts": [
    { "part": "0.0", "key": "type", "value": "Fix" },
    { "part": "0.0", "start": 6, "end": 14, "key": "ticket", "value": "PAY-1042" }
  ]
}
```

## Requirements

### Requirement: Extension classifier rule
The library SHALL accept in a classifier rule of a YAML rule pack the key `extension`, with an extension name as its value, together with the key `name` and the optional key `in`. IF a classifier rule has the key `extension` together with `match`, `where`, `ignore-case`, `assert` or `rego`, or the value is not an extension name, THEN the parse SHALL raise a typed error that names the rule, the key and the line.

#### Scenario: Rule with a document selector
- **WHEN** a classifier rule has `name: release-note-fixes`, `in: { type: Release Note }` and `extension: team-facts`
- **THEN** the pack parses, and the rule applies only to the documents with the type `Release Note`

#### Scenario: Extension together with a pattern
- **WHEN** a classifier rule has `extension: team-facts` and `match: { kind: paragraph }`
- **THEN** the parse raises an error that names the rule and `match`

#### Scenario: Value that is not an extension name
- **WHEN** a classifier rule has `extension: Team Facts`
- **THEN** the parse raises an error that names the rule and `extension`

### Requirement: Use of an extension by a classifier rule
Each extension classifier of a rule pack that a rule plan admits SHALL be a use of its extension in that rule plan. IF that extension is unavailable or no declaration names it, THEN the extension classifier SHALL give no fact and no fact with the key `classifier-problem`, and the library SHALL run each other classifier of the plan.

#### Scenario: Program without a host
- **WHEN** the plan admits `rules/notes.yaml`, and `team-facts` is unavailable because the program has no host
- **THEN** validation reports one `extension-unavailable` finding that names `team-facts`, no document has a fact from `release-note-fixes`, and no document has a `rego-classifier-failed` finding for it

#### Scenario: Pack of a bundle that names an extension of the configuration
- **WHEN** the configuration declares `team-facts`, and a rule pack of the bundle `design` has an extension classifier that names `team-facts`
- **THEN** the rule plan uses `team-facts`, and the classifier applies only to the documents of the bundle `design`

### Requirement: Extension classifier request
The library SHALL call the export `classify_v1` of the extension one time for each document that an extension classifier applies to. The request SHALL be an object with the key `classifier`, which has the name of the classifier rule, and the key `view`, which has the document that a Rego classifier of the same rule layer at the same place in the same rule source gets as its input.

#### Scenario: View that is equal to the input of a Rego classifier
- **WHEN** a rule pack has the extension classifier `release-note-fixes`, and a caller puts a Rego classifier in its place and makes the view of the same document with the same rule plan
- **THEN** the value of `view` in the request is equal to the input of that Rego classifier

#### Scenario: Fact of a lower layer
- **WHEN** a rule pack of the bundle `ops` has a classifier that gives the part `0.1` the fact `type: Step`, and the policy root has the extension classifier `release-note-fixes`
- **THEN** no part of the view in the request of `release-note-fixes` has the fact `type: Step`

#### Scenario: Request without a path
- **WHEN** the library makes the request for the document `releases/1.4.md`
- **THEN** the request has no path and no identifier of the document, no text of a different document, no origin of a fact and no time

#### Scenario: Two rules for one extension
- **WHEN** a rule pack has the extension classifiers `release-note-fixes` and `release-note-owners`, which each name `team-facts`
- **THEN** the extension gets two requests for a document, one with `"classifier": "release-note-fixes"` and one with `"classifier": "release-note-owners"`

### Requirement: Facts of the caller in an extension classifier request
The library SHALL write no path of the document, no identifier of the document and no time into the request of an extension classifier. The view of the request SHALL have each fact of the caller that the rule layer of the classifier trusts, with the value that the caller gave.

#### Scenario: Containment fact of the caller
- **WHEN** the caller gives each document the containment fact with the identifier `urn:mc:intent:add-status-5f0c9a1b`, and the library makes the request for the document `releases/1.4.md`
- **THEN** the resource of the view in the request has the fact `member-of` with that identifier, and the value of `view` is equal to the input of a Rego classifier in the place of the extension classifier

### Requirement: Text of an extension classifier request
The library SHALL write the request of an extension classifier with the request rules of the capability `resource/extensions`, which include the rule for a surrogate that is not in a pair.

#### Scenario: Line with a surrogate that is not in a pair
- **WHEN** a line of the document has a surrogate that is not in a pair, and the library makes the request of `release-note-fixes` on each of the four targets
- **THEN** the bytes of the request are valid UTF-8, the request has U+FFFD in the place of that surrogate, each other value of `view` is equal to the input of a Rego classifier at the same place, and the program does not stop

### Requirement: Call port of an extension classifier
The library SHALL make each call of an extension classifier through the call port that the rule plan has for the extension and the rule layer of its rule pack.

#### Scenario: Guest that keeps the facts of a bundle
- **WHEN** a rule pack of the bundle `ops` and a rule pack of the policy root each have an extension classifier that names `team-facts`, and the guest gives in each reply one fact whose value is the number of its earlier requests
- **THEN** the first reply for the classifier of the policy root has the value `0`, also when the calls for the bundle `ops` came first

### Requirement: Documents of the calls of an extension classifier
WHERE a rule plan has a scope, the library SHALL call an extension classifier only for a document of a bundle of the scope, and SHALL call it at most one time for each document in a validation.

#### Scenario: Plan of one bundle and a knowledge of five bundles
- **WHEN** a caller validates a knowledge of five bundles with a rule plan whose scope is the bundle `ops`, the policy root has the extension classifier `release-note-fixes`, and each bundle has two release notes
- **THEN** the extension gets two requests, one for each release note of `ops`

#### Scenario: Two rules that read one view
- **WHEN** two rules of the plan each read the facts of `releases/1.4.md`
- **THEN** the extension gets one request of `release-note-fixes` for that document

### Requirement: Extension classifier reply
The library SHALL read the reply of `classify_v1`, with the encoding rules of the capability `resource/extensions`, as an object with the key `facts`, which has a list of fact objects. The library SHALL read each fact object, with its keys `part`, `key`, `value` and the optional keys `start` and `end`, by the rules of the output of a Rego classifier of the capability `okf/rego-rules`, and SHALL give one fact for each fact object.

#### Scenario: Reply of the example
- **WHEN** the extension gives the reply of the example for a document in which the range of the paragraph `0.0` is 6 to 40
- **THEN** the view has the fact `type: Fix` about the part `0.0` and the fact `ticket: PAY-1042` about the range 6 to 14 in the part `0.0`

#### Scenario: Reply without a fact
- **WHEN** the extension gives the reply `{ "facts": [] }`
- **THEN** the classifier gives no fact for that document, and the view has no problem from that classifier

### Requirement: Extension classifier reply that is not valid
IF the reply of `classify_v1` breaks an encoding rule of the capability `resource/extensions`, is not an object with only the key `facts`, or has a fact object that the rules of the output of a Rego classifier refuse, THEN the library SHALL give no fact of that classifier for that document.

#### Scenario: Part that the outline does not have
- **WHEN** the reply has a fact object with `"part": "9"` for a document whose outline has no part `9`
- **THEN** the view has no fact from that classifier

#### Scenario: One fact object that is not valid
- **WHEN** the reply has two fact objects, and the range of the second object is not inside its part
- **THEN** the view has no fact from that classifier, also not the fact of the first object

#### Scenario: Origin in the reply
- **WHEN** the reply has a fact object with the key `origin`
- **THEN** the view has no fact from that classifier, and the full resource has one fact `classifier-problem` whose value names the key `origin`

#### Scenario: Value that is nested too deep
- **WHEN** the value of a fact object in the reply is a list that is nested 2000000 levels deep, on each of the four targets
- **THEN** the view has no fact from that classifier, the full resource has one fact `classifier-problem` whose value names the limit of 128 levels, and the program does not stop

### Requirement: Extension classifier fact origin
The library SHALL give each fact of an extension classifier the origin of the rule layer that has its rule pack: the policy root, the bundle layer of the bundle, or the command line. The library SHALL give the origin of the declaration of the extension to no fact.

#### Scenario: Pack of a bundle and an extension of the configuration
- **WHEN** the configuration declares `team-facts`, a rule pack of the bundle `design` has an extension classifier that names it, and the extension gives the fact `type: Fix` about the part `0.0`
- **THEN** that fact has the origin of the bundle layer of `design`, and a rule of the policy root without the permit to count the facts of lower layers does not count it

### Requirement: Extension classifier limits
The library SHALL apply to the reply of an extension classifier the output limit of a Rego classifier of the capability `okf/rego-rules`, with the host limits of the caller, and the limit of 4194304 bytes. The library SHALL admit into one rule plan, in the order of the plan, at most 32 extension classifiers. IF a rule pack makes the plan go above this count, THEN the library SHALL refuse that rule pack with a `rule-pack-invalid` finding that names the rule pack and the limit.

#### Scenario: Too many fact objects
- **WHEN** the host limit has a base of 4 fact objects, and an extension classifier gives 9 fact objects for a document of 2 lines
- **THEN** the classifier fails for that document with a problem that names the limit of 8 fact objects

#### Scenario: Thirty-third extension classifier
- **WHEN** the rule packs of the policy root have 32 extension classifiers, and a rule pack of a bundle has one more
- **THEN** the library refuses the rule pack of the bundle with a `rule-pack-invalid` finding that names the limit of 32 extension classifiers, and the 32 classifiers of the policy root run

### Requirement: Extension classifier failure
IF the call of an extension classifier ends with a call error that is not the stop cause, or the library refuses its reply, THEN the library SHALL keep the facts of each other classifier and SHALL give one fact `classifier-problem` about the full resource, with the value form and the origin of a failed Rego classifier of `okf/rego-rules` and a cause that names the extension. The library SHALL raise no error for that failure and SHALL run each classifier after it.

#### Scenario: Instruction limit
- **WHEN** the call of `release-note-fixes` reaches the instruction limit for `/releases/1.4.md`, and an earlier classifier gave the fact `type: Release Note` about the full resource
- **THEN** the view keeps the fact `type: Release Note`, and the full resource has one fact `classifier-problem` whose value starts with `release-note-fixes in rules/notes.yaml:` and names `team-facts` and the instruction limit

#### Scenario: Finding for the failure
- **WHEN** a caller validates a bundle in which the call of `release-note-fixes` ends with the guest error `bad ticket table` for `/releases/1.4.md`
- **THEN** the report has one error finding with the rule `rego-classifier-failed` for `/releases/1.4.md` that names `release-note-fixes`, `team-facts` and `bad ticket table`, and the report has the findings of each other rule

#### Scenario: Extension without the export
- **WHEN** the module of `team-facts` has no export `classify_v1`
- **THEN** each document that `release-note-fixes` applies to has one fact `classifier-problem` that names `classify_v1`, and the host does not stop the call port

### Requirement: Cause of an extension classifier failure
The library SHALL write the character U+FFFD in the place of each control character of the cause in the fact `classifier-problem` of an extension classifier, as the capability `resource/extensions` does for the message of a call error.

#### Scenario: Line end and escape character in the cause
- **WHEN** the reply has a fact object with a key that has a line end and the character U+001B
- **THEN** the full resource has one fact `classifier-problem` whose value has the character U+FFFD in the place of the line end and in the place of U+001B, and the value has no control character

### Requirement: View of each document of an extension classifier
WHEN a caller validates with a rule plan, the library SHALL make the view of each document that an extension classifier of the plan applies to, also when no rule of the plan reads a fact of that document. The library SHALL report the finding `rego-classifier-failed` of the capability `okf/rego-rules` for each fact `classifier-problem` of such a view.

#### Scenario: Plan with only an extension classifier
- **WHEN** the only classifier of a rule plan is the extension classifier `release-note-fixes` with no key `in`, the plan has no rule and no profile, and the call of `release-note-fixes` ends with the guest error `bad ticket table` for `/releases/README.md`, which has no frontmatter
- **THEN** the report has one error finding with the rule `rego-classifier-failed` for `/releases/README.md` that names `release-note-fixes`

### Requirement: Extension classifier and a stopped call port
IF the call of an extension classifier ends with the stop cause, THEN the classifier SHALL give no fact and no fact with the key `classifier-problem` for that document, and the library SHALL run each other classifier of the plan.

#### Scenario: Stop after four failed calls
- **WHEN** `release-note-fixes` applies to 500 documents, and the call reaches the instruction limit for each of the first four documents
- **THEN** each of the four documents has one fact `classifier-problem`, each of the other 496 documents has no fact from `release-note-fixes` and no fact `classifier-problem` from it, and validation reports four `rego-classifier-failed` findings and one `extension-stopped` finding that names `team-facts`

### Requirement: Order of the calls of extension classifiers
The library SHALL make the calls of the extension classifiers of a validation in the order of the bundles and the paths of the documents, and for one document in the order of the classifiers in the rule plan. WHEN a caller validates two times with equal knowledge, an equal rule plan and equal host limits, the library SHALL make equal requests in the same order.

#### Scenario: Two validations
- **WHEN** a caller validates the same three documents with the same rule plan two times, with a test double that records each request
- **THEN** the two records are equal

#### Scenario: Rule that reads the last document first
- **WHEN** the bundle `notes` has the documents `releases/1.3.md` and `releases/1.4.md`, and the first rule of the plan reads the facts of `releases/1.4.md` before a rule reads the facts of `releases/1.3.md`
- **THEN** the extension gets the request for `releases/1.3.md` before the request for `releases/1.4.md`

### Requirement: Same input, same request
An extension classifier SHALL give the extension equal requests for an equal name of its rule, an equal document and equal trusted facts of the classifiers before it. An extension classifier SHALL give equal facts for equal replies.

#### Scenario: Same document two times
- **WHEN** a caller runs `release-note-fixes` two times for `releases/1.4.md` with equal facts of the classifiers before it, and the test double of the extension is a function of its request
- **THEN** the two requests have equal bytes, and the classifier gives equal facts

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-facts` gives in each reply one fact whose value is the number of its earlier requests, and a caller runs `release-note-fixes` two times for `releases/1.4.md` through one call port
- **THEN** the two requests have equal bytes, the classifier gives the value `0` and then the value `1`, and it gives no fact `classifier-problem`

### Requirement: Extension classifier in a rule pack test case
WHEN a test case of a rule pack runs a classifier rule with the key `extension`, the library SHALL call the extension for each document of the fixture that the classifier applies to, and the rules of the pack SHALL count its facts as in a validation with a rule plan. IF such a call fails or its reply is not valid, THEN the test case SHALL have a fault with the cause of the fact `classifier-problem`.

#### Scenario: Fact that a rule needs
- **WHEN** the pack has the extension classifier `release-note-fixes` that names `team-facts` and the rule `note-needs-fix` with `parts: { of: { type: Fix }, min: 1 }`, the fixture has a release note with the ticket `PAY-1042`, and the test case expects no finding
- **THEN** `team-facts` gives the fact `type: Fix` to the paragraph, `note-needs-fix` reports nothing, and the test case passes

#### Scenario: Release note without a ticket
- **WHEN** the fixture has a release note without a ticket, and the test case expects one finding of `note-needs-fix` on its path
- **THEN** the test case passes

#### Scenario: Guest error in a classifier
- **WHEN** the call of `release-note-fixes` ends with the guest error `bad ticket table` for `/releases/1.4.md` of the fixture
- **THEN** the test case has a fault whose message names `release-note-fixes`, `team-facts` and `bad ticket table`, and it does not pass
