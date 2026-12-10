# Spec Delta

## ADDED Requirements

### Requirement: Extensions in the tests of a rule pack
WHEN the server runs a test case of a rule pack that names an extension, the server SHALL load that extension with the declarations of the committed project configuration and the permit that the program gave, as for its rule plans, and SHALL read the file of each such extension at most one time for a request.

#### Scenario: Test case of an extension check
- **WHEN** the program gave the permit `allow`, the committed `mission-control.toml` declares `team-checks`, and the one test case of `rules/notes.yaml` expects the finding that `team-checks` gives on `/releases/1.4.md`
- **THEN** the reply gives `rules/notes.yaml` one passed test and no error

#### Scenario: Server without the permit
- **WHEN** the program gave the permit `deny`, and the one test case of `rules/notes.yaml` expects no finding
- **THEN** the server reads no content of the file of `team-checks`, the reply gives `rules/notes.yaml` one test with an error and no passed test, and the reply has a problem that names the fixture and the permit

### Requirement: Extension fault in the tests of a rule pack
IF a test case of a rule pack has an extension fault, THEN the server SHALL count that test case as an error and not as passed or failed, and the reply SHALL have one problem for each fault that names the fixture and gives the message of the fault.

#### Scenario: Call that reaches a limit
- **WHEN** the call of `team-checks` for `/releases/1.5.md` of the fixture `fixtures/open` reaches the instruction limit
- **THEN** the reply counts that test as an error, and has a problem that names `fixtures/open` and gives the message ``/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit``

#### Scenario: Server without a host
- **WHEN** the server has no extension host, as in the desktop app
- **THEN** the reply counts each test case of `rules/notes.yaml` as an error, with a problem that says that the program has no extension host

### Requirement: Limit of the extension test cases of a request
The server SHALL apply to each `read_rule_plan` request a limit on the number of test cases that call an extension, with the default 64. WHEN the limit stops a test case, the server SHALL run no later test case of a pack that names an extension, SHALL give each such pack the number of its tests that did not run with the reason that a limit was reached, and the reply SHALL name the omitted tests.

#### Scenario: Limit of two test cases
- **WHEN** the limit is 2, `rules/notes.yaml` has three test cases, and no other pack names an extension
- **THEN** the reply gives `rules/notes.yaml` the results of two test cases and one test that did not run because of the limit, and names the tests of `rules/notes.yaml` as omitted work

#### Scenario: Pack without an extension after the limit
- **WHEN** the limit stopped the tests of `rules/notes.yaml`, and `rules/decisions.yaml` names no extension and has six test cases
- **THEN** the reply gives `rules/decisions.yaml` six passed tests
