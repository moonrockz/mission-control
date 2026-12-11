# Design

## Context

See [proposal.md](proposal.md) for the reason and the scope. This section gives only the facts of the code that the decisions use.

**What the code does now.**

| Fact | Evidence |
| --- | --- |
| The server accepts four preset names, and `custom-file` is one of them. | `pkgs/server/core/scorecards.mbt:31` |
| One function gives the next stage for all presets: `explore`, `propose`, `security` when the security gate is on, `implement`, `verify`, `archived`. | `pkgs/server/core/scorecards.mbt:459`, `:1053` |
| `.mission-control/workflow.toml` has `preset`, `min_scorecard` and `require_security_gate`. An unknown preset gives a note and the default. | `pkgs/server/core/scorecards.mbt:74` |
| The gates are five rules of the Rego package `mc.gates`. They apply to each item of each preset, and `gates_passed` is `allow`. | `default_rego_gate_policy` and `default_gate_specs` in the same file |
| The OpenSpec adapter gives a live change the stage `explore`, `propose`, `implement` or `verify` from its files and tasks, and gives each document a role. | `pkgs/server/core/openspec_adapter.mbt:269`, `:297` |
| The `State Contract` panel shows two lists of text. The `Plan` view fills them from the demonstration data, also for a live workspace. | `apps/web/ui/workflow_diagram.mbt:17`, `apps/web/plan/view.mbt:45`, `apps/web/state/mockup.mbt:1444` |
| `Settings` saves the preset of a fixed list of four. A different name in the file is lost at the next save. | `apps/web/state/model.mbt:1524` |
| The digest of `workflow.toml` is a part of the key of the scorecard cache. | `pkgs/server/analysis_cache.mbt:580` |

**The model that the owner decided, checked against the code.** The owner decided the model before this design. Each claim of it was checked. Five claims needed a correction or a limit.

