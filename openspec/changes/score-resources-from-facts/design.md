# Design

## Context

See [proposal.md](proposal.md) for the motivation. This section has only the facts that shape the design.

**What the code does today (observed):**

- `pkgs/server/core/scorecards.mbt` has the trait `DocumentScorer` (`:137`) and three scorers. Each scorer returns a deduction as an `Int32` and a list of findings. `score_document` (`:308`) subtracts the sum from 100 and limits the result to 0 through 100.
- `evaluate_sdlc_pure` (`:405`) gives a change the integer mean of its documents (`doc_sum / doc_cards.length()`), and 100 when it has no documents. The workspace rollup is the integer mean of these integers.
- The gate policy is a constant in the same file, the Rego package `mc.gates`. Its input has `score`, `min_scorecard`, `stage`, `artifact_count`, `tasks_completed`, `tasks_total` and `audit_findings`.
- `WireScoreFinding` (`pkgs/contracts/app/sdlc.mbt:4`) has `scorer`, `severity`, `message` and `document_path`. It has no points. `WireDocumentScorecard.score`, `WireItemEvaluation.score` and `WorkspaceSdlc.rollup_score` are `Int32`.
- The grade bands exist two times: `score_to_grade` (`pkgs/server/core/scorecards.mbt:119`) and `Score::grade` (`apps/web/state/shell_types.mbt:683`). The UI uses its copy for sample data and the grade text of the server for live data.
- The UI has no place that shows how a score was made. The `Project` panel shows the gates and at most four findings (`apps/web/chrome/shell.mbt:995`), the `Plan` board shows a badge (`apps/web/plan/view.mbt:423`), and the `Metadata` panel of Review shows a card with the gates (`apps/web/review/live.mbt:937`).
- The inspector of a perspective is a list of panels (`PerspectiveView.inspector`, `apps/web/ui/components.mbt:380`), and its slot shows one tab for each panel. The Knowledge Base reader gives `Links` and `Comments`, and each Review document view gives `Metadata` and `Comments` (`with_comments_panel`, `apps/web/knowledge/helpers.mbt:144` and `apps/web/review/helpers.mbt:195`). A tab has the identifier `dock-tab-<slot>-<role>-<panel id>` (`apps/web/state/sidebar.mbt:369`), and the model keeps the selected panel of the inspector for each perspective (`apps/web/state/model.mbt:6269`). The change `rename-notes-to-comments` made this in v0.10.0.
- The OpenSpec profile already has the rules `openspec-requirement-no-shall` and `openspec-requirement-no-scenario` (`pkgs/okf/openspec/checks.mbt:317`), with the severity error. Each reports one finding for a requirement, on the line of its heading.
- A rule plan is made only in the CLI: `prepare` in `apps/cli/command/validate.mbt:530` reads `KbSettings` (`apps/cli/settings/settings.mbt:61`) and calls `RulePlan::merge` (`pkgs/okf/packs/layers.mbt:486`). The server makes no rule plan, and it cannot import the settings package of the CLI, because the CLI imports the server.
- A layer can raise a severity. It can lower a severity or turn off a rule only when the policy root marks the rule as overridable (`pkgs/okf/packs/layers.mbt:62`).

**What this design takes from other changes:**

| From | What | Used for |
| --- | --- | --- |
| `add-numerics-decimal` | `Decimal` in `moonrockz/numerics` with `ToJson` and `FromJson` in the string form, and the optional argument `places` of `round` and `trunc` (its RND-1 and RND-2) | Points, scores, the wire, the shown score |
| `add-resource-read-model` | `ResourceView` with its `Subject`, its `Outline` of `Part` values with a `PartKey`, and its classification facts (its VIEW-1, FACT-1 and FACT-2) | The parts that a rule selects, and the form of a containment fact |
| `add-resource-read-model` | The selector key `part` with a mapping of facts, and the check `parts` (its RULE-1) | The selected parts of a scoring rule in a pack |
| `add-resource-read-model` | The origin of each fact, and the rule that a rule counts only the facts of its own layer, of a higher layer, of the resource itself and of built-in code (its TRUST-1) | The scored parts of a rule (SCORE-2), the members of a container (CONT-1), and the rule that a lower layer makes no scoring rule (RULE-2) |

The planning artifacts of the two changes are complete, and this design uses their names. TRUST-1 is an exception: this design refers to it by its id and uses no name of its types, because the two designs were written at the same time. The `MODIFIED` block of `Knowledge settings` in this change is a copy of the requirement after wave A, which has the key `trust_lower_facts` of TRUST-1, with the key `weight` added. Two things are not in `add-resource-read-model`, and this change owns them: a containment fact (containment is out of the scope of that change) and the rule plan in the server (its SRV-1 gives the server only the built-in classifiers). See CONT-1 and SRV-1.

**Constraints:** the scoring core has no I/O and gives equal results on four targets. A wire DTO is a different type from a core type. A wire union uses the union encoding rule of `CODING_STANDARDS.md`.

## Goals / Non-Goals

**Goals:**

- One formula for a part, a resource and a container, with no dependency on the size of a document.
- A weight is data in the rule layers, with the same stricter-only rule as a severity.
- Each number that the UI shows comes from the server, with the rule and the points that made it.
- The same rule gives the finding of `kb validate` and the points of a score.

**Non-Goals:**

- New kinds of checks. A team writes a scoring rule with the checks that the pack format and Rego have.
- A second formula, or a setting that selects a formula.
- A store or a cache of scorecards.
- A score for a comment or for a binding.

## Decisions

One example goes through the decisions. The change `add-status` is live and has four documents. The floor of the workspace is `min_scorecard = 95`.

| Document | Content |
| --- | --- |
| `proposal.md` | Uses the term `state`. The data dictionary says that `status` is the term to use. |
| `design.md` | No fault. |
| `specs/app/status/spec.md` | Three requirements. `Show status` has no fault. `Hide status` has no scenario. `Refresh status` has four scenarios, and the team allows three. |
| `tasks.md` | No fault. |

The team has a pack with one rule, and the project configuration raises its weight:

```yaml
pack: team-requirements
rules:
  - name: requirement-scenario-limit
    severity: info
    weight: 0.25
    select: { type: Spec Delta, part: { type: Requirement } }
    parts: { of: { type: Scenario }, min: 0, max: 3 }
```

