# Spec Delta

## ADDED Requirements

### Requirement: Containment facts in validation
WHEN the command validates a document of a live change of the OpenSpec tree, the command SHALL give the resource view of that document the containment fact that the server gives it, from the same function of the canonical identity of the workspace and the path in it, with the identifier of the live intent item as its value and with the built-in origin. The command SHALL give no containment fact to a document of an archived change.

#### Scenario: Pack rule that selects the containment fact
- **WHEN** the project configuration has `kb.use = ["openspec", "./rules/owner.yaml"]`, the pack `rules/owner.yaml` has a rule that selects `member-of` with the identifier of the live change `add-status` and requires the field `owner`, and `proposal.md` of `add-status` has no field `owner`
- **THEN** `mission-control kb validate openspec` reports the finding on `proposal.md`, and the scorecard of `proposal.md` in the server has the same finding

#### Scenario: Document of an archived change
- **WHEN** the command validates a document of an archived change that has no written field `member-of`, with the same pack
- **THEN** the rule does not select the document

#### Scenario: Same identifier in two checkouts
- **WHEN** two checkouts of one project are in two folders, and in each folder `kb validate openspec` and the server give the containment fact to `proposal.md` of `add-status`
- **THEN** in each folder the two values are the same identifier, and the identifiers of the two folders are different

### Requirement: Pack vocabulary in validation
WHEN the command validates a bundle, the command SHALL give each rule only the vocabulary that the library gives it for its permit (`Pack vocabulary that a rule counts` of `okf/rule-packs`). The command SHALL report a field that only a bundle pack defines for a rule of the policy root without the permit for the facts of lower layers.

#### Scenario: Root rule that used a bundle vocabulary
- **WHEN** `guide.md` of the bundle `team-x` has the key `audience`, only a pack of the bundle layer of `team-x` defines `audience` in its vocabulary, and a user runs `mission-control kb validate team-x`
- **THEN** the command reports `frontmatter-unknown-key` for `audience` on `guide.md`, which the release before this change did not report

#### Scenario: Pack rule with the profile of the command line
- **WHEN** the project configuration names only a pack with an error rule that selects `type: Change` and requires `owner`, a proposal has no frontmatter, and a user runs `mission-control kb validate openspec --use openspec`
- **THEN** the command reports the error of that rule on the proposal, as the release before this change does

### Requirement: Reads of the policy files in validation
WHEN the command makes a rule plan, the command SHALL check, before it reads a configuration file, a rule pack or a standalone Rego policy, that the file is a regular file of at most 2 MiB, that the real path of a source that a bundle layer names is in the bundle root, and that the real path of a source that a project file names is in the workspace root. The command SHALL load each source with the loader of `Rego classifier admission before reads` of `okf/rego-rules`.

#### Scenario: Bundle pack larger than the read limit
- **WHEN** a pack of the bundle layer of `docs` has 2200134 bytes and a valid rule, and a user runs `mission-control kb validate docs`
- **THEN** the command reads no content of the pack, reports `rule-pack-invalid` that names the pack and the limit, runs no rule of the pack, and the rule plan of the server for `docs` is the same

#### Scenario: Project pack outside the workspace
- **WHEN** `mission-control.toml` names `rules/team.yaml`, which is a symbolic link to a file outside the workspace
- **THEN** the command reads no content of that file and reports `rule-pack-invalid` that names the path

#### Scenario: Pack that the user file names
- **WHEN** the user file names a pack in the home folder of the person, and that pack is a regular file of 10 KiB
- **THEN** the command loads the pack
