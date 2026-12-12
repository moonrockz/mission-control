# okf/extension-checks Specification

## Purpose

An extension check is the check of a rule of a rule pack that asks an extension for its findings. It lets a team write a check in a different programming language, with the libraries of the team, and lets a finding carry its own points for a score. This capability states the key of such a check, the calls, the request and the reply of the extension, the findings that the library makes, the limits and what the library does when the extension fails.

The examples use the rule pack `rules/notes.yaml` of the policy root, with the rule `release-note-fix-has-ticket`, which has the severity warning, the weight 8, the selector `{ type: Release Note, part: { type: Fix } }` and the check `extension: team-checks`. For a release note with two fixes, the extension gives this reply:

```json
{
  "findings": [
    { "part": "0.0", "message": "PAY-1042 is still open", "hint": "Close the ticket or move the fix.", "points": "2" },
    { "part": "0.1", "message": "the fix names no ticket" }
  ]
}
```

## Requirements

### Requirement: Extension check of a pack rule
The library SHALL accept in a rule of a YAML rule pack the check `extension`, with an extension name as its value. IF a rule has the key `extension` together with a different check, THEN the parse SHALL raise the error of more than one check, which names the rule. IF the value is not an extension name, THEN the parse SHALL raise a typed error that names the rule, the key and the line.

#### Scenario: Rule of the example
- **WHEN** a caller parses the rule pack of the example
- **THEN** the pack has the rule `release-note-fix-has-ticket` with an extension check that names `team-checks`

#### Scenario: Extension check and a Rego check
- **WHEN** a rule has both the key `extension` and the key `rego`
- **THEN** the parse raises an error that names the rule

#### Scenario: Value that is not an extension name
- **WHEN** a rule has `extension: Team Checks`
- **THEN** the parse raises an error that names the rule and `extension`

### Requirement: Use of an extension by a rule
Each active rule with an extension check in a rule plan SHALL be a use of its extension in that rule plan. IF that extension is unavailable or no declaration names it, THEN the rule SHALL report no finding, and the library SHALL run each other rule of the plan.

#### Scenario: Program without a host
- **WHEN** the plan has `release-note-fix-has-ticket`, and `team-checks` is unavailable because the program has no host
- **THEN** validation reports one `extension-unavailable` finding that names `team-checks`, and reports no finding of `release-note-fix-has-ticket`

#### Scenario: Rule that the configuration turns off
- **WHEN** the configuration turns off `release-note-fix-has-ticket`, and no other rule or classifier names `team-checks`
- **THEN** the rule plan does not use `team-checks`

### Requirement: Calls of an extension check
The library SHALL call the export `check_v1` of the extension one time for each document that the rule selects, and at most one time for a document and a rule in a validation. WHERE the rule has a part selector, the library SHALL call the export only for a document in which the rule selects one or more parts. WHERE the rule plan has a scope, the library SHALL call the export only for a document of a bundle of the scope.

#### Scenario: Document with two selected parts
- **WHEN** a release note has two parts of the type `Fix`
- **THEN** the library calls `check_v1` one time for that document

#### Scenario: Document without a selected part
- **WHEN** a release note has no part of the type `Fix`
- **THEN** the library makes no call for that document, and the rule reports no finding for it

#### Scenario: Document that the selector does not match
- **WHEN** a document has the type `Decision`
- **THEN** the library makes no call of `team-checks` for that document

#### Scenario: Plan of one bundle and a knowledge of five bundles
- **WHEN** a caller validates a knowledge of five bundles with a rule plan whose scope is the bundle `ops`, and the rule of the example selects one release note in each bundle
- **THEN** the library calls `check_v1` one time, for the release note of `ops`

### Requirement: Order of the calls of extension checks
The library SHALL make the calls of the extension checks of a validation in the order of the rules of the plan, and for one rule in the order of the bundles and the paths of the documents. WHEN a caller validates two times with equal knowledge, an equal rule plan and equal host limits, the library SHALL make equal requests in the same order.