```toml
[kb]
use = [".rules/team-requirements.yaml"]

[kb.weight]
requirement-scenario-limit = "0.5"
```

The selector and the check have the form of RULE-1 of the change `add-resource-read-model`. In that change, `parts` is the only check that can read a part, so a pack rule that selects parts has this check (SCORE-2). `min: 0` is necessary, because the minimum of `parts` is 1 by default, and `Hide status` has no scenario.

### RULE-1. A scoring rule is a rule of the plan that has a weight

A rule gets one new property, its weight in points. A rule with a weight of more than zero is a scoring rule. A rule with the weight zero reports findings as before, takes no points, and makes no target a scored target.

The weight is the points that one finding of the rule costs. In the example, the finding of `openspec-requirement-no-scenario` on `Hide status` costs 8 points.

This makes scoring a property of the rules that exist, not a second system. Each rule source can give a scoring rule: a profile, a rule pack, an embedded Rego check, and a standalone `.rego` policy. The same finding is in the report of `kb validate` and in the scorecard.

In a pack, the weight is the key `weight`. A rule without the key has the weight zero, so each pack that exists today keeps its behavior. A rule in code gives its default weight where it is defined. A standalone Rego policy gets its weight from the `kb.weight` setting, so its metadata format does not change.

Alternative: a separate list of scorers, as today. It keeps two answers to one question. The scorer for EARS reads `contains("SHALL")` and the check `openspec-requirement-no-shall` reads `SHALL` or `MUST`.

Alternative: the weight is what a target loses for a rule, however many findings the rule reports on it. The tab must then show a finding that costs nothing next to one that costs 12, and the sum of the points of the findings is not the deduction. A rule that must cost one time for a target reports one finding for that target.

### RULE-2. A weight follows the layers, as a severity does

`PlannedRule` gets `default_weight`, `weight` and `weight_layer`, next to `default_severity`, `severity` and `severity_layer`. `PolicyLayer` and `Layer` get a list of weights by rule name.

| Layer | Can do |
| --- | --- |
| The policy root (the configuration) | Set each weight to each value. |
| A bundle layer | Raise the weight of a rule that is a scoring rule at the policy root. Lower a weight only when the policy root marks the rule as overridable. Never give a weight to a rule that has the weight zero at the policy root. |
| The command line | The same as a bundle layer. This change adds no option for it. |

Only the policy root makes a scoring rule. A rule is a scoring rule at the policy root when its weight there is more than zero: the default weight of a rule from a source of the policy root, or a weight that the configuration sets. A rule that a lower layer adds has the weight zero, also when its pack gives it a weight.

The reason is the mean. A scoring rule adds scored parts, and a scored part without a finding has 100. If a bundle layer could make a scoring rule, a bundle could name each paragraph a `Filler` with a classifier of its own, select those parts with a rule of its own and the weight 0.01, and move `spec.md` from 97.17 to almost 100. TRUST-1 does not stop this, because that rule trusts the facts of its own layer. With this rule, a bundle layer can make a score lower and cannot make it higher, unless the policy root marks a rule as overridable. This is the rule for a severity and for `disable`, applied to a weight. An earlier version of this design let a bundle layer raise a weight from zero. The trust decision of the owner showed that fault.

Cost: a team that owns a bundle cannot score its documents with the rules of its bundle layer alone. The configuration must name the pack.

The owner confirmed this decision on 2026-12-07. The permit for a rule of a bundle is one line of the configuration that names its pack, such as `use = ["openspec", "./rules/team-x.yaml"]`. The pack is then a source of the policy root.

A refused change gives a `rule-override-refused` finding, and the weight stays. In the example, the pack gives `requirement-scenario-limit` the weight 0.25 and the configuration raises it to 0.5. The rubric shows both numbers (RUB-1).

The settings get one new key, `weight`, in the `kb` section and in the bundle layer (`x-mission-control`). An entry is a rule name with a points value. The value can be a number or a text. The text form is for a value that a parser can change when it reads a number, and it is the form that the example uses.

The weight of a pack rule is read from the text of the YAML value, not through a `Double`. Assumption: the YAML library gives the text of a number. A task verifies this. If the library gives only a `Double`, the pack format accepts the weight as a quoted text, and the task says so in the pack guide.

Alternative: a weight only in the rule source, with no key in the layers. A team must then copy a rule to change one number, and the rubric cannot say who changed a weight.

### RULE-3. The three scorers become rules

| Today | Rule | Source | Severity | Weight | Selects |
| --- | --- | --- | --- | --- | --- |
| EARS scorer, no `SHALL` (12) | `openspec-requirement-no-shall` | `openspec` profile, exists | error | 12 | each requirement part of a specification and of a spec delta |
| EARS scorer, no scenario (8) | `openspec-requirement-no-scenario` | `openspec` profile, exists | error | 8 | each requirement part of a specification and of a spec delta |
| Structural, fewer than 3 lines (15) | `openspec-document-too-short` | `openspec-quality`, new | warning | 15 | each OpenSpec document |
| Structural, no summary (8) | `openspec-document-no-summary` | `openspec-quality`, new | warning | 8 | each OpenSpec document |
| Structural, spec delta without a requirement (25) | `openspec-spec-no-requirements` | `openspec-quality`, new | error | 25 | each spec delta |
| Structural, tasks without a task (20) | `openspec-tasks-no-items` | `openspec-quality`, new | warning | 20 | each tasks document |
| Dictionary, deprecated synonym (15) | `dictionary-deprecated-synonym` | server, new | warning | 15 | each document that the audit reads |
| Dictionary, other finding (8) | `dictionary-synonym-normalization` | server, new | warning | 8 | each document that the audit reads |

The two requirement rules keep their code and their severity. They get a default weight and a declaration of their scored parts (SCORE-2). The scorer for EARS goes, and with it one of the answers to "does this requirement have `SHALL`".

The four structural rules are a new rule set, `openspec-quality`, in `pkgs/okf/openspec`. It is not a part of `openspec_checks`, because those checks are the checks of `openspec validate`, and `kb validate` must not get four new findings for each tree. The server adds the rule set to the policy root. A user can name it in `kb.use` for `kb validate`. The rules select no document of an archived change, as the checks do today.

