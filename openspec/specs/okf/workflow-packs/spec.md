# okf/workflow-packs Specification

## Purpose

Let a team define a delivery workflow as data in a YAML workflow pack: the stages, the transitions and, for each stage, a contract of the artifact kinds that the stage requires and produces. The library merges packs from three layers, so that the workspace can only make a workflow stricter unless the policy root allows more, and it keeps the steps that set each item. The library gives each kind of a contract a status from artifact facts. The library does this without I/O, so the server, the CLI and the web UI can all use the same packs.

A workflow pack is not bound to one method. OpenSpec is one example. An artifact kind is an IRI, and by default a SKOS concept of the scheme `https://mission-control.local/ns/artifact-kind#`.

Running example: the pack `team-delivery` has the stage `propose`, which requires the kind `proposal` and produces the kinds `design` and `task-list`. The work item `add-status` has one fact of the kind `proposal` and no fact of the kind `task-list`. The contract of `propose` for `add-status` gives `proposal` the status `present` and `task-list` the status `missing`.

```yaml
workflow: team-delivery
initial: propose
stages:
  - id: propose
    label: Propose
    requires:
      - kind: proposal
    produces:
      - kind: design
      - kind: task-list
        by: team:delivery
  - id: done
    label: Done
transitions:
  - from: propose
    to: done
```

## Requirements

### Requirement: Workflow pack parsing
The library SHALL parse a workflow pack from YAML text whose top level is a mapping with the key `workflow`, which gives the name of the workflow. The library SHALL do this without I/O. IF the text is not valid YAML, has a key that the format does not have, has one key two times in one mapping, or has a value of the wrong form, THEN the parse SHALL raise a typed error that gives the line and the problem.

#### Scenario: Definition with two stages
- **WHEN** a caller parses the pack of the running example
- **THEN** the result is a definition with the name `team-delivery`, the initial stage `propose`, the stages `propose` and `done`, and one transition from `propose` to `done`

#### Scenario: Text that is not YAML
- **WHEN** a caller parses a text that is not valid YAML
- **THEN** the parse raises a typed error with a line and a problem

#### Scenario: Key that the format does not have
- **WHEN** a caller parses a pack with the top-level key `stagez`
- **THEN** the parse raises a typed error that names `stagez` and its line

#### Scenario: Key two times in one mapping
- **WHEN** a caller parses a change pack whose mapping `score-floor` has `overridable: false` on line 5 and `overridable: true` on line 6
- **THEN** the parse raises a typed error that names `overridable` and line 6

#### Scenario: Pack without a name
- **WHEN** a caller parses a mapping without the key `workflow`
- **THEN** the parse raises a typed error that names the key `workflow`

### Requirement: Title and description of a pack
The library SHALL read the optional keys `title` and `description` of a pack and the optional key `label` of a stage as text. WHEN a pack has no title, the library SHALL give the name of the workflow as its title. WHEN a stage has no label, the library SHALL give the identifier of the stage as its label.

#### Scenario: Pack with a title
- **WHEN** a caller parses a pack with `workflow: lid-v1` and `title: Linked-Intent Development v1`
- **THEN** the title of the workflow is `Linked-Intent Development v1`

#### Scenario: Pack and stage without a title and a label
- **WHEN** a caller parses a pack with `workflow: team-delivery`, no title, and the stage `done` without a label
- **THEN** the title of the workflow is `team-delivery`, and the label of the stage is `done`

### Requirement: Names of workflows and stages
The library SHALL accept as the name of a workflow and as the identifier of a stage only a text of 1 through 64 characters that starts with a lower-case letter from `a` through `z` and has only such letters, digits and hyphens. IF a name or an identifier does not have this form, or two stages of one pack have the same identifier, THEN the parse SHALL raise a typed error that names the text.

#### Scenario: Stage identifier with a space
- **WHEN** a caller parses a pack with a stage that has the identifier `Propose Stage`
- **THEN** the parse raises a typed error that names `Propose Stage`

#### Scenario: Two stages with one identifier
- **WHEN** a caller parses a pack with two stages that have the identifier `implement`
- **THEN** the parse raises a typed error that names `implement`

### Requirement: Definition of a workflow
A pack without the key `extends` SHALL be a definition, with the key `initial`, a list `stages` with at least one stage, and a list `transitions`. IF `initial` or an end of a transition names no stage of the pack, a transition has two equal ends, the list has one transition two times, or a stage cannot be reached from the initial stage, THEN the parse SHALL raise a typed error that names the stage.

#### Scenario: Transition to a stage that the pack does not have
- **WHEN** a caller parses a definition with a transition from `propose` to `review`, and the pack has no stage `review`
- **THEN** the parse raises a typed error that names `review`

#### Scenario: Stage that cannot be reached
- **WHEN** a caller parses a definition with the initial stage `propose`, the stages `propose`, `done` and `audit`, and the one transition from `propose` to `done`
- **THEN** the parse raises a typed error that names `audit`

#### Scenario: Definition with one stage
- **WHEN** a caller parses a definition with the one stage `done`, the initial stage `done` and no transition
- **THEN** the result is a definition with one stage

### Requirement: Contract of a stage
The library SHALL read for each stage the optional lists `requires` and `produces`, which are the contract of the stage. Each entry SHALL have the key `kind`. IF an entry has no kind, or one list of a stage has one kind two times, THEN the parse SHALL raise a typed error that names the stage and the entry.

#### Scenario: Entry with a producer
- **WHEN** a caller parses the pack of the running example
- **THEN** the stage `propose` requires one kind and produces two kinds, and the entry of `task-list` has the producer team `delivery`

#### Scenario: Kind two times in one list
- **WHEN** a caller parses a stage whose list `requires` has the kind `proposal` two times
- **THEN** the parse raises a typed error that names the stage and `proposal`

#### Scenario: Kind in the two lists of one stage
- **WHEN** a caller parses a stage that requires the kind `design` and produces the kind `design`
- **THEN** the stage has the two entries, and the parse raises no error

### Requirement: Producer of an entry in a pack
The library SHALL read the optional key `by` of an entry as an OKF actor, which is the producer of the artifact. IF the text of `by` is empty or is not a valid OKF actor of the form `<scheme>:<id>` or `<producer>/<version>`, THEN the parse SHALL raise a typed error that names the stage, the entry and the text.

#### Scenario: Producer that is a team
- **WHEN** a caller parses an entry with `by: team:security`
- **THEN** the entry has the producer team `security`

#### Scenario: Producer that is empty
- **WHEN** a caller parses an entry with `by: ""`
- **THEN** the parse raises a typed error that names the stage and the entry

#### Scenario: Producer that is free text
- **WHEN** a caller parses an entry with `by: "security team"`
- **THEN** the parse raises a typed error that names the stage, the entry and `security team`

#### Scenario: Producer with a version
- **WHEN** a caller parses an entry with `by: review-agent/2`
- **THEN** the entry has the producer `review-agent` with the version `2`

### Requirement: Artifact kinds in a pack
The library SHALL read the kind of an entry as an IRI. WHEN the text of a kind has no scheme, the library SHALL resolve it as a local name in the namespace `https://mission-control.local/ns/artifact-kind#`. IF the text is not an absolute IRI and is not a local name of lower-case letters, digits and hyphens, THEN the parse SHALL raise a typed error that names the text.

#### Scenario: Local name
- **WHEN** a caller parses an entry with `kind: proposal`
- **THEN** the kind is the IRI `https://mission-control.local/ns/artifact-kind#proposal`

#### Scenario: Full IRI
- **WHEN** a caller parses an entry with `kind: https://example.org/kinds#risk-register`
- **THEN** the kind is the IRI `https://example.org/kinds#risk-register`

#### Scenario: Text that is not a kind
- **WHEN** a caller parses an entry with `kind: Task List`
- **THEN** the parse raises a typed error that names `Task List`

### Requirement: Score floor of a pack
The library SHALL read the optional key `score-floor` of a pack, with a whole number `value` from 0 through 100 and the optional mark `overridable`. WHEN a definition has no score floor, the library SHALL use the value 85 without the mark. IF the value is not a whole number from 0 through 100, THEN the parse SHALL raise a typed error that names the value.

#### Scenario: Score floor with the mark
- **WHEN** a caller parses a definition with `score-floor: { value: 90, overridable: true }`
- **THEN** the definition has the score floor 90 with the mark `overridable`

#### Scenario: Definition without a score floor
- **WHEN** a caller parses the pack of the running example
- **THEN** the definition has the score floor 85 without the mark `overridable`

#### Scenario: Score floor out of range
- **WHEN** a caller parses a pack with `score-floor: { value: 150 }`
- **THEN** the parse raises a typed error that names `150`

### Requirement: Stage that is off
The library SHALL read the optional key `enabled` of a stage, which is `true` when the key is absent. WHILE a stage is off, the effective workflow SHALL list the stage as off and SHALL have no transition with that stage as an end. For each transition into a stage that is off, the effective workflow SHALL have a bypass transition from the start of that transition to each stage that is on and that the definition reaches from the stage through stages that are off.

