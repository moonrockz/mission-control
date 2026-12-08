# Spec Delta

## MODIFIED Requirements

### Requirement: Classifiers of the server
The server SHALL make the view with the structure provider, metadata facts, built-in classifiers, and each classifier of the rule plan of the document. The server SHALL give type `Purpose` to each level-2 Markdown section titled `Purpose`, without letter case. WHEN the document is in `openspec/`, the server SHALL also use the OpenSpec profile classifiers with the project lexicon.

#### Scenario: Requirement of a main specification
- **WHEN** a client invokes `read_resource_view` for `openspec/specs/app/gates/spec.md`, which has the requirement `Score floor`
- **THEN** the reply has a part with the facts `type: Requirement` and `name: Score floor`

#### Scenario: Markdown file outside the OpenSpec tree
- **WHEN** a client invokes `read_resource_view` for `docs/runbook.md`
- **THEN** the reply has the sections and the blocks of the document as parts, and no part has a fact from the OpenSpec profile

#### Scenario: Purpose section of a guide
- **WHEN** a client invokes `read_resource_view` for `docs/guide.md`, which has the heading `## purpose`
- **THEN** the part of that section has the fact `type: Purpose`

#### Scenario: Team classifier of the rule plan
- **WHEN** the committed project configuration names a rule pack with a classifier rule that gives the fact `type: Step` to each list item, and a client invokes `read_resource_view` for `docs/runbook.md`
- **THEN** the reply has the fact `type: Step` on each list item part with the origin of the policy root