The two dictionary rules are in the server, because the Prose Term Audit reads the data dictionary of the workspace. The server makes a profile for each evaluation that reports each audit finding as an issue on its document. The profile is a `ProfileSource` of the policy root, so the layers can change its weights and turn its rules off.

Each rule is a rule of the plan. The configuration can change its weight, change its severity and turn it off.

Alternative: the structural rules in `openspec_checks`. The test `the OpenSpec checks report nothing for this repository's tree` then depends on the prose style of each document in this repository.

### RULE-4. A replacement of a rule needs the `overridable` mark

On `main`, a rule of a lower layer with `replaces` turns off a rule of the policy root, and no mark is necessary (`Merge::add`, `pkgs/okf/packs/layers.mbt:332`). The test `a rule can replace an inherited rule` shows it (`pkgs/okf/packs/layers_test.mbt:141`). A lower severity and `disable` need the mark (`Merge::apply_layer`, `layers.mbt:434`). So a bundle can do with `replaces` what it cannot do with `disable`.

Example: the bundle `team-x` adds a pack rule with `replaces: openspec-requirement-no-scenario`, and the new rule never reports a finding. The requirement `Score floor` then has no finding and loses no points, and its item passes the `Error Findings` gate (GATE-1). RULE-2 does not stop this, because the new rule has the weight zero and the old rule does not run.

| Layer of the rule with `replaces` | Can replace |
| --- | --- |
| The policy root | Each rule. |
| A bundle layer or the command line | A rule that the policy root marks as overridable, and a rule that the same layer defines. |

A refused replacement does three things:

1. The named rule stays active.
2. The new rule runs as a rule that its layer adds. The merge result gives it no replaced rule, so `kb rules show` prints none.
3. The merge reports a `rule-override-refused` finding that names both rules.

A lower layer never replaces a rule of the merge itself (`policy_rules`, `layers.mbt:197`), as for `disable`.

A rule of a built-in rule set is overridable (`RulePlan::merge`, `layers.mbt:501`), so a bundle layer can replace an OKF conformance rule or an advisory rule, as before. A rule from a source of the policy root is overridable only when the configuration says so. The scoring rules of the server are such rules (SRV-1).

A replacement that this rule permits can remove points, because the new rule is a rule of a lower layer and has the weight zero (RULE-2). That is the meaning of the mark: the policy root lets a lower layer weaken the rule.

A standalone Rego policy gets the same test, because `RegoSource` uses the same `Merge::add` (`layers.mbt:421`).

The owner decided this on 2026-12-07. It is a breaking change of `moonrockz/okf`: a bundle or a command line that replaces a rule without the mark gets the finding, and the two rules run. Cost: a team that replaces a rule with a stricter rule of its own gets the findings of the two rules for one fault, until the configuration marks the rule as overridable. That is one line of the configuration. No pack of this repository uses `replaces`.

Alternative: no change. A bundle can then remove the points and the error finding of a rule of the policy root, and the law for a bundle layer must exclude each plan with a replaced rule. Alternative: a separate change after this campaign. The first release with scores then has the fault.

### SCORE-1. Points and scores are exact decimals

```moonbit
/// A number of points. Exact. From 0 through 100.
pub struct Points { priv value : @numerics.Decimal }
pub fn Points::Points(text : String) -> Points raise PointsError

/// A score. Exact. From 0 through 100.
pub struct Score { priv value : @numerics.Decimal }
```

These are proposed interfaces. `Points` is in the root package of `moonrockz/okf`, next to `Severity`, because the rule layers in `pkgs/okf/packs` use it and the scoring package imports the layers. `Score` and each other scoring type are in the new package `pkgs/okf/scoring`. `Points::Points` accepts plain decimal notation, such as `8`, `0.5` and `0.125`. It refuses a sign, an exponent, a value above 100 and each other text. The upper limit is the base score: a larger weight changes no score.

Neither type has `ToJson`. A mapper connects each of them to its wire DTO (WIRE-1).

Alternative: a fixed scale of two decimal places in an integer. It refuses `0.125`, and each rule that gives points from Rego then needs a conversion that can fail.

### SCORE-2. A finding takes points from the selected target that has it

A scoring rule has selected targets in a resource view: the resource, or parts of it. The source of the rule says which parts it selects:

| Source of the rule | Selected parts | Why the rule is valid |
| --- | --- | --- |
| A pack rule with the key `part` in its selector | The parts that the selector selects, as in `select: { type: Spec Delta, part: { type: Requirement } }` | The pack parser of `add-resource-read-model` refuses such a rule unless its check is `parts`. A weight does not change that rule of the parser. |
| A pack rule without the key `part`, with each check that the pack format has, also `rego` | None. The resource is the one target. | The targets of the rule are documents, as today. |
| A standalone Rego policy | None. The resource is the one target. | A policy has no selector. |
| A rule in profile code | The parts with the facts that the rule declares, in the documents of the types that the rule declares | No pack text exists, so the rule of the parser does not apply. The declaration does not change what the check reads. It says which parts the rule looks at, for the score. |

A rule in code declares its scored parts with a value, next to its default weight:

```moonbit
/// The parts that a rule in code looks at, for a score.
pub fn Rule::with_scored_parts(self : Rule, parts : ArrayView[PartSelection]) -> Rule
```

This is a proposed interface. A `PartSelection` has a document type and a mapping of part facts, which is the content of a selector with the key `part`. The two requirement rules declare the parts with the fact `type: Requirement` in documents of the types `Specification` and `Spec Delta`. They report one finding for a requirement on its heading line, which is the line where the part starts, so each finding is in a declared part. Assumption: the type for a mapping of part facts of `add-resource-read-model` is in `pkgs/okf/packs`, which the root package cannot import. The task then puts that type in the root package, as `Points` is. Task 1.2 checks this.

A later change that lets a second check read a part, such as a Rego check, gives that rule its parts as targets with no change to the formula.

A rule selects its scored parts with the facts that the layer of the rule trusts (TRUST-1 of `add-resource-read-model`): the facts of its own layer, of a higher layer, of the resource itself and of built-in code. For a pack rule, TRUST-1 says this for each selector and each check. For a rule in profile code, the scoring core applies the same rule to the parts that `Rule::with_scored_parts` declares. The layer of a rule is the layer whose source gives the rule.

