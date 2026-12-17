---
title: Workflow packs
summary: Describe how your team delivers work as a YAML workflow pack with stages, transitions and a contract for each stage, make a preset stricter for one workspace, set the workflow of an organization from the policy root, and inspect a stage in Processes.
order: 12
---
# Workflow packs

A workflow pack is a YAML file that describes how work is delivered: the stages,
the transitions between them and, for each stage, a **contract**. A contract
names the artifact kinds that the stage requires and the kinds that it produces.

Mission Control merges the packs of a workspace into one **effective workflow**.
Select its name in **Plan** to open **Processes → Workflow**. Choose **State
Machine** or **BPMN 2.0**, then select a stage to inspect its contract.
Entries show a status only for the selected change in its own stage.

A pack is not bound to one method. OpenSpec is one example. Linked-Intent
Development (`lid-v1`) is a second example.

## Files

| File | Purpose |
| --- | --- |
| `.mission-control/workflows/*.yaml` | The workflow packs of the workspace. The server reads at most 64 files, in the order of their names. It does not read a file of more than 2 MiB. |
| `.mission-control/workflow.toml` | The settings of the workspace: the selected workflow, the minimum scorecard and the security gate. `Settings` writes this file. |
| The committed project configuration, for example `.config/mission-control/config.toml` | The section `workflow` of the policy root. See [Set the workflow of an organization](#set-the-workflow-of-an-organization). |

A file of the workspace layer is a regular file in the workspace. The server
refuses a link that leaves the workspace and reads no byte of its target.

## Start with a built-in pack

Five packs are in Mission Control. Select one with `preset` in
`.mission-control/workflow.toml`. `Settings` lists the first three:

```toml
[workflow]
preset = "lightweight-rfc-v1"
min_scorecard = 85
require_security_gate = false
```

| Name | Stages |
| --- | --- |
| `openspec-sdlc-v1` | `explore`, `propose`, `security` (off), `implement`, `verify`, `archived`. This is the default. |
| `regulated-bpmn-v1` | The same stages with `security` on, and an owner approval in `verify`. |
| `lightweight-rfc-v1` | The same stages with a proposal and a task list, and no design. |
| `lid-v1` | The six phases of Linked-Intent Development, each with a review stop, then `done`. |
| `product-lifecycle-v1` | Overarching product lifecycle (`intake`, `explore`, `refine`, `deliver`, `release`, `improve`) with `gate: ready` on `refine -> deliver` and nested built-in delivery workflows on `deliver`. |

`min_scorecard` sets the score floor, and `require_security_gate` turns the
stage `security` on or off. A key that the file does not state changes nothing:
the pack gives the value. The first three packs let a workspace lower their
score floor of 85. `lid-v1` does not: a workspace can only raise it.

## Write a definition

A pack with the key `initial` is a **definition**: a complete workflow. Put it
in `.mission-control/workflows/`, and select its name with `preset`.

```yaml
# .mission-control/workflows/team-delivery.yaml
workflow: team-delivery
title: Team delivery
description: How the team delivers a change.
score-floor:
  value: 85
  overridable: true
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
  - id: security
    label: Security review
    enabled: false
    overridable: true
    requires:
      - kind: design
    produces:
      - kind: security-sign-off
        by: team:security
  - id: build
    label: Build
    requires:
      - kind: task-list
    produces:
      - kind: code
      - kind: test
  - id: done
    label: Done
transitions:
  - from: propose
    to: security
  - from: security
    to: build
  - from: build
    to: done
tests:
  - name: a proposal is ready and the task list is not
    stage: propose
    facts:
      - kind: proposal
    expect:
      requires:
        proposal: present
      produces:
        design: missing
        task-list: missing
```

A stage that is off stays in the list of stages, and no transition goes to it.
In the example, `propose` goes to `build` while `security` is off.

### Keys of a pack

A key that this table does not have is an error with its line. One key two
times in one mapping is also an error, at the line of its second place.

| Key | In | Meaning |
| --- | --- | --- |
| `workflow` | pack | The name. It has 1 through 64 characters: a lower-case letter, then lower-case letters, digits and hyphens. |
| `title`, `description` | pack | Text for people. The default title is the name. |
| `extends` | pack | Makes the pack a change pack of the workflow that the key names. |
| `score-floor` | pack | `value` from 0 through 100, and the mark `overridable`. A definition without the key has 85 without the mark. |
| `initial` | definition | The first stage. No layer can turn it off. |
| `stages` | pack | In a definition: each stage. In a change pack: the changes of stages, by `id`. |
| `id`, `label` | stage | The identifier, with the rule of a name, and the text for people (`label` is allowed only in a definition, not in a change pack). |
| `enabled` | stage | `false` turns the stage off. The default is `true`. |
| `overridable` | stage, entry, `score-floor` | The mark that lets the workspace layer make the item less strict. |
| `requires`, `produces` | stage | The contract: two lists of entries. |
| `kind` | entry | The artifact kind. See [Artifact kinds](#artifact-kinds). |
| `by` | entry, fact of a test | The producer. See [Producers](#producers). |
| `waive` | entry of a change pack | `true` removes the entry from the contract. |
| `transitions` | definition | Each transition, with `from` and `to`. |
| `tests` | pack | The tests of the pack. See [Test a pack](#test-a-pack). |
| `triggers` | pack | Optional rules that request actions for a run. See [Declare a trigger](#declare-a-trigger). |

### Artifact kinds

A kind is an IRI. A pack writes a short name, such as `task-list`, and
Mission Control reads it in the namespace
`https://mission-control.local/ns/artifact-kind#`. A pack can also write an
absolute IRI for a kind of its own vocabulary.

The built-in packs use these names: `proposal`, `design`,
`requirements-specification`, `task-list`, `wave-plan`, `code`, `test`,
`documentation`, `pull-request`, `check-result`, `review-verdict`, `approval`,
`owner-approval`, `security-sign-off`, `issue` and `release`.

The panel shows the preferred label of the kind from a
[data dictionary](domain-terms.md) of the workspace. Without one, it makes a
label from the name: `task-list` gives `Task list`. A kind matches only the
same IRI, so `owner-approval` does not satisfy `approval`.

### Producers

`by` names who makes the artifact, as an OKF actor: `<scheme>:<id>`, such as
`team:security` or `human:alex`, or `<producer>/<version>`, such as
`review-agent/2`. A text such as `security team` is an error.

The producer is a condition. For an entry with `by`, only an artifact of that
producer counts. An artifact of a different producer gives the status `Missing`,
and the panel names the producer that the stage expects.

## Read the statuses

The panel gives each entry of the selected item one status, as text:

| Status | Meaning |
| --- | --- |
| `Present` | A source states an artifact of the kind for the item, and the artifact is valid. |
| `Stale` | A source states artifacts of the kind, and none is valid now. |
| `Missing` | A source can state the kind, and the item has no such artifact. |
| `Not tracked` | No source of Mission Control states the kind. The artifact can exist. |

Mission Control reads the artifacts of an OpenSpec change from its files:
`proposal.md`, `design.md`, the proposed requirements specifications and
`tasks.md`. So the kinds
`proposal`, `design`, `requirements-specification` and `task-list` are
`Present` or `Missing`, and each other kind is `Not tracked`.

The stage of an item comes from its change. When the workflow does not have that
stage, the panel names the stage and the workflow, and shows no entry. Select the
control of a different stage to read its contract.

## Make a workflow stricter for one workspace

A pack with `extends` is a **change pack**. It changes the workflow that it
names: it adds entries, raises the score floor and turns stages on.

```yaml
# .mission-control/workflows/team-strict.yaml
workflow: team-strict
title: Team delivery with an owner approval
extends: team-delivery
score-floor:
  value: 90
stages:
  - id: security
    enabled: true
  - id: build
    produces:
      - kind: owner-approval
        by: team:owners
tests:
  - name: the owners approve a build
    stage: build
    facts:
      - kind: task-list
    expect:
      requires:
        task-list: present
      produces:
        owner-approval: missing
  - name: a sign-off of a different party does not count
    stage: security
    facts:
      - kind: design
      - kind: security-sign-off
        by: human:alex
    expect:
      requires:
        design: present
      produces:
        security-sign-off: missing
```

Select it with `preset = "team-strict"`. Mission Control applies the definition
`team-delivery`, then the changes of `team-strict`, then the settings of
`.mission-control/workflow.toml`.

## Layers and permits

The merge has three layers, in this order:

1. **Preset**: the definition of the selected workflow.
2. **Policy root**: the change packs that the committed project configuration
   names, in the order of the list `use`.
3. **Workspace**: the change packs of the selected workflow, from the definition
   to the selected pack, and then the settings of `.mission-control/workflow.toml`.

The workspace layer can only make a workflow stricter, unless the definition or
the policy root gives the mark `overridable` to an item.

| Change | Workspace layer without the mark | Workspace layer with the mark | Policy root |
| --- | --- | --- | --- |
| Add an entry | applied | applied | applied |
| Give a producer to an entry that has none | applied | applied | applied |
| Raise the score floor | applied | applied | applied |
| Turn on a stage | applied | applied | applied |
| Waive an entry | refused | applied | applied |
| Change a producer | refused | applied | applied |
| Lower the score floor | refused | applied | applied |
| Turn off a stage | refused | applied | applied |
| Set the mark `overridable` | refused | refused | applied |
| Turn off the initial stage | refused | refused | refused |

A refused change does not stop the merge. The item keeps its value, the panel
shows the refused step with the layer, the file and the reason, and the view
shows a problem of the workflow.

## Set the workflow of an organization

The section `workflow` of the committed project configuration is the policy
root. A workspace cannot change it with a local override file.

```toml
# .config/mission-control/config.toml
[workflow]
preset = "team-delivery"
use = [".mission-control/workflows/team-delivery.yaml", "policies/delivery.yaml"]
```

| Key | Meaning |
| --- | --- |
| `preset` | The workflow of each workspace. The workspace layer can then select only this workflow, or a pack that extends it. |
| `use` | Paths of up to 64 workflow pack files, from the root folder of the project. Each pack has the permits of the policy root. |

The policy root must also give the definition of the workflow that `preset`
names: a built-in pack, or a file of the list `use`, as in the example. A file
that only the folder `.mission-control/workflows/` gives cannot define that
workflow. Mission Control then does not use the file, and reports
`workflow-name-conflict` and `workflow-not-usable`.

### Fail-closed policy rules

> [!WARNING]
> A wrong value of `preset` does not let a workspace select its own workflow.
> When Mission Control cannot use the workflow that `preset` names, or when
> the value is not the name of a workflow (for example `Team-Delivery`), each
> workspace gets `openspec-sdlc-v1`, and Mission Control uses no workflow pack
> of the workspace. The view shows `workflow-not-usable`, and
> `workflow-override-refused` for a workspace that selects a workflow.

The same rule applies when Mission Control cannot read the policy root:

- A committed project configuration file is there, and Mission Control cannot
  read it. For example, the file has a syntax error, is larger than 2 MiB, or
  is a link out of the project.
- The key `workflow` of a committed file is not a section, for example
  `workflow = "team-delivery"`.

The view then also shows `workflow-pack-invalid` with the file and the reason.
Correct the file, and the workspace can select its workflow again. A project
with no committed configuration file has no policy root, and each workspace
selects its workflow.

> [!NOTE]
> A syntax error in a different section of a committed file, for example `kb`,
> has the same result, because Mission Control cannot read the section
> `workflow` of a file that does not parse.

### Lock values with `overridable: false`

A pack of the list `use` can do each change of the table, also for an item
without the mark:

```yaml
# policies/delivery.yaml
workflow: org-delivery-policy
title: Delivery policy of the organization
extends: team-delivery
score-floor:
  value: 90
  overridable: false
stages:
  - id: security
    enabled: true
    overridable: false
  - id: build
    requires:
      - kind: design
```

With this policy, a workspace that sets `min_scorecard = 60` keeps the score
floor 90, and the view shows one `workflow-override-refused` problem.

> [!WARNING]
> A value does not lock an item. A change of a policy pack keeps the mark
> `overridable` that the item has, unless the pack states the mark. The
> built-in packs `openspec-sdlc-v1`, `regulated-bpmn-v1` and
> `lightweight-rfc-v1` give the mark to their score floor (unlike `lid-v1`),
> and so does `team-delivery`. Write `overridable: false` with each value that
> a workspace must not make less strict.

For example, this pack raises the score floor and does not state the mark:

```yaml
# policies/floor.yaml
workflow: org-floor
extends: team-delivery
score-floor:
  value: 90
```

With only this pack, a workspace that sets `min_scorecard = 60` gets the score
floor 60: the project header shows `Score floor 60`, and the view shows no problem. With
`overridable: false` below `value: 90`, the score floor stays 90, and the view
shows one `workflow-override-refused` problem.

### Layer precedence and bases

A name belongs to the layer with the higher right: a built-in pack, then a pack
of the policy root, then a pack of the workspace. So a workspace file with the
name of a policy pack, or of the workflow that the policy root selects, is not
used.

When `preset` names a workflow, a pack of the list `use` can extend only a
built-in pack or a different pack of the list `use`. A workspace file is then
never the base of a policy pack:

- If the workflow that `preset` names extends a workspace file, Mission
  Control reports `workflow-not-usable` and uses `openspec-sdlc-v1`.
- If a pack of the list `use` extends a workspace file, Mission Control applies
  no change of that pack and reports `workflow-policy-not-applied`.

So put each base of a policy pack in the list `use`.

## Problems of a workflow

Mission Control always gives an effective workflow. A file or a change that it
cannot use becomes a problem, which **Processes → Workflow** shows with its message and its source.

| Problem | When |
| --- | --- |
| `workflow-pack-invalid` | The server cannot read a pack file, or the file does not parse. The message has the line. Also a key of the section `workflow` that is not valid, such as a `preset` that is not the name of a workflow, a committed project configuration file that the server cannot read, and a key `workflow` that is not a section. |
| `workflow-override-refused` | The workspace layer makes a change without the permit, or selects a workflow that the policy root does not permit: a different workflow, a workflow in which a policy pack extends a workspace file, or each workflow when Mission Control cannot use the workflow of the policy root or cannot read the policy root. |
| `workflow-change-refused` | A layer turns off the initial stage. |
| `workflow-change-not-applied` | A change names a stage or an entry that the workflow does not have. |
| `workflow-name-conflict` | A pack has a name that a pack with the right to it has, or two packs of one layer have one name. |
| `workflow-not-usable` | The selected name has no pack, its chain of `extends` has a cycle or more than 8 packs, the workflow that the policy root names extends a workspace file, the `preset` of the policy root is not the name of a workflow, or Mission Control cannot read the policy root. Mission Control uses `openspec-sdlc-v1`. |
| `workflow-policy-not-applied` | A change pack of the policy root does not extend the selected workflow or any resolved child workflow, or it extends a workspace file when the policy root names the workflow. |
| `workflow-nested-unknown` | A stage references a nested workflow that does not exist or whose chain cannot be used. |
| `workflow-nested-cycle` | Nested workflows form a cycle on the active ancestor stack. |
| `workflow-nested-limit-exceeded` | Nested workflow resolution exceeded depth 8, 64 distinct workflows, 512 total stages, or 2048 total steps. |

## Nested sub-workflows, steps, roles, gates, and model hooks

Stages and transitions accept optional keys that leave existing packs valid with no edits:

- **Nested sub-workflows (`workflows:`, `remove-workflows:`):** A stage can list child workflow names in `workflows:`. During merge, each distinct child resolves once into the normalized root `children` table in deterministic pre-order (capped at depth 8, 64 distinct workflows, 512 total stages, and 2048 total steps). Under a policy pin, the pin governs root selection only; nested children resolve by their own name while preserving `BuiltIn > PolicyRoot > Workspace` name precedence.
- **Stage steps (`steps:`):** A stage can declare ordered named steps (`id`, `label`, `description`, `enabled`, `overridable`, `roles`, `model`). Workspace change packs may add steps or turn steps on without `overridable`; disabling a step or setting `overridable` requires policy-root permission or `overridable: true`.
- **Roles (`roles:`, `remove-roles:`):** Stages and steps accept RDF-backed role lists. Local names resolve in `https://mission-control.local/ns/role#` (defined in `.mission-control/dictionary/roles.ttl`); full absolute IRIs are also accepted. Enabled stages and enabled steps project `delivery:hasRole` in RDF; disabled stages and disabled steps are omitted.
- **Transition exit gates (`gate:`):** A transition can declare an optional `gate:` identifier (for example `gate: ready` on `refine -> deliver`), projected as `delivery:hasGate` to a `delivery:Gate`.
- **Optional `model:` policy hook:** Packs, stages, and steps accept an optional `model:` YAML mapping whose keys belong to `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`.

A stage can name `director-of-engineering`, `director-of-product`, `team-lead`
or `engineering-lead`. For example, `roles: [engineering-lead, reviewer]`
describes who participates in a technical review. Recording a title in
[People](people.md) or selecting a persona does not assign the review.

## Inspect workflows from the CLI

Use `mission-control workflow` to inspect packs and merged effective workflows from the terminal or scripts (both `--format text` and `--format jsonl`):

```console
$ mission-control workflow list
$ mission-control workflow show product-lifecycle-v1
$ mission-control workflow validate
$ mission-control workflow effective --preset product-lifecycle-v1 --format jsonl
```

## Test a pack

Each pack can have tests. A test names a stage, gives facts and states the
status that it expects for kinds of the contract.

| Key | Meaning |
| --- | --- |
| `name` | The name of the test. |
| `stage` | The stage whose contract the test evaluates. |
| `facts` | The artifacts of the item: each has `kind`, and can have the producer `by` and `stale: true`. |
| `not-tracked` | Kinds that no source states in the test. Each other kind of the contract is tracked. |
| `expect` | `requires` and `produces`: each maps a kind to `present`, `stale`, `missing` or `not-tracked`. |

The library `moonrockz/mission-control-knowledge/workflows` runs the tests: `Definition::run_tests`
for a definition, and `run_tests` for an effective workflow. Its
[README](../../pkgs/knowledge/workflows/README.mbt.md) has an example.

The repository workflow packs under `.mission-control/workflows/`
(`standard-flow.yaml`, `ci-optimized-campaign-flow.yaml`,
`campaign-flow-with-landing-waves.yaml`, `spike-flow.yaml`, and
`product-lifecycle.yaml`) are complete examples with tests. `mise run test`
parses them, merges them together, and runs their tests.

## Declare a trigger

A trigger requests an action for a run when an observation meets its conditions.
For example, ask the delivery manager to review a run when its health changes
to **Off plan**. Add a second rule to check a report after file activity stops.

```yaml
workflow: reviews
initial: work
stages: [{id: work}]
triggers:
  - id: budget-review
    on: {event: run.health_changed, to: OffPlan}
    action: {kind: enlist_agent, role: delivery-manager}
    policy: automatic
  - id: check-report
    on:
      event: filesystem.changed
      root: reports
      patterns: ["**/*.md"]
      exclude: ["drafts/**"]
      changes: [added, modified]
      debounce: 2s
    conditions:
      - stage: work
      - artifact: {kind: design, status: present}
    action: {kind: run_check, check: report-quality}
    policy: notify
    cooldown: 10m
    overridable: true
```

Each `id` follows the workflow name rules and occurs once per pack. Each
rule has one `on` event, one `action` and a `policy`. Every condition must
match. An unknown fact cannot satisfy a condition.

> [!IMPORTANT]
> A declaration gives no permission to watch a folder, run a program or
> send data. The host must approve the root and the requested action separately.

### Choose the event and action

| Event | Fields in `on` |
| --- | --- |
| `run.started`, `run.blocked`, `run.completed`, `run.cancelled` | No other fields |
| `run.stage_entered`, `run.step_recorded` | Optional `stage` or `step`, respectively |
| `run.health_changed` | `to` selects `OffPlan`, `Stuck`, `Drifting`, `OnPlan` or `Idle` |
| `run.budget_exceeded` | Optional `budget` selects `lines` or `commits` |
| `pr.checks_changed` | Optional `result` selects `pending`, `passed`, `failed`, `cancelled` or `skipped` |
| `filesystem.changed` | A `root` name and relative `patterns`. Optional `exclude`, `debounce` and `changes`. The default includes `added`, `modified`, `deleted` and `renamed`. |
| `time.elapsed` | A `duration` and one continuous `condition`, such as `{stage: work}` |
| `time.schedule` | Local `time` such as `"09:30"`, `weekdays` such as `[monday, friday]` and a supported IANA `zone` such as `America/Chicago` or `UTC` |

Use one test per condition. Choose `stage`, `step`, `health`, `check-result`
or an `artifact` with a `kind` and a [status](#read-the-statuses).
Use positive whole numbers with `ms`, `s`, `m`, `h` or `d` for intervals.
Only a file event accepts `debounce`. Put `cooldown` on the rule.

For `run_check`, name a registered `check`. For `enlist_agent`, name a
`role`. Use a text `template` for `create_action_item` or `open_issue`.
For `open_issue`, also supply a configured `repository` name. A check
name cannot contain a shell command.

Use `draft_improvement` to [draft an improvement plan](improvement-workbench.md).
Supply the accepted revision IDs in `learnings`, the proposed `change`
and a `measure`. Choose `mode: child` with `target: current` for the
current run or `mode: independent` with a target such as `{work: task-1}`
or `{product: editor}`. The owner approves any trial separately.

### Restrict an inherited trigger

This workspace requires approval for the review and disables the report check.

```yaml
workflow: local-reviews
extends: reviews
triggers:
  - id: budget-review
    policy: approval_required
  - id: check-report
    enabled: false
```

The workspace can add a rule, add conditions, increase a cooldown or move
the requested policy from `automatic` toward `notify`, `approval_required` and
`prohibited`, in that order. A rule starts enabled and protected.
Only `overridable: true` permits the workspace to disable it. The workspace
cannot change an inherited source, action or permit, drop a condition or
enable a disabled rule. The policy root can replace a rule.

Inspect `EffectiveWorkflow.triggers` for the accepted rule, layer, file,
line and revision. Its `steps` include refused changes and their reasons.
The identity includes the project, parent workflows and stages, workflow
and local ID. A child run uses its own rules.

Each rule has a separate SHA-256 revision. Editing a pattern changes the
revision. Comments, file paths and mapping order have no effect. Trigger
edits leave the workflow digest for stages and steps unchanged. A pack
without `triggers` has an empty list and keeps its existing digest.

## Run workflows as durable live runs

Once a workflow pack resolves to an effective workflow, `mission-control run`
tracks live executions (`Campaign`, `Wave`, `Change`, and declared nested
`SubWorkflow` runs) in an append-only event store outside Git repositories. Each
live run pins its effective workflow's SHA-256 digest at start time, enforces
declared transitions, exit gates (`gate: ready`), and nested child declarations,
and evaluates model policies authoritatively on the server across the composed
`workspace -> workflow_chain -> stage -> step -> parent_run_chain -> run` stack.
See [Manage live workflow runs](project-commands.md#manage-live-workflow-runs) for the
`mission-control run` commands and JSONL schemas.

## Next steps

- [Workflows and scoring](workflows-and-scoring.md#inspect-a-stage-in-processes)
  shows how to inspect the effective workflow and its contracts in **Processes**.
- [Record and audit domain terms](domain-terms.md) shows how to define
  preferred labels for artifact kinds in the workspace data dictionary.
