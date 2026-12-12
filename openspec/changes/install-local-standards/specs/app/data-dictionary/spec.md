# Spec Delta

## ADDED Requirements

### Requirement: Shared engineering vocabulary
WHEN a workspace loads its dictionary, the server and the dictionary CLI SHALL expose source code and product capability as intrinsic resource classes and each locked vocabulary as a distinct read-only graph with its publisher, version and origin.

#### Scenario: Common terms across languages
- **WHEN** MoonBit and Scala 3 projects install the governance vocabulary
- **THEN** both clients resolve the same identifiers for Capability, Reviewer, RACI assignment, participation rule, separation of duties, risk classification and independence assurance level offline

#### Scenario: Files outside the vocabulary
- **WHEN** a bundle declares a vocabulary and a Turtle file as documentation
- **THEN** only the vocabulary supplies terms

#### Scenario: Invalid snapshot
- **WHEN** a locked vocabulary changes on disk
- **THEN** both clients report a problem and exclude the changed terms

### Requirement: Consumer extensions and conflicts
WHEN a workspace extends a shared term, the dictionary SHALL retain the original definition and the origin of the extension. IF definitions for the same identifier disagree, THEN the dictionary SHALL report both origins and prevent silent replacement.

#### Scenario: Local term with the same label
- **WHEN** a local role and a governance concept share the label Reviewer with different identifiers
- **THEN** a user can distinguish the two by identifier and origin and edit only the local term

#### Scenario: Local mapping
- **WHEN** a project links a local concept to a shared term and updates the bundle
- **THEN** the local concept and mapping retain their bytes

#### Scenario: Conflicting definition
- **WHEN** a local file gives an installed term identifier a different definition
- **THEN** the conflict names both sources and a lookup cannot silently choose one
