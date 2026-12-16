# Spec Delta

## ADDED Requirements

### Requirement: Planning classes in the intrinsic vocabulary
The intrinsic graph `urn:mc:dict:intrinsic` SHALL define `mc:Milestone` and `mc:Roadmap` as subclasses of `mc:Resource`, and `mc:Workstream` as a subclass of `mc:Effort`. Each class SHALL have a label and a description, and the graph SHALL define the property that says that an effort contributes to a milestone.

#### Scenario: Search for a planning term
- **WHEN** a user searches the data dictionary for `Milestone`
- **THEN** the result has the built-in class with its description and its relation to Effort

### Requirement: Workspace class with the name of a planning class
WHEN a document has the type text `Milestone`, `Roadmap` or `Workstream`, the system SHALL use the built-in type. IF a workspace declares a class with a built-in ancestor and one of these labels, THEN the system SHALL report that a built-in type has the label.

#### Scenario: Own class from before this version
- **WHEN** a workspace declares `acme:Workstream` with the label `Workstream` as a subclass of `mc:Effort` and has an effort of that kind in the ledger
- **THEN** validation reports `declared-type-invalid` for the label, and the recorded effort keeps its kind and its work

#### Scenario: Class of a different ontology
- **WHEN** a workspace declares a class with the label `Milestone` and with no built-in ancestor
- **THEN** validation reports nothing for the label, as for each other built-in name

#### Scenario: Class with an exact IRI
- **WHEN** a document gives the IRI of `acme:Workstream` as its type
- **THEN** the document has the declared type and not the built-in one
