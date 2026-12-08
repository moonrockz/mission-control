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

### Requirement: Profile definitions in validation
WHEN the command validates a bundle, the command SHALL give each rule only the profile definitions that the library gives it for its permit (`Profile definitions that a rule counts` of `okf/rule-packs`). The command SHALL report a field that only a bundle pack defines for a rule of the policy root without the permit for the facts of lower layers.

#### Scenario: Root rule that used a bundle vocabulary
- **WHEN** `guide.md` of the bundle `team-x` has the key `audience`, only a pack of the bundle layer of `team-x` defines `audience` in its vocabulary, and a user runs `mission-control kb validate team-x`
- **THEN** the command reports `frontmatter-unknown-key` for `audience` on `guide.md`, which the release before this change did not report
