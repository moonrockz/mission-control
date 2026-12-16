# Spec Delta

## ADDED Requirements

### Requirement: Declared types in the validation
WHEN a user runs `mission-control kb validate` in a workspace, the command SHALL use the declared types of that workspace and SHALL give the same findings about a resource as the server. The command SHALL report each ambiguous or circular declaration as a warning with the path of its file.

#### Scenario: Same result as the server
- **WHEN** a workspace declares `Enterprise Suite` and has a document of that type without a charter
- **THEN** the command and the Problems panel both report `product-missing-charter` for that document

#### Scenario: Bundle outside a workspace
- **WHEN** a user validates a bundle folder that is in no workspace
- **THEN** the command uses the RDF files of that bundle only
