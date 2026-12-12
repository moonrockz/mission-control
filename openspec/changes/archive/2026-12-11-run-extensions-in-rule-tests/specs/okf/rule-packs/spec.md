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
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL ask the source for new call ports for that test case, one for each extension that the admitted pack names. The library SHALL use no call port of a test case for a different test case.

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-checks` gives in each reply one finding whose message is the number of its earlier requests, and a pack has two test cases, each with one release note
- **THEN** the finding of each test case has the message `0`, in each order of the two test cases

#### Scenario: Source that counts its questions
- **WHEN** a pack names `team-facts` and `team-checks`, and a caller runs its two test cases with a source that counts its questions
- **THEN** the source gets four questions, two for each test case

### Requirement: Order of the calls of a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension, the library SHALL make the calls of the extension classifiers and of the extension checks in the order of a validation with a rule plan of the capabilities `okf/extension-classifiers` and `okf/extension-checks`. WHEN a caller runs the same test case two times with equal fixtures, the library SHALL make equal requests in the same order.

#### Scenario: Two runs
- **WHEN** a caller runs a test case with the release notes `1.3`, `1.4` and `1.5` two times, with a test double that records each request
- **THEN** the two records are equal, and the requests of each record have the order of the paths of the release notes

### Requirement: Rego classifier limits of a rule pack test case
WHEN a caller runs a test case of a rule pack that names an extension with host limits of Rego classifiers, the library SHALL apply those limits to each Rego classifier of the pack in that test case.

#### Scenario: Limit of steps of a classifier
- **WHEN** a pack names `team-checks` and has a Rego classifier that needs 5000 steps, and a caller runs its test case with a limit of 1000 steps for each classifier
- **THEN** the test case has a fault whose message names the classifier and the limit of steps, and it does not pass

### Requirement: Extension fault in a rule pack test case
IF an extension that a rule pack test case uses is unavailable or has no declaration, a call of an extension fails or gives a reply that is not valid, a classifier of the pack fails, the host stops a call port, or the rule plan refuses the pack, THEN the library SHALL give the test case one fault for each cause, with a message that names the cause, and SHALL NOT give it the result passed.

#### Scenario: Program without a host
- **WHEN** a test case of `rules/notes.yaml` expects no finding, and `team-checks` is unavailable because the program has no host
- **THEN** the test case has one fault with the message ``the extension `team-checks` is unavailable: the program has no extension host``, and it does not pass

#### Scenario: Call that reaches a limit
- **WHEN** the call of `team-checks` for `/releases/1.5.md` of the fixture reaches the instruction limit
- **THEN** the test case has one fault whose message names `/releases/1.5.md`, `team-checks` and the instruction limit, and it does not pass

#### Scenario: Pack that the rule plan refuses
- **WHEN** a pack has 65 rules with an extension check, and a test case of the pack expects no finding
- **THEN** the test case has one fault with the message of `rule-pack-invalid` that names the limit of 64 extension checks, the source gets no question, and the test case does not pass

#### Scenario: Fault and a missing finding
- **WHEN** `team-checks` is unavailable, and the test case expects one finding of `release-note-fix-has-ticket`
- **THEN** the outcome has the fault and lists that finding as missing

### Requirement: Number of the faults of a rule pack test case
WHERE a rule pack test case has more than 8 faults, the library SHALL give the first 8 faults in the order of the findings of the run and the number of the other faults.

#### Scenario: Guest error for twenty documents
- **WHEN** the guest of `team-checks` reports an error for each of the 20 release notes of a fixture
- **THEN** the test case has the faults of the first 8 release notes in the order of their paths and the number 12 of the other faults