#### Scenario: Security stage that is off
- **WHEN** a definition has the transitions `propose` to `security` and `security` to `implement`, and the stage `security` has `enabled: false`
- **THEN** the effective workflow has the transition `propose` to `implement`, has no transition to or from `security`, and lists `security` as off

#### Scenario: Security stage that is on
- **WHEN** the same definition has `enabled: true` for `security`
- **THEN** the effective workflow has the transitions `propose` to `security` and `security` to `implement`

#### Scenario: Two stages in sequence that are off
- **WHEN** a definition has the transitions `a` to `b`, `b` to `c` and `c` to `d`, and the stages `b` and `c` are off
- **THEN** the effective workflow has the one transition `a` to `d`

### Requirement: Initial stage that is off in a definition
IF the initial stage of a definition is off, THEN the parse SHALL raise a typed error that names the stage.

#### Scenario: Initial stage that is off
- **WHEN** a caller parses a definition whose initial stage has `enabled: false`
- **THEN** the parse raises a typed error that names the stage

### Requirement: Order of the transitions of an effective workflow
The effective workflow SHALL list its transitions in the order of the stages of their starts and, for one start, in the order of the transitions of the definition. A bypass transition SHALL have the place of the transition into the stage that is off, and the bypass transitions of one such transition SHALL be in the order of the stages of their ends. The effective workflow SHALL have no transition with two equal ends, and SHALL have each transition one time, at its first place.

#### Scenario: Bypass that would give a transition with two equal ends
- **WHEN** a definition has the transitions `review` to `rework` and `rework` to `review`, and the stage `rework` is off
- **THEN** the effective workflow has no transition from `review` to `review`

#### Scenario: Bypass that would give one transition two times
- **WHEN** a definition has the transitions `a` to `b`, `a` to `c` and `b` to `c`, in that order, and the stage `b` is off
- **THEN** the effective workflow has the transition `a` to `c` one time

#### Scenario: Stage that is off with two ends
- **WHEN** a definition has the stages `a`, `gate`, `b` and `c` in that order, the transitions `a` to `gate`, `gate` to `c` and `gate` to `b`, in that order, and the stage `gate` is off
- **THEN** the effective workflow has the transitions `a` to `b` and `a` to `c`, in that order

#### Scenario: Bypass at the place of the first transition
- **WHEN** a definition has the transitions `review` to `security`, `review` to `propose` and `security` to `implement`, in that order, and the stage `security` is off
- **THEN** the effective workflow has the transitions `review` to `implement` and `review` to `propose`, in that order, and the next stage of `review` is `implement`

#### Scenario: Same result for the same input
- **WHEN** a caller merges the same packs and the same settings two times
- **THEN** the two effective workflows are equal, with their transitions in the same order

### Requirement: Change packs
A pack with the key `extends` SHALL be a change pack of the named workflow. A change pack SHALL accept a score floor, an optional `model` policy hook, and, per stage by identifier, `requires`, `produces`, `waive: true`, `enabled`, `overridable`, `steps`, `roles`, `remove-roles`, `workflows`, `remove-workflows`, and `model`. IF a change pack has `initial`, `transitions`, or a stage `label`, THEN the parse SHALL raise a typed error that names the key.

#### Scenario: Change pack that adds a requirement
- **WHEN** a caller parses a pack with `workflow: team-strict`, `extends: team-delivery` and the stage `propose` with the entry `kind: owner-approval` in `requires`
- **THEN** the result is a change pack of `team-delivery` with one added entry for `propose`

#### Scenario: Change pack with transitions
- **WHEN** a caller parses a pack with the keys `extends` and `transitions`
- **THEN** the parse raises a typed error that names `transitions`

#### Scenario: Waiver in a definition
- **WHEN** a caller parses a definition with an entry that has `waive: true`
- **THEN** the parse raises a typed error that names the entry

#### Scenario: Change pack that adds a role and a nested workflow
- **WHEN** a caller parses a change pack that extends `product-lifecycle-v1` and adds `security-reviewer` in `roles` and `standard-flow` in `workflows` on stage `deliver`
- **THEN** the result is a change pack of `product-lifecycle-v1` with the added role and nested workflow for stage `deliver`

### Requirement: Order and permits of the layers
The library SHALL merge a workflow in this order: the definition of the selected workflow, which is the preset layer, then each eligible change pack of the policy root in the order in which the caller gives them, then each change pack of the chain of the selected workflow from the definition to the selected pack, then each setting of the workspace layer. The library SHALL apply a pack that has two places in this order only at its first place.

#### Scenario: Policy pack that is also in the chain
- **WHEN** the policy root gives the change pack `org-policy`, which extends `openspec-sdlc-v1`, the workspace pack `team-strict` extends `org-policy`, and a caller selects `team-strict`
- **THEN** the merge applies `org-policy` one time, with the permits of the policy root and before `team-strict`, and applies `team-strict` with the permits of the workspace layer

#### Scenario: Two policy packs
- **WHEN** the policy root gives the packs `floor-90` and `floor-95` in that order, each extends `openspec-sdlc-v1` and sets the score floor, and a caller selects `openspec-sdlc-v1`
- **THEN** the effective score floor is 95, and its steps have `floor-90` before `floor-95`

#### Scenario: Merge with no change pack
- **WHEN** a caller merges the definition `team-delivery` with no pack and no setting
- **THEN** the effective workflow has the stages, the entries and the transitions of the definition, and each step has the preset layer

### Requirement: Permits of the layers
Each change pack SHALL have the permits of its own layer, also when a pack of a different layer extends it. The policy root SHALL have the permit for each change of a contract, of a mark, of the score floor and of a stage that is not the initial stage.

#### Scenario: Policy root that waives an entry
- **WHEN** the definition `team-delivery` requires `proposal` in `propose` without the mark `overridable`, and a change pack of the policy root waives that entry
- **THEN** the effective workflow has the entry with the state `waived`, and the step of the policy root has the result `applied`

#### Scenario: Workspace pack that a policy pack extends
- **WHEN** the workspace pack `team-strict` extends `openspec-sdlc-v1` and waives an entry without the mark, the policy pack `org-policy` extends `team-strict`, and a caller selects `team-strict`
- **THEN** the merge refuses the waiver of `team-strict`, because that pack has the permits of the workspace layer

### Requirement: Change to a stage that the definition does not have
IF a change of a pack or of a setting names a stage that the definition of the selected workflow does not have, THEN the library SHALL make no change and SHALL report a `workflow-change-not-applied` problem that names the stage and the source.

#### Scenario: Entry for a stage that the definition does not have
- **WHEN** a change pack of the workspace layer adds an entry to the stage `audit`, and the definition has no stage `audit`
- **THEN** the effective workflow has no stage `audit`, and the merge reports a `workflow-change-not-applied` problem that names `audit` and the pack

### Requirement: Changes of the workspace layer that make a workflow stricter
The workspace layer SHALL be able to add an entry to a contract, give a producer to an entry that has none, raise the score floor and turn on a stage, for each item and without the mark `overridable`.

#### Scenario: Added requirement
- **WHEN** a change pack of the workspace layer adds the entry `kind: design` to `requires` of `propose`
- **THEN** the effective workflow requires `design` in `propose`, and the step of the workspace layer has the result `applied`

#### Scenario: Score floor that a setting raises
- **WHEN** the definition has the score floor 85 without the mark, and a setting of the workspace layer gives the score floor 95
- **THEN** the effective score floor is 95, and the merge reports no problem

#### Scenario: Producer for an entry that has none
- **WHEN** the definition has the entry `design` of `produces` of `propose` without a producer, and a change pack of the workspace layer gives the same entry with `by: team:architecture`
- **THEN** the entry of the effective workflow has the producer team `architecture`, and the merge reports no problem

### Requirement: Changes of the workspace layer that need the mark
The workspace layer SHALL be able to waive an entry, change a producer, lower the score floor or turn off a stage only when the item has the mark `overridable`. IF the workspace layer makes such a change to an item without the mark, THEN the library SHALL keep the item and SHALL report a `workflow-override-refused` problem that names the item and the source.

#### Scenario: Waiver of an entry without the mark
- **WHEN** the definition requires `proposal` in `propose` without the mark, and a change pack of the workspace layer waives that entry
- **THEN** the effective workflow requires `proposal` in `propose`, and the merge reports a `workflow-override-refused` problem that names `propose`, `proposal` and the pack

#### Scenario: Waiver of an entry with the mark
- **WHEN** the definition marks the entry `proposal` of `propose` as overridable, and a change pack of the workspace layer waives it
- **THEN** the effective workflow has the entry with the state `waived`, and the merge reports no problem

#### Scenario: Score floor that a setting lowers
- **WHEN** the definition has the score floor 85 without the mark, and a setting of the workspace layer gives the score floor 60
- **THEN** the effective score floor is 85, and the merge reports a `workflow-override-refused` problem that names the setting

