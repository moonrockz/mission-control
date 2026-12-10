# resource/extension-kits Specification

## Purpose

Give a team that writes an extension in TypeScript, Scala or Python the types and the functions of the extension contract. The team writes a handler from a typed request to a typed reply, and the kit gives the export, the encoding and the report of an error. Each kit reads the conformance fixtures of the contract in its tests, and one example extension in each language shows that the three kits give equal replies.

The examples use the example extension `release-notes`. It gives the outline of a text with the media type `text/x-team-notes`, the facts of the classifier rule `release-note-fixes` and the findings of the rule `release-note-fix-has-ticket`.

## ADDED Requirements

### Requirement: Guest kits of the repository
The repository SHALL have one guest kit for each of the languages TypeScript, Scala and Python, in the folders `kits/typescript`, `kits/scala` and `kits/python`. Each guest kit SHALL implement one version of the extension contract, and SHALL name that version in its README and in the name of each export that it gives.

#### Scenario: Version of the Scala kit
- **WHEN** a person reads `kits/scala/README.md`
- **THEN** the file names version 1 of the contract and the exports `outline_v1`, `classify_v1` and `check_v1`

#### Scenario: No dependency on a different kit
- **WHEN** a team copies only the folder `kits/typescript` into its repository
- **THEN** the team can build an extension with the Extism JavaScript kit and that folder, and needs no other folder of this repository

### Requirement: Function of an export
Each guest kit SHALL have one function for each of the exports `outline_v1`, `classify_v1` and `check_v1`. WHEN Mission Control calls an export that an extension made with that function, the guest kit SHALL read the request, SHALL give it to the handler of the extension as a typed value, and SHALL write the value that the handler returns as the reply.

#### Scenario: Outline handler in TypeScript
- **WHEN** an extension gives the outline function of the TypeScript kit a handler, and Mission Control calls `outline_v1` with the media type `text/x-team-notes` and the text `Fixes\nNo crash on start.`
- **THEN** the handler gets a value with that media type and that text, and the reply is the JSON document of the outline that the handler returns

#### Scenario: Check handler in Python
- **WHEN** an extension has a function `check_v1` at the top level of its module, with the export mark of the Extism Python kit, that gives the check function of the Python kit a handler, and Mission Control calls `check_v1` for the rule `release-note-fix-has-ticket` with the targets `0.0` and `0.1`
- **THEN** the handler gets a value with that rule name, the view and the two targets

#### Scenario: Extension with one function
- **WHEN** an extension uses only the outline function of a kit
- **THEN** its module has the export `outline_v1`, and has no export `classify_v1` and no export `check_v1`

### Requirement: Reply in the encoding of the contract
The guest kit SHALL write a reply as one JSON document in UTF-8 that has no null value, SHALL write each case of a union in the wrapper form of the contract, and SHALL write only the keys that the contract defines.

#### Scenario: Part without a title
- **WHEN** a handler returns a part with the kind paragraph and no title
- **THEN** the reply has the kind `"Paragraph"` for that part, and the part has no key `title`

#### Scenario: Section with a level
- **WHEN** a handler returns a part with the kind section and the level 2
- **THEN** the reply has the kind `{"Section": {"level": 2}}` for that part

#### Scenario: Finding without points
- **WHEN** a check handler returns a finding with a message and no points
- **THEN** the finding object of the reply has the key `message` and no key `points`

#### Scenario: Value with a key that the contract does not define
- **WHEN** a handler of the TypeScript kit returns a part object that also has the property `color`, which the types of the kit do not have
- **THEN** the part of the reply has no key `color`

### Requirement: Request that a kit cannot read
IF the bytes of a request are not a request of the contract version of the guest kit, THEN the guest kit SHALL report an error of the guest that names the export and the key, and SHALL NOT call the handler.

#### Scenario: Text that is a number
- **WHEN** a caller calls `outline_v1` of an extension of the Scala kit with the request `{"media_type": "text/x-team-notes", "text": 5}`
- **THEN** the call has the cause guest error, its message names `outline_v1` and `text`, and the handler did not run

### Requirement: Error of a handler
IF a handler raises an error, THEN the guest kit SHALL report an error of the guest whose message has the message of that error, and SHALL write no reply.

#### Scenario: Error in a TypeScript handler
- **WHEN** an outline handler throws an error with the message `line 3: no heading`
- **THEN** the call has the cause guest error, and its message has the text `line 3: no heading`

#### Scenario: Next call after an error
- **WHEN** a handler raises an error for one request, and Mission Control calls the same export again with a valid request
- **THEN** the second call gives the reply of the handler

### Requirement: Positions in code points
The TypeScript kit and the Scala kit SHALL each have a function that gives the code point index of a UTF-16 index of a text, and a function that gives the text between two code point indexes. IF an index is in the middle of a surrogate pair or is outside the text, THEN the function SHALL raise an error that names the index. The Python kit SHALL use the index of a text of Python, which counts code points.

#### Scenario: Character outside the basic plane
- **WHEN** an extension asks the TypeScript kit for the code point index of the UTF-16 index 3 of the text `a😀b`
- **THEN** the answer is 2

#### Scenario: Text between two code point indexes
- **WHEN** an extension asks the Scala kit for the text of `a😀b` from the code point index 1 to the code point index 2
- **THEN** the answer is `😀`

