# Spec Delta

## ADDED Requirements

### Requirement: Reviewed mapping of trial dictionary identifiers
WHEN a local dictionary graph and an installed standards graph define concepts with the same case-folded preferred label and different IRIs, the server and dictionary CLI SHALL recognize `skos:exactMatch` (equivalent) and `owl:differentFrom` (explicitly distinct) statements without deleting local concepts, SHALL preserve mapping predicates during `add_dictionary_concept` upserts, and SHALL report unmapped pairs via a non-fatal `ambiguities` list so `show`, `add`, and `format` exit 0.

#### Scenario: Mapped or distinct same-label terms clear ambiguity
- **WHEN** `.mission-control/dictionary/local.ttl` links `local:capability` via `skos:exactMatch governance:capability` and links `role:reviewer` via `owl:differentFrom governance:reviewer` alongside `moonrockz/governance`
- **THEN** both local and standards concepts remain loadable by their original identifiers, `dictionary show`, `add`, and `format` exit 0, and neither pair appears in `ambiguities`

#### Scenario: Unmapped duplicate label is reported without blocking CLI commands
- **WHEN** a local dictionary defines `role:reviewer` (`Reviewer`) and `moonrockz/governance` defines `governance:reviewer` (`Reviewer`) with neither `skos:exactMatch` nor `owl:differentFrom`
- **THEN** `list_workspace_dictionary` includes an entry in `ambiguities` naming both IRIs and origins, and `dictionary show`, `add`, and `format` still succeed with exit code 0

#### Scenario: Upserting a local concept preserves existing mapping triples
- **WHEN** `add_dictionary_concept` updates `Capability` in `.mission-control/dictionary/local.ttl` where `local:capability` already has `skos:exactMatch governance:capability`
- **THEN** the saved Turtle retains the `skos:exactMatch` statement alongside the updated definition
