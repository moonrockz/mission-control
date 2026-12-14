# Conformance fixtures of the extension contract

An extension is a WebAssembly module that Mission Control calls for an outline, for facts or for findings. The contract of such a call is the capability `resource/extensions`, and the library `moonrockz/resource/extension` has its code.

This folder has the fixtures of the contract. A fixture is one case of a call: the request, the reply, and the result that the reader of Mission Control gives for that reply. The tests of Mission Control run each fixture. A guest kit for a different language reads the same files in its own tests, so one set of cases tests the host side and each guest side.

## Layout

| Folder | Call | Export |
| --- | --- | --- |
| `v1/outline/` | The outline of one resource. | `outline_v1` |
| `v1/classify/` | The facts of one document for one classifier rule of a rule pack. | `classify_v1` |
| `v1/check/` | The findings of one document for one rule of a rule pack. | `check_v1` |

The number in the folder name is the contract version. A later version gets a new folder, and the files of an earlier version do not change.

## Form of a fixture

A fixture is a JSON object in UTF-8 with LF line ends. It has these keys and no other key:

| Key | Value |
| --- | --- |
| `document` | Only in `v1/classify/` and `v1/check/`, where each fixture has it: the text of the document that the request is for. Mission Control makes the request from this text. |
| `request` | The request, as a JSON value. Each fixture has it. |
| `reply` | The reply, as a JSON value. A fixture has this key or the next one, and not the two. |
| `reply_base64` | The exact bytes of the reply in Base64, for a case that a JSON value cannot hold: bytes that are not UTF-8, a byte order mark, a key that an object has two times, a null value, a nesting that is too deep, a number in a form that a JSON writer changes (`0.0`, `1e1`), or an exact number of bytes. |
| `limits` | Only in `v1/outline/`, and optional. The limits of the reader for this case: an object with the keys `bytes`, `parts` and `depth`, each optional. Without a key, the reader has the default limit: 4194304 bytes, 50000 parts and a depth of 32. |
| `expected` | The result of the reader: `{"Outline": [...]}` in `v1/outline/`, `{"Facts": [...]}` in `v1/classify/`, `{"Findings": [...]}` in `v1/check/`, or `{"Error": "..."}`. Each fixture has it. |

The file name has lower-case letters, digits and hyphens, with a letter first, and then `.json`.

### Expected outline

`{"Outline": [...]}` has one text for each part of the outline, in the order of the document. A part inside a different part comes after it. The text of a part is:

```text
KEY KIND SELECTOR
KEY KIND SELECTOR "TITLE"
```

- `KEY` is the part key, which the library makes from the order of the parts: `0`, `0.0`, `1`.
- `KIND` is `Section N`, `Heading N`, `Paragraph`, `List`, `ListItem`, `Table`, `CodeBlock`, `Quote` or `Custom NAME`, where `N` is the level.
- `SELECTOR` is `START-END` for a range in code points, or `SCHEME:VALUE` for a value in a named scheme.
- `"TITLE"` is there only for a part with a title.

### Expected facts

`{"Facts": [...]}` has one text for each fact that Mission Control adds to the view of the document. A view has its facts as a set, so the list is in the order of the view and not in the order of the reply. The text of a fact is:

```text
PART KEY "VALUE"
PART START-END KEY "VALUE"
```

- `PART` is the key of the part of the fact.
- `START-END` is there only for a fact about a range inside the part. The numbers are code points of the document.
- `KEY` and `"VALUE"` are the key and the value of the fact.

A reply is all of its facts or none: one fact object that is not valid gives an error and no fact.

### Expected findings

`{"Findings": [...]}` has one text for each finding that the rule of the request reports for the document. The list is in the order of the report, and not in the order of the reply. The text of a finding is:

```text
PART LINE POINTS "MESSAGE"
PART LINE POINTS "MESSAGE" "HINT"
```

- `PART` is the key of the part of the finding, or `-` for a finding on the document.
- `LINE` is the line of the finding, or `-` for a finding without a line. For a finding object with a part and no line, Mission Control gives the line where the part starts. A part with a selector in a named scheme has no line.
- `POINTS` is the points of the finding object, or `-` for a finding object without points. A scorecard gives such a finding the weight of its rule.
- `"MESSAGE"` and `"HINT"` are the message and the hint of the finding object. `"HINT"` is there only for a finding object with a hint.

A finding has the name and the severity of its rule, and the path of the document of the request. A reply does not give them, so the text does not have them.

A reply is all of its findings or none: one finding object that is not valid gives an error and no finding.

### Expected error of an outline

`{"Error": "..."}` has the name of the error of the reader and then its values, with a space before each value:

| Text | Cause |
| --- | --- |
| `TooManyBytes BYTES LIMIT` | The reply has more bytes than the limit. |
| `NotUtf8` | The reply is not valid UTF-8. |
| `NotJson` | The reply is not one JSON document. |
| `NestedTooDeep LIMIT` | The arrays and the objects of the reply are nested more than 128 deep. |
| `NullValue PLACE` | A value is `null`. |
| `WrongValue PLACE KIND` | A value is not an `Object`, an `Array`, a `Text` or an `Integer`, as the place needs. |
| `UnknownKey PLACE KEY` | An object has a key that the contract version does not define. |
| `MissingKey PLACE KEY` | An object does not have a key that it must have. |
| `UnknownCase PLACE NAME` | A kind or a selector has a case name that the contract version does not define. |
| `WrongCaseForm PLACE` | A case is not the text of its name or an object with its name as the one key. |
| `TooManyParts LIMIT` | The reply has more parts than the limit. |
| `PartsTooDeep PLACE LIMIT` | The parts are nested deeper than the limit. |
| `InvalidRange PLACE START END RULE` | A range breaks the rule `NegativeStart` or `EndBeforeStart`. |
| `InvalidSchemeName PLACE NAME RULE` | The name of a selector scheme breaks the rule `Empty` or `InvalidCharacter`. |
| `InvalidOutline RULE KEY` | The parts break an outline rule: `InvalidLevel`, `EmptyCustomKind`, `MissingSectionTitle`, `UnexpectedTitle`, `RangePastTextEnd`, `RangeOutsideParent` or `RangeOutOfOrder`. `KEY` is the part key. `InvalidLevel` also has the level after the key. |

