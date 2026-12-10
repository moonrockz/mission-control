# Spec Delta

## ADDED Requirements

### Requirement: Extensions in a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL run the rules and the classifier rules of the pack on the fixture with the source of extensions that the caller gives, with the rules at their default severities and weights. The library SHALL give the comparison of the test case the findings of each rule of the pack, also the findings of its extension checks.

#### Scenario: Extension check that gives the expected finding
- **WHEN** the pack `rules/notes.yaml` has the rule `release-note-fix-has-ticket` with `extension: team-checks`, a test case expects one finding of that rule on `/releases/1.4.md`, and the source gives a call port of `team-checks` that gives that finding
- **THEN** the comparison has no missing and no unexpected finding, and the test case passes

#### Scenario: Pack that names no extension
- **WHEN** a caller runs a test case of a pack that names no extension, with a source of extensions and without one
- **THEN** the two runs give equal outcomes, and the library asks the source no question

### Requirement: Call ports of a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL ask the source for new call ports for that test case, one for each extension that the pack names. The library SHALL use no call port of a test case for a different test case.

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-checks` gives in each reply one finding whose message is the number of its earlier requests, and a pack has two test cases, each with one release note
- **THEN** the finding of each test case has the message `0`, in each order of the two test cases

### Requirement: Order of the calls of a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL make the calls of the extension classifiers and of the extension checks in the order of a validation with a rule plan of the capabilities `okf/extension-classifiers` and `okf/extension-checks`. WHEN a caller runs the same test case two times with equal fixtures, the library SHALL make equal requests in the same order.

#### Scenario: Two runs
- **WHEN** a caller runs a test case with the release notes `1.3`, `1.4` and `1.5` two times, with a test double that records each request
- **THEN** the two records are equal, and the requests of each record have the order of the paths of the release notes

### Requirement: Extension fault in a rule pack test case
IF an extension that a rule pack test case uses is unavailable or has no declaration, a call of an extension fails or gives a reply that is not valid, a classifier of the pack fails, or the host stops a call port, THEN the library SHALL give the test case one fault for each cause, with a message that names the extension and the cause, and SHALL NOT give it the result passed.

#### Scenario: Program without a host
- **WHEN** a test case of `rules/notes.yaml` expects no finding, and `team-checks` is unavailable because the program has no host
- **THEN** the test case has one fault with the message ``the extension `team-checks` is unavailable: the program has no extension host``, and it does not pass

#### Scenario: Call that reaches a limit
- **WHEN** the call of `team-checks` for `/releases/1.5.md` of the fixture reaches the instruction limit
- **THEN** the test case has one fault whose message names `/releases/1.5.md`, `team-checks` and the instruction limit, and it does not pass

#### Scenario: Fault and a missing finding
- **WHEN** `team-checks` is unavailable, and the test case expects one finding of `release-note-fix-has-ticket`
- **THEN** the outcome has the fault and lists that finding as missing