| Claim of the model | Result of the check |
| --- | --- |
| A file artifact uses its resource URN. | True only for a bound resource. `Subject::iri` gives `urn:mc:res:<ulid>` for a bound subject and `https://mission-control.local/files/workspace/<path>` for an unbound subject (`pkgs/resource/view/facts.mbt:59`). The evaluation makes no binding. SRV-4 uses the IRI of the subject, which is one of the two. |
| Stages map to the states and the transitions of an OKF register. | True for the structure. A register is about concepts of one type, and an obligation reads only a `Record` (`pkgs/okf/register.mbt:152`, `:223`). A work item is not an OKF concept, so an obligation cannot check an artifact kind. MODEL-6 makes the register a projection, and the contract stays in the workflow package. |
| The presets keep their current stages. | The server and the UI disagree now. The server has one chain for all presets. The demonstration data of the UI removes `verify` for `lightweight-rfc-v1`. PACK-5 uses the chain of the server, because it sets `next_stage` on the wire, and the demonstration data gets `verify` for that preset. |
| A producer is an OKF actor. | True, with a limit. `Actor::parse` reads `human:`, `team:`, `process:`, `<scheme>:<id>` and `<producer>/<version>`, and gives the case `Other` for each other text, such as `security team` (`pkgs/okf/fields.mbt:259`). `Actor::is_valid` is false only for `Other` (`:300`). PACK-1 needs the parse and `is_valid`. |
| Facts have an origin. | `FactOrigin` has the resource itself, built-in code, the policy root, a bundle layer and the command line, each with a named graph `urn:mc:origin:*` (`pkgs/resource/view/facts.mbt:375`, `:402`). It has no origin for an adapter of an outside system. This change needs only the built-in origin. |
| A status has three values: missing, stale, fresh. | Not sufficient. No source of this change can state the kinds `code`, `test`, `check-result` or `review-verdict`. `missing` for such a kind would be a false statement. MODEL-4 adds the status `not tracked`. |
| The new vocabulary is in `https://mission-control.local/ns/`. | The code uses `urn:mc:` for its own terms (`urn:mc:fact:`, `urn:mc:type:`, `urn:mc:origin:`, `urn:mc:intent:`). The two forms do not conflict. The change `add-project-domain-language` (branch head `d3b7dcd5`, its `design.md` lines 88 through 120) gives the classes and the properties of the namespace `https://mission-control.local/ns/delivery#` and the 16 artifact kinds. MODEL-6 uses those terms as they are. |
| LID is a method with phases and review stops. | LID is Linked-Intent Development ([github.com/jszmajda/lid](https://github.com/jszmajda/lid)). Its README, read on 2026-12-10, gives six phases: HLD check, LLD check or draft, EARS specifications, intent-narrowing edge audit, tests first, code. The skill stops for a review after each phase. PACK-5 follows this list. |

**Constraints.**

- `moonrockz/mission-control-contracts` imports only `moonrockz/numerics` and `proton_contract`. It cannot use a type of `moonrockz/okf`.
- The server reads the configuration only from the committed project files, with a read that checks the real path and a limit of 2 MiB.
- A union on the wire uses the wrapper form `{"CaseName": {...}}` or a bare string.
- The server and the UI are in one release. A reply of a different release fails to decode, and the UI shows a notice (requirement `Reply that the UI cannot decode`).

## Goals / Non-Goals

**Goals:**

- One pure package that parses, checks and merges workflow packs, and that evaluates a contract. The server, and later the CLI, use the same package.
- The behavior of a workspace that has only `.mission-control/workflow.toml`, or no workflow file, stays the same: the same `next_stage`, the same gates, the same score floor.
- Each requirement of a contract can answer the question "why is this required" from its merge steps.
- A status never says more than the facts say.

**Non-Goals:**

- No change of the stage that the intent adapter gives to an item. A later change places an item from facts.
- No gate for one transition. The gate policy stays one policy for the workflow.
- No workflow editor and no list of the available workflows in `Settings`.
- No CLI command for workflow packs. The package has no I/O, so a later change can add `mission-control workflow validate` without a change of the package.
- No new fact origin and no fact store for artifacts outside the workspace.

## Decisions

The decisions follow one example. The workspace `shop` has the live OpenSpec change `add-status` with `proposal.md` and `specs/status/spec.md`. The adapter gives it the stage `propose`. The team uses the preset `openspec-sdlc-v1`. Its organization adds a policy pack, and one developer tries to remove a requirement.

#### Data flow of one evaluation

```mermaid
flowchart LR
  builtin[Built-in packs] --> merge
  policy["Policy root: section workflow, policy packs"] --> merge
  wspacks[".mission-control/workflows/*.yaml"] --> merge
  toml[".mission-control/workflow.toml"] --> merge
  merge["Merge (pure)"] --> eff[Effective workflow with steps and problems]
  packet[Packet documents and roles of each live item] --> facts[Artifact facts]
  eff --> eval["Contract evaluation (pure)"]
  facts --> eval
  eff --> gates[Rego gates with the effective score floor]
  eval --> reply[WorkspaceSdlc reply]
  gates --> reply
  eff --> reply
  reply --> panel[State Contract panel and Plan diagram]
```

The prose of SRV-1 explains this flow.

### MODEL-1. An artifact is a thing with an identity, a kind and a status

An artifact is anything that a stage needs or makes and that a source can check: a file, a pull request, a check result, a review verdict, an approval. An artifact has an IRI. A file of the workspace uses the IRI of its resource view subject. A thing outside the workspace uses its own IRI, for example the URL of a pull request.

A source states an artifact as an **artifact fact**: the IRI of the artifact, the IRI of its kind, the IRI of its work item, an optional producer, the origin of the fact, the time of observation, and an optional time at which the fact stops being valid. The work item IRI of a live intent item is its `IntentId`, `urn:mc:intent:<slug>-<hash>` (`pkgs/intent/ids.mbt:314`).

Alternative: a contract that names file patterns, such as `proposal.md`. Rejected, because it binds the model to OpenSpec and to files.

### MODEL-2. An artifact kind is an IRI, and a pack names it by a local name

A kind is an IRI. By default it is a SKOS concept of the scheme `https://mission-control.local/ns/artifact-kind#`. A pack writes `kind: task-list`, and the parser resolves it in that namespace. A pack can write a full IRI for a kind of its own scheme.

The parser does not check that the kind is in a dictionary. A dictionary is a file of a workspace, and the package has no I/O. The server gives the label: the preferred label of the concept in a dictionary of the workspace, or a label from the local name (`task-list` gives `Task list`). So a workspace without the dictionary file gets readable labels, and a workspace with it gets its own words.

A kind matches only the same IRI. `owner-approval` does not satisfy `approval`. A match through `skos:broader` needs the dictionary graph in the evaluation and a rule for cycles, and it is a later change.

The built-in packs name only kinds of the 16 concepts of the project data dictionary. This change makes no new kind IRI.

### MODEL-3. A contract belongs to a stage and has two lists

Each stage has `requires`, the kinds that the work of the stage needs, and `produces`, the kinds that the stage makes before the item leaves it. An entry has a kind and an optional producer (`by`). An approval is a kind (`owner-approval`, `review-verdict`, `security-sign-off`) in `produces`, with the approver as its producer.

The producer is a condition, not a note. The parser accepts as `by` only a text that `Actor::parse` reads and for which `is_valid` is true, so `security team` is an error and `team:security` is a producer. The evaluation counts for an entry with a producer only the facts that have the same producer (MODEL-4). Two producers are the same when their actors are equal: `review-agent/1` is not `review-agent/2`.

In the example, the stage `propose` of `openspec-sdlc-v1` requires `proposal` and produces `design`, `requirements-specification` and `task-list`.

Alternative: a contract on a transition. Rejected for this change: the UI and the adapter work with the stage of an item, and the question of a user is "what does my stage need". A contract on a stage also gives the entry needs and the exit needs of each transition.

### MODEL-4. Four statuses: present, stale, missing, not tracked

The evaluation gives each entry one status. The facts that **count** for an entry are the facts of its kind for the item and, when the entry has a producer, only those with the same producer.

| Status | Condition |
| --- | --- |
| `present` | A fact that counts is valid at the time of the evaluation. |
| `stale` | Facts count, and none is valid. |
| `missing` | No fact counts, and a source of the caller can state the kind. |
| `missing`, with the detail `producer expected` | No fact counts, the entry has a producer, and the kind is tracked or the item has a fact of the kind from a different producer or from none. The detail names the expected producer. |
| `not tracked` | No fact counts, no source of the caller can state the kind, and the item has no fact of the kind. |

The caller gives the set of tracked kinds. In this change the server gives the four kinds of the OpenSpec roles (SRV-4).

This changes the model of three statuses. The reason is in the Context table: `missing` for `code` would tell a user to wait for a thing that exists. When a later adapter can state a kind, the kind becomes tracked, and no pack changes.

A fact of the right kind from the wrong producer is evidence that a source states the kind. So the status is `missing` with the detail, also when the kind is not in the tracked set: the sign-off of `human:alex` does not satisfy a contract that needs `team:security`, and the panel says whose sign-off it needs. The facts of this change have no producer (SRV-4), so an entry with a producer on one of the four packet kinds shows `missing` with the detail until a source states the producer.

Alternative: `by` as a note that the evaluation does not use. Rejected in the review: a contract would show `present` for a sign-off of the wrong party.

### MODEL-5. Freshness comes from an end of validity of a fact

A fact has an optional time at which it stops being valid. A fact is valid at the time `t` when it has no such time or when `t` is before it. A source sets the time: a CI adapter sets it to the time of a newer commit, and an approval with a limited life sets a time in the future. The evaluation takes the time as an argument, so it stays pure.

The facts of this change have no end of validity, so no item of a real workspace is `stale` yet. The package tests and the pack tests cover `stale`. The wire does not carry the times of a fact: the scorecard cache returns a stored reply, and a time in it would be old.

Alternative: the source states `fresh` or `stale`. Rejected, because a fact that becomes stale after a known time would need a new statement of the source at that time.

### MODEL-6. A typed core, with the OKF register and RDF as projections

The package holds the workflow as typed values and evaluates a contract on typed facts. It gives two projections:

- An OKF register and a profile: the stages that are on are the states, and the effective transitions are the transitions. The caller gives the concept type and the state field. A team that keeps its work items as OKF documents gets the state checks of OKF from the same pack.
- Two RDF datasets with the terms of the delivery model of the project data dictionary (`https://mission-control.local/ns/delivery#`, prefix `delivery:`), each fact in the named graph of its origin.

| Statement | Subject | Object |
| --- | --- | --- |
| `rdf:type delivery:Workflow` | `urn:mc:workflow:<name>` | |
| `delivery:hasStage` | the workflow | `urn:mc:workflow:<name>:stage:<id>`, a `delivery:Stage`, for each stage that is on |
| `delivery:hasContract` | the stage | the IRI of the stage with `:contract`, a `delivery:Contract` |
| `delivery:requires`, `delivery:produces` | the contract | the IRI of the kind, for each entry that is not waived |
| `delivery:hasTransition` | the workflow | `urn:mc:workflow:<name>:transition:<start>:<end>`, a `delivery:Transition` |
| `delivery:fromStage`, `delivery:toStage` | the transition | the two stages |
| `rdf:type delivery:Artifact` | the artifact | |
| `delivery:ofKind` | the artifact | the IRI of the kind |
| `dcterms:isPartOf` | the artifact | the IRI of the work item |
| `delivery:producedBy` | the artifact | `urn:mc:actor:<actor>`, a `delivery:Producer` |

The contract is a node of its own, because the vocabulary gives `delivery:requires` and `delivery:produces` the domain `delivery:Contract`. A stage identifier has no colon, so the IRI of a transition has one reading. The IRI of a producer has the text of the actor in percent-encoded form: `team:security` gives `urn:mc:actor:team%3Asecurity`. The vocabulary has no property from an artifact to its work item, so the dataset keeps `dcterms:isPartOf`. The vocabulary has no property for the expected producer of an entry, so the dataset of the workflow does not have it.

A law keeps the two forms equal: for a contract without a producer in its entries, a kind is `present` or `stale` in the typed evaluation only when the dataset has an artifact of that kind for that work item. The later views and rules can query the dataset and get the result of the panel.

Cost: `moonrockz/okf` gets the import `moonrockz/rdf`. `moonrockz/resource` already imports it, so the publish order does not change. The IRIs of the terms are constants in one file of the package. The code wave of this change lands after the change `add-project-domain-language`, so a test then compares each constant with the vocabulary file `.mission-control/dictionary/delivery-model.ttl` and each kind of a built-in pack with `artifact-kinds.ttl`.

Alternative: evaluate on the RDF dataset. Rejected: the repository has no query engine for RDF, and a typed evaluation is smaller and total.

### PACK-1. One YAML format with the conventions of rule packs

A workflow pack is YAML with the top-level key `workflow`. The package `moonrockz/okf/workflows` parses it with `moonbit-community/yaml`, as `moonrockz/okf/packs` does. The parse raises a typed error with a line and a problem. A key that the format does not have is an error, so a wrong key is not a silent no-op. One key two times in one mapping is also an error, at the line of its second place: one reader of YAML uses the first value and a different reader the last, so `overridable: false` and `overridable: true` in one mapping would give two readings of one permit.

| Key | Where | Meaning |
| --- | --- | --- |
| `workflow` | pack | Name. 1 through 64 characters: `a`-`z`, digits, hyphens, starts with a letter. |
| `title`, `description` | pack | Text. The title is the name when the key is absent. |
| `extends` | change pack | Name of the workflow that the pack changes. |
| `score-floor` | pack | `value` (0 through 100) and `overridable`. |
| `initial` | definition | Identifier of the first stage. |
| `stages` | pack | List of stages. |
| `id`, `label` | stage | Identifier and label. A change pack gives no label. |
| `enabled` | stage | `true` when absent. |
| `overridable` | stage, entry, score floor | The mark that lets the workspace layer make a looser change. |
| `requires`, `produces` | stage | Lists of entries. |
| `kind`, `by` | entry | Artifact kind and producer. The producer is a valid OKF actor: `<scheme>:<id>` or `<producer>/<version>`. |
| `waive` | entry of a change pack | `true` removes the entry from the contract. |
| `transitions` | definition | List of `from` and `to`. |
| `tests` | pack | Test cases (PACK-4). |

### PACK-2. Two forms: a definition and a change pack

A pack without `extends` is a definition. It has all stages and all transitions. A pack with `extends` is a change pack. It can change the score floor, turn a stage on or off, set a mark, add an entry, give a producer and waive an entry. It cannot add a stage or a transition.

This limit keeps the rule "stricter only" exact: each change is one of a small set, and each has a known direction. A team that needs a different graph writes a definition. A definition also gets the policy of the policy root (LAYER-1).

Alternative: a change pack that inserts a stage. Rejected for this change: an inserted stage changes transitions, and the direction of that change is not clear.

### PACK-3. A stage that is off is bypassed

A stage has `enabled`. When a stage is off, the effective workflow has no transition with that stage as an end. Each transition into the stage becomes bypass transitions: from the start of that transition to each stage that is on and that the definition reaches from the stage through stages that are off. This gives the behavior of `require_security_gate` from data: with `security` off, `propose` goes to `implement`.

The bypass is a function with one result for each graph, also for a graph with a cycle and for a chain of packs:

1. The search for the ends of a bypass visits each stage one time, so a cycle of stages that are off ends.
2. A bypass transition with two equal ends is dropped. Example: `review` to `rework` and `rework` to `review`, with `rework` off, gives no transition `review` to `review`.
3. The list has each transition one time, at its first place. Example: `a` to `b`, `a` to `c` and `b` to `c`, with `b` off, gives `a` to `c` one time.
4. The order is fixed. The list has the transitions in the order of the stages of their starts. For one start, it has them in the order of the definition, and the bypass transitions of one transition take the place of that transition, in the order of the stages of their ends.

Rule 4 keeps a bypass at the place of the transition that it replaces. So the first transition from a stage, which gives `next_stage`, stays on the path that the author wrote first: `review` to `security`, `review` to `propose` and `security` to `implement`, with `security` off, gives `review` to `implement` and then `review` to `propose`. A sort of all transitions of one start by the stage of the end would move `next_stage` of `review` to `propose` when a stage is turned off.

Laws check the four rules on random graphs with cycles and on chains of several packs (task 2.2).

#### Preset openspec-sdlc-v1 with and without the security stage

```mermaid
stateDiagram-v2
  [*] --> explore
  explore --> propose
  propose --> security: security is on
  security --> implement
  propose --> implement: security is off
  implement --> verify
  verify --> archived
  archived --> [*]
```

The initial stage cannot be off. A definition with such a stage does not parse, and a change that turns it off is refused in each layer, also in the policy root.

### PACK-4. Tests of a pack

A pack can have `tests`, as a rule pack can. A test names a stage, gives facts by kind (with the optional producer `by` and the optional state `stale`), can list kinds that are not tracked, and gives the expected statuses. The run evaluates the stage in the effective workflow of the pack with no other layer. Each built-in pack and each pack of this repository has tests, and `mise run test` runs them.

```yaml
tests:
  - name: proposal is ready and the task list is not
    stage: propose
    facts:
      - kind: proposal
    expect:
      requires:
        proposal: present
      produces:
        task-list: missing
  - name: sign-off of the security team
    stage: security
    facts:
      - kind: security-sign-off
        by: team:security
    expect:
      produces:
        security-sign-off: present
```

A test fact needs `by`, because an entry with a producer counts only the facts of that producer (MODEL-4). Without it, no test could give `present` to such an entry.

### PACK-5. Built-in packs

The three presets of the earlier releases keep the chain of the server: `explore`, `propose`, `security`, `implement`, `verify`, `archived`. The stage `security` is off, with the mark `overridable`, in `openspec-sdlc-v1` and `lightweight-rfc-v1`, and on, with the mark, in `regulated-bpmn-v1`. The score floor is 85 with the mark. With these marks, each value of `.mission-control/workflow.toml` that the server accepts now gives the same result.

The contracts are new. No contract was in the server before, so this content is a proposal of this design. It follows the demonstration text of the UI where that text names an artifact. A team changes it with a pack, without code.

| Stage | `openspec-sdlc-v1` requires | `openspec-sdlc-v1` produces |
| --- | --- | --- |
| `explore` | none | `proposal` |
| `propose` | `proposal` | `design`, `requirements-specification`, `task-list` |
| `security` | `proposal`, `design` | `security-sign-off` by `team:security` |
| `implement` | `requirements-specification`, `task-list` | `code`, `test` |
| `verify` | `code`, `test` | `check-result`, `review-verdict` |
| `archived` | none | none |

`regulated-bpmn-v1` is the same, and adds `design` to `requires` of `implement` and `owner-approval` to `produces` of `verify`. `lightweight-rfc-v1` has no `design` and no `requirements-specification`: `propose` requires `proposal` and produces `task-list`, `implement` requires `task-list` and produces `code` and `test`, and `verify` requires `code` and produces `review-verdict`.

`lid-v1` has the title `Linked-Intent Development v1`. It has the six phases of the LID README, each with a review stop, and the last stage `done`:

| Stage | LID phase | Requires | Produces |
| --- | --- | --- | --- |
| `high-level-design` | 1, HLD check | none | `design`, `review-verdict` |
| `low-level-design` | 2, LLD check or draft | `design` | `design`, `review-verdict` |
| `ears-specs` | 3, EARS specifications | `design` | `requirements-specification`, `review-verdict` |
| `edge-audit` | 4, intent-narrowing edge audit | `requirements-specification` | `review-verdict` |
| `tests-first` | 5, tests first | `requirements-specification`, `review-verdict` | `test`, `review-verdict` |
| `code` | 6, code | `test` | `code`, `review-verdict` |
| `done` | none | none | none |

The pack makes no new kind. The dictionary of the change `add-project-domain-language` maps the HLD and the LLD of LID to the kind `design`, and the edge audit to `review-verdict`. So the review stop of `edge-audit` and its audit are one entry. The stage `done` is an addition, so that an item has a stage after the review of `code`.

Limit: the kinds do not tell the HLD from the LLD, and a fact has no stage. One `design` fact satisfies the two design stages, and one `review-verdict` fact satisfies each review stop. No source states these kinds for LID in this change. The Risks table has the mitigation.

The packs are YAML text in the package, embedded as string constants, and parsed one time. A test fails when a built-in pack does not parse.

### PACK-6. Packs for the delivery flows of this repository

The repository gets `.mission-control/workflows/standard-flow.yaml` and `.mission-control/workflows/ci-optimized-campaign-flow.yaml`, and `.mission-control/workflow.toml` with `preset = "standard-flow"`. They are workspace packs, not built-in packs, because they describe the factory of this repository and exercise the reads of the server.

The packs use the stage identifiers of the adapter where a stage of the flow is the same stage, so that a live OpenSpec change of this repository gets statuses: `explore`, `propose`, `implement` and `verify`. The other stages (`proposal-review`, `land`, `archive`, `publish`, and `wave-gate`, `integrated` and `final-pull-request` for the campaign flow) show their contract with no item in them, until a later change places items from facts.

`SOFTWARE_FACTORY.md` stays the single source of truth for the flows. It gets one sentence that names the two packs and says that the guide wins when they disagree. A test that `mise run test` runs parses the two packs, merges them with no problem, and runs their tests. The test is in `mise run test` and not in `mise run validate`, because a pack is code of the factory: a change of a pack is a change of code, and CI then runs the tests. The delta `tooling/software-factory` has the requirement for the two packs.

### LAYER-1. Three layers and their permits

The merge has this order:

1. **Preset**: the definition of the selected workflow. A built-in pack, or a definition file of the policy root or of the workspace.
2. **Policy root**: the eligible change packs that the section `workflow` of the committed project configuration names, in the order of the list `use`. The policy root has the permit for each change.
3. **Workspace**: the change packs of the chain of the selected workflow, from the pack next to the definition to the selected pack, then the settings of `.mission-control/workflow.toml`. The workspace layer can only make the workflow stricter.

The **chain** of the selected workflow is the selected pack and each pack that it reaches with `extends`, down to the definition. A change pack of the policy root is **eligible** when the packs that it reaches with `extends`, directly or through other packs of the policy root, have a pack of the chain. So a policy pack that extends a policy pack that extends the preset is eligible, and a policy pack for a different preset is not (LAYER-2). The search does not go through a workspace pack, because the merge applies a workspace pack only when it is in the chain.

A pack can have two places in the order: a policy pack that a workspace pack extends is in the list `use` and in the chain. The merge applies each pack one time, at its first place. Each pack has the permits of the layer that it comes from, not of the pack that extends it. So a workspace pack does not get the permits of the policy root when a policy pack extends it, and a policy pack keeps its permits when a workspace pack extends it.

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

This is the rule of rule packs (`okf/rule-packs`, requirement `Rule layers`): a more specific layer can only make the rules stricter, unless the policy root marks an item as overridable. The definition and the policy root set the marks.

In the example, the organization commits `policies/delivery.yaml`:

```yaml
workflow: org-delivery-policy
extends: openspec-sdlc-v1
score-floor:
  value: 90
  overridable: false
stages:
  - id: implement
    requires:
      - kind: design
```

A developer adds `.mission-control/workflows/team.yaml`, which extends `openspec-sdlc-v1` and waives `proposal` of `propose`, and sets `min_scorecard = 60` in `Settings`. The merge keeps the entry and the floor 90, and reports two `workflow-override-refused` problems. The entry `design` of `implement` has one step of the policy root that names `policies/delivery.yaml`.

### LAYER-2. The policy root can select the workflow

The workspace layer selects the definition, with `preset`. So a workspace could select a different preset, or its own definition, to leave the policy of the policy root. The section `workflow` of the configuration has the key `preset` to close this: when the policy root names a workflow, the workspace layer can select only that workflow or a pack that extends it.

When the policy root names no workflow, the workspace selects any workflow, as now. A change pack of the policy root that is not eligible makes no change, and the merge reports `workflow-policy-not-applied`, so the gap is visible.

A name that no pack has, a cycle of `extends`, or a chain of more than 8 packs gives the workflow `openspec-sdlc-v1` and a `workflow-not-usable` problem. This is the behavior of an unknown preset now: a note and the default.

**A workflow of the policy root that the merge cannot use does not open the selection.** The policy root states its intent with the key `preset`, also when the value is wrong. So the merge has three states for the key, and not two:

| Key `preset` of the policy root | Selected workflow | Selection of the workspace layer |
| --- | --- | --- |
| Absent | The selection of the workspace layer, or `openspec-sdlc-v1`. | Each workflow. |
| The name of a workflow that the merge can use | That workflow. | That workflow, or a pack that extends it. Each other selection gives `workflow-override-refused`. |
| The name of a workflow that the merge cannot use | `openspec-sdlc-v1`, with `workflow-not-usable`. | None. A selection that is not the named workflow gives `workflow-override-refused`. |
| A value that is not the name of a workflow: a wrong case, a space, an empty text, or a value that is not a text | `openspec-sdlc-v1`, with `workflow-not-usable`. | None. Each selection gives `workflow-override-refused`. |
| A key that the caller cannot read: a committed project configuration file that is there and that the server cannot read or parse, or a key `workflow` that is not a section | `openspec-sdlc-v1`, with `workflow-not-usable`. | None. Each selection gives `workflow-override-refused`. |

In the last three rows the merge applies no pack of the workspace, and each rule for a policy root that names a workflow stays in force: a workspace pack does not have the named name, and it does not make a policy pack eligible. Without the third row, a workspace pack that extends `openspec-sdlc-v1` with the score floor 0 would take the place of a workflow of the policy root that has a broken file. Without the fourth row, `preset = "Regulated-BPMN-v1"` would be the same as no key, and the workspace would select any workflow. The settings of the workspace layer still apply to `openspec-sdlc-v1` with the permits of that layer, so `min_scorecard = 60` lowers its score floor, which has the mark. The library has the type `PolicyPreset` (`NoPreset`, `Named`, `Invalid`) for the key, with the reason `InvalidPreset` (`NotAName`, `NotAText`, `PolicyNotReadable`), and the server has `CommittedPreset` (`NotStated`, `Stated`, `NotText`, `NotReadable`) for the value of the configuration.

**A project configuration that the server cannot read closes the selection.** The server cannot know then if the file states the key `preset`. Without the fifth row, a syntax error, a file of more than 2 MiB, a link out of the workspace, or the line `workflow = "regulated-bpmn-v1"` in place of a section would be the same as no policy, and one damaged line would open the selection to the workspace. So the server gives a `workflow-pack-invalid` problem that names the file and the reason, gives the merge `Invalid(PolicyNotReadable)`, and gives no pack of the key `use`. These are the cases:

| Committed project configuration | Policy for the merge |
| --- | --- |
| No file | `NoPreset`. Nothing states a policy. |
| A file with no key `workflow`, an empty file, or a top-level `workflow` key with no value (YAML `workflow:`) | `NoPreset`. The section has no key. |
| A file that is there and that the read refuses: not a regular file, a real path out of the workspace root, or more than 2 MiB | `Invalid(PolicyNotReadable)`. |
| A file that does not parse, or a YAML file that uses aliases | `Invalid(PolicyNotReadable)`. |
| A top-level key `workflow` of a file that is not a section or YAML null (including `nan`/`inf`, text, number, list, boolean, timestamp) | `Invalid(PolicyNotReadable)`. |

The server parses each committed file directly into its raw Ion AST (`@config.parse_file`, with a YAML alias guard that rejects aliases before expansion) and merges the `workflow` section fields in precedence order on the raw Ion values before any null-stripping or JSON conversion. This preserves exact Ion types (so `nan`/`inf`, YAML `null`/`~`/empty fields inside `workflow`, and TOML timestamps are never silently dropped or coerced to strings) and records the exact file path for each field (including empty subtables such as `[workflow.preset]`). `CommittedWorkflowPolicy` is a discriminated union (`Loaded` | `NotReadable`), and the core ignores any `policy_packs` whenever `policy` is `NotReadable`.

This rule has a cost: a syntax error in a different section of a committed file, for example `kb`, also closes the selection of the workspace until a user corrects the file. The problem names the file and the reason of the parser, and the workspace keeps `openspec-sdlc-v1` and its settings in that time. The alternative, a workspace that selects each workflow when the file does not parse, makes the policy only as strong as the syntax of one file.

**A name belongs to the layer with the higher right.** A workspace must not be able to remove a policy with a file name. So the right to a name has an order: a built-in pack, then a pack of the policy root, then a pack of the workspace layer.

| Packs with one name | Result |
| --- | --- |
| A built-in pack and a pack of a caller | The built-in pack stays. The pack of the caller is dropped with `workflow-name-conflict`. |
| A pack of the policy root and a pack of the workspace layer | The pack of the policy root stays, with its changes. The workspace pack is dropped with `workflow-name-conflict`. |
| Two packs of one layer | The two are dropped with one `workflow-name-conflict`. A workspace pack with the name of two such policy packs is also dropped. |
| The workflow that the policy root names with `preset`, and a workspace pack | The workspace pack is dropped with `workflow-name-conflict`, also when no other pack has the name. The merge then reports `workflow-not-usable` for the name. |

The last row closes one more way out: the policy root names `org-flow`, no policy pack defines it, and a workspace file defines `org-flow` with no security stage. Without the row, that file would be the selected workflow.

**When the policy root names a workflow, a policy pack does not extend a workspace pack.** The name of the selected workflow is not the only name that a policy pack uses: it also names its base, with `extends`. The policy root names `org-flow`, `org-flow` extends `corp-base`, and no policy pack has the name `corp-base`, because the file is not in the list `use` or does not parse. A workspace file with `workflow: corp-base` would then be the definition of the workflow of the organization. So, when the policy root names a workflow:

| Place of a workspace pack | Result |
| --- | --- |
| A base of a policy pack in the chain of the workflow that the policy root names | The workflow cannot be used. The merge reports `workflow-not-usable` with the two sources and uses `openspec-sdlc-v1`. |
| A base of a policy pack in the chain of the workflow that the workspace selects | The selection is refused with `workflow-override-refused`, and the merge uses the workflow of the policy root. |
| The pack of the chain that a change pack of the policy root extends | The change pack is not eligible. The merge reports `workflow-policy-not-applied` with the two sources. |

The third row is necessary because a change pack of the policy root has the permit for each change. Without the row, a workspace pack with the right name would make a policy pack eligible, and that pack could waive an entry of the workflow that the policy root names. With the three rows, the definition and the policy packs that the merge applies are the same with each workspace layer. When the policy root names no workflow, a policy pack can extend a workspace pack, because the workspace then selects any workflow.

Laws check the rule (task 2.2). They make random packs of the policy root and of the workspace, where a workspace pack can have the name of a built-in pack, of a policy pack, of the selected workflow or of a base that a policy pack extends and that no policy pack has, and they compare the merge with the workspace packs and the merge without them:

1. The merge uses the same packs of the policy root.
2. When the selection names no workspace pack, the two effective workflows are equal, apart from their problems.
3. When the policy root names the workflow, the effective workflow with the workspace packs has the definition of that workflow, and no item without the mark is looser: no entry is waived, no stage is off, and the score floor is not lower.
4. When the merge cannot use the workflow that the policy root names, or the value is not the name of a workflow, or the caller cannot read the policy, the effective workflow with each workspace layer has the name and the packs of the merge without a workspace layer. The law gives the workspace a pack that extends the default workflow, and the workspace selects it in one case of three.

Alternative: no key `preset` in the policy root, and an organization that trusts its workspaces. Rejected: the rule "stricter only" would be a statement that one line of a file removes.

### LAYER-3. Steps on each item, problems on the workflow

The merge never raises. It gives an effective workflow, and that value has:

- on the score floor, on each stage and on each entry, the steps that changed it, in merge order. A step has the layer (`Preset`, `PolicyRoot`, `Workspace`), the source (a built-in pack, a pack file, or a setting with file and key), the change and the result (`applied`, `refused` with a reason, `not applied` with a reason). This is the form of `LayerStep` of `moonrockz/okf/packs`.
- a list of problems with a code, a message and a source, for a change that has no item to attach to and for each refused change.

A waived entry stays in the list with the state `waived` and its steps, so the UI can say who removed a requirement.

### SRV-1. Pure merge and evaluation in the core, reads in the shell

[Data flow of one evaluation](#data-flow-of-one-evaluation) shows the parts. The shell (`pkgs/server/scorecards.mbt`) reads the files with the read of the rule plans: the real path is in the workspace root, the file is a regular file of at most 2 MiB. It reads at most 64 files of `.mission-control/workflows/` in the order of the names, and at most 64 files from `workflow.use` (deduplicated by canonical path key in a `Set`). It gives the texts to the core. A file that the list `use` of the policy root names and that is in `.mission-control/workflows/` is a pack of the policy root only: the server does not give it a second time as a workspace pack, so it does not conflict with itself. The core (`pkgs/server/core/`) parses the packs, makes the effective workflow, evaluates each item and builds the wire values. The core has no I/O and no failure: a file that cannot be used becomes a `workflow-pack-invalid` problem of the effective workflow. For a committed project configuration file, the shell keeps two results apart: a file that is not there gives the core nothing, and a file that is there and that the read refuses gives the core the policy `CommittedWorkflowPolicy::not_readable` (LAYER-2).

`valid_workflow_presets` and `next_stage_for` are removed. The valid names are the names of the usable packs and `custom-file`. The next stage is the end of the first effective transition from the stage of the item.

### SRV-2. The settings file is the last part of the workspace layer

`.mission-control/workflow.toml` keeps its form. The parse keeps the fact whether the file states each key. `preset` selects the workflow. `min_scorecard` is a change of the score floor. `require_security_gate` turns the stage `security` on or off. A key that the file does not state gives no change, so the default of the pack applies: `regulated-bpmn-v1` has `security` on.

`require_security_gate = false` for a workflow without the stage `security` gives no change and no problem, because `Settings` writes all three keys at each save. `require_security_gate = true` for such a workflow gives a `workflow-change-not-applied` problem.

`custom-file` stays a valid name. The server uses the definition of `openspec-sdlc-v1` for it, as it does now, and a pack cannot have that name.

`save_workspace_workflow` writes the file when the preset is a usable name and the floor is from 0 through 100, as now. A name of a pack is usable when the merge of the files of the workspace, with the workflow policy of the policy root, selects that name. So the save refuses a name that the policy root names and that only a workspace pack has, a workspace pack that does not extend the workflow of the policy root, and each workspace pack when the merge cannot use the workflow of the policy root or the server cannot read the project configuration. A built-in name and `custom-file` are always accepted; the reply then shows a refused selection. When a layer refuses a saved setting, the file has the setting, and the reply shows the refused step. The alternative, a refused save, would make `Settings` unable to write a file that the user can write in an editor, and the file would then disagree with what `Settings` shows.

### SRV-3. The stage of an item stays the stage of the adapter

The intent adapter gives the stage. When the effective workflow does not have that stage, or the stage is off, the evaluation of the item has `stage not in workflow` and no next stage. The scores and the gates of the item do not change. The UI names the stage and the workflow.

So `lid-v1` and the stages `proposal-review` or `land` of the repository packs show their contracts, and no OpenSpec item is in them in this change. A map from adapter stages to workflow stages in a pack was considered. It is not in this change, because the placement from facts of the later adapter change makes it unnecessary.

### SRV-4. Artifact facts from the packet of an item

For each document of the packet of a live intent item, the server states one fact with the built-in origin:

| Role of the document | Kind |
| --- | --- |
| Proposal | `proposal` |
| Design | `design` |
| Requirements specification with the baseline `Proposed` | `requirements-specification` |
| Tasks | `task-list` |

A requirements specification with the baseline `Current` and a custom role give no fact. The artifact IRI is the IRI of the subject of the resource view that the evaluation already has. The tracked kinds are these four. A fact of a packet document has no producer, because a file does not say who made it.

In the example, `add-status` has facts of the kinds `proposal` and `requirements-specification`. The contract of `propose` gives: `proposal` present, `requirements-specification` present, `design` missing, `task-list` missing.

Alternative: a fact `artifact-kind` on the resource view, which a classifier pack could state for the files of a team. This is the better long-term form, because it uses the origins and the trust rules that exist. It changes the replies of `read_resource_view` and the trust rules of rules, so it is for the adapter change.

### SRV-5. The gates do not change

The gate policy and the five gates stay. The policy input gets the effective score floor in place of the configured floor. The effective workflow on the wire lists the gates of the policy with `in_allow`, so the workflow, its contracts and its gates are in one value.

### SRV-6. The cache key gets the new inputs

The key of the scorecard cache gets a digest of each file of `.mission-control/workflows/` that the server reads and of each pack file that the policy root names. The cache already makes a digest of each committed project configuration file (`pkgs/server/analysis_cache.mbt:420`), so a change of the section `workflow` changes the key. A test changes a pack between two requests and expects the new contract.

### WIRE-1. New required fields on the SDLC reply

`WorkspaceSdlc` gets `effective_workflow`, and `WireItemEvaluation` gets `contract`. The field `workflow` keeps the saved settings, so `Settings` shows what the file has, and `effective_workflow.score_floor` has the value that the gates use. `next_stage` stays.

```json
{
  "name": "openspec-sdlc-v1",
  "title": "OpenSpec SDLC v1",
  "score_floor": { "value": 90, "overridable": false, "steps": [] },
  "stages": [
    {
      "id": "propose",
      "label": "Propose",
      "enabled": true,
      "overridable": false,
      "steps": [],
      "requires": [
        {
          "artifact_kind": {
            "iri": "https://mission-control.local/ns/artifact-kind#proposal",
            "label": "Proposal"
          },
          "overridable": false,
          "waived": false,
          "steps": [
            { "layer": "Preset", "source": { "BuiltIn": "openspec-sdlc-v1" }, "change": "Defined", "result": "Applied" },
            { "layer": "Workspace", "source": { "PackFile": ".mission-control/workflows/team.yaml" }, "change": "Waived", "result": { "Refused": "NotOverridable" } }
          ]
        }
      ],
      "produces": []
    }
  ],
  "transitions": [{ "from": "explore", "to": "propose" }],
  "gates": [{ "name": "Scorecard Floor", "in_allow": true }],
  "problems": []
}
```

The example leaves out the other stages and the steps of the score floor. The field of an entry is `artifact_kind`, not `kind`, so that no reader takes it for a union tag. Each union is in the wrapper form or a bare string.

The contract of an item is `"StageNotInWorkflow"` or `{"Evaluated": {"requires": [...], "produces": [...]}}`. A status entry has `artifact_kind`, `status` (`Present`, `Stale`, `Missing`, `NotTracked`), `artifacts`, and the optional `detail`. The one detail is `{"ProducerExpected": "team:security"}`, and the decode accepts it only with the status `Missing`.

The reply of the earlier release has no `effective_workflow`, so the decode fails, and the UI shows the notice of the requirement `Reply that the UI cannot decode`. Optional fields were considered and rejected: the repository decodes strictly, and the UI would need a second path for a reply without a workflow.

### WIRE-2. The contracts keep their own smart constructors

`moonrockz/mission-control-contracts` does not import `moonrockz/okf`. The wire types check a name, a stage identifier, a score floor, an IRI and the ends of a transition in their own constructors, and the decode fails with a validation error for a wrong value. A law in `tests/server-laws` gives random texts to the name check of the contracts and to the name check of the package and expects the same answer.

### UI-1. The panel and the diagram read the reply

For a live workspace with a reply, the `State Machine` and `BPMN 2.0` views of `Plan` take their nodes and stage controls from the stages of the effective workflow that are on, in the order of the reply. `workflow_diagram_panel` gets typed rows in place of two lists of text. A row has the label of the kind, the producer, the status as text (`Present`, `Missing`, `Stale`, `Not tracked`), the paths of the file artifacts, and the layer and the source of the step that set the entry. A `Missing` row with the detail names the expected producer, for example `Missing: needs team:security`. A refused step of an entry is a second line of the row.

The stage of the panel is the stage of the selected live item. A stage control of a stage with no item selects that stage, and the panel then shows the contract with no status. This needs one new field of the web state: the selected stage of the diagram.

A workspace without live data keeps the demonstration data. That data gets the stage `verify` for `lightweight-rfc-v1`, so that the demonstration and the server show the same stages for each preset. The diagram draws the stages in the order of the pack as one chain. A workflow with a branch shows each stage, and the drawing of the branch is for the viewer change. The `Board` and `Build` views keep their fixed stage columns in this change.

### UI-2. Settings keeps a workflow name that it does not list

`Settings` lists four presets. When the settings of the reply have a different name, such as `standard-flow` or `lid-v1`, `Settings` shows that name as the selected workflow and sends it at a save. The top bar and the project facts show the title of the effective workflow from the reply, in place of the fixed titles of `live_preset_title`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The contracts of the three presets are new content. A user can disagree with an entry. | The content is data in a pack. PACK-5 gives the tables for the review. A workspace pack changes an entry without a release. |
| Most kinds of `implement` and `verify` are `not tracked` in this change. The panel shows less than a user expects. | The status says the truth (MODEL-4), and the later adapter change adds sources. The text of the panel explains `Not tracked`. |
| One `review-verdict` fact would satisfy each stage of `lid-v1`, and one `design` fact would satisfy the HLD stage and the LLD stage, because a fact has no stage and the dictionary has one kind for the two designs. | No source states these kinds for LID in this change. The adapter change adds the stage or the subject of a fact before a source states it, or the dictionary gets narrower kinds. |
| An entry with a producer on a packet kind shows `missing` with the detail, because a packet fact has no producer. | No built-in pack has a producer on `proposal`, `design`, `requirements-specification` or `task-list`. The detail names the producer, and the guide states the limit. |
| The terms of the `delivery:` vocabulary can change before the change `add-project-domain-language` lands. | The names are constants in one file of the package. Task 2.6 compares them with the vocabulary files when they are in the branch. |
| `require_security_gate = false` that a policy root refuses leaves `Settings` with a value that has no effect. | The reply has the refused step and a problem, and `Plan` shows the problems. |
| The repository packs can become different from `SOFTWARE_FACTORY.md`. | The guide names the packs and wins. The packs have tests, and a change of a flow changes the pack in the same pull request. |
| A new `.mission-control/workflow.toml` in this repository changes what a test sees that opens the repository root as a workspace. | Task group 4 runs the full checks after the files are added. |
| The section `workflow` is new in the project configuration. | The review checked that the CLI accepts a section that it does not know, so this change has no delta for the CLI. Task 3.2 keeps a test of the read with the section. |
| A workflow with a branch is drawn as a chain. | Each built-in pack and each repository pack is a chain. The limit is in UI-1 and in the guide. |
| The reply grows with the steps of each entry. | A workflow has tens of entries, not thousands. The limit of 64 pack files and of 2 MiB for a file bounds the input. |

## Migration Plan

1. The package, the built-in packs and their tests land first. Nothing uses them.
2. The server change and the wire change land together with the web change, in one release, because the reply changes.
3. A workspace needs no migration. A workspace with only `.mission-control/workflow.toml`, or with no workflow file, gets the same next stages, gates and score floor. A test compares `next_stage` of the new code with a table of the results of `next_stage_for` for each preset, each stage and each value of `require_security_gate`.
4. Rollback: revert the commits. `.mission-control/workflow.toml` has the same form before and after. An earlier release reads a `preset` that is a pack name as an unknown preset, and uses the default with a note.

## Open Questions

- The titles of the stage labels and of the statuses in other languages. The labels of kinds come from the dictionary, and the status texts are fixed English text in this change.
- The property for the expected producer of an entry in the `delivery:` vocabulary. The dataset of MODEL-6 does not have it, and the view change needs it.
- Kinds that tell the HLD from the LLD of LID. The dictionary has one kind `design` for the two.