#### Scenario: Producer that the workspace layer changes
- **WHEN** the definition has the entry `security-sign-off` with the producer team `security` and without the mark, and a change pack of the workspace layer gives the same entry with `by: human:alex`
- **THEN** the entry keeps the producer team `security`, and the merge reports a `workflow-override-refused` problem

#### Scenario: Stage that the policy root does not let the workspace turn off
- **WHEN** the definition marks the stage `security` as overridable, a change pack of the policy root gives the stage `overridable: false`, and a setting of the workspace layer turns the stage off
- **THEN** the stage `security` stays on, and the merge reports a `workflow-override-refused` problem

### Requirement: Overridable marks
The library SHALL read the mark `overridable` of an item from the definition and from each change pack of the policy root, and the last of them that states the mark SHALL set it. IF a change pack of the workspace layer states the mark, THEN the library SHALL keep the mark as it is and SHALL report a `workflow-override-refused` problem that names the item and the pack.

#### Scenario: Mark that the workspace layer states
- **WHEN** the definition requires `proposal` in `propose` without the mark, and a change pack of the workspace layer gives that entry `overridable: true` and `waive: true`
- **THEN** the entry stays required without the mark, and the merge reports one `workflow-override-refused` problem for the mark and one for the waiver

#### Scenario: Mark that the policy root removes
- **WHEN** the definition marks the score floor as overridable, and a change pack of the policy root gives the score floor `overridable: false`
- **THEN** the score floor of the effective workflow has no mark

### Requirement: Changes that the library refuses in each layer
IF a change of a layer turns off the initial stage of the workflow, THEN the library SHALL keep the stage on and SHALL report a `workflow-change-refused` problem that names the stage and the source, also when the layer is the policy root.

#### Scenario: Policy root that turns off the initial stage
- **WHEN** a change pack of the policy root gives the initial stage `explore` the key `enabled: false`
- **THEN** the stage `explore` stays on, and the merge reports a `workflow-change-refused` problem that names `explore`

### Requirement: Names of the packs of a caller
The library SHALL take from the caller the packs of the policy root and the packs of the workspace layer, each with its source. A built-in pack SHALL keep its name against each pack of the caller, and a pack of the policy root SHALL keep its name against each pack of the workspace layer. IF a pack has a name that a pack with such a right has, THEN the library SHALL not use that pack and SHALL report a `workflow-name-conflict` problem that names the two sources.

#### Scenario: Workspace pack with the name of a built-in pack
- **WHEN** the workspace has a pack with `workflow: openspec-sdlc-v1`, and a caller selects `openspec-sdlc-v1`
- **THEN** the effective workflow is the built-in workflow, and the merge reports a `workflow-name-conflict` problem that names the file of the pack

#### Scenario: Workspace pack with the name of a policy pack
- **WHEN** the policy root gives the change pack `org-policy`, which extends `openspec-sdlc-v1` and sets the score floor 90, the workspace has a pack with `workflow: org-policy` that changes nothing, and a caller selects `openspec-sdlc-v1`
- **THEN** the merge applies the pack of the policy root, the effective score floor is 90, and the merge reports a `workflow-name-conflict` problem that names the file of the workspace pack

#### Scenario: Policy pack with the name of a built-in pack
- **WHEN** the policy root gives a pack with `workflow: lid-v1`
- **THEN** the merge uses the built-in pack `lid-v1` and reports a `workflow-name-conflict` problem that names the file of the policy pack

### Requirement: Base of a pack of the policy root
WHERE the policy root names a workflow, the library SHALL NOT use a pack of the workspace layer as the base of a pack of the policy root. IF the chain of the workflow that the policy root names has a pack of the workspace layer, THEN the library SHALL use the built-in workflow `openspec-sdlc-v1` and SHALL report a `workflow-not-usable` problem that names the pack of the policy root, the base and the two sources.

#### Scenario: Workspace definition with the name of the base of the selected policy pack
- **WHEN** the policy root gives the change pack `org-flow`, which extends `corp-base` and sets the score floor 90, the policy root names `org-flow`, no built-in pack and no pack of the policy root has the name `corp-base`, and the workspace has a definition with `workflow: corp-base` that has two stages
- **THEN** the effective workflow is `openspec-sdlc-v1` with its six stages, and the merge reports a `workflow-not-usable` problem that names `org-flow`, `corp-base`, the file of the policy pack and the file of the workspace pack

#### Scenario: Workspace base of a policy pack when the policy root names no workflow
- **WHEN** the policy root gives the change pack `org-flow`, which extends `corp-base` and sets the score floor 90, the policy root names no workflow, the workspace has a definition with `workflow: corp-base`, and the workspace layer selects `org-flow`
- **THEN** the effective workflow has the name `org-flow`, the definition `corp-base` and the score floor 90, and the merge reports no problem

### Requirement: Packs of one layer with one name
IF two packs of one layer have one name, THEN the library SHALL use neither pack and SHALL report one `workflow-name-conflict` problem that names each source. The library SHALL NOT use a pack of the workspace layer that has the name of such packs of the policy root.

#### Scenario: Two workspace packs with one name
- **WHEN** the workspace has the packs `a.yaml` and `b.yaml`, each with `workflow: team-delivery`
- **THEN** the merge uses neither pack and reports one `workflow-name-conflict` problem that names `a.yaml` and `b.yaml`

#### Scenario: Two policy packs with one name and a workspace pack with that name
- **WHEN** the policy root gives two packs with `workflow: org-policy`, and the workspace has a pack with `workflow: org-policy`
- **THEN** the merge uses none of the three packs and reports a `workflow-name-conflict` problem for the two policy packs and one for the workspace pack

### Requirement: Name of the workflow that the policy root selects
WHERE the policy root names a workflow, the library SHALL NOT use a pack of the workspace layer that has that name, and SHALL report a `workflow-name-conflict` problem that names the source of that pack.

#### Scenario: Workspace definition with the name of the selected workflow
- **WHEN** the policy root names `regulated-bpmn-v1`, and the workspace has a definition with `workflow: regulated-bpmn-v1` that has no stage `security`
- **THEN** the effective workflow is the built-in workflow `regulated-bpmn-v1` with the stage `security`, and the merge reports a `workflow-name-conflict` problem

#### Scenario: Name that only the workspace defines
- **WHEN** the policy root names `org-flow`, no built-in pack and no pack of the policy root has that name, and the workspace has a definition with `workflow: org-flow`
- **THEN** the merge does not use the workspace definition, the effective workflow is `openspec-sdlc-v1`, and the merge reports a `workflow-name-conflict` problem and a `workflow-not-usable` problem that names `org-flow`

### Requirement: Selection of a workflow
WHEN a caller selects a workflow by name, the library SHALL find the pack with that name in the built-in packs and in the packs of the caller, and SHALL follow the key `extends` to a definition. IF no pack has the name, the chain has a cycle, or the chain has more than 8 packs, THEN the library SHALL use the built-in workflow `openspec-sdlc-v1` and SHALL report a `workflow-not-usable` problem that names the reason and the name.

#### Scenario: Workspace pack that extends a built-in pack
- **WHEN** the workspace has the change pack `team-strict` with `extends: openspec-sdlc-v1`, and a caller selects `team-strict`
- **THEN** the effective workflow has the name `team-strict`, the stages of `openspec-sdlc-v1` and the changes of `team-strict`

#### Scenario: Name that no pack has
- **WHEN** a caller selects `no-such-flow`
- **THEN** the effective workflow is `openspec-sdlc-v1`, and the merge reports a `workflow-not-usable` problem that names `no-such-flow`

#### Scenario: Cycle
- **WHEN** the pack `a` extends `b`, the pack `b` extends `a`, and a caller selects `a`
- **THEN** the effective workflow is `openspec-sdlc-v1`, and the merge reports a `workflow-not-usable` problem that names the cycle

### Requirement: Workflow that the policy root selects
WHERE the policy root names a workflow, the library SHALL use that workflow as the selected workflow when the workspace layer names no workflow. IF the workspace layer selects a workflow that is not the workflow of the policy root and does not extend it, THEN the library SHALL use the workflow of the policy root and SHALL report a `workflow-override-refused` problem that names the two workflows.

#### Scenario: Different preset in the workspace layer
- **WHEN** the policy root names `regulated-bpmn-v1`, and the workspace layer selects `lightweight-rfc-v1`
- **THEN** the effective workflow is `regulated-bpmn-v1`, and the merge reports a `workflow-override-refused` problem that names `regulated-bpmn-v1` and `lightweight-rfc-v1`

#### Scenario: Workspace pack that extends the workflow of the policy root
- **WHEN** the policy root names `regulated-bpmn-v1`, and the workspace layer selects the change pack `team-strict`, which extends `regulated-bpmn-v1`
- **THEN** the effective workflow has the name `team-strict`, and the merge reports no problem for the selection

#### Scenario: Policy root that names no workflow
- **WHEN** the policy root names no workflow, and the workspace layer selects `lightweight-rfc-v1`
- **THEN** the effective workflow is `lightweight-rfc-v1`

