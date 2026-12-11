# Spec Delta

## ADDED Requirements

### Requirement: Suggested term of a deprecated concept
WHEN the Prose Term Audit reports a label of a deprecated concept, the server SHALL give as the suggested term the concept that the deprecated concept names with `dcterms:isReplacedBy`. WHEN the deprecated concept has no `dcterms:isReplacedBy` statement, the server SHALL give the first concept that it names with `skos:related`. WHEN the deprecated concept has neither statement, the server SHALL give the deprecated concept itself.

#### Scenario: Replacement wins over a related concept
- **WHEN** the deprecated concept `Spec Delta` has `dcterms:isReplacedBy` with the concept `Requirements specification` and `skos:related` with the concept `Proposal`, and an OpenSpec document has the text `Spec Delta`
- **THEN** the finding for that document has the suggested term `Requirements specification`

#### Scenario: Dictionary from before this rule
- **WHEN** the deprecated concept `CC#` has only `skos:related` with the concept `C#`
- **THEN** the finding has the suggested term `C#`

#### Scenario: Deprecated concept without a replacement
- **WHEN** the deprecated concept `Sprint` has no `dcterms:isReplacedBy` and no `skos:related` statement
- **THEN** the finding has the suggested term `Sprint`

### Requirement: Replacement in more than one statement
IF a deprecated concept has more than one `dcterms:isReplacedBy` statement with an IRI, THEN the server SHALL give the replacement with the first IRI in the order of the dataset. The server SHALL ignore a `dcterms:isReplacedBy` statement whose object is not the IRI of a term of the dictionary.

#### Scenario: Replacement that is not a term
- **WHEN** a deprecated concept has `dcterms:isReplacedBy` with an IRI that no graph of the dictionary defines, and `skos:related` with the concept `C#`
- **THEN** the finding has the suggested term `C#`

### Requirement: One Prose Term Audit for the server and the command
WHEN the server audits the lines of an intent document, the server SHALL use the rules of the audit of `cli/dictionary` for the labels that it reports, and SHALL return one finding for each label of each document. The results of `list_workspace_dictionary` for a dictionary without `dcterms:isReplacedBy` statements SHALL be the same as before this requirement.

#### Scenario: Label on three lines
- **WHEN** an OpenSpec document has the non-preferred label `workflow state` on three lines
- **THEN** `list_workspace_dictionary` returns one finding for that label and that document, and `mission-control dictionary audit` of the same file returns three findings

#### Scenario: Scores do not change
- **WHEN** a workspace has a dictionary without `dcterms:isReplacedBy` statements, and a user opens it before and after the upgrade
- **THEN** the Prose Term Audit findings and the issues of the dictionary profile are the same