#### Scenario: Two validations
- **WHEN** a caller validates the same three release notes with the same rule plan two times, with a test double that records each request
- **THEN** the two records are equal, and the requests of each record have the order of the paths of the release notes

### Requirement: Call port of an extension check
The library SHALL make each call of an extension check through the call port that the rule plan has for the extension and the rule layer that has the rule pack of the rule.

#### Scenario: Guest that keeps the facts of a bundle
- **WHEN** a rule of a pack of the bundle `ops` and a rule of a pack of the policy root each have an extension check that names `team-checks`, and the guest gives in each reply one finding whose message is the number of its earlier requests
- **THEN** the first finding of the rule of the policy root has the message `0`, also when the calls for the rule of `ops` came first

### Requirement: Extension check request
The request of `check_v1` SHALL be an object with the key `rule`, which has the name of the rule, and the key `view`, which has the document of the capability `okf/extension-classifiers` for one resource, with only the facts that the rule counts. WHERE the rule has a part selector, the request SHALL have the key `targets` with the keys of the selected parts in the order of the outline. The library SHALL write the request with the request rules of the capability `resource/extensions`.

#### Scenario: Request of the example
- **WHEN** the rule of the example selects the parts `0.0` and `0.1` of a release note
- **THEN** the request has `"rule": "release-note-fix-has-ticket"`, the view of that release note and `"targets": ["0.0", "0.1"]`

#### Scenario: Rule without a part selector
- **WHEN** a rule has `select: { type: Release Note }` and an extension check
- **THEN** the request has no key `targets`

#### Scenario: Fact that the rule does not count
- **WHEN** a classifier of the bundle `ops` gives a part the fact `type: Fix`, and the rule of the example, in the policy root, has no permit to count the facts of lower layers
- **THEN** that part is not a target, and no part of the view in the request has that fact

#### Scenario: Problem fact of a classifier
- **WHEN** a classifier failed for the document, and the full resource has a fact with the key `classifier-problem`
- **THEN** the view in the request has no fact with the key `classifier-problem`

#### Scenario: Line with a surrogate that is not in a pair
- **WHEN** a line of a selected release note has a surrogate that is not in a pair, on each of the four targets
- **THEN** the bytes of the request are valid UTF-8, the request has U+FFFD in the place of that surrogate, and the program does not stop

### Requirement: Data that an extension check request does not have
The request of `check_v1` SHALL NOT have the path or the identifier of the document, a different document, the links of the knowledge, the weight of the rule, the origin of a fact or a time.

#### Scenario: Equal documents at two paths
- **WHEN** the release notes `/releases/1.4.md` and `/archive/1.4.md` have equal text and equal facts that the rule counts
- **THEN** the two requests have equal bytes

#### Scenario: Weight that a bundle layer sets
- **WHEN** the bundle layer of `design` sets the weight of the rule to 4, and the rule selects a document of `design` and a document of a different bundle with equal text and equal facts
- **THEN** the two requests have equal bytes

### Requirement: Extension check reply
The library SHALL read the reply of `check_v1`, with the encoding rules of the capability `resource/extensions`, as an object with the key `findings`, which has a list of finding objects. Each finding object SHALL have the key `message`, and can have the keys `part`, `line`, `hint` and `points`. WHERE the rule has a part selector, each finding object SHALL have the key `part` with the key of one of the targets of the request.

#### Scenario: Reply of the example
- **WHEN** the extension gives the reply of the example for a release note in which the part `0.0` starts on line 6 and the part `0.1` starts on line 8
- **THEN** the rule reports two findings for that release note: one on the part `0.0` and line 6 with the message `PAY-1042 is still open`, its hint and 2 points, and one on the part `0.1` and line 8 with the message `the fix names no ticket`, no hint and no points

#### Scenario: Reply without a finding
- **WHEN** the extension gives the reply `{ "findings": [] }`
- **THEN** the rule reports no finding for that document

### Requirement: Findings of an extension check
The library SHALL make one finding for each finding object, with the name and the effective severity of the rule, the document of the call as its subject, and the message, the hint, the part and the points of the object. WHERE a finding object has the key `line`, the finding SHALL have that line. WHERE a finding object has a part with a range of text and no line, the finding SHALL have the line where the part starts. The library SHALL read no rule name, no severity and no document from a reply.