### Requirement: Workflow of the policy root that the library cannot use
IF the policy root names a workflow that the library cannot use, THEN the library SHALL use the built-in workflow `openspec-sdlc-v1` and SHALL NOT use a workflow that the workspace layer selects. IF the workspace layer then selects a workflow that is not the workflow that the policy root names, THEN the library SHALL report a `workflow-override-refused` problem that names the two workflows. The library SHALL apply each setting of the workspace layer with the permits of that layer.

#### Scenario: Workspace pack that extends the default workflow
- **WHEN** the policy root names `org-flow`, no pack has that name, the workspace pack `team-loose` extends `openspec-sdlc-v1` and sets the score floor 0, and the workspace layer selects `team-loose`
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, the merge applies no pack of the workspace, and the merge reports a `workflow-not-usable` problem that names `org-flow` and a `workflow-override-refused` problem that names `org-flow` and `team-loose`

#### Scenario: Workspace layer that names the workflow of the policy root
- **WHEN** the policy root names `org-flow`, no pack has that name, and the workspace layer selects `org-flow`
- **THEN** the effective workflow is `openspec-sdlc-v1`, and the merge reports only a `workflow-not-usable` problem

#### Scenario: Setting of the workspace for the default workflow
- **WHEN** the policy root names `org-flow`, no pack has that name, and a setting of the workspace gives the score floor 60
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 60, because the score floor of that workflow has the mark `overridable`

### Requirement: Preset of the policy root that is not a workflow name
IF the policy root names a workflow with a value that is not the name of a workflow, THEN the library SHALL use the built-in workflow `openspec-sdlc-v1`, SHALL report a `workflow-not-usable` problem that names the value, and SHALL apply each rule for a policy root that names a workflow. IF the workspace layer then selects a workflow, THEN the library SHALL NOT use that workflow and SHALL report a `workflow-override-refused` problem that names it.

#### Scenario: Preset with a wrong case and a workspace pack
- **WHEN** the policy root names a workflow with the text `Regulated-BPMN-v1`, the workspace pack `team-loose` extends `openspec-sdlc-v1` and sets the score floor 0, and the workspace layer selects `team-loose`
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, and the merge reports a `workflow-not-usable` problem that names `Regulated-BPMN-v1` and a `workflow-override-refused` problem that names `team-loose`

#### Scenario: Policy pack for a workspace pack with a preset that is not a workflow name
- **WHEN** the policy root names a workflow with the text `Org-Flow`, the workspace pack `team-flow` extends `openspec-sdlc-v1`, the policy pack `org-exempt` extends `team-flow` and waives the entry `proposal` of `requires` of `propose`, and the workspace layer selects `team-flow`
- **THEN** the effective workflow is `openspec-sdlc-v1`, the stage `propose` requires `proposal`, and the merge reports a `workflow-policy-not-applied` problem that names the file of the policy pack

### Requirement: Workflow policy of the policy root that the caller cannot read
IF a caller states that it cannot read the workflow policy of the policy root, THEN the library SHALL use the built-in workflow `openspec-sdlc-v1`, SHALL report a `workflow-not-usable` problem, and SHALL apply each rule for a policy root that names a workflow. IF the workspace layer then selects a workflow, THEN the library SHALL NOT use that workflow and SHALL report a `workflow-override-refused` problem that names it.

#### Scenario: Policy that cannot be read and a workspace pack
- **WHEN** the caller cannot read the workflow policy of the policy root, the workspace pack `team-loose` extends `openspec-sdlc-v1` and sets the score floor 0, and the workspace layer selects `team-loose`
- **THEN** the effective workflow is `openspec-sdlc-v1` with the score floor 85, the merge applies no pack of the workspace, and the merge reports a `workflow-not-usable` problem and a `workflow-override-refused` problem that names `team-loose`

#### Scenario: Policy that cannot be read and no selection of the workspace
- **WHEN** the caller cannot read the workflow policy of the policy root, and the workspace layer selects no workflow
- **THEN** the effective workflow is `openspec-sdlc-v1`, and the merge reports only a `workflow-not-usable` problem

### Requirement: Selected workflow with a policy pack that extends a workspace pack
IF the policy root names a workflow and the chain of the workflow that the workspace layer selects has a pack of the policy root that extends a pack of the workspace layer, THEN the library SHALL use the workflow of the policy root and SHALL report a `workflow-override-refused` problem that names the two workflows and the two sources.

#### Scenario: Selected pack with a policy pack that extends a workspace pack
- **WHEN** the policy root names `regulated-bpmn-v1`, the workspace pack `team-base` extends `regulated-bpmn-v1`, the policy pack `org-mid` extends `team-base` and waives the entry `proposal` of `requires` of `propose`, the workspace pack `team-top` extends `org-mid`, and the workspace layer selects `team-top`
- **THEN** the effective workflow is `regulated-bpmn-v1`, the stage `propose` requires `proposal`, and the merge reports a `workflow-override-refused` problem that names `team-top`, the file of the policy pack and the file of `team-base`

### Requirement: Eligible change packs of the policy root
A change pack of the policy root SHALL be eligible when the packs that it extends, directly or through other packs of the policy root, have a pack of the chain of the selected workflow. IF a change pack of the policy root is not eligible, THEN the library SHALL apply no change of that pack and SHALL report a `workflow-policy-not-applied` problem that names the pack and the selected workflow.

#### Scenario: Policy for a preset that the workspace does not use
- **WHEN** a change pack of the policy root extends `regulated-bpmn-v1`, the policy root names no workflow, and the workspace layer selects `lid-v1`
- **THEN** the effective workflow is `lid-v1` without a change of that pack, and the merge reports a `workflow-policy-not-applied` problem that names the pack and `lid-v1`

#### Scenario: Policy pack that extends a policy pack
- **WHEN** the policy root gives `org-base`, which extends `openspec-sdlc-v1`, and `org-security`, which extends `org-base`, and a caller selects `openspec-sdlc-v1`
- **THEN** the merge applies the two packs in the order in which the caller gives them

#### Scenario: Policy packs that extend each other
- **WHEN** the policy root gives `a`, which extends `b`, and `b`, which extends `a`, and a caller selects `openspec-sdlc-v1`
- **THEN** the merge applies neither pack, reports a `workflow-policy-not-applied` problem for each, and gives the effective workflow of `openspec-sdlc-v1`

#### Scenario: Policy pack that extends a workspace pack that is not in the chain
- **WHEN** the workspace pack `team-flow` extends `regulated-bpmn-v1`, the policy pack `org-exempt` extends `team-flow` and waives the entry `proposal` of `requires` of `propose`, and the workspace layer selects `regulated-bpmn-v1`
- **THEN** the merge applies only the definition `regulated-bpmn-v1`, the stage `propose` requires `proposal`, and the merge reports a `workflow-policy-not-applied` problem that names the file of the policy pack

### Requirement: Eligible change packs when the policy root names a workflow
WHERE the policy root names a workflow, the library SHALL NOT make a change pack of the policy root eligible through a pack of the workspace layer in the chain of the selected workflow. IF a change pack of the policy root extends such a pack, THEN the library SHALL apply no change of that change pack and SHALL report a `workflow-policy-not-applied` problem that names the two sources and the selected workflow.

#### Scenario: Policy pack for a workspace pack when the policy root names a workflow
- **WHEN** the policy root names `regulated-bpmn-v1`, the workspace pack `team-flow` extends `regulated-bpmn-v1`, the policy pack `org-exempt` extends `team-flow` and waives the entry `proposal` of `requires` of `propose`, and the workspace layer selects `team-flow`
- **THEN** the effective workflow has the name `team-flow`, the stage `propose` requires `proposal`, and the merge reports a `workflow-policy-not-applied` problem that names the file of the policy pack and the file of the workspace pack

### Requirement: Merge steps
The library SHALL give, with the score floor, with each stage and with each contract entry of an effective workflow, the steps that changed it, in merge order. Each step SHALL have the layer, the source, the change and the result. The source SHALL be the name of a built-in pack, the path of a pack file, or the file and the key of a setting. The result SHALL be `applied`, `refused` with its reason, or `not applied` with its reason.

#### Scenario: Entry of the policy root
- **WHEN** the change pack `policies/delivery.yaml` of the policy root adds the entry `owner-approval` to `requires` of `implement`
- **THEN** the entry has one step with the policy root as its layer, `policies/delivery.yaml` as its source and the result `applied`

#### Scenario: Refused waiver
- **WHEN** the built-in pack `openspec-sdlc-v1` requires `proposal` in `propose`, and the workspace pack `.mission-control/workflows/team.yaml` waives the entry without the permit
- **THEN** the entry has a first step with the preset layer, the built-in pack and the result `applied`, and a second step with the workspace layer, the file and the result `refused` with the reason that the entry is not overridable

#### Scenario: Setting that changes nothing
- **WHEN** the score floor is 85, and the setting `min_scorecard` of `.mission-control/workflow.toml` gives 85
- **THEN** the score floor has a step with the workspace layer, the file and the key as its source, and the result `not applied` with the reason that the value is the same

