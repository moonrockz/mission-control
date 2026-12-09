# Spec Delta

## ADDED Requirements

### Requirement: Extensions that a rule plan uses
The library SHALL take, for a merge, a source of extensions from the caller, and SHALL record in the rule plan each extension that the plan uses, with the answer of the source for its name. The library SHALL give the recorded extensions in the order of their names.

#### Scenario: One extension that is loaded and one that is not
- **WHEN** a caller merges a rule plan that uses `team-notes` and `team-score`, with a source in which `team-notes` is loaded and `team-score` is unavailable because the program has no host
- **THEN** the rule plan records `team-notes` as loaded and `team-score` as unavailable with that reason, in this order

#### Scenario: Source without extensions
- **WHEN** a caller merges a rule plan with no source of extensions, and no rule source names an extension
- **THEN** the rule plan records no extension, and the plan is equal to the plan of the same merge before this capability had extensions

### Requirement: Call ports of a rule plan
The library SHALL ask the source for one call port for each pair of an extension and a rule layer that uses that extension in a rule plan. The library SHALL use a call port only for the calls of its rule layer in its rule plan.

#### Scenario: Policy root and a bundle use one extension
- **WHEN** a rule pack of the policy root and a rule pack of the bundle `design` each name `team-facts`, the guest counts its calls in its memory, and the library makes three calls for the pack of the bundle and then one call for the pack of the policy root
- **THEN** the guest of the call for the policy root counts one call

#### Scenario: Two rule plans
- **WHEN** a caller merges two rule plans that each use `team-facts` in the policy root, with one source
- **THEN** the library asks the source two times, and the calls of the second plan do not go through the call port of the first plan

#### Scenario: Extension that no rule layer uses
- **WHEN** the source has the declaration of `team-score`, and no rule layer of the plan uses it
- **THEN** the library asks the source no question about `team-score`

### Requirement: Scope of the extension calls of a rule plan
The library SHALL take, for a merge, an optional scope, which is a list of bundles. WHERE a rule plan has a scope, the library SHALL call an extension only for a document of a bundle of the scope. WHERE a rule plan has no scope, the library SHALL call an extension for each document that its rule or its classifier rule applies to.

#### Scenario: Knowledge of five bundles
- **WHEN** a caller validates a knowledge of five bundles one time for each bundle, each time with a rule plan whose scope is that bundle, and a rule of the policy root names an extension and selects one document of the bundle `ops`
- **THEN** the library calls the extension one time for that document, in the validation of the rule plan of `ops`

#### Scenario: Plan without a scope
- **WHEN** a caller validates a knowledge of two bundles with one rule plan without a scope, and a rule of the policy root names an extension and selects one document of each bundle
- **THEN** the library calls the extension two times

### Requirement: Extension of a rule plan that is unavailable
IF a rule plan uses an extension that is unavailable or that no declaration names, THEN the library SHALL report one `extension-unavailable` finding with the severity error on the configuration, which names the extension and the reason, SHALL use no result of that extension, and SHALL keep each other rule, classifier and structure provider of the plan. The library SHALL treat `extension-unavailable` as a rule of the merge itself.

#### Scenario: Program without a host
- **WHEN** a rule plan uses `team-notes`, and `team-notes` is unavailable because the program has no host
- **THEN** validation reports one `extension-unavailable` error finding that names `team-notes` and says that the program has no host, and reports each finding of each other rule

#### Scenario: Extension without a declaration
- **WHEN** a rule plan uses `team-links`, and no declaration names `team-links`
- **THEN** validation reports one `extension-unavailable` error finding that names `team-links` and says that no declaration names it

#### Scenario: One finding for many documents
- **WHEN** a rule plan uses an unavailable extension for 200 documents
- **THEN** validation reports one `extension-unavailable` finding for that extension, and not one for each document

### Requirement: Extension that the host stopped
WHEN a call of an extension ends with the stop cause, the library SHALL use no result of that call and SHALL report no finding for it. WHEN the rules of a rule plan ran, the library SHALL report one `extension-stopped` finding with the severity error on the configuration for each stopped call port of the plan, which names the extension, the rule layer and the reason. The library SHALL treat `extension-stopped` as a rule of the merge itself.

#### Scenario: Stop after four failed calls
- **WHEN** a rule of the policy root names `team-checks` and selects 500 documents, and the call reaches the instruction limit for each of the first four documents
- **THEN** the report has the finding of each of the four failed calls and one `extension-stopped` finding that names `team-checks`, the policy root and the failed calls, and it has no finding for a call of the other 496 documents

#### Scenario: Stop for the total time
- **WHEN** a call port reaches the limit for its total time after 60 documents of 200
- **THEN** the report has one `extension-stopped` finding that names the extension and the total time, and the findings that the extension gave for the first 60 documents

#### Scenario: Port that is not stopped
- **WHEN** three calls of a call port end with a limit and each other call gives a reply
- **THEN** the report has no `extension-stopped` finding