#### Scenario: Severity of the rule
- **WHEN** the configuration sets the severity of `release-note-fix-has-ticket` to error, and the extension gives the reply of the example
- **THEN** the two findings have the severity error

#### Scenario: Line inside a part
- **WHEN** a finding object has `"part": "0.0"` and `"line": 8`, and the part `0.0` has the lines 6 to 9
- **THEN** the finding has the part `0.0` and the line 8

#### Scenario: Finding on a document
- **WHEN** a rule without a part selector gets a finding object with only the key `message`
- **THEN** the finding has the path of the document, no part and no line

### Requirement: Equal finding objects of a reply
WHEN two finding objects of one reply give equal findings, the library SHALL make one finding for them.

#### Scenario: Two equal finding objects
- **WHEN** a reply has two finding objects with the part `0.0`, the message `PAY-1042 is still open` and 2 points, the second also has `"line": 6`, and the part `0.0` starts on line 6
- **THEN** the rule reports one finding for that release note, on the part `0.0` and line 6 with 2 points

### Requirement: Report that does not depend on the order of a reply
The report of a validation SHALL be equal for two replies of an extension check that have the same finding objects in a different order.

#### Scenario: Two findings that differ only in the hint
- **WHEN** a reply has two finding objects with the same part, the same line and the same message, one with the hint `a` and one with the hint `b`, and a second validation gets the two objects in the other order
- **THEN** the two reports are equal, with the finding of the hint `a` before the finding of the hint `b`

### Requirement: Extension check reply that is not valid
IF the reply of `check_v1` breaks an encoding rule of the capability `resource/extensions`, is not an object with only the key `findings`, or has one or more finding objects that are not valid, THEN the library SHALL make no finding from that reply.

#### Scenario: One finding object that is not valid
- **WHEN** a reply has two finding objects, and the second has an empty message
- **THEN** the rule reports no finding of that reply, also not the finding of the first object

#### Scenario: Second key in the reply
- **WHEN** a reply is `{ "findings": [], "score": 90 }`
- **THEN** the rule reports no finding of that reply, and the failure names the key `score`

#### Scenario: Reply that is nested too deep
- **WHEN** the value of `findings` in a reply is a list that is nested 2000000 levels deep, on each of the four targets
- **THEN** the rule reports no finding of that reply, the failure names the limit of 128 levels, and the program does not stop

### Requirement: Finding object that is not valid
The library SHALL treat a finding object as not valid WHEN it has an unknown key, a `part` that the outline does not have or that is not a target of a rule with a part selector, a `line` that the document does not have, that is outside its part or that is for a part with a selector in a named scheme, or `points` that are not the text of a points value.

#### Scenario: Part that is not a target
- **WHEN** the request has `"targets": ["0.0", "0.1"]`, and a finding object has `"part": "0.2"`
- **THEN** the rule reports no finding of that reply for the document

#### Scenario: Points as a number
- **WHEN** a finding object has `"points": 2`
- **THEN** the rule reports no finding of that reply for the document

#### Scenario: Points above the limit of a points value
- **WHEN** a finding object has `"points": "250"`
- **THEN** the rule reports no finding of that reply for the document

#### Scenario: Severity in a reply
- **WHEN** a finding object has the key `severity`
- **THEN** the rule reports no finding of that reply for the document, and the failure names the key `severity`

#### Scenario: Line for a part in a named scheme
- **WHEN** a finding object has `"part": "0"` and `"line": 2`, and the part `0` has a selector in the scheme `office.selector/1`
- **THEN** the rule reports no finding of that reply for the document, and the failure names the key `line`

### Requirement: Text of a finding object
The library SHALL treat a finding object as not valid WHEN its `message` or its `hint` is empty, has more than 2000 code points, or has a control character, which is a code point from U+0000 to U+001F or from U+007F to U+009F.