### Requirement: Waived entries in an effective workflow
WHEN a layer with the permit waives an entry, the library SHALL keep the entry in the effective workflow with the state `waived` and with the step of the waiver. The library SHALL give no status for a waived entry in the evaluation of a contract.

#### Scenario: Waived entry in an evaluation
- **WHEN** the policy root waives the entry `design` of `requires` of `implement`, and a caller evaluates the contract of `implement` for a work item without a fact of the kind `design`
- **THEN** the evaluation has no status for `design`, and the effective workflow lists the entry as waived with the step of the policy root

### Requirement: Built-in workflow packs
The library SHALL have the built-in workflow packs `openspec-sdlc-v1`, `regulated-bpmn-v1`, `lightweight-rfc-v1`, `lid-v1`, `product-lifecycle-v1` and `improvement-v1`. Each built-in pack SHALL parse as a definition, SHALL merge with no problem, and SHALL have tests that pass.

#### Scenario: Tests of each built-in pack
- **WHEN** a caller runs the tests of each built-in pack
- **THEN** each pack has at least one test, and no test reports a difference

### Requirement: Stages of the presets of the earlier releases
The packs `openspec-sdlc-v1`, `regulated-bpmn-v1` and `lightweight-rfc-v1` SHALL each have the stages `explore`, `propose`, `security`, `implement`, `verify` and `archived`, with one transition from each stage to the next stage in that order. The stage `security` SHALL have the mark `overridable`, and SHALL be on only in `regulated-bpmn-v1`. The score floor of each of the three packs SHALL be 85 with the mark `overridable`.

#### Scenario: Next stage without the security stage
- **WHEN** a caller merges `openspec-sdlc-v1` with no other layer
- **THEN** the next stage of `propose` is `implement`, the next stage of `verify` is `archived`, and `archived` has no next stage

#### Scenario: Next stage with the security stage
- **WHEN** a caller merges `regulated-bpmn-v1` with no other layer
- **THEN** the next stage of `propose` is `security`, and the next stage of `security` is `implement`

#### Scenario: Setting that lowers the score floor of a preset
- **WHEN** a caller merges `openspec-sdlc-v1` with a setting of the workspace layer that gives the score floor 60
- **THEN** the effective score floor is 60, and the merge reports no problem

#### Scenario: Contract of the stage propose
- **WHEN** a caller merges `openspec-sdlc-v1` with no other layer
- **THEN** the stage `propose` requires the kind `proposal` and produces the kinds `design`, `requirements-specification` and `task-list`

### Requirement: Built-in pack for Linked-Intent Development
The pack `lid-v1` SHALL have the title `Linked-Intent Development v1` and the stages `high-level-design`, `low-level-design`, `ears-specs`, `edge-audit`, `tests-first`, `code` and `done`, with one transition from each stage to the next stage in that order. Each stage before `done` SHALL produce the kind `review-verdict`, and the stage `done` SHALL have an empty contract. The pack SHALL name only the kinds `design`, `requirements-specification`, `test`, `code` and `review-verdict`.

#### Scenario: Review stop of a stage
- **WHEN** a caller merges `lid-v1` with no other layer
- **THEN** the stage `ears-specs` requires `design`, and produces `requirements-specification` and `review-verdict`

#### Scenario: Two design stages with one kind
- **WHEN** a caller merges `lid-v1` with no other layer
- **THEN** the stage `high-level-design` produces `design` and `review-verdict`, and the stage `low-level-design` requires `design` and produces `design` and `review-verdict`

#### Scenario: Edge audit
- **WHEN** a caller merges `lid-v1` with no other layer
- **THEN** the stage `edge-audit` requires `requirements-specification` and produces only `review-verdict`

#### Scenario: Kinds of the pack
- **WHEN** a caller reads each entry of each stage of `lid-v1`
- **THEN** each kind is a concept of the scheme `https://mission-control.local/ns/artifact-kind#` that the project data dictionary defines

#### Scenario: Last stage
- **WHEN** a caller merges `lid-v1` with no other layer
- **THEN** the next stage of `code` is `done`, and `done` has an empty contract

### Requirement: Tests of a pack
The library SHALL read the optional list `tests` of a pack. Each test SHALL have a name, a stage, a list of facts, an optional list of kinds that are not tracked, and the expected status of kinds. A fact of a test SHALL have a kind, an optional producer `by` and an optional state `stale`.

#### Scenario: Test of a stage that the pack does not have
- **WHEN** a test names the stage `audit`, and the pack has no stage `audit`
- **THEN** the parse raises a typed error that names the test and the stage

#### Scenario: Test fact with a producer that is not a valid actor
- **WHEN** a fact of a test has `by: "security team"`
- **THEN** the parse raises a typed error that names the test and the text

### Requirement: Run of the tests of a pack
WHEN a caller runs the tests of a pack, the library SHALL evaluate the stage of each test in the effective workflow of that pack with no other layer, and SHALL report each kind whose status is different from the expected status, with the two statuses.

#### Scenario: Test that passes
- **WHEN** a test of the pack of the running example has the stage `propose`, one fact of the kind `proposal`, and the expected statuses `proposal: present` and `task-list: missing`
- **THEN** the run reports no difference

#### Scenario: Test that fails
- **WHEN** the same test expects `task-list: present`
- **THEN** the run reports the test, the kind `task-list`, the expected status `present` and the status `missing`

#### Scenario: Test fact with a producer
- **WHEN** a stage produces `security-sign-off` with `by: team:security`, and a test has the fact `kind: security-sign-off` with `by: team:security` and the expected status `security-sign-off: present`
- **THEN** the run reports no difference

### Requirement: Artifact facts
The library SHALL accept an artifact fact with the IRI of the artifact, the IRI of its kind, the IRI of its work item, an optional producer, the origin of the fact, the time at which the source observed the artifact, and an optional time at which the fact stops being valid. IF the time at which a fact stops being valid is before the time of observation, THEN the library SHALL refuse the fact with a typed error.

#### Scenario: Fact of a file
- **WHEN** a caller makes a fact for the artifact `https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md` with the kind `proposal`, the work item `urn:mc:intent:add-status-1a2b3c4d` and the built-in origin
- **THEN** the fact has those values, no producer and no time at which it stops being valid

#### Scenario: Fact that stops being valid before its observation
- **WHEN** a caller makes a fact that was observed at `2026-03-02T00:00:00Z` and that stops being valid at `2026-03-01T00:00:00Z`
- **THEN** the library refuses the fact with a typed error

### Requirement: Status of a kind in a contract
WHEN a caller evaluates the contract of a stage for a work item at a time, the library SHALL give one status to each entry that is not waived, with the artifacts of the facts that count for the entry. The status SHALL be `present` when a fact that counts is valid at that time, `stale` when facts count and none is valid, `missing` when no fact counts and the kind is tracked, and `not tracked` in each other case. Each fact of the kind for the item SHALL count for an entry without a producer.

#### Scenario: Present and missing kinds
- **WHEN** a caller evaluates the stage `propose` of the running example for `add-status`, which has one fact of the kind `proposal`, and the kinds `proposal`, `design` and `task-list` are tracked
- **THEN** `proposal` in `requires` has the status `present` with one artifact, and `design` and `task-list` in `produces` have the status `missing` with no artifact

#### Scenario: Stale kind
- **WHEN** the one fact of the kind `proposal` for `add-status` stops being valid at `2026-03-01T00:00:00Z`, and a caller evaluates the contract at `2026-03-02T00:00:00Z`
- **THEN** `proposal` has the status `stale` with one artifact

#### Scenario: Fact that stops being valid at the time of the evaluation
- **WHEN** the one fact of the kind `proposal` stops being valid at `2026-03-01T00:00:00Z`, and a caller evaluates the contract at `2026-03-01T00:00:00Z`
- **THEN** `proposal` has the status `stale`

#### Scenario: One valid fact and one fact that is not valid
- **WHEN** `add-status` has two facts of the kind `proposal`, and only one of them is valid at the time of the evaluation
- **THEN** `proposal` has the status `present` with two artifacts

#### Scenario: Kind that no source states
- **WHEN** the stage `implement` produces the kind `code`, `add-status` has no fact of that kind, and the tracked kinds do not have `code`
- **THEN** `code` has the status `not tracked`

#### Scenario: Fact of a different work item
- **WHEN** the work item `add-export` has a fact of the kind `proposal`, and `add-status` has none
- **THEN** `proposal` has the status `missing` in the contract for `add-status`

#### Scenario: Kind with a different IRI
- **WHEN** a stage requires the kind `approval`, the item has only a fact of the kind `owner-approval`, and the two kinds are tracked
- **THEN** `approval` has the status `missing`

### Requirement: Producer of an entry in an evaluation
WHILE an entry has a producer, the library SHALL count for that entry only the facts of its kind for the item that have the same producer. IF no fact counts for an entry with a producer, and the kind is tracked or the item has a fact of the kind, THEN the library SHALL give the status `missing` with a detail that names the expected producer.

