# Spec Delta

## ADDED Requirements

### Requirement: Mockups travel with the change

WHEN a caller loads, imports or exports an OpenSpec change, the OpenSpec profile SHALL preserve files in its `mockups/` directory as assets, including Markdown handoffs, for active and archived changes.

#### Scenario: A handoff links to a local preview

- **WHEN** a change contains a Markdown handoff beside an HTML mockup
- **THEN** import and export keep both files byte for byte with their relative link intact
