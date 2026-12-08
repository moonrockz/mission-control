# Spec Delta

## ADDED Requirements

### Requirement: Containment facts in validation
WHEN the command validates a document of a live change of the OpenSpec tree, the command SHALL give the resource view of that document the containment fact that the server gives it, from the same function of the path, with the identifier of the live intent item as its value and with the built-in origin. The command SHALL give no containment fact to a document of an archived change.

#### Scenario: Pack rule that selects the containment fact
- **WHEN** a pack that the configuration names has a rule that selects `member-of` with the identifier of the live change `add-status` and requires the field `owner`, and `proposal.md` of `add-status` has no field `owner`
- **THEN** `mission-control kb validate openspec` reports the finding on `proposal.md`, and the scorecard of `proposal.md` in the server has the same finding

#### Scenario: Document of an archived change
- **WHEN** the command validates a document of an archived change with the same pack
- **THEN** the rule does not select the document