#### Scenario: Fact with the expected producer
- **WHEN** the stage `security` produces `security-sign-off` with `by: team:security`, and the item has a valid fact of that kind with the producer team `security`
- **THEN** `security-sign-off` has the status `present` with one artifact

#### Scenario: Fact with a different producer
- **WHEN** the same entry is evaluated for an item whose one fact of the kind has the producer `human:alex`, and the kind is not tracked
- **THEN** `security-sign-off` has the status `missing`, with no artifact and a detail that names the expected producer `team:security`

#### Scenario: Fact without a producer
- **WHEN** the same entry is evaluated for an item whose one fact of the kind has no producer
- **THEN** `security-sign-off` has the status `missing` with a detail that names `team:security`

#### Scenario: No fact for an entry with a producer
- **WHEN** the same entry is evaluated for an item without a fact of the kind, and the kind is not tracked
- **THEN** `security-sign-off` has the status `not tracked` and no detail

#### Scenario: Producer with a different version
- **WHEN** an entry has `by: review-agent/2`, and the one fact of the kind has the producer `review-agent/1`
- **THEN** the entry has the status `missing` with a detail that names `review-agent/2`

### Requirement: Evaluation of a stage that the workflow does not have
IF a caller evaluates the contract of a stage that the effective workflow does not have, or of a stage that is off, THEN the library SHALL give the result `stage not in workflow` and SHALL give no status.

#### Scenario: Stage of a different workflow
- **WHEN** a caller evaluates the contract of the stage `implement` in the effective workflow of `lid-v1`
- **THEN** the result is `stage not in workflow`

#### Scenario: Stage that is off
- **WHEN** a caller evaluates the contract of the stage `security` in the effective workflow of `openspec-sdlc-v1` with no other layer
- **THEN** the result is `stage not in workflow`

### Requirement: Next stage
The library SHALL give, as the next stage of a stage of an effective workflow, the end of the first transition of the effective workflow from that stage. The library SHALL give no next stage for a stage without a transition from it, for a stage that is off, and for a stage that the workflow does not have.

#### Scenario: Stage with two transitions
- **WHEN** a definition has the transitions `review` to `implement` and `review` to `propose`, in that order
- **THEN** the next stage of `review` is `implement`

#### Scenario: Stage that the workflow does not have
- **WHEN** a caller asks for the next stage of `release` in the effective workflow of `openspec-sdlc-v1`
- **THEN** the library gives no next stage

### Requirement: Effective workflow as an OKF register
WHEN a caller gives a concept type and a field key for the state, the library SHALL give an OKF register with the name of the workflow, with one state for each stage that is on, in the order of the definition, and with no obligation. The register SHALL allow a change of state from one stage to a second stage only when the effective workflow has that transition. The library SHALL give an OKF profile with the name of the workflow that has this register.

#### Scenario: Register of a preset
- **WHEN** a caller asks for the register of the effective workflow of `openspec-sdlc-v1` with the concept type `Change` and the field key `stage`
- **THEN** the register has the states `explore`, `propose`, `implement`, `verify` and `archived`, allows the change from `propose` to `implement`, and denies the change from `explore` to `verify`

#### Scenario: Profile of a workflow
- **WHEN** a caller asks for the profile of the same effective workflow
- **THEN** the profile has the name `openspec-sdlc-v1` and one register

### Requirement: Effective workflow as RDF
The library SHALL give an effective workflow as an RDF dataset with the classes and the properties of the delivery model of the project data dictionary, in the namespace `https://mission-control.local/ns/delivery#`, which has the prefix `delivery:` here. The workflow SHALL be a `delivery:Workflow` with the IRI `urn:mc:workflow:<name>`. For each stage that is on, the workflow SHALL have a `delivery:hasStage` statement to a `delivery:Stage` with the IRI `urn:mc:workflow:<name>:stage:<identifier>`.

#### Scenario: Stages of the running example
- **WHEN** a caller asks for the dataset of the effective workflow of the running example
- **THEN** the dataset has `urn:mc:workflow:team-delivery` as a `delivery:Workflow`, with `delivery:hasStage` statements to `urn:mc:workflow:team-delivery:stage:propose` and `urn:mc:workflow:team-delivery:stage:done`, each a `delivery:Stage`

### Requirement: Contracts of an effective workflow as RDF
For each stage that is on, the dataset of an effective workflow SHALL have a `delivery:hasContract` statement from the stage to a `delivery:Contract` with the IRI of the stage and the suffix `:contract`. For each entry that is not waived, the contract SHALL have one statement with `delivery:requires` or `delivery:produces` to the kind of the entry. The dataset SHALL have no statement for a waived entry and no statement about a stage that is off.

#### Scenario: Requirement of a stage
- **WHEN** a caller asks for the dataset of the effective workflow of the running example
- **THEN** the dataset has the statement `urn:mc:workflow:team-delivery:stage:propose` `delivery:hasContract` `urn:mc:workflow:team-delivery:stage:propose:contract`, and that contract has one `delivery:requires` statement to `https://mission-control.local/ns/artifact-kind#proposal` and two statements with `delivery:produces`

#### Scenario: Waived entry and stage that is off
- **WHEN** an effective workflow has a waived entry and a stage that is off
- **THEN** the dataset has no statement for the waived entry and no statement about the stage that is off

### Requirement: Transitions of an effective workflow as RDF
For each transition of an effective workflow, the dataset SHALL have a `delivery:hasTransition` statement from the workflow to a `delivery:Transition` with the IRI `urn:mc:workflow:<name>:transition:<start>:<end>`. The transition SHALL have a `delivery:fromStage` statement to the stage of its start and a `delivery:toStage` statement to the stage of its end.

#### Scenario: Transition of the running example
- **WHEN** a caller asks for the dataset of the effective workflow of the running example
- **THEN** the dataset has the `delivery:Transition` `urn:mc:workflow:team-delivery:transition:propose:done`, with `delivery:fromStage` to the stage `propose` and `delivery:toStage` to the stage `done`

#### Scenario: Bypass transition
- **WHEN** an effective workflow has the bypass transition `propose` to `implement` for the stage `security`, which is off
- **THEN** the dataset has one transition from `propose` to `implement`, and no transition with `security` as an end

### Requirement: Artifact facts as RDF
The library SHALL give a list of artifact facts as an RDF dataset. For each fact, the dataset SHALL have, in the named graph that `resource/classification` gives to the origin of the fact, the statements that the artifact is a `delivery:Artifact`, has its kind with `delivery:ofKind`, and is `dcterms:isPartOf` its work item.

#### Scenario: Fact with the built-in origin
- **WHEN** a caller asks for the dataset of the one fact of the kind `proposal` for the work item `urn:mc:intent:add-status-1a2b3c4d`, which has the built-in origin
- **THEN** the named graph of the built-in origin has three statements about the artifact, with `delivery:Artifact`, `delivery:ofKind` to the kind `proposal`, and the work item

#### Scenario: Dataset and statuses agree
- **WHEN** a caller evaluates a contract with no producer in its entries for a work item, and asks for the dataset of the same facts
- **THEN** a kind of the contract has the status `present` or `stale` only when the dataset has an artifact with that kind that is part of that work item

### Requirement: Producer of an artifact fact as RDF
WHEN an artifact fact has a producer, the dataset of the facts SHALL have, in the named graph of the origin of the fact, a `delivery:producedBy` statement from the artifact to a `delivery:Producer` with the IRI `urn:mc:actor:<actor>`, with the text of the actor in percent-encoded form.

#### Scenario: Fact with a producer
- **WHEN** a caller asks for the dataset of a fact with the producer `team:security`
- **THEN** the dataset has a `delivery:producedBy` statement from the artifact to `urn:mc:actor:team%3Asecurity`, which is a `delivery:Producer`

#### Scenario: Fact without a producer
- **WHEN** a caller asks for the dataset of a fact that has no producer
- **THEN** the dataset has no `delivery:producedBy` statement for that artifact

### Requirement: Overarching product lifecycle workflow pack
The built-in pack `product-lifecycle-v1` SHALL define the six stages `intake`, `explore`, `refine`, `deliver`, `release`, and `improve` in that order, with one transition from each stage to the next stage. The transition from `refine` to `deliver` SHALL declare the exit gate `ready`, and the stage `deliver` SHALL reference built-in delivery sub-workflows. The stage `improve` SHALL declare `improvement-v1` as an optional sub-workflow.

#### Scenario: Product lifecycle stages and ready exit gate
- **WHEN** a caller merges `product-lifecycle-v1` with no other layer
- **THEN** the effective workflow has the six stages `intake`, `explore`, `refine`, `deliver`, `release`, and `improve`, the transition from `refine` to `deliver` has the gate `ready`, and the merge reports no problem

#### Scenario: Deliver stage nests built-in delivery workflows
- **WHEN** a caller inspects stage `deliver` and the normalized `children` table of `product-lifecycle-v1`
- **THEN** stage `deliver` references the built-in delivery presets in order and `children` holds each resolved built-in delivery workflow once

