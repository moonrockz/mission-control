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
