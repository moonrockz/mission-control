# Spec Delta

## ADDED Requirements

### Requirement: Extensions that a rule plan uses
The library SHALL take, for a merge, the set of extensions of the caller, and SHALL record in the rule plan each extension that the plan uses, with the answer of the set for its name. The library SHALL give the recorded extensions in the order of their names.

#### Scenario: One extension that is loaded and one that is not
- **WHEN** a caller merges a rule plan that uses `team-notes` and `team-score`, with a set in which `team-notes` is loaded and `team-score` is unavailable because the program has no host
- **THEN** the rule plan records `team-notes` as loaded and `team-score` as unavailable with that reason, in this order

#### Scenario: Set without extensions
- **WHEN** a caller merges a rule plan with no set of extensions, and no rule source names an extension
- **THEN** the rule plan records no extension, and the plan is equal to the plan of the same merge before this capability had extensions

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