#### Scenario: Improve can start a plan
- **WHEN** a caller resolves the built-in lifecycle or the repository lifecycle
- **THEN** Improve accepts the improvement child and retains the release input and issue output

### Requirement: Transition exit gates
The library SHALL read the optional key `gate` of a transition as a gate identifier with the same syntax as a stage identifier. IF the text of `gate` does not match that syntax, THEN the parse SHALL raise a typed error that names the text. WHEN a stage is on, the effective workflow SHALL preserve the gate on each non-bypassed transition.

#### Scenario: Transition with an exit gate
- **WHEN** a caller parses a definition with a transition `{ from: refine, to: deliver, gate: ready }`
- **THEN** the transition has the gate `ready`

#### Scenario: Transition with an invalid gate identifier
- **WHEN** a caller parses a definition with a transition `{ from: refine, to: deliver, gate: "Ready Gate" }`
- **THEN** the parse raises a typed error that names `Ready Gate`

### Requirement: Nested sub-workflows in a stage
The library SHALL read the optional key `workflows` of a stage as a list of workflow names, defaulting to an empty list when absent. IF an item is not a valid workflow name, a stage lists one workflow name two times, or a definition stage lists its own workflow name, THEN the parse SHALL raise a typed error that names the stage and the workflow name.

#### Scenario: Stage with nested delivery workflows
- **WHEN** a caller parses a definition whose stage `deliver` has `workflows: [standard-flow, ci-optimized-campaign-flow, campaign-flow-with-landing-waves, spike-flow]`
- **THEN** stage `deliver` holds those four nested workflow names in order

#### Scenario: Stage without nested workflows
- **WHEN** a caller parses an existing workflow pack that omits the key `workflows`
- **THEN** each stage has an empty nested workflow list and the parse raises no error

#### Scenario: Direct self-nesting at parse time
- **WHEN** a caller parses a definition `product-a` whose stage `deliver` lists `product-a` in `workflows`
- **THEN** the parse raises a typed error that names `deliver` and `product-a`

#### Scenario: Duplicate nested workflow in one stage
- **WHEN** a caller parses a stage whose `workflows` list contains `standard-flow` two times
- **THEN** the parse raises a typed error that names the stage and `standard-flow`

### Requirement: Normalized resolution of nested sub-workflows
WHEN merging a workflow, the library SHALL resolve each nested workflow referenced by an enabled stage into a normalized root table `children` (`ReadOnlyArray[(WorkflowName, EffectiveWorkflow)]`), resolving each distinct child one time in deterministic pre-order while keeping child workflow names on each stage instead of cloning subgraphs inline. IF a child does not exist or is unusable, THEN the library SHALL report `workflow-nested-unknown`.

#### Scenario: Unknown nested workflow reference
- **WHEN** a workspace definition references `missing-flow` in stage `deliver` and no pack has that name
- **THEN** the merge omits `missing-flow` from `children` and reports a `workflow-nested-unknown` problem naming `deliver` and `missing-flow`

#### Scenario: Wide acyclic DAG resolves each distinct child once in bounded deterministic order
- **WHEN** a root workflow forms an 8-level acyclic diamond DAG where each level references two shared children at the next level (17 distinct workflows across 256 paths)
- **THEN** the merge resolves each distinct child workflow one time in `children` (16 child entries in deterministic pre-order, with empty `children` on each child entry) and reports no problem

#### Scenario: Nested workflows resolved across repository packs
- **WHEN** a caller merges `product-lifecycle` together with `standard-flow`, `ci-optimized-campaign-flow`, `campaign-flow-with-landing-waves`, and `spike-flow`
- **THEN** stage `deliver` lists those four workflow names in order, `children` holds all four resolved workflows once each, and the merge reports no problem

### Requirement: Cycle and resource cap checks for nested sub-workflows
IF nested workflows form a cycle on the active ancestor stack, THEN the library SHALL reject the cycle and SHALL report a `workflow-nested-cycle` problem naming the cycle path. IF resolution exceeds nesting depth 8, 64 distinct resolved workflows, 512 total stages, or 2048 total steps, THEN the library SHALL stop expanding further children and SHALL report a `workflow-nested-limit-exceeded` problem naming the cap and workflow.

#### Scenario: Indirect cyclic workflow nesting
- **WHEN** workflow `flow-a` nests `flow-b` in stage `deliver` and `flow-b` nests `flow-a` in stage `implement`
- **THEN** the merge terminates without infinite recursion and reports a `workflow-nested-cycle` problem naming `flow-a` and `flow-b`

#### Scenario: Exceeding nested workflow cap stops expansion
- **WHEN** a workflow graph references more than 64 distinct workflows, nests deeper than depth 8, or exceeds 512 total stages or 2048 total steps
- **THEN** the merge stops expanding further children within the cap and reports a `workflow-nested-limit-exceeded` problem naming the exceeded cap and workflow

### Requirement: Nested child resolution under a policy pin
WHERE the policy root pins a workflow, the pin SHALL govern root selection only. The library SHALL resolve each nested child of an enabled stage by its own name from built-ins, policy-root packs, and eligible workspace packs without requiring the child to extend the pinned root. The library SHALL enforce built-in and policy-root name precedence to prevent shadowing, and SHALL apply eligible policy-root change packs to matching child chains without reporting `workflow-policy-not-applied`.

#### Scenario: Pinned parent with built-in child and policy-root change pack
- **WHEN** the policy root pins `product-lifecycle-v1` and gives a policy-root change pack `org-openspec-strict` that extends `openspec-sdlc-v1`
- **THEN** the merge selects `product-lifecycle-v1`, resolves built-in child `openspec-sdlc-v1` by its own name in `children`, applies `org-openspec-strict` to `openspec-sdlc-v1` with policy-root permits, and reports no `workflow-override-refused` or `workflow-policy-not-applied` problem

#### Scenario: Pinned parent with workspace extension root adding a workspace child
- **WHEN** the policy root pins `product-lifecycle-v1`, a workspace change pack `team-lifecycle` extends `product-lifecycle-v1` and adds workspace workflow `team-flow` to stage `deliver`, and the workspace selects `team-lifecycle`
- **THEN** the merge accepts `team-lifecycle` as the root, resolves `team-flow` by its own name in `children` with workspace permits on its workspace packs, and reports no problem

### Requirement: Unusable nested child policy chain
IF a nested child workflow chain contains a policy-root pack that extends a workspace pack while the policy root pins a workflow, THEN the library SHALL omit that child from `children` and SHALL report a `workflow-nested-unknown` problem naming the stage, child workflow, and conflicting pack sources.

#### Scenario: Pinned parent with unusable child policy chain
- **WHEN** the policy root pins `product-lifecycle-v1`, a stage nests `org-bad-child`, and policy-root pack `org-bad-child` extends workspace pack `team-base`
- **THEN** the merge omits `org-bad-child` from `children` and reports a `workflow-nested-unknown` problem naming the stage, `org-bad-child`, and the sources of `org-bad-child` and `team-base`

### Requirement: Layer rules for nested sub-workflows
WHEN a change pack names `workflows` on a stage, the library SHALL append each new workflow name in both the policy root and the workspace layer. WHEN a change pack names `remove-workflows`, the library SHALL remove each listed workflow only in the policy root or when the stage has `overridable: true`; otherwise the library SHALL keep it and SHALL report a `workflow-override-refused` problem.

#### Scenario: Workspace change pack adds a nested workflow
- **WHEN** a workspace change pack adds `spike-flow` to `workflows` of stage `deliver`
- **THEN** the effective stage `deliver` includes `spike-flow` and the merge reports no problem

#### Scenario: Workspace change pack removes a nested workflow without overridable
- **WHEN** a definition stage `deliver` without `overridable` nests `standard-flow`, and a workspace change pack lists `standard-flow` in `remove-workflows`
- **THEN** `standard-flow` remains on stage `deliver` and the merge reports a `workflow-override-refused` problem

### Requirement: Stage steps
The library SHALL read the optional key `steps` of a stage as an ordered list, defaulting to empty. Each step SHALL have an `id` with stage-identifier syntax, optional `label` (defaulting to `id`), `description`, `enabled` (default `true`), `overridable` (default `false`), `roles`, and `model`. IF two steps in one stage share an `id` or an `id` is invalid, THEN the parse SHALL raise a typed error.

#### Scenario: Stage with ordered steps
- **WHEN** a caller parses a stage `refine` with steps `draft-proposal` and `adversarial-review`
- **THEN** stage `refine` holds those two steps in order with their labels and defaults

#### Scenario: Duplicate step identifier in one stage
- **WHEN** a caller parses a stage whose `steps` list has two entries with `id: review`
- **THEN** the parse raises a typed error that names the stage and `review`

#### Scenario: Existing pack without steps
- **WHEN** a caller parses a workflow pack that omits `steps`
- **THEN** each stage has an empty step list and the parse raises no error

