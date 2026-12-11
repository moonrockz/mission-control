# Design

## Context

See [proposal.md](proposal.md) for the motivation. This section gives the current state that the decisions use.

The word "delta" is in four layers. Each row gives one place that the code has now.

| Layer | Current state | Evidence |
| --- | --- | --- |
| Facts of the resource view | The OpenSpec profile derives `type: Specification` and `type: Spec Delta`, and gives `type: Delta Section` with `operation` about a section | `pkgs/okf/openspec/types.mbt:228`, `pkgs/okf/openspec/profile.mbt:99`, `pkgs/okf/openspec/classifiers.mbt:18` |
| Canonical intent model | `ArtifactRole` has `SpecDelta` and `MainSpec`. `RequirementDeltaKind` has `Added`, `Modified`, `Removed` and `Renamed` | `pkgs/intent/model.mbt:9`, `pkgs/intent/model.mbt:40` |
| Wire contract | The role is the JSON string `SpecDelta` or `MainSpec`. A requirement has the member `kind` | `pkgs/contracts/app/intent.mbt:31`, `pkgs/contracts/app/intent.mbt:125` |
| Web UI | A requirement card reads the `operation` of an ancestor with `type: Delta Section`. Labels have `Spec delta`, `Spec Delta` and `Main Spec` | `apps/web/ui/view_cards.mbt:160`, `apps/web/review/live.mbt:191`, `apps/web/state/mockup.mbt:246`, `pkgs/contracts/app/intent.mbt:19` |

Four constraints shape the design:

- The web UI reads the facts of a requirement card only from the facts that the built-in origin trusts (`apps/web/ui/view_cards.mbt:143`). A new fact must keep that rule.
- `apps/web` imports `moonrockz/resource/view` and the contracts, and imports neither `moonrockz/okf` nor `moonrockz/intent`. The UI and the OpenSpec profile cannot share a constant from those modules.
- A `RENAMED Requirements` section of OpenSpec has `FROM:` and `TO:` lines and no requirement heading. The profile reads them into the renames of its structured content (`pkgs/okf/openspec/classifiers.mbt:54`, `pkgs/okf/openspec/projection.mbt:297`). The adapter does not read those renames, so no code makes the kind `Renamed` now (`pkgs/server/core/openspec_adapter.mbt:410`).
- OpenSpec 2.3.0 refuses a `MODIFIED` block that does not have each scenario name of the current requirement (`dist/core/validation/validator.js:689` of the installed CLI). The schema of this repository lets an author edit only the `## Purpose` of a capability in `openspec/specs/` (`openspec/schemas/moonrockz-design/schema.yaml:153`).

## Goals / Non-Goals

**Goals:**

- One neutral name for a document that states requirements, in the facts, the intent model, the wire contract and the UI.
- A `baseline` fact and a `requirement-change` fact that a profile of each framework can give, with the origin rules that `resource/classification` has now.
- A requirement with the change `Renamed` for each rename that an OpenSpec author states.
- An exact list of the places that keep the OpenSpec word.

**Non-Goals:**

