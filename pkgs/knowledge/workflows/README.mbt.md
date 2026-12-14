# Workflow packs

The `moonrockz/mission-control-knowledge/workflows` package reads a delivery workflow from YAML
workflow packs: the stages, the transitions and, for each stage, a contract of
the artifact kinds that the stage requires and produces. It merges packs from
three layers into one effective workflow, and it gives each kind of a contract
a status from artifact facts. The package has no I/O: the caller reads the
pack texts and gives the facts. It builds on `wasm`, `wasm-gc`, `js` and
`native`.

A pack is not bound to one method. OpenSpec is one example, and
Linked-Intent Development (`lid-v1`) is a second example.

## The format

```yaml
workflow: team-delivery          # the name (required)
title: Team delivery             # optional; the default is the name
description: How the team delivers a change
score-floor: { value: 85, overridable: true }
initial: propose                 # the first stage
stages:
  - id: propose
    label: Propose               # optional; the default is the identifier
    requires:
      - kind: proposal
    produces:
      - kind: design
      - kind: task-list
        by: team:delivery        # only an artifact of this producer counts
  - id: done
    label: Done
transitions:
  - from: propose
    to: done
tests:
  - name: a proposal is ready
    stage: propose
    facts:
      - kind: proposal
    expect:
      requires:
        proposal: present
      produces:
        task-list: missing
```

A name or a stage identifier has 1 through 64 characters: a lower-case letter,
then lower-case letters, digits and hyphens. A key that this table does not
have is an error with its line, and so is one key two times in one mapping.

| Key | In | Meaning |
| --- | --- | --- |
| `workflow` | pack | The name of the workflow. |
| `title`, `description` | pack | Text for people. |
| `extends` | pack | Makes the pack a change pack of the workflow that the key names. |
| `score-floor` | pack | `value` from 0 through 100 and the mark `overridable`. A definition without the key has 85 without the mark. |
| `initial` | definition | The first stage. No layer can turn it off. |
| `stages` | pack | In a definition: each stage. In a change pack: the changes of stages, by `id`. |
| `id`, `label` | stage | The identifier, and the text for people (`label` only in a definition). |
| `enabled` | stage | `false` turns the stage off. The default is `true`. |
| `overridable` | stage, entry, `score-floor` | The mark that lets the workspace layer make the item less strict. |
| `requires`, `produces` | stage | The contract: lists of entries. |
| `kind` | entry | The artifact kind: a local name in `https://mission-control.local/ns/artifact-kind#`, or an absolute IRI. |
| `by` | entry, test fact | The producer, as an OKF actor: `<scheme>:<id>` or `<producer>/<version>`. |
| `waive` | entry of a change pack | `true` removes the entry from the contract. |
| `transitions` | definition | Each transition, with `from` and `to`. |
| `tests` | pack | Each test has `name`, `stage`, `facts` (`kind`, `by`, `stale`), `not-tracked` (kinds) and `expect` (`requires` and `produces`, each from a kind to `present`, `stale`, `missing` or `not-tracked`). |

## Parse a pack and evaluate a contract

```mbt check
///|
test "evaluate the contract of a stage" {
  let pack = @workflows.WorkflowPack::parse(
    (
      #|workflow: team-delivery
      #|initial: propose
      #|stages:
      #|  - id: propose
      #|    requires:
      #|      - kind: proposal
      #|    produces:
      #|      - kind: task-list
      #|  - id: done
      #|transitions:
      #|  - { from: propose, to: done }
    ),
  )
  guard pack is Defines(definition) else { fail("a definition") }
  let workflow = definition.effective()
  let item = @rdf.Iri("urn:mc:intent:add-status-1a2b3c4d")
  let proposal = @workflows.ArtifactKind("proposal")
  let fact = @workflows.ArtifactFact(
    artifact=@rdf.Iri(
      "https://mission-control.local/files/workspace/proposal.md",
    ),
    kind=proposal,
    work_item=item,
    origin=BuiltIn,
    observed=@okf.Instant::of_millis(0L),
  )
  let evaluation = workflow.evaluate(
    @workflows.StageId("propose"),
    work_item=item,
    facts=[fact],
    tracked=[proposal, @workflows.ArtifactKind("task-list")],
    time=@okf.Instant::of_millis(1000L),
  )
  guard evaluation is Evaluated(statuses) else { fail("an evaluation") }
  assert_eq(statuses.requires[0].status, Present)
  assert_eq(statuses.produces[0].status, Missing)
  assert_eq(
    workflow.next_stage(@workflows.StageId("propose")),
    Some(@workflows.StageId("done")),
  )
}
```

The status of an entry is:

| Status | When |
| --- | --- |
| `present` | A fact that counts for the entry is valid at the time of the evaluation. |
| `stale` | Facts count for the entry, and none is valid. |
| `missing` | No fact counts, and the kind is tracked. For an entry with a producer, also when the item has a fact of the kind from a different producer; the detail then names the expected producer. |
| `not-tracked` | Each other case: no source states the kind. |

A fact counts for an entry when it has the kind of the entry and the work
item and, when the entry has a producer, the same producer.

## Merge the layers

`merge` never raises. A pack or a change that it cannot use becomes a problem
of the effective workflow.

