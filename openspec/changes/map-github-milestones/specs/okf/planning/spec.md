# Spec Delta

## ADDED Requirements

### Requirement: Counterparts of a milestone
WHERE a milestone has the field `maps_to`, the system SHALL read it as a list of addresses in which each one names a counterpart: the equivalent of the milestone on an outside platform. The system SHALL accept one address with no list, SHALL use two addresses of one counterpart as one, and SHALL keep an address of a platform that it does not know.

#### Scenario: One address
- **WHEN** a milestone has `maps_to: https://github.com/acme/billing/milestone/7`
- **THEN** the milestone has one counterpart

#### Scenario: Two repositories
- **WHEN** a milestone lists the addresses of one GitHub milestone in each of two repositories
- **THEN** the milestone has two counterparts, in the order of the document

#### Scenario: Two forms of one address
- **WHEN** a milestone lists `https://github.com/Acme/Billing/milestone/7` and `https://github.com/acme/billing/milestone/7/`
- **THEN** each view and command shows one counterpart

#### Scenario: Profile knows the field
- **WHEN** a workspace uses the profile `planning` and a milestone has a correct address in `maps_to`
- **THEN** validation reports no finding for the field

#### Scenario: Platform without a reader
- **WHEN** a milestone has an address of a platform that Mission Control cannot read
- **THEN** the address stays in the document and shows as a counterpart that Mission Control cannot read, and validation reports no finding for it

#### Scenario: Declared kind of milestone
- **WHEN** a workspace declares `Release Gate` as a subclass of `Milestone` and a document of that type has `maps_to`
- **THEN** the document has the counterparts, and the rule for an address applies to it

### Requirement: A mapping is optional
The system SHALL treat a milestone with no counterpart as complete. The planning rules SHALL report no finding because a milestone has no counterpart.

#### Scenario: Milestone with no outside platform
- **WHEN** a milestone has an owner and one condition, and has no field `maps_to`
- **THEN** the planning rules report no finding for it

#### Scenario: Empty field
- **WHEN** a milestone has `maps_to: []` or the field with no value
- **THEN** the milestone has no counterpart, and the planning rules report no finding

### Requirement: Form of an address
WHERE the profile `planning` is in use, the system SHALL report `milestone-invalid-mapping`, with the severity warning, for each entry of `maps_to` that is not an `https` address with a host and a path and with no user name or password.

#### Scenario: Title in place of an address
- **WHEN** a milestone has `maps_to: Sprint 12`
- **THEN** the system reports `milestone-invalid-mapping` at the line of `maps_to`, and the milestone has no counterpart

#### Scenario: Correct and wrong entry
- **WHEN** a list has one correct address and one text that is not an address
- **THEN** the system reports the text, and the milestone has the counterpart of the correct address