`PLACE` is the place of the value in the reply, such as `$.parts[1].kind`.

### Expected error of a classify call

In `v1/classify/`, `{"Error": "..."}` has the cause of the refusal as text. It is the last part of the message of the finding `rego-classifier-failed`, after the name of the rule, the path of the rule pack and the name of the extension. For example: ``unknown part `9` ``.

### Expected error of a check call

In `v1/check/`, `{"Error": "..."}` has the cause of the refusal as text. It is the last part of the message of the error finding that the rule reports on its rule pack, after the path of the document, the bundle and the name of the extension. For example: ``the reply has the key `score`, which the contract does not have``.

## What a kit does with a fixture

- A kit reads the `request` of each fixture with its reader of a request.
- For a fixture with `reply` and an expected outline, a kit writes that outline with its writer and compares the result with `reply` as JSON values. The order of the keys and the white space are not a part of the contract.
- For a fixture with `reply` and expected facts, a kit writes those facts with its writer of a classify reply and compares the result with `reply` as JSON values. The order of the fact objects in the list `facts` is not a part of the contract, so a kit compares the two lists as sets.
- For a fixture with `reply` and expected findings, a kit reads the reply with its types of a check reply, writes it again, and compares the result with `reply` as JSON values. The expected findings have the line that Mission Control gives to a finding on a part, so a kit does not write a reply from them.
- A kit does not read `reply_base64`. Its writer cannot make such bytes.
- A kit does not read `document`. Its text is in the lines of the request.
- A fixture with an expected error is a case for the reader of Mission Control. A kit that also has a reader of a reply can use it.

## Scenarios

Each fixture of `v1/outline/` has one scenario of the capability `resource/extensions`. The test file `tests/resource-extension-acceptance/fixtures_wbtest.mbt` has the list of the files and their scenarios.

Two fixtures are smaller than their scenarios, because a fixture of some megabytes helps no kit:

- `nesting-over-the-limit.json` has 129 nested arrays. The scenario "Two million nested arrays" has 2000000. The limit of 128 is the same.
- `too-many-parts.json` gives the limit of 3 parts and has 4 parts. The scenario "Too many parts" has 50001 parts and the default limit.

The acceptance feature of the same test folder and the unit tests of the library run the two scenarios with their full size.

Each fixture of `v1/classify/` has a scenario or a requirement of the capability `okf/extension-classifiers`. The test file `tests/okf-acceptance/classify_fixtures_wbtest.mbt` has the list. For each fixture, the test makes a rule plan with one classifier rule of the extension, gives the document to the plan, and compares the request that the extension gets with `request` and the result with `expected`.

- `nesting-over-the-limit.json` of this folder also has 129 nested arrays. The unit tests of `moonrockz/mission-control-knowledge/packs` run the scenario "Value that is nested too deep" with 2000000.
- `key-two-times.json` has the key `facts` two times. The reader takes the last value, as it does for an outline.

Each fixture of `v1/check/` has a scenario or a requirement of the capability `okf/extension-checks` or `okf/rule-packs`. The test file `tests/okf-acceptance/check_fixtures_wbtest.mbt` has the list. For each fixture, the test makes a rule plan with one rule that has an extension check, validates the document with the plan, and compares the request that the extension gets with `request` and the findings of the rule with `expected`.

The request of a fixture states its rule:

- A request with `targets` is a request of the rule of the example, which selects each part of the type `Fix` in a release note.
- A request without `targets` is a request of the same rule without its part selector. Only such a rule can report a finding on the document.
- A request with a part that has no `start` is for a document whose outline comes from a provider: `line-for-a-part-in-a-named-scheme.json` and `part-in-a-named-scheme.json`. The part has a selector in the scheme `office.selector/1`, so it has no range of text and no lines. The test gives the plan such a provider, because no text gives this outline.

Three fixtures need a note:

- `nesting-over-the-limit.json` of this folder also has 129 nested arrays. The unit tests of `moonrockz/mission-control-knowledge/packs` run the scenario "Reply that is nested too deep" with 2000000.
- `key-two-times.json` has the key `findings` two times. The reader takes the last value.
- `two-findings-that-differ-in-the-hint.json` has the hint `b` before the hint `a` in its reply, and the expected findings have the hint `a` first.

The scenarios "Too many finding objects" and "Message of 2000 code points outside the basic plane" have no fixture, because a fixture of that size helps no kit. The unit tests of the library and the acceptance feature of `tests/okf-acceptance` run them.

## Change of a fixture

Run `mise run extension:fixtures` after each change of a file in this folder. The task writes the fixtures of `v1/outline/` into `tests/resource-extension-acceptance/fixtures.generated.mbt`, because a pure test has no file system on each target. The tests of `v1/classify/` and `v1/check/` read their files, so they run on the native and the JavaScript targets. `mise run validate` fails when the generated file is old or when a file of the three folders does not have the form of a fixture.