### Requirement: Optional model policy hook
A workflow pack, stage, or step SHALL accept an optional `model` YAML mapping whose keys are within `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`, preserving its raw YAML text for `add-workflow-model-policy` and `add-live-workflow-runs`. IF `model` is not a mapping or has an unknown key, THEN the parse SHALL raise a typed error naming the key and line.

#### Scenario: Valid model hook preserved on pack, stage, and step
- **WHEN** a caller parses a definition with `model:` mappings on the pack, on stage `refine`, and on step `adversarial-review` using keys from `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`
- **THEN** the parse succeeds and preserves each raw `model` hook on its corresponding pack, stage, and step

#### Scenario: Unknown key inside model hook
- **WHEN** a caller parses a stage with `model: { provider-fallback: true }`
- **THEN** the parse raises a typed error that names `provider-fallback` and its line

### Requirement: Layer rules for stage steps
WHEN a change pack lists a step on a stage, the library SHALL add a new step or update an existing step by identifier. The workspace layer SHALL be able to add a step or turn a step on without `overridable`. IF the workspace layer turns off a step without `overridable: true` or states `overridable` on a step, THEN the library SHALL keep the current value and SHALL report a `workflow-override-refused` problem.

#### Scenario: Workspace change pack adds a step
- **WHEN** a workspace change pack adds step `threat-model` to stage `refine`
- **THEN** effective stage `refine` contains `threat-model` and the merge reports no problem

#### Scenario: Workspace change pack disables a non-overridable step
- **WHEN** a definition defines step `adversarial-review` without `overridable`, and a workspace change pack sets `enabled: false` on `adversarial-review`
- **THEN** step `adversarial-review` stays enabled and the merge reports a `workflow-override-refused` problem

### Requirement: Role values in a pack
The library SHALL parse each item of the optional `roles` list on a stage or step as a `Role` IRI, distinct from `Producer`. WHEN the text has no scheme, the library SHALL resolve it as a local name in `https://mission-control.local/ns/role#`. IF the text is neither an absolute IRI nor a local name of lower-case letters, digits, and hyphens, or if one list names the same role two times, THEN the parse SHALL raise a typed error that names the text.

#### Scenario: Local role name
- **WHEN** a caller parses a stage with `roles: [product-owner]`
- **THEN** the role IRI is `https://mission-control.local/ns/role#product-owner`

#### Scenario: Full role IRI
- **WHEN** a caller parses a stage with `roles: [https://example.org/roles#compliance-officer]`
- **THEN** the role IRI is `https://example.org/roles#compliance-officer`

#### Scenario: Invalid role text
- **WHEN** a caller parses a stage with `roles: ["Product Owner"]`
- **THEN** the parse raises a typed error that names `Product Owner`

#### Scenario: Duplicate role in one stage
- **WHEN** a caller parses a stage with `roles: [architect, architect]`
- **THEN** the parse raises a typed error that names the stage and `architect`

### Requirement: Stage roles and layer rules
The library SHALL default a stage's `roles` list to empty so existing workflow packs remain valid unchanged. WHEN a change pack names `roles` on a stage, the library SHALL append each new role in both the policy root and the workspace layer. IF the workspace layer names `remove-roles` on a stage without `overridable: true`, THEN the library SHALL keep the role and SHALL report a `workflow-override-refused` problem.

#### Scenario: Existing pack without roles
- **WHEN** a caller parses and merges `openspec-sdlc-v1` with no `roles` key
- **THEN** each stage has an empty role list and the merge reports no problem

#### Scenario: Workspace change pack removes a role without overridable
- **WHEN** a definition assigns `product-owner` to stage `refine` without `overridable`, and a workspace change pack lists `product-owner` in `remove-roles`
- **THEN** `product-owner` stays on stage `refine` and the merge reports a `workflow-override-refused` problem

### Requirement: RDF projection of stage roles, step roles, nested workflows, and gates
The library SHALL project `delivery:hasRole` with range `delivery:Role` on `delivery:Stage` or `delivery:Step` subjects. For each enabled stage, the dataset SHALL emit `delivery:hasRole` on the stage, `delivery:hasNestedWorkflow` to each resolved nested workflow, and for each enabled step, `delivery:hasStep` to `delivery:Step` and `delivery:hasRole` on that step. Each gated transition SHALL emit `delivery:hasGate` to `delivery:Gate`.

#### Scenario: Stage roles, enabled step roles, nested workflows, and transition gate in RDF
- **WHEN** a caller asks for the RDF dataset of an effective workflow whose enabled stage `refine` has stage role `product-owner`, enabled step `adversarial-review` with step role `security-reviewer`, and transition to `deliver` with gate `ready`, and whose enabled stage `deliver` nests `openspec-sdlc-v1`
- **THEN** the dataset contains `delivery:hasRole` from stage `refine` to `https://mission-control.local/ns/role#product-owner`, `delivery:hasStep` from stage `refine` to `urn:mc:workflow:<name>:stage:refine:step:adversarial-review` typed as `delivery:Step`, `delivery:hasRole` from that step subject to `https://mission-control.local/ns/role#security-reviewer`, `delivery:hasNestedWorkflow` from stage `deliver` to `urn:mc:workflow:openspec-sdlc-v1`, and `delivery:hasGate` from the transition to the `delivery:Gate` IRI

### Requirement: Disabled stages and disabled steps omitted from RDF projection
WHILE a step of an enabled stage is off (`enabled: false`), the dataset SHALL emit no `delivery:hasStep`, `delivery:Step`, or `delivery:hasRole` statement for that step. WHILE a stage is off, the dataset SHALL emit no `delivery:hasRole`, `delivery:hasStep`, `delivery:hasNestedWorkflow`, or step statement for that stage.

#### Scenario: Disabled step omitted from RDF projection
- **WHEN** an enabled stage `refine` has enabled step `draft-proposal` with role `architect` and disabled step `optional-audit` (`enabled: false`) with role `security-reviewer`
- **THEN** the dataset emits `delivery:hasStep`, `delivery:Step`, and `delivery:hasRole` for `draft-proposal` and emits no `delivery:hasStep`, `delivery:Step`, or `delivery:hasRole` statement for `optional-audit`

#### Scenario: Disabled stage omitted from RDF projection
- **WHEN** a stage with roles, steps, and nested workflows is off in the effective workflow
- **THEN** the dataset emits no `delivery:hasRole`, `delivery:hasStep`, `delivery:hasNestedWorkflow`, or step statement for that stage

### Requirement: Trigger declarations in packs
The library SHALL accept an optional `triggers` list with unique IDs, one source, optional conditions, one typed action, an execution policy and an optional cooldown. The library SHALL accept a debounce duration only in a file source. The library SHALL preserve the result of packs without triggers.

#### Scenario: Existing pack
- **WHEN** a pack has stages but no triggers
- **THEN** its effective trigger list is empty and its workflow digest stays the same

#### Scenario: Bad declaration
- **WHEN** a trigger repeats an ID in the same pack, names an unknown action or has a negative duration
- **THEN** the parser reports the line, field and reason and returns no partial pack

#### Scenario: Conflicting debounce settings
- **WHEN** a file rule supplies `on.debounce` and a second `debounce` at trigger level
- **THEN** the parser rejects the trigger-level key and identifies its line

### Requirement: Supported events and actions
The library SHALL match the arguments of each event and action to its kind. The library SHALL support live run events, health and budget changes, pull request check changes, file changes and time, with actions `run_check`, `enlist_agent`, `create_action_item`, `open_issue` and `draft_improvement`.

#### Scenario: Budget review
- **WHEN** a rule selects entry into Off plan and names the delivery manager role
- **THEN** the result includes the transition and the role

#### Scenario: Missing target
- **WHEN** a file rule gives no path pattern or a check action supplies a shell string instead of a check ID
- **THEN** the library rejects the rule

#### Scenario: Draft a plan
- **WHEN** a rule specifies `draft_improvement` with a start mode, target and learning references
- **THEN** the parsed action retains those inputs and can request only a draft

#### Scenario: Invalid approval field
- **WHEN** a draft action includes a field to approve a trial
- **THEN** the library rejects the field and identifies its line

### Requirement: Effective trigger permissions
WHEN the library resolves a workflow, the library SHALL report each trigger with its layer, file and revision and report each refused override with its reason. The library SHALL prevent a workspace from expanding authority or replacing a protected trigger.

#### Scenario: Local override
- **WHEN** a workspace replaces a protected review with issue creation
- **THEN** the protected review stays effective and the override has a refusal reason

#### Scenario: Local rule
- **WHEN** a workspace adds a rule for an external folder
- **THEN** the definition gives no permission to observe that folder

### Requirement: Trigger revision identity
WHEN an effective trigger changes, the library SHALL change its revision independently of the stage and step digest. The library SHALL ignore comments and mapping order for revision identity.

#### Scenario: Edit a filter
- **WHEN** the file pattern alone changes
- **THEN** the trigger revision changes and the structural workflow digest stays the same

#### Scenario: Edit a stage
- **WHEN** a required stage entry changes
- **THEN** the existing workflow digest check still detects the change
