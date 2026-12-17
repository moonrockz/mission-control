# Spec Delta

## ADDED Requirements

### Requirement: Declared kinds of effort
WHEN a user registers an effort with a kind that the workspace declares as a subclass of `mc:Effort`, the ledger SHALL record the IRI and the label of the kind and its nearest built-in ancestor. IF the kind is not declared, THEN the ledger SHALL refuse the registration and name the kinds that it accepts.

#### Scenario: Declared kind
- **WHEN** a workspace declares `Discovery Track` as a subclass of `mc:Effort` and a user registers an effort with that kind
- **THEN** each ledger report shows the effort with the kind `Discovery Track`

#### Scenario: Spelling mistake
- **WHEN** a user registers an effort with the kind `Epik`, which no file declares
- **THEN** the ledger records nothing, and the message names `Epic` and the declared kinds

### Requirement: Recorded kinds stay readable
WHEN the ledger reads a recorded effort, the ledger SHALL give the kind as it was recorded, also when the declaration is changed or removed. IF a record has a kind that this version does not know, THEN the ledger SHALL keep its text and read the other records.

#### Scenario: Declaration is removed
- **WHEN** a user removes the declaration of `Discovery Track` after an effort with that kind was registered
- **THEN** the report still shows the effort with the kind `Discovery Track`

#### Scenario: Records of an earlier version
- **WHEN** the ledger reads a record that v0.18.0 wrote with the kind `FeaturePush`
- **THEN** the effort has the kind `FeaturePush`, and its links and history are complete

#### Scenario: Kind of a later version
- **WHEN** the ledger reads a record whose kind is an unknown text or an unknown constructor
- **THEN** the report shows the effort with that kind, and the other records of the project are complete

#### Scenario: Damaged declared kind
- **WHEN** the ledger reads a record with a declared kind that has no IRI
- **THEN** the ledger reports a corrupt record and does not show it as an unknown kind

### Requirement: Identity of an effort
WHEN a link or an observation names an effort that the project registered, the ledger SHALL use the kind of the registration in the new record. IF the given kind is not the kind of the registration, THEN the ledger SHALL refuse the record and name the registered kind. The identity of a declared kind SHALL be its IRI.

#### Scenario: Label changes after the registration
- **WHEN** a user registers the effort `E1` with the kind `Discovery Track`, changes the label of that class to `Research Track`, and links a work item to `effort:Research Track:E1`
- **THEN** the progress of `E1` counts the work item, and the report still shows `Discovery Track`

#### Scenario: Link after the declaration is removed
- **WHEN** a user removes the declaration and links a work item to `effort:Discovery Track:E1`
- **THEN** the ledger accepts the link and the progress of `E1` counts it

#### Scenario: Wrong kind
- **WHEN** the effort `E1` is an `Epic` and a user links a work item to `effort:sprint:E1`
- **THEN** the ledger records nothing, and the message says that `E1` is an `Epic`

### Requirement: Effort references with a declared kind
WHEN a user gives an effort as `effort:<kind>:<id>`, the command SHALL read the text after the last colon as the identifier and all text before it as the kind.

#### Scenario: Kind given as an IRI
- **WHEN** a user links a work item to `effort:urn:acme:track:E1`
- **THEN** the command reads the kind `urn:acme:track` and the identifier `E1`

### Requirement: Publication of declared kinds
IF the IRI, the label or the text of a kind has a private local path, THEN the ledger SHALL NOT publish the effort, or a link or observation that names it, and SHALL give the reason in the preview without the path.

#### Scenario: Private path in the IRI of a kind
- **WHEN** a user selects an effort whose declared kind has the IRI `file:///home/alice/private/track` for publication
- **THEN** the preview excludes the effort as a private path, and neither the preview nor the journal has the text of the IRI

#### Scenario: Kind with a public IRI
- **WHEN** a user publishes an effort whose kind has the IRI `https://acme.example/terms#DiscoveryTrack`
- **THEN** a second clone that reads the journal shows the effort with the same kind
