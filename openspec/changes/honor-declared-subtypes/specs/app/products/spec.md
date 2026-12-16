# Spec Delta

## ADDED Requirements

### Requirement: Declared subtypes in the catalog
WHEN a client invokes `list_products`, the server SHALL list each resource of a declared subtype in the place of its built-in ancestor and SHALL give its exact type. The server SHALL give the exact type of products, suites, components, capabilities and requirements documents, also when they are archived. The UI SHALL show the label of the exact type.

#### Scenario: Enterprise suite in the catalog
- **WHEN** a workspace has a document with `type: Enterprise Suite`, a declared subclass of `mc:ProductSuite`
- **THEN** Products lists it with the suites and shows the label `Enterprise Suite`

#### Scenario: Capability and requirements of a declared subtype
- **WHEN** a suite has a requirements document and a capability, each with a type that the workspace declares
- **THEN** the reply gives the exact type of each of them, and the suite still has both

#### Scenario: Archived suite
- **WHEN** a user archives a document with `type: Enterprise Suite`
- **THEN** the archived entry has the kind `Suite` and the exact type `Enterprise Suite`

#### Scenario: Architectural kind of a component
- **WHEN** a component has the declared type `Data Pipeline` and `kind: service`
- **THEN** the reply has the exact type `Data Pipeline` and the component kind `service`

#### Scenario: Worker and in-process executor agree
- **WHEN** the pooled worker executor and the in-process executor read a workspace with declared subtypes
- **THEN** both return the same `WorkspaceProducts` reply

### Requirement: Edits keep the declared type
WHEN a user edits, archives, restores, deletes or recovers a resource of a declared subtype, the server SHALL apply the operation of its built-in ancestor and SHALL leave the `type` value of the document unchanged.

#### Scenario: Edit in Products Studio
- **WHEN** a user changes the owner of a document with `type: Enterprise Suite` in Products Studio and saves it
- **THEN** the file has the new owner and still has `type: Enterprise Suite`

#### Scenario: Recover from the bin
- **WHEN** a user moves that document to the bin and recovers it
- **THEN** the recovered file has the same bytes as before