```mbt check
///|
test "merge a workspace pack with a preset" {
  let team = @workflows.WorkflowPack::parse(
    (
      #|workflow: team-strict
      #|extends: openspec-sdlc-v1
      #|score-floor: { value: 90 }
      #|stages:
      #|  - id: propose
      #|    requires:
      #|      - kind: proposal
      #|        waive: true
    ),
  )
  let workflow = @workflows.merge(
    workspace=@workflows.WorkspaceLayer(
      preset=@workflows.WorkflowName("team-strict"),
      packs=[
        @workflows.SourcedPack(
          team,
          @workflows.PackPath(".mission-control/workflows/team.yaml"),
        ),
      ],
    ),
  )
  // The workspace layer can raise the score floor.
  assert_eq(workflow.score_floor.value.to_int(), 90)
  // It cannot waive an entry without the mark `overridable`.
  assert_eq(workflow.problems.length(), 1)
  assert_eq(workflow.problems[0].code.key(), "workflow-override-refused")
}
```

The merge order is:

1. The definition of the selected workflow. This is the preset layer.
2. Each eligible change pack of the policy root, in the order of the caller.
   A pack is eligible when the packs that it extends, directly or through
   other packs of the policy root, have a pack of the chain of the selected
   workflow.
3. Each change pack of the chain of the selected workflow, from the definition
   to the selected pack. A pack with two places is applied at its first place.
4. Each setting of the workspace layer.

Each change pack has the permits of the layer that gives it:

| Change | Policy root | Workspace layer |
| --- | --- | --- |
| Add an entry, give a producer to an entry that has none, raise the score floor, turn on a stage | yes | yes |
| Waive an entry, change a producer, lower the score floor, turn off a stage | yes | only with the mark `overridable` |
| Set the mark `overridable` | yes | no |
| Turn off the initial stage | no | no |

A built-in pack keeps its name against each pack of the caller, and a pack of
the policy root keeps its name against each pack of the workspace layer. The
workspace layer also cannot use the name of the workflow that the policy root
selects. Two packs of one layer with one name are both not used.

When the policy root names a workflow, a pack of the policy root extends only
a built-in pack or a pack of the policy root. A pack of the workspace layer is
then not the base of a pack of the policy root: a chain with such a base cannot
be used, and such a base makes no change pack of the policy root eligible. So
the packs of the policy root that the merge applies do not depend on the packs
of the workspace layer.

The preset of the policy root is a `PolicyPreset`: `NoPreset`, `Named` with
the name of a workflow, or `Invalid` with the reason, an `InvalidPreset`:
`NotAName` for a text that is not the name of a workflow, `NotAText` for a
value that is not a text, and `PolicyNotReadable` when the caller cannot read
the policy of the policy root. When the merge cannot use the workflow that
`Named` gives, and for `Invalid`, the selected workflow is `openspec-sdlc-v1`,
and the workspace layer selects no workflow: the merge applies no pack of the
workspace layer. The settings of the workspace layer keep their permits.

A caller that cannot know if the policy root names a workflow gives
`Invalid(PolicyNotReadable)`, and not `NoPreset`. `NoPreset` says that the
policy root names no workflow.

| Problem | When |
| --- | --- |
| `workflow-override-refused` | The workspace layer makes a change without the permit, or selects a workflow that is not the workflow of the policy root and does not extend it, or one in which a pack of the policy root extends a pack of the workspace layer, or each workflow when the merge cannot use the workflow of the policy root or the caller cannot read its policy. |
| `workflow-change-refused` | A layer turns off the initial stage. |
| `workflow-change-not-applied` | A change names a stage or an entry that the workflow does not have. |
| `workflow-name-conflict` | A pack has a name that a pack with the right to it has. |
| `workflow-not-usable` | The selected name has no pack, its chain has a cycle or more than 8 packs, the chain of the workflow that the policy root names has a pack of the workspace layer, the preset of the policy root is not the name of a workflow, or the caller cannot read the policy of the policy root. The merge uses `openspec-sdlc-v1`. |
| `workflow-policy-not-applied` | A change pack of the policy root is not eligible. |

Each item of the effective workflow (the score floor, each stage and each
entry) has its merge steps, with the layer, the source, the change and the
result.

## A stage that is off

The effective workflow keeps a stage that is off in its list of stages, and
has no transition with that stage as an end. A transition into the stage is
replaced, at its place, by one bypass transition to each stage that is on and
that the definition reaches through stages that are off, in the order of the
stages. The effective workflow has no transition with two equal ends, and it
has each transition one time. `next_stage` gives the end of the first
transition from a stage.

## Built-in packs

`builtin_definitions()` gives `openspec-sdlc-v1`, `regulated-bpmn-v1`,
`lightweight-rfc-v1` and `lid-v1`. `builtin_pack_texts()` gives their YAML
texts, which a team can copy. Each one has tests, and `Definition::run_tests`
runs them.

## Projections

- `EffectiveWorkflow::register` and `EffectiveWorkflow::profile` give the
  workflow as an OKF register and an OKF profile.
- `EffectiveWorkflow::to_dataset` and `facts_dataset` give the workflow and a
  list of facts as RDF datasets, with the terms of the delivery model
  (`https://mission-control.local/ns/delivery#`). A fact is in the named
  graph of its origin.
