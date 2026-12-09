# Conformance fixtures of the extension contract

An extension is a WebAssembly module that Mission Control calls for an outline, for facts or for findings. The contract of such a call is the capability `resource/extensions`, and the library `moonrockz/resource/extension` has its code.

This folder has the fixtures of the contract. A fixture is one case of a call: the request, the reply, and the result that the reader of Mission Control gives for that reply. The tests of Mission Control run each fixture. A guest kit for a different language reads the same files in its own tests, so one set of cases tests the host side and each guest side.

## Layout

| Folder | Call | Export |
| --- | --- | --- |
| `v1/outline/` | The outline of one resource. | `outline_v1` |

The number in the folder name is the contract version. A later version gets a new folder, and the files of an earlier version do not change.

## Form of a fixture

A fixture is a JSON object in UTF-8 with LF line ends. It has these keys and no other key:

| Key | Value |
| --- | --- |
| `request` | The request, as a JSON value. Each fixture has it. |
| `reply` | The reply, as a JSON value. A fixture has this key or the next one, and not the two. |
| `reply_base64` | The exact bytes of the reply in Base64, for a case that a JSON value cannot hold: bytes that are not UTF-8, a byte order mark, a key that an object has two times, a null value, a nesting that is too deep, a number in a form that a JSON writer changes (`0.0`, `1e1`), or an exact number of bytes. |
| `limits` | Optional. The limits of the reader for this case: an object with the keys `bytes`, `parts` and `depth`, each optional. Without a key, the reader has the default limit: 4194304 bytes, 50000 parts and a depth of 32. |
| `expected` | The result of the reader: `{"Outline": [...]}` or `{"Error": "..."}`. Each fixture has it. |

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

### Expected error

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

## What a kit does with a fixture

- A kit reads the `request` of each fixture with its reader of a request.
- For a fixture with `reply` and an expected outline, a kit writes that outline with its writer and compares the result with `reply` as JSON values. The order of the keys and the white space are not a part of the contract.
- A kit does not read `reply_base64`. Its writer cannot make such bytes.
- A fixture with an expected error is a case for the reader of Mission Control. A kit that also has a reader of a reply can use it.

## Scenarios

Each fixture has one scenario of the capability `resource/extensions`. The test file `tests/resource-extension-acceptance/fixtures_wbtest.mbt` has the list of the files and their scenarios.

Two fixtures are smaller than their scenarios, because a fixture of some megabytes helps no kit:

- `nesting-over-the-limit.json` has 129 nested arrays. The scenario "Two million nested arrays" has 2000000. The limit of 128 is the same.
- `too-many-parts.json` gives the limit of 3 parts and has 4 parts. The scenario "Too many parts" has 50001 parts and the default limit.

The acceptance feature of the same test folder and the unit tests of the library run the two scenarios with their full size.

## Change of a fixture

Run `mise run extension:fixtures` after each change of a file in this folder. The task writes the fixtures into `tests/resource-extension-acceptance/fixtures.generated.mbt`, because a pure test has no file system on each target. `mise run validate` fails when that file is old or when a file does not have the form of a fixture.