Example: the pack of the configuration also has the rule `requirement-needs-scenario` of RULE-1 of that change, with `select: { type: Spec Delta, part: { type: Requirement } }`, `parts: { of: { type: Scenario } }` and the weight 8. The bundle layer of the bundle has a pack with two classifier rules: one names each list a `Scenario`, and one names each section a `Requirement`. For the rule of the policy root, and for the two requirement rules of the OpenSpec profile, nothing changes:

- `Hide status` has a list and no scenario. The rule does not count the `Scenario` fact of the bundle, so the requirement does not pass, and its part has 92.
- The sections that the bundle names `Requirement` are not scored parts of these rules, so they add no part with 100 to the mean. The resource has 97.17.
- The three requirements stay scored parts. A classification is a union of facts, so a fact of a lower layer can add a match and cannot remove one.

A finding belongs to the innermost selected part of its rule that has the part or the line of the finding. A finding in no selected part belongs to the resource. A rule with no selected part in a resource has the resource as its one selected target, so its findings belong to the resource.

In the example, `openspec-requirement-no-scenario` selects the three requirement parts. It reports one finding on the heading line of `Hide status`. That line is in the part of `Hide status`, so the part loses 8 points and the resource loses none directly.

This rule lets a rule that reports only a path and a line score a part. `Finding` (`pkgs/okf/validation.mbt:72`) has a subject and an optional line, and the outline gives each part its range of text. No rule source must learn a new way to report.

The selection is necessary, and the findings alone are not sufficient. `Show status` has no finding, but it must be in the mean with 100. Only the selection says that the rule looked at it.

Alternative: each finding belongs to the innermost part at its line, with no selection. A finding of a rule about a full document then lands on a heading part that no rule selects, and the points are lost.

### SCORE-3. One formula for a part, a resource and a container

| Target | Score |
| --- | --- |
| A part that a scoring rule selects | 100 minus the points of its findings |
| A resource with scored parts | The mean of its scored parts, minus the points of its own findings |
| A resource with no scored part, which a scoring rule selects | 100 minus the points of its own findings |
| A container with scored members | The mean of its scored members, minus the points of its own findings |

Each result has the lower limit 0. No upper limit is necessary, because points are not negative.

The example:

| Target | Calculation | Score |
| --- | --- | --- |
| `Show status` | 100 | 100 |
| `Hide status` | 100 - 8 | 92 |
| `Refresh status` | 100 - 0.5 | 99.5 |
| `spec.md` | (100 + 92 + 99.5) / 3 = 97.1666... | 97.17 |
| `proposal.md` | 100 - 15, no scored part | 85 |
| `design.md`, `tasks.md` | 100, no scored part, `openspec-quality` selects them | 100 |
| `add-status` | (85 + 100 + 97.17 + 100) / 4 = 95.5425 | 95.54 |

Today the same change gets 94: the spec gets 92, the team rule cannot exist, and the mean 94.25 is cut.

The score of a resource does not depend on its size. Nine requirements with the same fault give the score of one requirement with that fault. Today nine requirements without a scenario cost 72 points and thirteen cost all 100.

The members of a container come from containment facts (CONT-1). A member is a resource or a container. The server uses two containers: a live intent item, with its documents, and the workspace, with its live intent items. An archived change is not a member of the workspace. No rule of this change reports a finding on a container itself. The formula has the term, so a later rule about a full change needs no new formula.