#### Scenario: Message with a line break
- **WHEN** a finding object has the message `ok` + a line break + `error: the build failed`
- **THEN** the rule reports no finding of that reply for the document, and the failure names the key `message`

#### Scenario: Hint with an escape character
- **WHEN** a finding object has a hint with the code point U+001B
- **THEN** the rule reports no finding of that reply for the document, and the failure names the key `hint`

#### Scenario: Message of 2000 code points outside the basic plane
- **WHEN** a finding object has a message of 2000 times the code point U+1F600
- **THEN** the finding object is valid

### Requirement: Extension check limits
The library SHALL refuse a reply of `check_v1` of more than 4194304 bytes or with more than 10000 finding objects, as a reply that is not valid. The library SHALL admit into one rule plan, in the order of the plan, at most 64 rules with an extension check. IF a rule pack makes the plan go above this count, THEN the library SHALL refuse that rule pack with a `rule-pack-invalid` finding that names the rule pack and the limit.

#### Scenario: Too many finding objects
- **WHEN** a reply has 10001 finding objects
- **THEN** the rule reports no finding of that reply, and the failure names the limit of 10000 findings

#### Scenario: Sixty-fifth rule
- **WHEN** the rule packs of the policy root have 64 rules with an extension check, and a rule pack of a bundle has one more
- **THEN** the library refuses the rule pack of the bundle with a `rule-pack-invalid` finding that names the limit of 64 extension checks, and the 64 rules of the policy root run

### Requirement: Extension check failure
IF the call of an extension check ends with a call error that is not the stop cause, or the reply is not valid, THEN the library SHALL report one finding with the severity error and the name of the rule, on the rule pack of the rule, with a message that names the document, the extension and the cause, SHALL make no other finding from that call, and SHALL run the rule for each other document and each other rule.

#### Scenario: Instruction limit for one document
- **WHEN** the call of `team-checks` reaches the instruction limit for `/releases/1.4.md` and gives the reply of the example for `/releases/1.5.md`
- **THEN** the report has one error finding of `release-note-fix-has-ticket` on `rules/notes.yaml` that names `/releases/1.4.md`, `team-checks` and the instruction limit, and the two findings for `/releases/1.5.md`

#### Scenario: Error of the guest
- **WHEN** the guest reports the error `ticket table is absent`
- **THEN** the report has one error finding of the rule on `rules/notes.yaml` whose message has `ticket table is absent`

#### Scenario: Failure of a scoring rule in a scorecard
- **WHEN** the rule of the example fails for each of ten documents with an error of the guest
- **THEN** no target loses points for these failures, and each scorecard of the plan has one rule problem that names `release-note-fix-has-ticket` and `rules/notes.yaml`

### Requirement: Extension check and a stopped call port
IF the call of an extension check ends with the stop cause, THEN the rule SHALL report no finding for that document and no finding for that call, and the library SHALL run each other rule of the plan.

#### Scenario: Stop after four failed calls
- **WHEN** the rule of the example selects 500 release notes, and the call reaches the instruction limit for each of the first four
- **THEN** the report has four error findings of the rule on `rules/notes.yaml`, one `extension-stopped` finding that names `team-checks`, and no finding of the rule for the other 496 release notes

### Requirement: Extension check in a rule pack test case
WHEN a test case of a rule pack runs a rule with an extension check, the library SHALL call the extension for each document of the fixture that the rule selects, and SHALL give the comparison each finding that the reply gives, with the name of the rule, the path and the line. IF such a call fails or its reply is not valid, THEN the test case SHALL have a fault with the message of the failure, and the comparison SHALL NOT count that failure as a finding.

#### Scenario: Two fixes of a release note
- **WHEN** the fixture has `/releases/1.4.md` with the open ticket `PAY-1042` in the first fix and no ticket in the second fix, and the test case expects the two findings of `release-note-fix-has-ticket` on that path
- **THEN** the test case passes

#### Scenario: Guest error
- **WHEN** the guest reports the error `ticket table is absent` for `/releases/1.5.md` of the fixture
- **THEN** the test case has a fault whose message is `/releases/1.5.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent`, and it does not pass