#### Scenario: Index in the middle of a pair
- **WHEN** an extension asks the TypeScript kit for the code point index of the UTF-16 index 2 of the text `a😀b`
- **THEN** the kit raises an error that names the index

#### Scenario: Index after the end of the text
- **WHEN** an extension asks the Scala kit for the code point index of the UTF-16 index 9 of the text `a😀b`, which has 4 UTF-16 code units
- **THEN** the kit raises an error that names the index 9

### Requirement: Conformance fixtures in the tests of a kit
The tests of each guest kit SHALL read each fixture file of `kits/contract/v1/`. For each fixture, the tests SHALL read the request with the types of the kit. For each fixture that has the key `reply` and whose expected result is not an error, the tests SHALL read the reply with the types of the kit, SHALL write it again, and SHALL fail when the two JSON values are not equal. The tests SHALL read no key of a fixture except `request`, `reply` and `expected`.

#### Scenario: New fixture
- **WHEN** a person adds a fixture file to `kits/contract/v1/check/`
- **THEN** the tests of each kit read that file with no change of a test

#### Scenario: Case that a kit does not have
- **WHEN** a fixture has a reply with the part kind `{"Section": {"level": 2}}`, and the Python kit writes that kind as `"Section"`
- **THEN** the tests of the Python kit fail and name the fixture file

#### Scenario: Fixture with an expected error
- **WHEN** a fixture has a reply with an unknown key and the expected result of an error
- **THEN** the tests of a kit read only the request of that fixture

#### Scenario: Fixture with a reply in bytes
- **WHEN** a fixture has the key `reply_base64` with bytes that are not valid UTF-8, the key `limits` and no key `reply`
- **THEN** the tests of a kit read only the request of that fixture, and pass

### Requirement: Example extension in each language
The repository SHALL have the example extension `release-notes` in TypeScript, in Scala and in Python, with a handler for each of the three exports. The folder `kits/examples/release-notes/cases/` SHALL have case files, each with one export name, one request and one expected reply. For each case, the reply of each of the three modules SHALL be equal to the expected reply as a JSON value.

#### Scenario: Same outline in three languages
- **WHEN** the test calls `outline_v1` of the TypeScript module, of the Scala module and of the Python module with the request of the case `outline-fixes`
- **THEN** each of the three replies is equal to the expected reply of the case as a JSON value

#### Scenario: Character outside the basic plane in a case
- **WHEN** a case has a text with the character `😀` before a section, and the expected reply has the positions of that section in code points
- **THEN** the replies of the three modules are equal to the expected reply

#### Scenario: Module that gives a different finding
- **WHEN** the Scala module gives 3 points for a finding of the case `check-open-ticket`, and the expected reply has 2 points
- **THEN** the test fails and names the case and the Scala module

### Requirement: Example calls in two orders
WHEN the test of an example module calls the cases through one instance in the order of their names and through a second instance in the opposite order, the reply of each case SHALL be equal in the two orders.

#### Scenario: Handler that keeps a count
- **WHEN** a person changes a handler of the TypeScript example so that it adds the number of earlier calls to each message
- **THEN** the test of the TypeScript module fails and names the first case with different replies

### Requirement: Example modules through the host
The test task SHALL load each example module through the host of the native release form with the default limits of an extension, and SHALL read each reply with the reader of Mission Control for that export.

#### Scenario: Reply that the reader refuses
- **WHEN** the Python module writes a fact object with the key `range` for a case
- **THEN** the test fails for that case with the error of the classifier reply reader

#### Scenario: Module above a default limit
- **WHEN** an example module needs more than 64 MiB of memory to answer a case
- **THEN** the test fails for that case with the cause memory limit

### Requirement: Systems that build a module
The task `test:extension-kits` SHALL build and test the TypeScript module and the Scala module on Linux, on macOS and on Windows, and the Python module on Linux and on macOS. WHEN the task runs on Windows, it SHALL report a skip for the Python module that names the tool without a released build for Windows and the CI job that gives the result, and SHALL run the unit tests of the Python kit. IF a build tool of a kit does not start on a different system, THEN the task SHALL fail.

#### Scenario: Run on Windows
- **WHEN** a developer runs `mise run test:extension-kits` on Windows, and each test passes
- **THEN** the output has the results of the TypeScript module, of the Scala module and of the unit tests of the Python kit, it has one skip that names `extism-py` and the job `test-extension-kits` of the smoke tests on Linux, and the task passes

#### Scenario: Run on Linux
- **WHEN** the job `test-extension-kits` of the smoke tests runs on Linux
- **THEN** the task builds and tests the three modules, and its output has no skip

#### Scenario: Tool that does not start on Linux
- **WHEN** `extism-py` does not start on Linux
- **THEN** the task fails and names the tool, and its output has no skip

### Requirement: Systems of the CI job for the kits
The CI workflow SHALL run the task `test:extension-kits` in the smoke tests, on each system of the smoke tests. The check `ci-ok` SHALL need the result of that task on Linux and on Windows.

#### Scenario: Scala module that fails only on Windows
- **WHEN** the Scala module gives a different reply on Windows for one case, in a pull request
- **THEN** the smoke tests fail on Windows, and `ci-ok` does not pass

#### Scenario: Failure on macOS
- **WHEN** the task fails only on macOS, in a pull request
- **THEN** the check of the smoke tests on macOS fails, and `ci-ok` can pass