The [Data flow of a score](#data-flow-of-a-score) shows the inputs. The scoring core is a pure function of a rule plan, the resource views and the findings.

```moonbit
pub fn score_resource(
  plan : @packs.RulePlan,
  view : ResourceView,
  findings : ArrayView[@okf.Finding],
) -> Scorecard

pub fn score_container(
  rubric : Rubric,
  container : ContainerRef,
  members : ArrayView[Scorecard],
  findings : ArrayView[@okf.Finding],
) -> Scorecard

/// The views that a containment fact puts in `container` (CONT-1).
pub fn members_of(
  container : ContainerRef,
  views : ArrayView[ResourceView],
) -> Array[ResourceView]
```

These are proposed interfaces. A `Scorecard` has its target, its outcome, the findings on the target itself with their points, one entry for each part or member, the lowest entry, the number of scored entries, the number of error findings and the digest of the rubric.

#### Data flow of a score

```mermaid
flowchart LR
  CFG["kb settings and bundle layers"] --> PLAN["Rule plan with weights"]
  SRC["Profiles, packs, Rego policies"] --> PLAN
  DOC["Documents"] --> VIEW["Resource views: parts and facts"]
  SRC --> VIEW
  ITEMS["Live intent items"] -->|"member-of facts"| VIEW
  PLAN --> VAL["Validation: findings"]
  DOC --> VAL
  PLAN --> CORE["Scoring core"]
  VIEW --> CORE
  VAL --> CORE
  CORE --> CARD["Scorecards and the rubric"]
  CARD --> GATE["Rego gates"]
  CARD --> WIRE["Wire replies"]
  WIRE --> UI["Badges and the Scoring tab"]
```

Alternative: a maximum deduction for each rule. It is simpler, but three faults in three requirements and three faults in thirty requirements still get the same score.

### CONT-1. Containment is a fact that the server states

The change `add-resource-read-model` has no containment fact. This change defines one, with the classification vocabulary of that change (its FACT-1 and FACT-2).

| Field | Value |
| --- | --- |
| Target | `Whole`: the resource that is the member |
| Key | `member-of`, so the predicate is `urn:mc:fact:member-of` |
| Value | The identifier of the container, as a plain literal. For a live intent item it is the text of its `IntentId`, such as `urn:mc:intent:add-status-5f0c9a1b`. |

Example: `<https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md> <urn:mc:fact:member-of> "urn:mc:intent:add-status-5f0c9a1b"`.

The scoring package owns the key. It gives the function that makes the fact for a container, and `members_of`, which reads it. No other code writes the text `member-of`.

The server makes the facts. It reads the documents of each live intent item of the workspace intent (`item.packet.documents`, `pkgs/server/core/scorecards.mbt:434`). For each such document it gives the view builder one `member-of` fact, as a fact of the caller. The fact has the built-in origin of TRUST-1, so each layer trusts it. The view of a document is thus the same for `read_resource_view` and for a score, and the fact is in both. A document of an archived change and a Knowledge Base document get no such fact. No classifier and no pack states containment in this change. `kb validate` states no containment fact, and it computes no score.

The scoring core reads the facts. `members_of(container, views)` gives the views that have the fact `member-of` with the identifier of the container and the built-in origin. It counts no `member-of` fact with a different origin. The metadata of a document gives a fact for each frontmatter field, so a document with the field `member-of` has such a fact with the origin of the resource itself. Without this rule, an author could put a document into the container of a different item and change the mean of that item. A resource with two such facts is a member of two containers. The core does not read the intent items.

The workspace is the one container whose members are not resources. Its members are the live intent items. An intent item has no resource view, and a fact has a target in a resource, so no fact can say "this item is in the workspace". The server gives the core the scorecards of the live intent items as the members of the workspace. An item that no `member-of` fact names is in that list. It has no member, so it has no score.

Alternative: the server gives the core the documents of each item directly, with no fact. The membership is then not in the view, and the reader and the `Scoring` tab need a second source for the line `In add-status`. Alternative: an IRI as the value. FACT-2 of that change says that each value other than a type is a plain literal, and this change does not change that vocabulary.

### SCORE-4. A target can have no score

A target has no score when no scoring rule selects it and it has no scored part and no scored member. The outcome is a union:

```moonbit
pub(all) enum Outcome {
  Scored(Score, Grade)
  Unscored
}
```

Today a change with no documents gets 100, which says "perfect" about a thing that nothing looked at. A Knowledge Base document that no team rule scores has `Unscored`, and the `Scoring` tab says so.

An unscored entry is not in a mean, and it is not in the number of scored entries. It is in the list of entries, so the tab can show it.

### SCORE-5. Only a mean rounds, and the grade uses the exact score

A mean is rounded to two decimal places with `mean.round(places=2)` of `moonrockz/numerics`. The mode is a tie away from zero (RND-1 of `add-numerics-decimal`): the mean of 100 and 94.25 is 97.125, and the score is 97.13. A subtraction is exact. A score can thus have more than two decimal places: a mean of 97.17 and one finding of 0.125 points give 97.045.

The grade compares the exact score with the bands: A from 90, B from 80, C from 70, D from 60, and F below 60. The score 89.99 is a B. The values of the bands are the values of today, and they have one copy, in the scoring core.

A score with one rounding at each level is equal on each target, because `Decimal` is exact and its division keeps at least 50 significant digits before the rounding.

### RUB-1. The rubric is a value of the library, with a digest

```moonbit
/// How scores and grades are made, for one rule plan.
pub struct Rubric {
  priv base : Score                         // 100
  priv bands : ReadOnlyArray[GradeBand]     // A from 90, B from 80, ...
  priv formula : ReadOnlyArray[FormulaLine] // the text for a part, a resource and a container
  priv rules : ReadOnlyArray[WeightedRule]  // rule, weight, default weight, source, layers
  priv digest : RubricDigest
}
```

`Rubric::of_plan` makes the rubric from a rule plan. `PlannedRule` already has the name, the description, the source and the layer that defines the rule. The weight fields are new (RULE-2). A rule with the weight zero is not in the rubric.

The formula is text that the library gives, one line for each level. The UI shows the text and has no sentence of its own about the formula.

The digest is a 64-bit FNV-1a value in the form `fnv1a64:<hex>`, the same form as the fingerprint of a document text. Its input is the base, the bands, the formula lines and the name and the weight of each scoring rule in the order of the rule names. The source and the layers are not in the input, because they do not change a score. Each scorecard names the digest. Two scorecards with the same digest were made with the same rules and weights.

The digest is a label for people and for a later cache. It is not a security value.

### GATE-1. The gate reads the lowest member, the count and the error findings

A mean hides a weak member. Nine documents at 100 and one at 0 give 90. One requirement without a scenario among thirty costs 0.27 points.

The gate input gets four values from the scorecard of the item:

| Key | Value |
| --- | --- |
| `score` | The exact score, as a Rego number. Absent when the item has no score. |
| `scored` | `true` when the item has a score. |
| `lowest_member_score` | The lowest score of the scored members. Absent when the item has no scored member. |
| `member_count` | The number of scored members. |
| `error_findings` | The number of findings with the severity error on the item, its documents and their parts. |

The default policy gets one new gate, `Error Findings`, which passes when `error_findings` is 0, and `allow` needs it. The floor gate passes for an item that has no score, with the detail `no score`: the configuration scores nothing for that item, and a gate that can never pass helps nobody.

In the example, the score 95.54 passes the floor of 95. The finding on `Hide status` has the severity error, so `error_findings` is 1 and the gates of `add-status` do not pass. Today the same change fails the floor with 94, and the missing scenario alone never stops a transition.

The floor stays an integer in `.mission-control/workflow.toml`. Rego compares it with the decimal score exactly.

The default policy does not read `lowest_member_score` and `member_count`. They are in the input for a later policy, and the `Scoring` tab shows them. This follows the decision that the first slice has no setting for the aggregation.

Alternative: the input gets the values and the default policy does not change. The gate then lets a change with a missing scenario pass on its mean, which is the fault that the lowest member and the error count are there to prevent.

### SRV-1. The server makes the rule plan of a workspace

The server needs a rule plan for each bundle of a workspace: the OpenSpec tree and each Knowledge Base bundle. It uses the same merge as `kb validate`, with the `kb` section of the configuration as the policy root and the bundle layer of the bundle. The server has no command-line layer.

The policy root of the server also has `openspec-quality` and the dictionary profile (RULE-3). The server gives them, and the `openspec` profile, as sources of the policy root. It does not give them as built-in rule sets of the merge, because the merge marks each rule of a built-in set as overridable (`RulePlan::merge`, `pkgs/okf/packs/layers.mbt:486`), and a bundle layer could then turn them off.

The decoder of the `kb` settings and the function that makes the layers move out of the CLI packages, to a package that the server and the CLI both import. The reading of files stays in the shell of each side. The proposed home is `pkgs/okf/packs`, which already owns the layers. The type `RuleSourceRef` of the CLI request package moves with them.

This change owns the move. SRV-1 of `add-resource-read-model` says that its server uses only the built-in classifiers and reads no rule pack, because it has no rule plan, and that the server gets the plan when a later change needs it for scores. This is that change.

With the plan, the server makes each resource view with the classifiers of the rule plan of the bundle of the document: the classifiers of the built-in profiles, and the classifier rules of the packs of the workspace. `read_resource_view` and the scores use that one view. The reason is the goal that one rule gives the finding of `kb validate` and the points of a score. A team rule that selects parts by a fact of a team classifier selects those parts in `kb validate`. With only the built-in classifiers, the same rule selects no part in the server, and the report and the score disagree. A second view only for the scores would let the `Scoring` tab name a part that the reader cannot show.

Cost: `read_resource_view` reads the configuration and the packs for each read, and a problem of the plan is in the problems of its reply. The requirement `Classifiers of the server` of `app/resource-views` names only the built-in profiles, so its text is not complete after this change. A delta is not possible now, because `add-resource-read-model` creates that capability and is not archived. The requirement `Classifier rules of the workspace in the server` of `app/scorecards-and-sdlc` states the behavior from the scoring side. The text of `app/resource-views` gets its update in wave B: after the pull request of wave A archives `add-resource-read-model`, this change gets a MODIFIED block for that requirement (task 6.5).

A problem of the merge, such as a refused change, is in the reply of each scoring command, in a list of problems.

Alternative: a second, simpler plan in the server, with only the built-in rules. A weight in the configuration then changes `kb validate` and not the score.

### SRV-2. One command changes its reply, and one command is new

| Command | Request | Reply |
| --- | --- | --- |
| `evaluate_workspace_sdlc` | workspace | `WorkspaceSdlc`, with an outcome in place of each integer score, and for each item the lowest member score, the number of scored members, the number of error findings and the digest of the rubric |
| `read_scorecard` | workspace, target | The scorecard of the target, with its entries, its findings, the problems of the merge and the full rubric |

The target of `read_scorecard` is a union:

```json
{"Document":{"path":"openspec/changes/add-status/specs/app/status/spec.md"}}
{"Item":{"item_id":"<IntentId of add-status>"}}
"Workspace"
```

The `item_id` is the `IntentId` that the workspace intent gives for the item.

The reply for `spec.md` of the example, shortened:

```json
{
  "target": {"Document": {"path": "openspec/changes/add-status/specs/app/status/spec.md"}},
  "outcome": {"Scored": {"score": "97.17", "grade": "A"}},
  "lowest": {"label": "Requirement: Hide status", "score": "92"},
  "scored_count": 3,
  "error_findings": 1,
  "entries": [
    {"label": "Requirement: Show status", "line": 5, "outcome": {"Scored": {"score": "100", "grade": "A"}}, "findings": []},
    {"label": "Requirement: Hide status", "line": 14, "outcome": {"Scored": {"score": "92", "grade": "A"}}, "findings": [
      {"rule": "openspec-requirement-no-scenario", "severity": "Error", "points": "8", "line": 14, "message": "the requirement `Hide status` has no scenario"}
    ]}
  ],
  "findings": [],
  "container": {"item_id": "<IntentId of add-status>", "outcome": {"Scored": {"score": "95.54", "grade": "A"}}},
  "problems": [],
  "rubric": {"digest": "fnv1a64:5d0c9a1b7e3f2a44", "base": "100", "bands": [], "formula": [], "rules": []}
}
```

An entry of a part has the file line where the part starts, counted from 1, as the line of a finding is. The link of UI-3 uses it. An entry of a member has no line.

`read_scorecard` is a read. It writes nothing and makes no binding: the subject of the view is bound or unbound as the read model found it. A scorecard does not go into a store, so an unbound subject is sufficient.

The command refuses a path that leaves the workspace root, with the containment rule that the commands for comments use (`pkgs/server/comments_files.mbt`).

`evaluate_workspace_sdlc` does not carry the full rubric for each item. It carries the digest. The `Scoring` tab reads the rubric with `read_scorecard`.

Alternative: the rubric in each reply of `evaluate_workspace_sdlc`. The UI calls this command for each change of the workspace, and the list of rules is the same text each time.

### WIRE-1. A score is decimal text on the wire

`moonrockz/mission-control-contracts` gets a dependency on `moonrockz/numerics`. A score, a points value and a weight are `Decimal` fields, which the string form of `Decimal` writes as text, such as `"97.17"`. No side reads a score through a `Double`.

An outcome uses the union encoding rule: `{"Scored":{"score":"97.17","grade":"A"}}` or `"Unscored"`. A severity is `"Error"`, `"Warning"` or `"Info"`.

`WireScoreFinding` gets `rule` and `points`, and an optional `line`. Its field `scorer` goes: the rule name says more. The decoder refuses a score outside 0 through 100.

This is a breaking change of the published contracts module. The server and the UI of one release change together, so no running pair has two forms. Alternative: new fields next to the integers. Each client must then know which of two scores is correct, and the integer cannot say "no score".

### UI-1. `Scoring` is one more tab of the inspector

The inspector takes a list of panels and shows one tab for each (Context). `main` made `Comments` such a tab in v0.10.0, because a user can miss a section at the end of a long panel. `Scoring` is one more panel in that list:

| Reader | Tabs of the inspector |
| --- | --- |
| Review, for a document of a change and for a main specification | `Metadata`, `Comments`, `Scoring` |
| Knowledge Base reader | `Links`, `Comments`, `Scoring` |

The panel has the id `scoring`, a vector icon, the label `Scoring`, an accessible title, and the grade of the open document as the badge of its tab. The tab has no badge for a document with no score and before the scorecard loads. It is the last tab, so the first tab stays the tab that a new page shows. The model keeps the selected panel for each perspective, so `Scoring` stays selected when the user opens the next document. The placement is the placement of the inspector role: `ui.panels.inspector` moves the three tabs together. The dock, the tab identifiers and `PanelDockConfig` need no change. One helper adds the panel after the `Comments` panel, in the two places that call `with_comments_panel`.

The requirement `Icon-first dock panel chrome and shared-slot tabs` of `app/workspace-shell` gets no delta. An earlier version of this design said that `Scoring` makes its list of panels false, and it had a MODIFIED block. That was wrong: `main` added the `Comments` tab with no change to that requirement, the `Scoring` panel declares each thing that the requirement asks for, and tabs for the panels of one slot are the behavior that it describes. The requirement for the tab is in `app/scorecards-and-sdlc`, in the manner of `Comments inspector tab in the Knowledge Base reader and Review` of `app/comments`. No requirement of `app/ui` names a dock panel.

The tab is there while a live reader shows a document, which is the condition of the `Comments` tab (`Model::comments_section`, `apps/web/state/comments.mbt:463`). A reader of sample data has no `Scoring` tab. The UI reads `read_scorecard` when a live reader opens a document of the workspace tree, so the badge needs no click. The owner confirmed the badge on 2026-12-07, with a limit. Task 7.4 measures one `read_scorecard` on the tree of this repository. If one read takes more than 1 second, the UI reads the scorecard only when the `Scoring` tab is selected, and the badge goes. The states of the tab follow the `Comments` tab:

| Open document | The tab shows |
| --- | --- |
| In the workspace tree | The scorecard, or `No score` with the rubric |
| From a mount outside the workspace tree | A sentence that a score is not available for the document. The UI calls no command. |
| In the workspace tree, and the server refuses `read_scorecard` | The message of the server |

The Knowledge Base reader gets the tab in this change, because a score is for each resource kind that has a view. A document from a mount outside the workspace tree gets no score. `read_scorecard` and `read_resource_view` take a path in the workspace and refuse a path that leaves its root, and the UI has no such path for that document (`kb_document_path`, `apps/web/state/comments.mbt:271`). The `Comments` tab has the same limit and says so in the same manner.

```text
Scoring                                                       A · 97.1

  3 scored parts, lowest 92
    100     Requirement: Show status
     92     Requirement: Hide status
              -8    openspec-requirement-no-scenario     error
    99.5    Requirement: Refresh status
              -0.5  requirement-scenario-limit           info
  Findings on the document: none

  In add-status                              A · 95.5    4 members, lowest 85

How this score is made
  Part       100 minus the points of its findings, not below 0
  Document   mean of its scored parts, to two decimal places,
             minus the points of its own findings, not below 0
  Container  mean of its scored members, to two decimal places,
             minus the points of its own findings, not below 0
  Grade      A from 90 · B from 80 · C from 70 · D from 60 · F below 60
  Rules      openspec-requirement-no-shall       12    openspec profile
             openspec-requirement-no-scenario     8    openspec profile
             requirement-scenario-limit         0.5    team-requirements, the configuration (was 0.25)
             openspec-document-too-short         15    openspec-quality
             ...
  Rubric fnv1a64:5d0c9a1b7e3f2a44
```

The line `In add-status` opens the scorecard of the container in the same tab: the four documents with their scores, the lowest member and the count. A control goes back to the document.

A target with no score shows `No score`, one sentence that no scoring rule selects it, and the rubric. The user then sees which rules exist and that none of them selects this document.

The other places that show a score keep their place and read the outcome: the badge of the `Plan` board, the Change & Gate Inspector, the card in the `Metadata` panel and the findings in the `Project` panel.

Alternative: a `Scoring` section at the end of the `Metadata` panel. v0.9.0 had the comments there, and `main` moved them to a tab because a user can miss a section at the end of a long panel. The rubric is the longest part of a scorecard, and it would be at that end. Alternative: a panel with its own role and its own placement setting. It adds a key to `[ui.panels]`, which is saved on disk, and a control in Settings. `main` rejected the same for `Comments`.

### UI-2. The UI shows a score and computes nothing

Outside the `Scoring` tab, the UI cuts a score to one decimal place with `score.trunc(places=1)` of `moonrockz/numerics` and shows no zero after the decimal point: `97.17` is `97.1`, `92` is `92`, and `89.99` is `89.9`, never `90`. A shown number thus never looks better than its grade. These places are the badge of the `Plan` board, the Change & Gate Inspector, the card in the `Metadata` panel and the findings in the `Project` panel.

In the `Scoring` tab, the UI shows each score as the decimal text of the server, with no cut: `97.17` is `97.17`. The tab says how a score was made, so a reader must be able to do the arithmetic of the formula with the numbers of the tab. The owner confirmed the two forms on 2026-12-07. `apps/web` gets a dependency on `moonrockz/numerics` for this function and for the decoder.

The grade is the grade of the server. `Score::grade` goes from `apps/web/state/shell_types.mbt`, and the sample data states its grades as values. The integer `Score` type stays for the floor on the Settings page, which is an integer from 0 through 100.

### UI-3. A finding or a part in the tab goes to its line in Source mode

A finding can have a line, and an entry of a scored part has the line where the part starts. The marks that exist are for comment threads. A click on a mark or a pin in the document selects the `Comments` tab (`Thread marks select the Comments tab` of `app/comments`). A click on the quote of a thread in that tab selects Source mode and moves the Source view to the mark (`QuoteChosen`, `apps/web/state/comments.mbt:1012`).

This change uses the second of these two behaviors and adds no mark:

- A click on a finding that has a line, or on an entry of a scored part, selects the Source mode of the reader and moves the Source view to that line. The `Scoring` tab stays selected.
- The document gets no highlight and no pin for a finding, in each reading mode. Thus no click in the document selects the `Scoring` tab, and each mark and each pin still selects the `Comments` tab.
- A finding without a line is text with no control. This applies also to each finding while the text of the document is not loaded.

Source mode is the one mode where a line is exact. The rendered text of Structured and Preview has no source offsets. The requirement cards of Review are made from parsed data and not from lines, so a thread in a requirement has no mark there (`Thread marks in Structured and Preview modes`). A finding on a requirement is the most frequent finding of this change, and it could have no mark in the default mode.

Two facts of the Source view apply. A line has its index from 0 in `data-line` (`apps/web/ui/source_view.mbt:560`), and a finding counts its file line from 1, as `@okf` does (`pkgs/okf/document.mbt:142`). A long text shows only some of its lines (`source_kept_lines`, `apps/web/ui/source_view.mbt:300`), so the chosen line is one more line that the view keeps, as the line of the add-comment control is.

Alternative: a pin for each finding in Structured and Preview, from the line spans of the blocks that `main` has now. A pin of a finding and a pin of a thread then need two looks and two click rules in one margin, and a requirement card can have neither. Alternative: no link. The user must then find line 14 by hand, and a comment thread already has this link.

### TEST-1. The worked example is the acceptance test

The acceptance scenarios in `tests/okf-acceptance/` use the example of this design with its numbers: the three part scores, 97.17 for the spec, 95.54 for the change, the lowest member, the count, one error finding, and the weight that the configuration raised.

The laws in `tests/okf-laws/` are:

- A points text that the constructor accepts gives the same text back.
- A score is from 0 through 100. The owner confirmed the lower bound 0 and the largest weight 100 on 2026-12-07.
- One more finding never raises the score of its target.
- A resource with `n` equal scored parts has the score of a resource with one such part.
- The order of the parts, the members and the findings does not change a scorecard.
- A mean is not below its lowest entry and not above its highest entry.
- A higher score never has a lower grade.
- An unscored member does not change the score of its container.
- A view without a `member-of` fact for a container is not a member of it, and the order of the views does not change the members.
- Each finding of the two requirement rules of the OpenSpec profile is in a part that the rule declares, for each fixture.
- A merged weight is not below the weight of the policy root, unless the rule is overridable.
- A merged weight is above zero only when the weight of the policy root is above zero.
- A bundle layer never raises the score of a resource, for a plan with no overridable rule: its classifiers, its rules, its replacements and its weights give a score that is not above the score of the policy root alone.
- A replacement by a layer below the policy root turns off a rule only when the rule is overridable or the same layer defines it, and a refused replacement leaves each rule of the layers above it active (RULE-4).
- A `member-of` fact that does not have the built-in origin does not change the members of a container.
- The digest does not depend on the order in which the rules are defined, and it changes when a weight changes.

A law in `tests/web-laws/` says that a shown score is never above the exact score and never in a higher band.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Scores change for each workspace. A long document gets a higher score, and a floor can be too low or too high. | The release notes say so. The guide has a table with the old and the new result for the usual cases. The floor stays under the control of the user. |
| The `Error Findings` gate stops an item that passed before, such as a draft spec with a requirement without a scenario. | The configuration can lower the severity of a rule or turn it off. The gate detail names the number of error findings, and the `Scoring` tab names each one. |
| A Prose Term Audit finding has no range, so it stays on the document, and many such findings still cost a document many points. | The lower limit is 0. A range for an audit finding is a later change, and the rule then selects parts with no change to the formula. |
| This design uses names and forms of two changes that are not code yet: `round` and `trunc` with `places`, the selector key `part`, the check `parts`, and the vocabulary of facts. | Each name agrees with the planning artifacts of those changes. Task 1.2 compares them with the code on the integration branch and stops when one does not hold. |
| The membership of a document in an item is a fact, and the membership of an item in the workspace is a list of the server (CONT-1). | An item is not a resource, so a fact about it needs a second kind of subject in the read model. The scoring core takes both as members, so a later fact changes no formula. The owner confirmed this on 2026-12-07. |
| `read_resource_view` gets the cost of the rule plan, and the text of `app/resource-views` is not complete until wave B (SRV-1). | The server makes the plan one time for a request. Task 6.5 adds the MODIFIED block after the archive of `add-resource-read-model`. |
| A rule in code and the classifiers can disagree on what a requirement is: the two checks use `parse_spec`, and the facts come from the classifier pack. | A finding in no selected part goes to the resource, so no points are lost. OSP-2 of `add-resource-read-model` compares the two, and a law says that each finding of the two rules is in a declared part. |
| The server runs validation for a bundle on each scoring command, and the UI reads a scorecard for each document that a live reader opens (UI-1). | The work is the same order as the scoring of today for the OpenSpec tree. For a Knowledge Base bundle it is new work. The digest and the fingerprints of the views are the key of a later cache. Baseline of 2026-12-07, before this change: the load of the `openspec/` tree of this repository (418 Markdown files, 4.0 MB) and all OpenSpec checks take about 0.46 s on native on macOS. Task 7.4 measures one `read_scorecard` on that tree. If one read takes more than 1 second, the UI reads the scorecard only when the `Scoring` tab is selected, and the badge goes (owner decision of 2026-12-07, UI-1). |
| A YAML or TOML number can go through a `Double` before the weight is read. | The settings accept a text. The pack reader takes the text of the value. A task verifies both with `0.1`, `0.125` and `0.3`. |
| A team uses `replaces` to put a stricter rule of its bundle in the place of a rule of the policy root. After RULE-4, the two rules run, and one fault gives two findings. | The `rule-override-refused` finding names both rules and says that the configuration does not mark the rule as overridable. The guide says how to add the mark. No strictness is lost. |
| TRUST-1 was written at the same time as this design. | This design uses only what is decided: the kinds of origin and the trust of a layer. Task 1.2 compares it with `add-resource-read-model` and with the code. |
| A mean hides a weak part. | The scorecard has the lowest entry, the `Scoring` tab shows it, and the gate reads the error findings. |
| Two rules about `SHALL` stay: `openspec-requirement-no-shall` and `openspec-requirement-not-ears`. | Only the first has a default weight. The change `add-rego-classifier-tier` puts both on the facts of the read model. |
| The contracts change breaks a client that reads the integer score. | The change is marked as breaking. The server and the UI are in one release. |

## Migration Plan

1. The changes `add-numerics-decimal` and `add-resource-read-model` are complete on the integration branch before the scoring core starts.
2. The weight in the pack format and in the merge lands first. It changes no behavior, because each weight is zero until a rule source or a setting gives one.
3. The scoring core, the default weights and `openspec-quality` land next. Nothing calls them yet.
4. The contracts, the server and the web UI change in one group of commits, because the wire form breaks.
5. No file of a workspace changes its format, so no data moves. A rollback is a revert of the commits of step 4.

## Open Questions

- Does `openspec-requirement-not-ears` get a default weight when the change `add-rego-classifier-tier` puts the EARS answer on the facts? The answer changes no interface of this change.
- Does `kb rules` show the weight of a rule? The merge result has it. The command is out of scope here.
- Is a cache of scorecards necessary? The digest and the fingerprints give its key. Measure first.
