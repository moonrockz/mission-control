# Spec Delta

## ADDED Requirements

### Requirement: Reviewed mapping of trial dictionary identifiers
WHEN a local dictionary graph defines a concept whose preferred label matches an installed standards bundle concept with a different identifier, the server and dictionary CLI SHALL recognize explicit `skos:exactMatch` mappings without deleting the local concept or altering untouched bytes, and SHALL report an unmapped ambiguous-label diagnostic when two concepts in local and standards graphs share a preferred label without an explicit mapping.

#### Scenario: Mapped trial concept clears ambiguity while keeping local term
- **WHEN** `.mission-control/dictionary/local.ttl` defines `local:capability` (`Capability`) with `skos:exactMatch governance:capability` alongside the installed governance bundle
- **THEN** both concepts remain loadable by their original identifiers, local file bytes are preserved, and no ambiguous-label diagnostic is emitted for `Capability`

#### Scenario: Unmapped duplicate label between local and standards graphs is diagnosed
- **WHEN** `.mission-control/dictionary/local.ttl` defines `local:risk-classification` (`Risk classification`) without a `skos:exactMatch` statement while the installed governance bundle defines `governance:risk-classification` (`Risk classification`)
- **THEN** the dictionary load reports an ambiguous-label diagnostic naming both identifiers and origins without deleting either term