- No comparison of two versions, no Git call and no new fact origin. See [VCS-1](#vcs-1-changes-from-version-control-are-a-later-change).
- No change to the delta sections of OpenSpec: the facts `type: Delta Section` and `operation`, the classifier `openspec-delta-section`, and the rule `openspec-delta-unknown-capability` stay.
- No shared module for fact names between the UI and the profiles. The UI reads the `requirement-change` fact by its key text, as it reads `name`, `keyword` and `type: Requirement` now.
- No alias for the old names: not in the JSON, not in the frontmatter of a native bundle, not in a rule selector.

## Decisions

The worked example is the change `add-status`. Its spec delta `openspec/changes/add-status/specs/app/status/spec.md` has two requirements and one rename, and the main specification `openspec/specs/app/status/spec.md` has the requirements `Score floor` and `Status row`:

```markdown
# Spec Delta

## ADDED Requirements

### Requirement: Hide status
WHEN a user hides the status, the UI SHALL remove the status row.

## MODIFIED Requirements

### Requirement: Score floor
WHEN a score is below the floor, the gate SHALL fail.

## RENAMED Requirements

- FROM: `### Requirement: Status row`
- TO: `### Requirement: Status line`
```

The decisions follow this document from the text of the file to the screen. [Flow of the baseline and the change](#flow-of-the-baseline-and-the-change) shows the path.

#### Flow of the baseline and the change

```mermaid
flowchart LR
  file["spec.md of add-status"] --> profile["OpenSpec profile"]
  profile -->|"type, baseline (derived fields)"| view["Resource view"]
  profile -->|"Delta Section, operation, Requirement, requirement-change (classifiers)"| view
  view -->|"requirement-change fact, built-in origin"| cards["Requirement cards in Review"]
  view --> projection["Structured content: requirements and renames"]
  projection --> adapter["OpenSpec adapter"]
  adapter -->|"role with baseline, requirement with change"| wire["WorkspaceIntent JSON"]
  wire --> rows["Packet rows and role labels in Plan, Build, Review"]
```

The profile is the only place that reads the delta sections. The view carries the neutral facts to the cards. The adapter carries the neutral model to the wire.

### TERM-1. One kind with a baseline, and a change for each requirement

A document that states requirements has the type `Requirements Specification`. The fact `baseline` about the full resource has the value `proposed` or `current`. The fact `requirement-change` about a requirement part has the value `added`, `modified` or `removed`.

For the worked example:

| Target | Facts now | Facts after this change |
| --- | --- | --- |
| The spec delta, full resource | `type: Spec Delta`, `change: add-status` | `type: Requirements Specification`, `baseline: proposed`, `change: add-status` |
| The main specification, full resource | `type: Specification` | `type: Requirements Specification`, `baseline: current` |
| The section `MODIFIED Requirements` | `type: Delta Section`, `operation: MODIFIED` | The same facts |
| The part of `Score floor` in the spec delta | `type: Requirement`, `name: Score floor` | The same facts and `requirement-change: modified` |
| The part of `Score floor` in the main specification | `type: Requirement`, `name: Score floor` | The same facts, and no `requirement-change` fact |
| The `FROM:` and `TO:` lines of the rename | `rename-from: Status row`, `rename-to: Status line` about their ranges | The same facts |

Why one type: a rule for "each requirement of a requirements specification" needs one selector for each framework and each baseline. With two types, each neutral rule has two selectors, and the baseline is in the type name a second time.

Why `baseline` and not `scope`: ISO/IEC/IEEE 29148 uses "scope" for the limits of a specification, LID has a "scoped LID", and the configuration editor of Mission Control has a `scope` of a setting (`apps/web/chrome/config_editor.mbt:81`). The same standard has the word "baseline" for the accepted set of requirements. The fact answers one question: is this specification the accepted baseline (`current`), or does a change propose it (`proposed`).

Alternatives:

- Keep `Spec Delta` and add a second, neutral type. Rejected: the product has two names for one thing, and the old name stays in each selector and each screen.
- Two types, `Proposed Specification` and `Current Specification`. Rejected: the baseline is a property of one kind.

The type name has the same letter case as each other type name of the profile (`Delta Section`, `Requirement`). The label for people is `Requirements specification`.

### TERM-2. Where the OpenSpec word stays

The word stays where the text names a concept of OpenSpec. The list is the acceptance criterion of the last task group: after the change, `git grep -n -i "spec.\?delta"` gives lines only in these places.

| Place | Reason |
| --- | --- |
| `pkgs/okf/openspec/` code and tests, and the tests of the profile in `tests/okf-laws/` and `tests/okf-openspec-acceptance/`: `DeltaOp`, `DeltaSection`, `DeltaFile`, `OpenSpecType::SpecDelta`, the classifier `openspec-delta-section`, the rule `openspec-delta-unknown-capability` | The OpenSpec profile reads delta sections |
| `pkgs/server/core/openspec_adapter.mbt`: the heading test `is_generic_heading`, the message of the `EmptySpec` diagnostic, the type `@openspec.DeltaOp`, comments | The OpenSpec adapter |
| Text of an OpenSpec document in a test or a fixture, such as `# Spec Delta` and `## ADDED Requirements` | The format of OpenSpec |
| A test of `apps/web` that asserts that the UI does not show `Spec Delta` or `Spec delta`, and the test of `pkgs/contracts/app` that asserts that the wire form refuses the role string `SpecDelta` | The scenarios of `Neutral name of a requirements specification` and the scenario `Role string of an earlier version` name the text that the product must not show or accept |
| `apps/openspec-ext/`, `openspec/schemas/`, `tests/openspec-ext-fixtures/`, the `openspec-*` skills | The OpenSpec extension and its generated files |
| `openspec/specs/okf/openspec/` and `openspec/specs/app/openspec-adapter/` | The requirements of the profile and the adapter |
| The names of the scenarios in `openspec/specs/`, and the requirements that this change does not edit | A scenario name is a label (SPEC-1) |
| `docs/guides/okf-and-openspec.md` and the OpenSpec section of `pkgs/okf/README.md`, where the text names the file of OpenSpec | The guide to OpenSpec |
| `.agents/skills/adversarial-review/SKILL.md`, `.agents/skills/code-review/SKILL.md`, the other changes in `openspec/changes/` | They name the files of an OpenSpec change of this repository |
| `openspec/changes/archive/` and the `# Spec Delta` heading of each delta file of a change | History, and the template of the schema |
| `openspec/changes/use-neutral-requirements-language/` | This change names the word that it removes |

Until the archive of this change, `openspec/specs/` also has the earlier text of each requirement that a delta of this change modifies. The archive replaces that text.

The words "main specification" stay in the requirements that this change does not edit. They name the `openspec/specs/` file of OpenSpec.

### TERM-3. Baseline of a spec delta of an archived change

The baseline comes from the location of the file. A spec delta of an archived change has `baseline: proposed` and `state: archived`.

Why: the baseline answers "does a change propose this document, or is it accepted". The `state` fact answers "is the change in progress", and the checks of the profile already read it (`pkgs/okf/openspec/checks.mbt:16`). A rule that selects `baseline: proposed` gets the same documents that `type: Spec Delta` selected.

Alternative: a third value for an archived change. Rejected: the owner decided two values, and `state` has the fact.

### OKF-1. Types of the OpenSpec profile and the native form

Observed: the profile finds the OpenSpec kind of a document from its type text only, in two places: for a document, `type_of` (`pkgs/okf/openspec/types.mbt:262`), and for a resource view, `requirement_parts_of` and `view_openspec_type` (`pkgs/okf/openspec/checks.mbt:108`, `pkgs/okf/openspec/checks.mbt:550`).

Proposed:

- `OpenSpecType` keeps its cases `Specification` and `SpecDelta`. They are the kinds of OpenSpec inside the profile. The two cases give the type text `Requirements Specification`.
- A new type, `Baseline`, has the cases `Current` and `Proposed`, with the texts `current` and `proposed` and a parser.
- One pure function gives the kind from a type text and an optional baseline text. Two helpers use it: one for an `@okf.Document`, from its concept type and its field `baseline`, and one for an `@view.ResourceView`, from the facts `type` and `baseline` about the full resource that the built-in origin trusts. They replace `OpenSpecType::of_concept_type`, which is the breaking change of the `moonrockz/okf` API.
- `derived_fields` adds `baseline` (`pkgs/okf/openspec/profile.mbt:69`). The vocabulary of the profile gets the key `baseline` with its two values. `import_keys` gets `baseline`, so the native form has it (`pkgs/okf/openspec/convert.mbt:14`).
- A native concept with the type `Requirements Specification` and no valid `baseline` has no kind. The rule `openspec-invalid-name` reports it, as it reports a missing `capability` now.
- A native concept with the type `Specification` or `Spec Delta` gets an `openspec-invalid-name` finding that names the new type and the baseline. Without this finding, an old native bundle loses each OpenSpec check with no message. `export_openspec` refuses such a concept, and a `Requirements Specification` concept without a valid `baseline`, with the error `NoSpecificationKind`, which holds the path of the concept and the same problem value as the finding (`SpecificationKindProblem`). The adversarial review found that the export left these concepts out and gave a plan with fewer files and no error.
- The classifier `openspec-renames` selects `in: { type: Requirements Specification, baseline: proposed }`.

Observed: the `in` selector of a classifier rule reads each key of its mapping, and each key must match. A key that is not `type`, `status`, `tag` or `bundle` matches a field of the document or a fact about the full resource (`pkgs/okf/packs/pack.mbt:692`, `pkgs/okf/packs/pack.mbt:723`, `pkgs/okf/packs/classify.mbt:837`). The derived field `baseline` thus matches as the derived field `capability` does.

Alternative: one new `OpenSpecType` case for the two files. Rejected: each check of the profile makes a decision on "main specification or spec delta", and the two cases keep those decisions typed.

### FACT-1. The `requirement-change` fact comes from a classifier in code

A new built-in classifier of the OpenSpec profile, `openspec-requirement-change`, runs after the pack rules of the profile. In a proposed requirements specification, for each part with the fact `type: Requirement`, it finds the nearest ancestor with the facts `type: Delta Section` and an `operation` of `ADDED`, `MODIFIED` or `REMOVED`, and gives `requirement-change` with the operation in lower case.

- The view builder gives a classifier only the facts that its origin trusts. The classifier has the built-in origin, so an `operation` fact of a bundle pack gives no `requirement-change` fact. The scenario `Operation fact of a bundle` tests this.
- A requirement heading in a `RENAMED Requirements` section gets no fact. OpenSpec states a rename with `FROM:` and `TO:` lines, and such a heading is not a rename. The fact has no value `renamed`: a rename has no requirement part in the text of the spec delta.
- The structured content of the profile (`pkgs/okf/openspec/projection.mbt:284`) continues to read `Delta Section` and `operation`. Two readers of one source can disagree, so the requirement `Change facts agree with the structured content` is a law in `tests/okf-laws/`.
- A requirement that is in no delta section gets no fact. This includes each requirement of a main specification.
- A document that is not a proposed requirements specification gets no fact, also when it has a delta heading. The classifier reads the facts `type` and `baseline` about the full resource, among the facts that the built-in origin trusts, as the selector of `openspec-renames` does. The code review found that a main specification with the heading `## MODIFIED Requirements` got the fact, while the adapter gives the requirements of a current requirements specification no change (MODEL-1). The scenarios `Delta heading in a main specification` and `Baseline fact of a bundle` test this.

Why a classifier in code and not a Rego rule: the classifier reads only the outline and the facts, has no text to parse, and must not use the step budget of a view. The clause classifier of the profile is the pattern (`pkgs/okf/openspec/classifiers.mbt:296`).

Alternative: no fact, and the UI continues to read `Delta Section`. Rejected: the UI then has the format of one framework in its code.

### FACT-2. The key is `requirement-change`, and `change` stays the name of a change

Observed: the OpenSpec profile derives the field `change` for each document of a change. Its value is the name of the change, and the vocabulary of the profile defines the key as "The change name." (`pkgs/okf/openspec/profile.mbt:101`, `pkgs/okf/openspec/profile.mbt:125`). Each fact key has one predicate IRI, `urn:mc:fact:` and the key (`pkgs/resource/view/facts.mbt:218`).

Decided: the key of the change of a requirement is `requirement-change`. One key then has one meaning and one predicate: `urn:mc:fact:change` is the name of a change, and `urn:mc:fact:requirement-change` is the change of a requirement. The profile does not rename its field, so the frontmatter of a native bundle keeps `change: add-status`.

The member of the wire contract and the field of the intent model keep the name `change`. There the member is in a requirement object, and no second meaning is possible.

### MODEL-1. The intent model has a role with a baseline and an optional change

Proposed interface of `moonrockz/intent`:

```moonbit
pub(all) enum SpecificationBaseline {
  Proposed
  Current
}

pub(all) enum ArtifactRole {
  Proposal
  Design
  RequirementsSpecification(SpecificationBaseline)
  Tasks
  Custom(AdapterId)
}

pub(all) enum RequirementChange {
  Added
  Modified
  Removed
  Renamed(from~ : IntentTitle)
}

pub struct Requirement {
  priv change : RequirementChange?
  priv title : IntentTitle
  priv text : String
  priv scenarios : ReadOnlyArray[ScenarioEntry]
}
```

- The baseline is in the role because only a requirements specification has a baseline. A design with a baseline is not a value that the model can make.
- `Requirement` replaces `RequirementDelta`. A requirement of a current specification is not a delta.
- The change is optional. The OpenSpec adapter gave `Added` to each requirement of a main specification (`pkgs/server/core/openspec_adapter.mbt:407`). That statement is false for an accepted specification, so the adapter now gives no change there, and no change for a requirement of a spec delta that is in no delta section.
- `Renamed` holds the earlier title. A rename with no earlier title is not a value that the model can make, and a reader gets the two titles without a parse of text.
- `ArtifactRole::label` gives `Requirements specification` for each baseline, and `SpecificationBaseline::label` gives `Proposed` or `Current`.
- The order of the documents of a reading packet does not change: proposal, design, proposed specification, tasks.

Alternative: two renamed roles, `ProposedSpecification` and `CurrentSpecification`. Rejected: a caller that wants "each requirements specification" must name two cases, and a third baseline adds a third role.

### REN-1. A renamed requirement comes from the rename lines

For the worked example, the structured content of the spec delta has one rename, from `Status row` to `Status line`. The adapter gives one requirement for it:

| Member | Value |
| --- | --- |
| Title | `Status line` |
| Change | `Renamed`, with the earlier title `Status row` |
| Text | Empty |
| Scenarios | None |

- The adapter sorts the requirements and the renames of a document by their lines, so the reply has `Hide status`, `Score floor` and then `Status line`.
- An incomplete rename gives no requirement. The rule `openspec-rename-incomplete` already reports it.
- A requirement heading in a `RENAMED Requirements` section gets no change, as FACT-1 gives no fact for it.
- The `EmptySpec` rule does not change: a spec delta with only an incomplete rename has no requirement and no `EmptySpec` diagnostic.

A unit test of the adapter uses a spec delta with a real `RENAMED Requirements` section.

### WIRE-1. The wire form changes with no alias

For the worked example, the role and two requirements of the spec delta are:

```json
{ "role": "SpecDelta", "requirements": [{ "kind": "Modified", "title": "Score floor" }] }
```

After this change:

```json
{
  "role": { "RequirementsSpecification": "Proposed" },
  "requirements": [
    { "change": "Modified", "title": "Score floor" },
    { "change": { "Renamed": { "from": "Status row" } }, "title": "Status line" }
  ]
}
```

The example leaves out the members that do not change. The role and the change `Renamed` use the wrapper form of a union, as `Custom` does now. A requirement with no change has no member `change`, by the rule of `pkgs/contracts/README.md` for a member without a value.

A decode of the role string `SpecDelta` or `MainSpec`, or of the change string `Renamed`, fails with an error that names the string. A decode of a requirement that has the member `kind` of an earlier version fails with an error that names `kind` and `change`. The adversarial review found that the decode ignored the member and gave a requirement with no change. No alias: the server and the UI bundle ship in one release, and an alias keeps the old name in the contract.

The kind text of a `MissingArtifact` diagnostic has the baseline, such as `missing_artifact:Requirements specification (proposed)` (`pkgs/server/core/openspec_adapter.mbt:1017`). Without the baseline, the text for a missing proposed specification and for a missing current specification is the same.

### UI-1. Cards read the `requirement-change` fact, and labels use the neutral name

- `build_structured_cards` and the Review card model read the `requirement-change` fact about the part of the requirement, among the facts that the built-in origin trusts. They do not look at the ancestors of the part. The member `delta_op` becomes `change` (`apps/web/ui/view_cards.mbt:98`, `apps/web/review/ears_view.mbt:93`).
- The badge shows `Added`, `Modified` or `Removed`. The CSS classes `delta-added`, `delta-modified`, `delta-removed` and `delta-renamed` become `change-added`, `change-modified` and `change-removed` (`apps/web/theme/styles/page.css:673`).
- The tag `Delta Section` on a section card stays. The UI shows it from a type fact and does not know the word.

Labels of a document:

| Place | Now | After |
| --- | --- | --- |
| Role label of the contracts (`WireArtifactRole::label`), used in Plan and Review | `Spec Delta`, `Main Spec` | `Requirements specification`, with the baseline `Proposed` or `Current` beside it |
| Packet row with no requirement (`apps/web/review/live.mbt:191`) | `Spec delta · <domain>` | `Requirements specification · <domain>` |
| Column of the specifications table in Plan (`apps/web/plan/view.mbt:1494`) | `Specification` | `Requirements specification` |
| Role chip of the detail popover for a current specification with no requirement (`apps/web/chrome/workspace_lifecycle.mbt:43`) | `Main Spec` | `Current` |
| Mockup data: the case `SpecDeltaDoc` and its label (`apps/web/state/mockup.mbt:228`, `apps/web/state/mockup.mbt:246`) | Kind `Spec Delta`, titles `Spec Delta: …`, the step `EARS spec deltas authored` | The case `RequirementsSpecDoc`, kind `Requirements specification`, titles `Requirements specification: …`, the step `EARS requirements authored` |

The short chip `Spec · 3` stays: it has no framework word.

Labels of the collection of the specifications with the baseline `current`. The word for the baseline is `current`, and the short form `specification` is correct where the view already shows the full term.

| Place | Now | After |
| --- | --- | --- |
| Summary of the Plan board (`apps/web/plan/view.mbt:1760`, `:1763`) and of Build (`apps/web/build/view.mbt:289`) | `9 main spec(s)` | `9 current specification(s)` |
| Plan header with no active change (`apps/web/plan/view.mbt:187`) | `Active: none (9 main specs)` | `Active: none (9 current specifications)` |
| List title in the `Specifications` view of Plan (`apps/web/plan/view.mbt:1626`) | `Committed Main Specifications (9)` | `Current specifications (9)` |
| Empty state of that view (`apps/web/plan/view.mbt:1245`) | `No committed Main Specifications` | `No current specifications` |
| Text of the Review landing page (`apps/web/review/landing.mbt:192`, `:207`) | `9 main specifications across …` | `9 current specifications across …` |
| Section of the Review landing page and the dock panel (`apps/web/review/landing.mbt:686`, `apps/web/review/live.mbt:356`) | `Main Specifications (2)`, `Main Specifications` | `Current specifications (2)`, `Current specifications` |
| Filter label and summary in Review (`apps/web/review/live.mbt:385`, `:1015`) | `Filter main specifications`, `Main specs:` | `Filter current specifications`, `Current specifications:` |
| Link from Build (`apps/web/build/view.mbt:297`) | `Browse Main Specs in Review ->` | `Browse current specifications in Review ->` |
| Status message (`apps/web/state/model.mbt:4367`) | `Opened main specification #1` | `Opened current specification #1` |

The identifiers of `apps/web` that have `MainSpec` or `main_spec`, such as `HoveredMainSpec` and `MainSpecifications`, get names with `CurrentSpec` (46 lines in 18 files on 2026-12-10).

### VCS-1. Changes from version control are a later change

The proposal gives the measurements. The change `derive-requirement-changes-from-git` adds the pure comparison of two versions with its laws, the shell that reads the base version, the fact origin and the cache. A comparison function with no caller is not in this change.

That change gets from this change: the optional change of a requirement, with the cases `Added`, `Modified` and `Removed`, and the `requirement-change` fact with its values.

Observed: the server already has pure Git plans. `base_plan` finds the base reference, and `tasks_at` reads a file of a commit with `git ls-tree` and `git show --no-textconv` (`pkgs/server/core/runs_plan.mbt:144`, `pkgs/server/core/runs_plan.mbt:604`).

That change decides:

- The identity of a requirement in two versions. The title is the candidate, and a framework with identifiers, such as `FR-001` in Spec Kit, can need a different identity.
- The white space rule of the comparison, so that a Git blob with LF and a work tree file with CR LF give no change.
- The base of a workspace: the merge base of `HEAD` and the base reference of `base_plan`, or a different commit.
- The cache: the text of a file at a commit does not change, so the key can be the commit and the path.
- The target of `removed`: the head text has no part for a removed requirement.
- The fact origin for version control, and which origins trust it. The UI reads requirement cards from the facts that the built-in origin trusts, so the trust rule must include the new origin.

### DICT-1. The data dictionary IRI

The change `add-project-domain-language` gives the kind the IRI `https://mission-control.local/ns/artifact-kind#requirements-specification`.

No code of this change needs an IRI for the kind:

- The type fact keeps the IRI that `resource/classification` defines for each type, `urn:mc:type:Requirements%20Specification`. A different IRI for one type name changes the requirement `Fact keys and types`, which is out of scope.
- The intent model and the wire contract name the kind with an enum case.

If the implementation finds a place that needs the IRI of the kind, it uses the dictionary IRI and no second IRI.

### SPEC-1. Requirement text that a delta cannot change

A delta cannot change a Purpose or the name of a scenario. The schema lets an author edit only a Purpose in `openspec/specs/`. This change edits two Purposes there, and keeps each scenario name.

| Capability | Text of the Purpose | New text |
| --- | --- | --- |
| `resource/classification` | The example: "in a spec delta", `type: Spec Delta` | "in a proposed requirements specification"; `type: Requirements Specification`, `baseline: proposed`; `requirement-change: added` in the row of the part `0.0` |
| `intent/canonical-model` | "specification deltas" | "requirements specifications with a baseline, changes of requirements" |

Ten scenario names keep the words "spec delta" or "main specification", such as `Classification of a spec delta` and `Spec delta with only a rename`. The text of those scenarios uses the neutral term.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A rule pack of a user with `type: Spec Delta` in a selector selects nothing after the upgrade, with no error | The commit has `!` and a `BREAKING CHANGE` footer, and `docs/guides/okf-and-openspec.md` gets a table of the old and the new selector. A finding for an unknown type in a selector is out of scope |
| A user replaces `Spec Delta` with `Requirements Specification` only, and the rule now selects the main specifications also | The guide and the requirement `Part selectors of a rule` show the selector with `baseline: proposed` |
| A second change of the campaign modifies the same requirement, such as `Shared app commands`, and the later archive overwrites the earlier text | The orchestrator archives the changes one at a time, and `openspec validate` of the later change fails when its `MODIFIED` block does not have a scenario of the current requirement |
| The `requirement-change` fact and the structured content of the profile disagree | The law of FACT-1 compares them for each spec delta of this repository |
| A count of requirements in the UI, such as `3 req`, now includes each rename | A rename is a change to a requirement. The count agrees with the rows that the packet shows |
| The type text of the profile and the label of the data dictionary get different letter case | DICT-1: the type text follows the type names of the profile, and the label for people is in one function of the contracts |
| The screenshots of the web UI show the old labels | Task groups 4 and 5 make the screenshots again, as the user documentation skill requires |
| The requirement of a spec delta outside each delta section loses its `Added` change on the wire | The proposal states the behavior change. The requirement card of such a requirement had no badge before this change |

## Migration Plan

The change needs no data migration in Mission Control: the server makes the workspace intent from the files for each request, and the UI bundle ships with the server.

A user changes these files of a project:

| File | Old text | New text |
| --- | --- | --- |
| Rule pack selector for spec deltas | `type: Spec Delta` | `type: Requirements Specification` and `baseline: proposed` |
| Rule pack selector for main specifications | `type: Specification` | `type: Requirements Specification` and `baseline: current` |
| Rego rule | `"Spec Delta" in input.resource.facts.type` | `"Requirements Specification" in input.resource.facts.type` and `"proposed" in input.resource.facts.baseline` |
| Frontmatter of a native OKF bundle | `type: Spec Delta` or `type: Specification` | `type: Requirements Specification` with `baseline: proposed` or `baseline: current` |

An `openspec/` tree needs no change: the profile derives the type and the baseline from the path.

Rollback: revert the commit. The change writes no file of a user.

## Open Questions

- The UI text that shows the term of the framework as context, such as "Requirements specification (OpenSpec: delta spec)". It needs the mapping schemes of `add-project-domain-language`. This change shows the neutral name and the baseline only.
