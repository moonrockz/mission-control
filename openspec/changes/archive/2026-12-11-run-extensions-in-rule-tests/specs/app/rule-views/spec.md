# Spec Delta

## ADDED Requirements

### Requirement: Extensions in the tests of a rule pack
WHEN the server runs a test case of a rule pack that names an extension, the server SHALL load that extension with the declarations of the committed project configuration and the permit that the program gave, SHALL use the Rego classifier limits of its rule plans, and SHALL read the file of each such extension at most one time for a request.

#### Scenario: Test case of an extension check
- **WHEN** the program gave the permit `allow`, the committed `mission-control.toml` declares `team-checks`, and the one test case of `rules/notes.yaml` expects the finding that `team-checks` gives on `/releases/1.4.md`
- **THEN** the reply gives `rules/notes.yaml` one passed test and no error

#### Scenario: Server without the permit
- **WHEN** the program gave the permit `deny`, and the one test case of `rules/notes.yaml` expects no finding
- **THEN** the server reads no content of the file of `team-checks`, the reply gives `rules/notes.yaml` one test with an error and no passed test, and the reply has a problem that names the fixture and the permit

#### Scenario: Classifier limits of the server
- **WHEN** the server has a limit of Rego classifier steps that a Rego classifier of `rules/notes.yaml` goes above in its fixture
- **THEN** the reply counts that test as an error, as the scorecard of the same document has the failed classifier

### Requirement: Tests of a rule that the configuration turns off
WHEN the configuration turns off a rule with an extension check and the server runs a test case of its pack, the server SHALL run that rule and SHALL read the file of its extension, because a test case runs the pack alone.

#### Scenario: Turned-off rule in a test case
- **WHEN** the committed `mission-control.toml` has `disable = ["release-note-fix-has-ticket"]`, and the one test case of `rules/notes.yaml` expects the finding of that rule on `/releases/1.4.md`
- **THEN** the server reads the content of the file of `team-checks`, and the reply gives `rules/notes.yaml` one passed test

### Requirement: Extension fault in the tests of a rule pack
IF a test case of a rule pack has an extension fault, THEN the server SHALL count that test case as an error and not as passed or failed, and the reply SHALL have a problem that names the fixture and gives the message for each fault. The reply SHALL have each equal problem one time.

#### Scenario: Call that reaches a limit
- **WHEN** the call of `team-checks` for `/releases/1.5.md` of the fixture `fixtures/open` reaches the instruction limit
- **THEN** the reply counts that test as an error, and has a problem that names `fixtures/open` and gives the message ``/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit``

#### Scenario: Two test cases on one fixture
- **WHEN** two test cases of `rules/notes.yaml` name the fixture `fixtures/open`, and `team-checks` is unavailable
- **THEN** the reply counts two tests as errors, and has one problem that names `fixtures/open` and the reason

#### Scenario: More than eight faults
- **WHEN** the guest of `team-checks` reports an error for each of the 20 release notes of the fixture `fixtures/many`
- **THEN** the reply has 8 problems with the messages of the first 8 release notes and one problem `12 more faults`, each naming `fixtures/many`

#### Scenario: Server without a host
- **WHEN** the server has no extension host, as in the desktop app
- **THEN** the reply counts each test case of `rules/notes.yaml` as an error, with a problem that says that the program has no extension host

### Requirement: Limit of the extension loads of a request
The server SHALL apply to each `read_rule_plan` request a limit of 32 extension loads, where one load is one extension for one test case, and SHALL count no load for a test case whose fixture fails or has no bundle, or whose pack has no admitted extension. WHEN a test case needs more loads than remain, the server SHALL run no later test case of a pack that names an extension, and SHALL give such a test case the result not run because a limit was reached.

#### Scenario: Limit of four loads
- **WHEN** the limit is 4, `rules/notes.yaml` names `team-facts` and `team-checks` and has three test cases, and no other pack names an extension
- **THEN** the reply gives `rules/notes.yaml` the results of two test cases and one test that did not run because of the limit, and names the tests of `rules/notes.yaml` as omitted work

#### Scenario: Fixture that cannot be read
- **WHEN** the limit is 1, and the first test case of `rules/notes.yaml` names a fixture that does not exist and the second names a fixture that exists
- **THEN** the reply counts the first test as an error and runs the second test

#### Scenario: Pack without an extension after the limit
- **WHEN** the limit stopped the tests of `rules/notes.yaml`, and `rules/decisions.yaml` names no extension and has six test cases
- **THEN** the reply gives `rules/decisions.yaml` six passed tests
