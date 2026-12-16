## ADDED Requirements

### Requirement: Optional setup assistance

WHEN a person starts, resumes or adds a repository in Home or interactive setup, the system SHALL offer Assist setup with manual entry, skip and exit available and require an explicit request with inspected source choices and an eligible read-only provider before sending selected evidence or optional work text.

#### Scenario: A first visit without a checkout

- **WHEN** the person has no repository or no eligible provider
- **THEN** setup explains unavailable choices, keeps applicable steps available and sends nothing automatically

#### Scenario: Narrow disclosure

- **WHEN** the person deselects the README and requests suggestions
- **THEN** the provider receives no README evidence, private paths, credentials or unrelated answers and has no checkout tools

### Requirement: Grounded checklist suggestions

WHEN a provider recommends an answer, the system SHALL show its selected evidence, resolve existing records first, ask about ambiguity and keep existing answers and deliberate clears intact.

#### Scenario: A charter with an untyped owner

- **WHEN** the selected Moonbase document names moonrockz and the selected README links that charter
- **THEN** setup offers the existing Studio product with its description, whole product or named component, and a separate Team, Organization or Decide later question without inferring membership or creating another product

#### Scenario: Missing catalog match

- **WHEN** the catalog has no matching product and the person supplies a product name
- **THEN** setup can draft a Studio product for separate document and location review

#### Scenario: Personal and repository scope

- **WHEN** selected facts support other steps
- **THEN** setup can suggest repository discovery, profile from verified identity, My teams and People & teams relationship review, Default persona from described responsibilities and supported Skills & factory choices without granting access or verifying identities

### Requirement: Review before draft and save

WHEN a person selects, dismisses, defers or edits suggestions in either client, the system SHALL preview the exact selected changes and their destinations, apply only those choices in memory and keep separate explicit save and file review gates.

#### Scenario: Cancel or discard a stale result

- **WHEN** the person cancels, evidence or answers change, or an answer fails validation
- **THEN** no invalid or late suggestion changes a draft, the person can retry or continue manually and prior progress survives

#### Scenario: Continue after review

- **WHEN** a person applies a product link and defers the owner
- **THEN** the draft shows the link, no directory change or file write occurs and only a later explicit save makes the link available to the other client
