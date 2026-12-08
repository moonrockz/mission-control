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
| `add-numerics-decimal` | `Decimal` in `moonrockz/numerics` with `ToJson` and `FromJson` in the string form; `Decimal::div_round(self : Decimal, other : Decimal, places~ : Int) -> Decimal raise DecimalError`, which rounds the exact quotient one time, with a tie away from zero; `add`, `sub`, `mul` and `from_bigint`, which raise `DecimalError`; the case `TooManyDigits(digits~ : Int64)` of `DecimalError` above `max_digits` (10000000 digits); `to_string`, the canonical text, which does not raise and is the plain notation for a power of ten from -7 through 20; and the optional argument `places` of `trunc`. This change does not use `to_plain_string`, which raises `DecimalError`. | Points, each mean, the wire, the shown score |
| `add-resource-read-model` | `ResourceView` with its `Subject`, its fingerprint, its `Outline` of `Part` values with a `PartKey`, and its classification facts (its VIEW-1, FACT-1 and FACT-2) | The parts that a rule selects, the fingerprint of a scorecard, and the form of a containment fact |
| `add-resource-read-model` | The selector key `part` with a mapping of facts, and the check `parts` (its RULE-1) | The selected parts of a scoring rule in a pack |
| `add-resource-read-model` | The origin of each fact, and the facts that a rule counts (its TRUST-1): the facts that the layer of the rule trusts, or each fact when the rule has the permit for the facts of lower layers. `PlannedRule::counted_facts(view)` gives the view with these facts, and the selector and the checks of one rule read only that view. | The scored parts of a rule (SCORE-2), the members of a container (CONT-1), and the rule that a lower layer makes no scoring rule (RULE-2) |
| `add-resource-read-model` | `SpecModel::of_view(view, text, dialects?)`, which reads only the facts that built-in code trusts and parses the requirement text again with the dialects of the caller (its OSP-2) | The scored parts of the two requirement rules (SCORE-2) |
| `add-resource-read-model` | The pure function of the server that makes a view, `resource_view_of(text, context)` in `pkgs/server/core`. Its `ViewContext` has the classifiers and the facts of the caller (its SRV-1) | The containment facts (CONT-1) and the classifiers of the plan (SRV-1) |
| `add-resource-read-model` | The requirement that the reply of `read_resource_view` gives each fact with each origin that its producers have | The origin of a fact of a workspace pack (SRV-1) |
| `add-rego-classifier-tier` | The definition of an empty spec delta of the OpenSpec adapter (`Empty spec delta diagnostic` of `app/openspec-adapter`), and the limits that the host sets for a Rego classifier | `openspec-spec-no-requirements` (RULE-3), and the views of the server (SRV-1) |

The owner decided on 2026-12-07, after the adversarial reviews of the five changes of the campaign, which change owns each thing that two changes use. This design names a type or a function of a different change only when the planning artifacts of that change or the owner decisions give the name. It refers to each other thing by its description. Task 1.2 compares each row of the table with the code.

The `MODIFIED` block of `Knowledge settings` in this change is a copy of the requirement after wave A, with each scenario that the requirement has then: the key `trust_lower_facts` of TRUST-1 and the scenario `Permit key is a known key`, with the key `weight` and one scenario added. The OpenSpec CLI refuses an archive when a `MODIFIED` block does not have a scenario of the current requirement. The adversarial review found that fault in an earlier version of this change. Task 8.3 archives the changes in their order in a copy of the repository.

Two things are not in `add-resource-read-model`, and this change owns them: a containment fact (containment is out of the scope of that change) and the rule plan in the server (its SRV-1 gives the server only the built-in classifiers). See CONT-1 and SRV-1.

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

A rule gets one new property, its weight in points. An active rule of a plan with an effective weight of more than zero is a scoring rule. A rule with the weight zero, and a rule that a layer turned off or replaced, reports no finding that takes points and makes no target a scored target. `RulePlan::scoring_rules()` gives the scoring rules of a plan. The rubric, the scoring core and the Rules view of `add-rule-views` use this one function, so a disabled or a replaced rule with a weight is in none of them (round 2 review of `add-rule-views`).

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

The reason is the mean. A scoring rule adds scored parts, and a scored part without a finding has 100. If a bundle layer could make a scoring rule, a bundle could name each paragraph a `Filler` with a classifier of its own, select those parts with a rule of its own and the weight 0.01, and move `spec.md` from 97.17 to almost 100. TRUST-1 does not stop this, because that rule trusts the facts of its own layer. With this rule, a bundle layer can make a score lower and cannot make it higher, unless the policy root marks a scoring rule as overridable or gives a scoring rule the permit for the facts of lower layers (SCORE-2). This is the rule for a severity and for `disable`, applied to a weight. An earlier version of this design let a bundle layer raise a weight from zero. The trust decision of the owner showed that fault.

Cost: a team that owns a bundle cannot score its documents with the rules of its bundle layer alone. The configuration must name the pack.

The owner confirmed this decision on 2026-12-07. The permit for a rule of a bundle is one line of the configuration that names its pack, such as `use = ["openspec", "./rules/team-x.yaml"]`. The pack is then a source of the policy root.

A refused change gives a `rule-override-refused` finding, and the weight stays. In the example, the pack gives `requirement-scenario-limit` the weight 0.25 and the configuration raises it to 0.5. The rubric shows both numbers (RUB-1).

The settings get one new key, `weight`, in the `kb` section and in the bundle layer (`x-mission-control`). An entry is a rule name with a points value. The value can be a text or a number. A text is exact, and it is the form that the example uses. A number of the configuration is a floating-point number after the TOML reader, so the settings decoder reads it through the shortest plain decimal text that gives the same number: the number `0.1` is 0.1, and the number `0.5` is 0.5. A number with more digits than a floating-point number keeps is the nearest such number. The owner decided this rule for a number on 2026-12-07.

One consequence of that decision is not a separate decision. The adversarial review showed that the TOML reader gives one value for `100.00000000000000001` and for `100.0`. The shortest text that gives that number is `100`, so the number `100.00000000000000001` is the weight 100, and the settings report no problem. The text `"100.00000000000000001"` has more than 6 decimal places, so the settings refuse it. The guide says to use a text when each digit matters.

The weight of a pack rule is read from the text of the YAML value, not through a `Double`. The adversarial review verified that the pack reader keeps the text of a number as it is written: with `moonbit-community/yaml@0.0.10`, the texts `0.10000000000000001`, `100.00000000000000001` and `1e0` came back with no change. The points grammar then refuses each of these three texts (SCORE-1). Task 2.2 keeps a test for this.

A rule of the merge itself (`rule-override-refused`, `rule-disabled`, `rule-pack-invalid`) reports about the plan: its subject is the configuration, a pack or a policy file. The round 2 review showed that a weight on such a rule made each refusal a rule problem (SCORE-6), so one refused change of a bundle failed the gates of each item. A finding of a rule of the merge itself takes no points and makes no rule problem, also when the configuration gives the rule a weight. A source of the policy root that does not load has its own rule problem, which does not need these findings (SCORE-6). The owner decided on 2026-12-08 that this applies to each finding of a rule of the merge itself, also to a finding on a document, such as `rego-classifier-failed` of `add-rego-classifier-tier`. Such a finding stays visible, and when its severity is error, it is one error finding of the scorecard of its document, so it counts for the `Error Findings` gate. It never takes points and never makes a target, whatever its weight, and a rule of the merge itself is never a scoring rule. The round 3 review showed that the earlier text gave a failed classifier of a bundle with a root weight of 8 two values: 92, because the text charged a finding about a document, and 100, because task 3.3 gave each finding of a rule of the merge zero points. The value 92 was also a change of a score by a bundle that the law below does not permit.

#### What a bundle pack can do to a score

The owner gave this law to this change on 2026-12-07 (the text of the Rules view belongs to `add-rule-views`), and gave it this text on 2026-12-08: a bundle changes a score only through a replacement that the policy root permits, facts that a rule with the permit counts, or a profile of the product that it names. The three ways are:

- A replacement that the policy root permits: the policy root marks a scoring rule as overridable, and a rule of the bundle replaces it (RULE-4). The new rule has the weight zero, so the points of the old rule go.
- Facts that a rule with the permit counts: the policy root gives a scoring rule the permit for the facts of lower layers, and a classifier of the bundle changes its targets (SCORE-2).
- A profile of the product that the bundle names: the bundle layer names a built-in profile, such as `openspec`, and its facts, documents and links apply to the documents of that bundle for each rule (see below).

The rules of the bundle pack have the weight zero, so their own findings take no points. The round 2 review of `add-rule-views` showed that a view that says "the rules of this pack cannot change a score" is false for the first way. The Rules view describes an applied replacement on each rule that it changes.

The round 2 review found a third way. Validation gave each check the profile definitions of each profile of the plan, such as the vocabulary of the fields (`pkgs/okf/packs/layers.mbt:385`). A bundle pack with only a vocabulary changed the result of a profile rule of the policy root from one finding to none, with no permit and no replacement. With the weight 8, the document went from 92 to 100.

The owner decided on 2026-12-07 to close this way for the vocabulary of a rule pack and of a standalone Rego policy. A rule without the permit for the facts of lower layers gets such a vocabulary only from the layers that it trusts, as it gets only their facts (TRUST-1 of `add-resource-read-model`). A rule with the permit gets the vocabulary of each layer, as today. The merge keeps the layer of each pack vocabulary that it collects (`Merge::add_sources`, `pkgs/okf/packs/layers.mbt:369`), and validation gives each rule the vocabulary of its trust. In the example, the profile rule of the policy root does not know the field that the bundle vocabulary defines, so it reports the field, and the document keeps 92.

A profile of the product is different. The owner decided on 2026-12-08 that a built-in profile that `kb.use`, a bundle layer or `--use` names is product code for each layer, also when only a bundle turns it on. Its facts keep the origin `BuiltIn`, which the policy root trusts. Its vocabulary, the documents that it admits, their derived metadata and its links are the same for each rule. Validation thus keeps one context for a run, with the documents and the graph of each profile of the plan, as today. Only the vocabulary that rule packs and standalone Rego policies define is filtered by trust.

An earlier version of this design gave each set of trusted layers its own context, with its own vocabulary, documents and links. The round 3 review showed two faults of that version. First, the server makes one view with each classifier, and the classifier of a profile that only a bundle turns on gives facts with the origin `BuiltIn`, so a separate vocabulary and graph could not take those facts away from a rule of the policy root. Second, `kb validate openspec --use openspec` lost the error of a pack rule of the policy root that selects `type: Change`, because the type comes from the profile of the command line. With the decision of 2026-12-08, that error stays, and the scenario of `add-resource-read-model` that promises the same findings for such a pack stays true.

Cost of the profile rule: a bundle can change the score of a rule of the policy root when it names a profile of the product for its documents. For example, the bundle layer of `team-x` names `openspec`, the configuration does not, and a pack rule of the policy root with the weight 8 selects `type: Change` and requires the field `owner`. The rule then selects the proposals of `team-x`, and a proposal without the field loses 8 points. The owner accepted on 2026-12-08 that a bundle can move a score in this way, in each direction, such as from 92 to 100.

Cost of the vocabulary rule: `kb validate` changes for a rule of the policy root whose result depended on the vocabulary of a bundle pack. Such a rule now reports the field that the bundle names, for example `frontmatter-unknown-key` for a key that only a bundle pack defines. A team that wants the bundle vocabulary for such a rule names the vocabulary in a pack of the configuration, or gives the rule the permit. The release notes name the change.

Alternative: a weight only in the rule source, with no key in the layers. A team must then copy a rule to change one number, and the rubric cannot say who changed a weight.

### RULE-3. The three scorers become rules

| Today | Rule | Source | Severity | Weight | Selects |
| --- | --- | --- | --- | --- | --- |
| EARS scorer, no `SHALL` (12) | `openspec-requirement-no-shall` | `openspec` profile, exists | error | 12 | each requirement that the check reads: of a specification, and of the `ADDED` and `MODIFIED` sections of a spec delta |
| EARS scorer, no scenario (8) | `openspec-requirement-no-scenario` | `openspec` profile, exists | error | 8 | each requirement that the check reads: of a specification, and of the `ADDED` and `MODIFIED` sections of a spec delta |
| Structural, fewer than 3 lines (15) | `openspec-document-too-short` | `openspec-quality`, new | warning | 15 | each OpenSpec document |
| Structural, no summary (8) | `openspec-document-no-summary` | `openspec-quality`, new | warning | 8 | each OpenSpec document |
| Structural, spec delta without a requirement (25) | `openspec-spec-no-requirements` | `openspec-quality`, new | error | 25 | each spec delta |
| Structural, tasks without a task (20) | `openspec-tasks-no-items` | `openspec-quality`, new | warning | 20 | each tasks document |
| Dictionary, deprecated synonym (15) | `dictionary-deprecated-synonym` | server, new | warning | 15 | each document that the audit reads |
| Dictionary, other finding (8) | `dictionary-synonym-normalization` | server, new | warning | 8 | each document that the audit reads |

The two requirement rules keep their code and their severity. They get a default weight and a declaration of their scored parts (SCORE-2). The scorer for EARS goes, and with it one of the answers to "does this requirement have `SHALL`".

The four structural rules are a new rule set, `openspec-quality`, in `pkgs/okf/openspec`. It is not a part of `openspec_checks`, because those checks are the checks of `openspec validate`, and `kb validate` must not get four new findings for each tree. The server adds the rule set to the policy root when the configuration does not name it (SRV-1). A user can name it in `kb.use` for `kb validate`. The rules select no document of an archived change, as the checks do today.

`openspec-spec-no-requirements` reports a spec delta that is empty: it has no requirement, no rename and no incomplete rename. That is the definition of the OpenSpec adapter after `add-rego-classifier-tier`, which lands in the same wave (`Empty spec delta diagnostic` of `app/openspec-adapter`). An earlier version of this design reported each spec delta without a requirement. The adversarial review archived a delta with one complete rename and no requirement with the pinned OpenSpec CLI, so such a delta is valid, and the rule gave it an error finding and 25 points. A rename with one part only has its own check, `openspec-rename-incomplete`. In this change the rule reads the renames from the model of the profile (`DeltaSection`, `pkgs/okf/openspec/model.mbt:65`).

The two dictionary rules are in the server, because the Prose Term Audit reads the data dictionary of the workspace. The server makes a profile for each evaluation that reports each audit finding as an issue on its document. The profile is a `ProfileSource` of the policy root, so the layers can change its weights and turn its rules off.

Each rule is a rule of the plan. The configuration can change its weight, change its severity and turn it off.

Alternative: the structural rules in `openspec_checks`. The test `the OpenSpec checks report nothing for this repository's tree` then depends on the prose style of each document in this repository.

### RULE-4. A replacement of a rule needs a permit

On `main`, a rule of a lower layer with `replaces` turns off a rule of the policy root, and no mark is necessary (`Merge::add`, `pkgs/okf/packs/layers.mbt:332`). The test `a rule can replace an inherited rule` shows it (`pkgs/okf/packs/layers_test.mbt:141`). A lower severity and `disable` need the mark (`Merge::apply_layer`, `layers.mbt:434`). So a bundle can do with `replaces` what it cannot do with `disable`.

Example: the bundle `team-x` adds a pack rule with `replaces: openspec-requirement-no-scenario`, and the new rule never reports a finding. The requirement `Score floor` then has no finding and loses no points, and its item passes the `Error Findings` gate (GATE-1). RULE-2 does not stop this, because the new rule has the weight zero and the old rule does not run.

One test decides each replacement, in two steps. Each requirement that names a replacement says the same: `Rule replacement`, `Rule replacement permit` and `Rule layers` of `okf/rule-packs`, and `Stricter-only layers` of `cli/configuration`.

**Step 1, the target.** The rule that `replaces` names must be an active rule that is earlier in the merge order. The merge order is: the rules of the merge itself (`policy_rules`, `layers.mbt:197`), the rules of the built-in rule sets, the rules of the sources of the policy root, and then the rules of the sources of each more specific layer. In one layer the sources keep their order, and in one source the rules keep their order (`Merge order of rules` of `okf/rule-packs`). The target can thus be a rule of the same layer, also of the same pack, when it is earlier. If no such rule has the name, the merge reports `rule-pack-invalid` with both rule names, as on `main`, and the new rule runs as a rule that its layer adds.

**Step 2, the permit.**

| Layer of the rule with `replaces` | Can replace |
| --- | --- |
| The policy root | Each rule. |
| A bundle layer or the command line | A rule that the policy root marks as overridable, and a rule that the same layer defines. Never a rule of the merge itself. |

An earlier version of this decision had this table and a scenario for a rule of the same layer. But `Rule layers` and `Stricter-only layers` said that each replacement by a more specific layer needs the mark, and `Rule replacement` looked for the target only in "a layer below". The adversarial review found the conflict: for two packs of one bundle, with a rule and its replacement and no mark, the requirements had two answers.

A refused replacement does three things:

1. The named rule stays active.
2. The new rule runs as a rule that its layer adds. The merge result gives it no replaced rule, so `kb rules show` prints none.
3. The merge reports a `rule-override-refused` finding that names both rules.

A rule of the merge itself goes through the same two steps. On `main`, `Merge::add` does not find such a rule, because the merge keeps these rules apart from the rules of the sources, and it reports `rule-pack-invalid`. With this decision, the rules of the merge are the first rules of the merge order. A replacement by a bundle layer or by the command line is refused, as `disable` is for such a rule (`Policy findings` of `cli/configuration`). A replacement by the policy root turns the rule off, as `kb.disable` of the policy root does. This is new behavior compared with `main`. The owner decided it on 2026-12-07: the policy root can replace a rule of the merge itself, as `kb.disable` can, and a bundle layer and the command line cannot.

A rule of a built-in rule set has the mark from the merge (`RulePlan::merge`, `layers.mbt:501`, and `Overridable rules` of `cli/configuration`), so a bundle layer can replace an OKF conformance rule or an advisory rule, as before. A rule from a source of the policy root has the mark only when the configuration says so. The scoring rules of the server are such rules (SRV-1).

A replacement that this rule permits can remove points, because the new rule is a rule of a lower layer and has the weight zero (RULE-2). That is the meaning of the mark: the policy root lets a lower layer weaken the rule. It is one of the two ways in which a bundle pack changes a score (RULE-2, "What a bundle pack can do to a score").

A standalone Rego policy gets the same test, because `RegoSource` uses the same `Merge::add` (`layers.mbt:421`).

The owner decided this on 2026-12-07. It is a breaking change of `moonrockz/okf`: a bundle or a command line that replaces a rule of a layer above it without the mark gets the finding, and the two rules run. Cost: a team that replaces a rule with a stricter rule of its own gets the findings of the two rules for one fault, until the configuration marks the rule as overridable. That is one line of the configuration. No pack of this repository uses `replaces`.

Alternative: no change. A bundle can then remove the points and the error finding of a rule of the policy root, and the law for a bundle layer must exclude each plan with a replaced rule. Alternative: a separate change after this campaign. The first release with scores then has the fault.

### SCORE-1. Points and scores are exact decimals

```moonbit
/// A number of points. Exact. From 0 through 100, with at most 6 decimal places.
pub struct Points { priv value : @numerics.Decimal }
pub fn Points::Points(text : String) -> Points raise PointsError

/// A score. Exact. From 0 through 100, with at most 6 decimal places.
pub struct Score { priv value : @numerics.Decimal }
```

These are proposed interfaces. `Points` is in the root package of `moonrockz/okf`, next to `Severity`, because the rule layers in `pkgs/okf/packs` use it and the scoring package imports the layers. `Score` and each other scoring type are in the new package `pkgs/okf/scoring`.

`Points::Points` accepts one grammar: one or more digits, and then, optionally, a decimal point with one to six digits. `8`, `0.5`, `0.125` and `0.000001` are points values. The constructor refuses a sign, an exponent, a seventh decimal place, a text such as `.5` or `5.`, a value above 100 and each other text. The upper limit is the base score: a larger weight changes no score.

Two texts of one number give equal values: `0.50` is `0.5`. `Points` writes its value with `Decimal::to_string` of `moonrockz/numerics`, the canonical text, which does not raise. For a power of ten from -7 through 20 that text is the plain notation (TEXT-1 of `add-numerics-decimal`), and each points value is in that interval, so each text that `Points` writes has no exponent and is a text that it reads. The parser of `Decimal` raises `TooManyDigits` for a text of more than 10000000 digits, such as a long run of leading zeros that the grammar permits. `Points::Points` gives a `PointsError` that names the text in place of each `DecimalError`.

The owner decided the limit of 6 decimal places on 2026-12-07. It has three effects:

- A score has at most 6 decimal places. A part is 100 minus points, a mean has two decimal places (SCORE-5), and a subtraction gives no more decimal places than its two numbers have.
- Each value has a short text with no exponent, which each reader accepts (WIRE-1).
- Each value is far inside the range in which the arithmetic of `Decimal` is exact (`Range of the power of ten` of `numerics/decimal`).
- Each value has a coefficient of at most 9 digits at the scale of 6 decimal places, because 100 is 100000000 millionths. A sum of at most 2^31 such values has at most 18 digits. The exact division of `div_round` can scale that sum by 10^30 before it divides, so its dividend has at most 48 digits, and this design uses 49 digits as the bound for a mean (round 3 review of `add-numerics-decimal`). This is far below `max_digits` (LIMIT-1 of `add-numerics-decimal`), so no input of the public interface makes `TooManyDigits` (SCORE-5).

Without the limit, the adversarial review made a legal weight with 32,769 decimal places. The JSON text of that decimal has an exponent that the reader of `Decimal` refuses, so the server could write a scorecard that the UI cannot read.

Neither type has `ToJson`. A mapper connects each of them to its wire DTO (WIRE-1).

Alternative: a fixed scale of two decimal places in an integer. It refuses `0.125`, and each rule that gives points from Rego then needs a conversion that can fail.

### SCORE-2. A finding takes points from the selected target that has it

A scoring rule has selected targets in a resource view: the resource, or parts of it. The validation run decides them and records them, and the scoring core reads that record (see "The selection comes from validation" below). The source of the rule says which parts it selects:

| Source of the rule | Selected parts | Why the rule is valid |
| --- | --- | --- |
| A pack rule with the key `part` in its selector | The parts that the selector selects, as in `select: { type: Spec Delta, part: { type: Requirement } }` | The pack parser of `add-resource-read-model` refuses such a rule unless its check is `parts`. A weight does not change that rule of the parser. |
| A pack rule without the key `part`, with each check that the pack format has, also `rego` | None. The resource is the one target. | The targets of the rule are documents, as today. |
| A standalone Rego policy | None. The resource is the one target. | A policy has no selector. |
| A rule in profile code | The selection that the function of the rule gives for the view: none, the resource, or parts | No pack text exists, so the rule of the parser does not apply. The function does not change what the check reads. It says which targets the check looks at, for the score. |

A rule in code declares its scored parts with a function, next to its default weight:

```moonbit
/// What a rule looks at in one resource.
pub(all) enum Selection {
  NotSelected
  Resource
  Parts(PartKeys)
}

/// One or more part keys. Opaque: no value is empty, and a caller cannot
/// change the keys after it makes the value.
pub struct PartKeys { priv first : PartKey; priv rest : ReadOnlyArray[PartKey] }
pub fn PartKeys::PartKeys(first : PartKey, rest? : ArrayView[PartKey] = []) -> PartKeys

/// The targets that a rule in code looks at, for a score. Validation gives
/// the function the view with only the facts that the rule counts, and the
/// text of that view.
pub fn Rule::with_scored_parts(
  self : Rule,
  parts : (ResourceView, @text.DocumentText) -> Selection,
) -> Rule
```

The constructor of `PartKeys` copies the other keys. The round 3 review showed that a public case `Parts(Array[PartKey])` accepted `Parts([])`, and that a caller could empty the array after it made the value. The round 2 review showed that an array of part keys alone is not sufficient: an empty array can say that the rule looked at the full document, or that the rule did not apply. The two dictionary rules apply only to a document that the Prose Term Audit read. Their function gives `NotSelected` for each other document, so such a document gets no 100 from them. A rule in code without a function gives `Resource` for each document that its rule set applies to.

This is a proposed interface. An earlier version of this design declared a document type and a mapping of part facts. The adversarial review showed that this is not sufficient for the two requirement rules. Their checks read the requirements of a specification and of the `ADDED` and `MODIFIED` sections of a spec delta (`all_requirements`, `pkgs/okf/openspec/checks.mbt:21`), and not a requirement of a `REMOVED` section. A mapping of facts about one part cannot say in which delta section the part is. A delta with one added requirement without a scenario and one removed requirement got 96, because the removed requirement was a scored part with 100 that no check looked at. The correct score is 92.

The two requirement rules declare one function. It gives the parts of the requirements that the two checks read: it makes the model of the document with `SpecModel::of_view(view, text, dialects?)` of `add-resource-read-model`, with the OpenSpec dialect and the project lexicon, takes the requirements of `all_requirements`, and gives, for each requirement, the part that starts on its heading line. The checks report one finding for a requirement on that line, so each finding is in a declared part. That projection reads only the facts that built-in code trusts (OSP-2 of that change). Thus a classifier rule of a pack, in each layer and with each permit, adds no scored part to these two rules.

In this change the two checks move from `parse_spec` to the same projection, in the same task that gives them their weights (task 4.1). An earlier version of this design kept `parse_spec` for the checks until `add-rego-classifier-tier`. The round 2 review showed the fault: a heading `### Requirement: Example` inside a list item gave a finding of the check, and the projection has no requirement for it, because a heading in a list item starts no section (decision 1). The finding went to the resource, and the law that each finding of the two rules is in a declared part was false. With one model for the checks and for the parts, the check does not report that heading, which is the behavior that decision 1 gives. `add-rego-classifier-tier` then moves the other OpenSpec checks.

Assumption: the root package of `moonrockz/okf` can import the packages of `moonrockz/resource` that have `ResourceView`, `PartKey` and `DocumentText`. `moonrockz/resource` does not depend on `moonrockz/okf` (TRUST-1 of that change says so), so no import cycle is possible. Task 1.2 checks this.

A later change that lets a second check read a part, such as a Rego check, gives that rule its parts as targets with no change to the formula.

#### The selection comes from validation

The validation run records, for each scoring rule and each document, the `Selection` of the rule, and it gives the record next to its findings. The scoring core reads that record and does not compute a selection again. The round 2 review showed that it cannot: the document keys of a selector use the effective status with the default status of the bundle, and the name of the bundle (decision 2, `Filter::matches`, `pkgs/okf/query.mbt:21`). A concept with no status, in a bundle that changes its default status from `stable` to none, has the same view, the same text and the same findings (none) in the two cases. A rule that selects `status: stable` selects the concept in the first case only, so the score is 100 in the first case and no score in the second. Only validation has the bundle.

The record has the same selection that validation used for the checks of the rule:

- For a pack rule, the document keys of its selector with the bundle, and its part selector with the facts that the rule counts.
- For a rule in profile code, the result of its function.
- For a standalone Rego policy, and for a pack rule without the key `part`, `Resource` for each document that the rule applies to.

A selection `Parts` has at least one key (`PartKeys`). The owner decided on 2026-12-08 that a rule with a part selector that selects no part of a document has `NotSelected` for it. A rule without a part selector that applies to a document has `Resource`. The round 3 review showed the fault of the earlier text, which gave `Resource` to a rule that selected no part: a runbook with no `Step` part that the rule counts had two specified results, no score and 100.

#### The facts that a rule counts

A rule selects its scored parts with the facts that the rule counts. `add-resource-read-model` owns this term (its TRUST-1, with the owner decision of 2026-12-07). A rule of a plan has one effective trust: the trust of the layer of the rule, or each fact when the rule has the permit for the facts of lower layers (`trust-lower-facts` in a pack, or `kb.trust_lower_facts`). `PlannedRule::counted_facts(view)` of that change gives the view with that trust. The selector, the checks and the scored parts of one rule all use that one view:

- For a pack rule, the scored parts are the parts that the selector of the rule selects in the view that validation gives that selector.
- For a rule in profile code, the scoring core gives the function of the rule the same view.

Thus validation and the score never disagree on the parts of a rule. An earlier version of this design used only the trust of the layer. The adversarial review found the fault: a rule of the policy root with the permit selected, in validation, a part that only a bundle classifier named, and the score did not have that part.

Example: the configuration turns off `openspec-requirement-no-scenario` with `kb.disable`, and its pack has, in the place of that rule, the rule `requirement-needs-scenario` of RULE-1 of that change, with `select: { type: Spec Delta, part: { type: Requirement } }`, `parts: { of: { type: Scenario } }` and the weight 8. With the two rules active, `Hide status` loses 8 points two times and has 84, and the resource has 94.5. The bundle layer of the bundle has a pack with two classifier rules: one names each list a `Scenario`, and one names each section a `Requirement`. For the rule of the policy root, and for the rule `openspec-requirement-no-shall` of the OpenSpec profile, nothing changes:

- `Hide status` has a list and no scenario. The rule does not count the `Scenario` fact of the bundle, so the requirement does not pass, and its part has 92.
- The sections that the bundle names `Requirement` are not scored parts of these rules, so they add no part with 100 to the mean. The resource has 97.17.
- The three requirements stay scored parts. A classification is a union of facts, so a fact of a lower layer can add a match and cannot remove one.

When the configuration gives `requirement-needs-scenario` the permit, the rule counts the facts of the bundle: `Hide status` passes, and each section that the bundle names `Requirement` is a target of the rule in validation and a scored part. The score changes. That is the meaning of the permit: the configuration lets the facts of the bundle change the result of that one rule. The parts of `openspec-requirement-no-shall` do not change, because its function reads the projection.

#### The target of a finding

A finding belongs to the selected part of its rule that it names with its part key. A finding with no part key belongs to the innermost selected part of its rule that has the line of the finding. A finding in no selected part belongs to the resource. A rule with `Resource` has the resource as its one selected target, so its findings belong to the resource.

`add-resource-read-model` gives `Finding` and `Issue` (`pkgs/okf/validation.mbt:72`) the field `part : PartKey?`, and a finding has a line only for a part that has a range of text. The check `parts` of that change gives the key of the part that it reports. In this change the two requirement rules give the key of the part of the requirement, and the scoring core reads the key first. The round 2 review showed why the line is not sufficient: a list and its first list item start on one line. A rule with the weight 80 that selects the two parts and reports each of them one time charged the list item two times with the line only: the scores were 100 and 0, with the mean 50. With the part key, each part has 20, and the mean is 20. A part whose selector is a value in a named scheme has no line, and it gets its finding by the key.

A finding of a scoring rule can name a document that the rule did not select. The round 2 review ran an embedded Rego check that selected a Decision and returned a finding for a Guide (`pkgs/okf/packs/rego_input.mbt:382`). The owner decided on 2026-12-07 that the finding takes its points from that document, and on 2026-12-08 that this is a later step after the record of validation. The scoring core reads the record first. Then, for each finding of a scoring rule on a resource that the record does not select, such as a resource with `NotSelected`, it adds the resource to the targets of that rule and gives it the finding. The record does not change. In the example, the Guide has a score from the finding, and the Decision keeps 100. A rule problem, which fails the gates of each item of the plan, is not the result.

In the example of the Decisions, `openspec-requirement-no-scenario` selects the three requirement parts. It reports one finding on the heading line of `Hide status`. That line is in the part of `Hide status`, so the part loses 8 points and the resource loses none directly.

The line rule lets a rule that reports only a path and a line score a part. `Finding` has a subject and an optional line, the outline gives each part its range of text, and the text of the document gives the lines of that range. The view keeps no copy of the text (VIEW-1 of `add-resource-read-model`), so the scoring core takes the text with the view (SCORE-3). A part whose selector is a value in a named scheme has no range of text. A finding with a line and no part key is never in such a part, and the part has no line in a scorecard. A rule source that does not give a part key keeps its way to report. A line after the last line of the text is in no part, so such a finding belongs to the resource.

A finding of a scoring rule whose subject is not a document has no target. SCORE-6 says what the scoring core does with it.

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

The [Data flow of a score](#data-flow-of-a-score) shows the inputs. The scoring core is a pure function of a rule plan, the resource views, their texts and the findings.

```moonbit
pub fn score_resource(
  plan : @packs.RulePlan,
  view : ResourceView,
  text : @text.DocumentText,
  findings : ArrayView[@okf.Finding],
  selections : ArrayView[RuleSelection],
) -> Scorecard raise ScoringError

pub fn score_container(
  rubric : Rubric,
  container : ContainerRef,
  members : ArrayView[Scorecard],
  findings : ArrayView[@okf.Finding],
  plan_problems : ArrayView[RuleProblem],
) -> Scorecard raise ScoringError

/// The views that a containment fact puts in `container` (CONT-1).
pub fn members_of(
  container : ContainerRef,
  views : ArrayView[ResourceView],
) -> Array[ResourceView]
```

These are proposed interfaces. `score_resource` gets the text of the view, for the lines of the parts (SCORE-2). It raises a typed error when the text is not the text of the view (`view.is_current` of `add-resource-read-model`), and it makes no scorecard then. Its findings are the findings of the validation run that are about the resource, and each finding of that run whose subject is not a document (SCORE-6). Its selections are the records of that run for the resource: one `RuleSelection` (the name of the rule and its `Selection`) for each scoring rule (SCORE-2).

A `Scorecard` has its target, its outcome, the findings on the target itself with their points, one entry for each part or member, the lowest entry, the number of scored entries, the number of error findings, its rule problems (SCORE-6) and the digest of the rubric. The scorecard of a resource also has the fingerprint of the scored text, and each entry of a part has the line where the part starts, when the part has a range of text. The link from the `Scoring` tab to the Source view uses the two (UI-3).

#### Data flow of a score

```mermaid
flowchart LR
  CFG["kb settings and bundle layers"] --> PLAN["Rule plan with weights"]
  SRC["Profiles, packs, Rego policies"] --> PLAN
  DOC["Documents"] --> VIEW["Resource views: parts and facts"]
  SRC --> VIEW
  PATHS["Paths of the workspace files"] -->|"member-of facts"| VIEW
  PLAN --> VAL["Validation: findings"]
  DOC --> VAL
  PLAN --> CORE["Scoring core"]
  DOC -->|"text"| CORE
  VIEW --> CORE
  VAL -->|"findings and selections"| CORE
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

The server makes the facts, and it finds the membership from the paths of the workspace files, before it makes a view. The intent adapter of the server decides the documents of a change from their paths only: `proposal.md`, `design.md`, `tasks.md` and each `specs/**/spec.md` below `openspec/changes/<slug>/`, and nothing below `openspec/changes/archive/` (`pkgs/server/core/openspec_adapter.mbt:453`). It makes the identifier of the item from the URN of the workspace, the adapter and the path of the origin (`IntentId::for_origin`, `:595`; `pkgs/intent/ids.mbt:375`). This change puts these two rules into one pure function, which gets the canonical identity of the workspace (`workspace_id_of`, `pkgs/server/core/urn.mbt:119`) and the path relative to the workspace root, and gives the identifier of the live intent item of that path, or none. The round 3 review showed that a function of the relative path alone cannot give the right identifier in two checkouts of one project, which have two workspace identities. The adapter and the scoring both call it, so the two cannot disagree. The server has one intent adapter, for OpenSpec. A later adapter gives its own function of this kind.

For each document of a live intent item, the server gives the pure view function of `add-resource-read-model`, `resource_view_of(text, context)`, one `member-of` fact, as a fact of the caller in its `ViewContext` (SRV-1 of that change). The fact has the built-in origin of TRUST-1, so each layer trusts it. The view of a document is thus the same for `read_resource_view` and for a score, and the fact is in both. The server states no such fact for a document of an archived change and for a Knowledge Base document. No classifier and no pack states containment in this change.

`kb validate` states the same fact. The owner gave this contract to this change on 2026-12-07: scoring and `kb validate` give the same inputs to a classifier and a rule, the containment fact included. The round 2 reviews showed the fault of the earlier version, in which only the server stated the fact: a pack rule that selects `member-of` selected a document in the server and not in `kb validate`, so the score had a finding that `kb validate` could not show, and a classifier that reads the fact gave the reader a part that validation did not have. When `kb validate` reads the OpenSpec tree, it calls the same pure function with the identity of the folder that contains `openspec/` and the path of each document in that folder, and it gives the fact of a live intent item to the view of that document. The CLI finds the OpenSpec tree only when the OpenSpec profile is on, from the configuration or from `--use` (`apps/cli/command/validate.mbt:89`), so the acceptance fixture names `openspec` in its project configuration. The CLI already imports `pkgs/server/core`. `kb validate` computes no score.

An earlier version of this design took the membership from the reading packets of the items (`item.packet.documents`, `pkgs/server/core/scorecards.mbt:434`). After `add-rego-classifier-tier`, the adapter makes the packets from the views, and a view needs the fact before a packet exists. The owner decided the order on 2026-12-07: the paths, then the views, then the packets and the scores (SRV-1).

The scoring core reads the facts. `members_of(container, views)` gives the views that have the fact `member-of` with the identifier of the container and the built-in origin. It counts no `member-of` fact with a different origin. The metadata of a document gives a fact for each frontmatter field, so a document with the field `member-of` has such a fact with the origin of the resource itself. This applies to each document, also to a document of an archived change: its view can have a `member-of` fact from its frontmatter, and it never has one with the built-in origin. Without this rule, an author could put a document into the container of a different item and change the mean of that item. A resource with two such facts is a member of two containers. The core does not read the intent items.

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

A mean is rounded to two decimal places in one operation: `sum.div_round(count, places=2)` of `moonrockz/numerics`. `div_round` rounds the exact quotient one time, with a tie away from zero (`Division rounded to decimal places` of `numerics/decimal`): the mean of 100 and 94.25 is 97.125, and the score is 97.13. The sum is exact, because an addition of decimals is exact below `max_digits`. The scoring core has no `div` with a `round` after it.

`add`, `sub`, `mul`, `div_round`, `to_bigint`, `from_bigint` and `to_plain_string` raise `DecimalError`, with the case `TooManyDigits` above `max_digits` (LIMIT-1 of `add-numerics-decimal`). The rule of this change: a score is exact, or it does not exist. The bound of SCORE-1 shows that no input of the public interface makes the error. The scoring core still does not hide it. Each operation on a decimal that can raise goes through one private function that gives `ScoringError::Arithmetic` with the target and the `DecimalError`. This change calls no `from_bigint`, `to_bigint` or `to_plain_string`; a later call goes through the same function. `score_resource` and `score_container` then make no scorecard, so no scorecard and no wire value has a partial score. The server refuses the command with the message of the error, as it refuses a text that is not the text of the view. The refusal is for the whole command: `read_scorecard` for a document, an item or the workspace, and `evaluate_workspace_sdlc`, give no score when one member is scored and a later score fails. `save_workspace_workflow` keeps the settings that it saved, and its reply is the refusal, which says that the settings are saved and that the scores are not available. A test injects a late scoring error through the private function of SCORE-5 for each of these commands. A rule problem is not the result: no rule is at fault, and a scorecard with a rule problem keeps its score.

An earlier version of this design divided with `div`, which keeps 50 significant digits, and then rounded. That rounds two times. The adversarial review showed the fault with thirty values of 90 and one value that is `1e-60` less than 89.845. The exact mean is less than 89.995, so the score is 89.99 and the grade is B. The two operations gave 90 and the grade A. With the limit of 6 decimal places (SCORE-1), the public interface cannot make that input. The scoring core does not depend on that limit for a correct mean, and the case is a test of its mean function.

A subtraction is exact. A score can thus have more than two decimal places: a mean of 97.17 and one finding of 0.125 points give 97.045.

The grade compares the exact score with the bands: A from 90, B from 80, C from 70, D from 60, and F below 60. The score 89.99 is a B. The values of the bands are the values of today, and they have one copy, in the scoring core.

A score is equal on each target, because each operation is exact or rounds one time from exact whole numbers.

### SCORE-6. A scoring rule that cannot give its result is a rule problem

The owner decided this on 2026-12-07.

A finding of a scoring rule takes points from a target. In two cases a finding has no target (adversarial review):

- A Rego rule fails to evaluate, or reaches its step limit. The evaluator reports one error finding of that rule on the policy file or the pack (`pkgs/okf/packs/rego_input.mbt:427`).
- A standalone Rego policy reports a message with no path. The finding is on the policy file (`rego_input.mbt:343`).

In an earlier version of this design, the scorecard counted only the findings on the item, its documents and their parts. The points and the error of such a finding were lost: an item with a weighted rule that did not run had 100 and passed the `Error Findings` gate.

A **rule problem** is a finding of a scoring rule whose subject is not a document: a rule pack or a policy file, a profile, or the configuration (`FindingSubject`, `pkgs/okf/validation.mbt:23`). A finding of a rule of the merge itself is not a rule problem (RULE-2).

| Question | Answer |
| --- | --- |
| Points | None. No target can lose them. |
| Where it is | In each scorecard that the scoring core makes with the rule plan of the rule, in the list `rule_problems`. The list is apart from the findings on targets. It has one entry for each pair of a rule and a subject, with the message and the number of findings that the entry stands for. |
| A container | It has each rule problem of its members and each problem of its plan that the caller gives (`plan_problems`), each one time. Four documents with the same problem give their item one problem. A container with no member has the problems of its plan. |
| The count | Each rule problem of a scorecard is one error finding in the number `error_findings` of that scorecard, whatever the severity of the rule. The gate input also has the number of rule problems (GATE-1). |
| The score | It does not change. The scorecard says that it is not complete. |

The rule did not say for which targets it failed, so each score of its plan can be too high. That is why each scorecard of the plan has the problem, and why an item with the problem does not pass its gates. The owner decided this range on 2026-12-07: one scoring rule that cannot run fails the `Error Findings` gate of each live item of its rule plan. The problem is one time in a scorecard, and not one time for each document or each part.

A rule can report more than one such finding for one subject: an embedded Rego check of a pack rule that fails for each of ten documents reports ten findings on the pack. The scorecard has one entry for them. Its message is the first of the messages in the order of their text, so the order of the findings does not change a scorecard.

A finding of a rule with the weight zero whose subject is not a document is not a rule problem. It stays a finding of validation, as today.

#### A source or a configuration that does not load

This is a consequence of decision 6, which the coordinator stated on 2026-12-07. The round 2 review showed a gap: when a standalone Rego policy of the policy root does not compile, the merge adds no planned rule for it (`RegoSource(Invalid)`, `pkgs/okf/packs/layers.mbt:425`), and validation reports `rule-pack-invalid` on the file. That rule has the weight zero, so the scorecard had no rule problem, and an item with no other finding passed with a score that looked complete. The same is true for a pack of the policy root that does not parse, and for a configuration that the server cannot read or parse. A rule that does not exist cannot run, so the case is the case of decision 6.

| Case | What the scorecard has |
| --- | --- |
| A source of the policy root (a rule pack or a standalone Rego policy that the configuration names) is absent, cannot be read, is refused by the bounded read (SRV-1), does not parse or does not compile | One rule problem that names the file and the reason, and no rule. The rules of the file are not known, so the problem names none. |
| A configuration file of the workspace cannot be read, is refused by the bounded read, or does not parse | One rule problem that names the file and the reason. The plan of SRV-1 for this case gives the scores. |
| A source of a bundle layer has the same fault | No rule problem. Validation reports `rule-pack-invalid` as today. A rule of a bundle layer has the weight zero, so the score cannot be too high. |

Each such rule problem is in each scorecard of the plan and is one error finding, as each other rule problem is. The round 3 review showed that a container with no member lost such a problem: a workspace with no live item, or a live item with no document, got its problems only from its members, and a configuration that did not parse gave it no error finding. The caller thus gives `score_container` the problems of the plan (`RulePlan::plan_problems()`: the failed sources of the policy root and the configuration problem that the server records in the plan), and the core keeps each problem one time with the problems of its members. Such a container stays unscored, and it has one rule problem and one error finding. The merge records the sources of the policy root that did not load in the rule plan, and the scoring core reads them from the plan (`RulePlan::failed_root_sources()`, a proposed name).

The rule problems show in three places. The `Scoring` tab shows them before the scored parts, with the rule when the problem has one, the file and the message (UI-1). The detail of the `Error Findings` gate names their number as the number of rule problems (GATE-1). The words do not say that a rule did not run, because a standalone policy that reports a message with no path did run (round 2 review), and one rule can have a problem for two subjects. The reply of `evaluate_workspace_sdlc` has their number for each item (SRV-2). The report of `kb validate` does not change.

Alternative: the rule takes its weight from each target that it selects. The scoring core does not know for which target the rule failed, and a standalone policy has no selector. Alternative: a target of a plan with a rule problem has no score. The item then passes the floor gate with `no score`, and the `Scoring` tab can show no number for the faults that are known.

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

The digest is a 64-bit FNV-1a value in the form `fnv1a64:<hex>`, the same form as the fingerprint of a document text. Its input is the base, the bands, the formula lines and the name and the weight of each scoring rule in the order of the rule names. The source and the layers are not in the input, because they do not change a score. Each scorecard names the digest.

The digest is a label for people. Two scorecards with the same digest show the same formula, the same bands and the same rule names with the same weights. The digest does not say that two scores were made in the same way: a rule can get a different selector or a different check and keep its name and its weight, and the digest then stays the same (adversarial review). Thus the digest is not a key of a cache, and it is not a security value.

### GATE-1. The gate reads the lowest member, the count and the error findings

A mean hides a weak member. Nine documents at 100 and one at 0 give 90. One requirement without a scenario among thirty costs 0.27 points.

The gate input gets these values from the scorecard of the item:

| Key | Value |
| --- | --- |
| `score` | The exact score, as a Rego number. Absent when the item has no score. |
| `scored` | `true` when the item has a score. |
| `lowest_member_score` | The lowest score of the scored members. Absent when the item has no scored member. |
| `member_count` | The number of scored members. |
| `error_findings` | The number of findings with the severity error on the item, its documents and their parts, plus the number of rule problems (SCORE-6). |
| `rule_problems` | The number of rule problems of the item. |

The default policy gets one new gate, `Error Findings`, which passes when `error_findings` is 0, and `allow` needs it. Its detail names the number of error findings and, when it is not zero, the number of rule problems. The floor gate passes for an item that has no score, with the detail `no score`: the configuration scores nothing for that item, and a gate that can never pass helps nobody.

In the example, the score 95.54 passes the floor of 95. The finding on `Hide status` has the severity error, so `error_findings` is 1 and the gates of `add-status` do not pass. Today the same change fails the floor with 94, and the missing scenario alone never stops a transition.

The floor stays an integer in `.mission-control/workflow.toml`. Rego compares it with the decimal score exactly.

The default policy does not read `lowest_member_score` and `member_count`, and it reads `rule_problems` only for the detail. They are in the input for a later policy, and the `Scoring` tab shows them. This follows the decision that the first slice has no setting for the aggregation.

Alternative: the input gets the values and the default policy does not change. The gate then lets a change with a missing scenario pass on its mean, which is the fault that the lowest member and the error count are there to prevent.

### SRV-1. The server makes the rule plan of a workspace

The server needs a rule plan for each bundle of a workspace: the OpenSpec tree and each Knowledge Base bundle. It uses the same merge as `kb validate`, with the `kb` section of the configuration as the policy root and the bundle layer of the bundle. The server has no command-line layer.

A document of the workspace tree that is in no bundle uses the plan of the policy root only: the merge of the policy root with no more specific layer. `read_resource_view` accepts each path in the workspace tree, and OKF has a subject for a Markdown file outside each bundle (`Stray`, `pkgs/okf/validation.mbt:26`). An earlier version of this design gave a plan only to a bundle, so `read_scorecard` had no answer for such a path (adversarial review). Usually no scoring rule selects such a document. Its scorecard then has no score, and it has the rubric of that plan.

The server always uses three sources: the `openspec` profile, `openspec-quality` and the dictionary profile (RULE-3). It gives them as sources of the policy root. It does not give them as built-in rule sets of the merge, because the merge marks each rule of a built-in set as overridable (`RulePlan::merge`, `pkgs/okf/packs/layers.mbt:486`), and a bundle layer could then turn them off.

The server adds `openspec` and `openspec-quality` only when the configuration does not name that source in `kb.use`. The guide shows `use = ["openspec", "./rules/decisions.yaml"]` (`docs/guides/validate-knowledge.md:63`), and the merge refuses a second definition of a rule name (`Merge::add`, `layers.mbt:314`). With no test for the name, such a configuration gets one `rule-override-refused` finding for each rule of the profile (adversarial review). The dictionary profile has no name that a configuration can use, so the server always adds it. Two different sources that define one rule name still get the finding.

The decoder of the `kb` settings and the function that makes the layers move out of the CLI packages, to a package that the server and the CLI both import. The reading of files stays in the shell of each side. The proposed home is `pkgs/okf/packs`, which already owns the layers. The type `RuleSourceRef` of the CLI request package moves with them.

#### The reads of the policy files

The owner gave this contract to this change on 2026-12-07. The round 2 reviews showed that a score request reads more files than the document: the configuration, the bundle layer and each pack or Rego policy that they name. The CLI reads a source with a plain read (`apps/cli/command/validate.mbt:262`), and the bounded reads of `add-resource-read-model` name only the document, the lexicon and the binding log.

The server reads each policy file of a plan with one checked read, which does these checks before it reads the content:

| File | Its real path must be in | Other checks |
| --- | --- | --- |
| A configuration file | The workspace root | A regular file, at most 2 MiB |
| A rule pack or a standalone Rego policy that the configuration names | The workspace root | A regular file, at most 2 MiB |
| A rule pack or a standalone Rego policy that a bundle layer names | The root of that bundle | A regular file, at most 2 MiB |
| The root `index.md` of a bundle, which has the bundle layer | The root of that bundle | The read of a document of `add-resource-read-model` |

The limit is the limit of a document of `add-resource-read-model`. The real path is the path after each symbolic link is resolved. The loader of rule packs and standalone Rego policies is the one loader of `pkgs/okf/packs` that `add-rego-classifier-tier` adds (`Rego classifier admission before reads` of `okf/rego-rules`, its task 2.8). That loader takes the sources in the order of the plan and applies the admission limits before it reads and compiles a source. That change owns the wiring: its task 2.9 wires the loader into the CLI, and its task 5.5 wires it into the server, inside the checked read of this change. This change does not wire the loader. The server reader of this change keeps the checked read for the configuration files and for the root `index.md` of each bundle. `read_scorecard`, `evaluate_workspace_sdlc`, `save_workspace_workflow` and `read_resource_view` use this read, and the Rules view of `add-rule-views` uses the same read.

The owner decided on 2026-12-07 that the server reads the configuration only from the committed project files in the workspace root: `mission-control.toml`, `.mission-control/mission-control.toml`, `.config/mission-control/config.toml` and their YAML forms. It does not read the local override file (`mission-control.local.toml` and its YAML form), the system file, the user file or the variables of the environment, which `kb validate` also reads (`Configuration files` of `cli/configuration`). So each person gets the same score from the files of the project, also in two checkouts. A person who wants to try a weight in the UI edits the project file. A system file and a user file are also outside the workspace, so the bounded read above does not permit their read.

A personal setting, in the local override file or outside the workspace, can thus make a `kb validate` result different from the score. For example, the user file of a person turns off `openspec-requirement-no-scenario`: `kb validate` reports no finding of that rule, and the `Scoring` tab shows the finding with 8 points. The user sees the difference in the rubric of the `Scoring` tab (UI-1): it shows each scoring rule with its weight and the layer that set the weight, and one sentence that the score uses only the committed project configuration files, and not the local override file or a personal setting. The guide says the same.

| The file | The plan | The scorecards |
| --- | --- | --- |
| Is absent | A configuration that is absent is no configuration. A source that is absent has no rules. | For a source of the policy root, a rule problem (SCORE-6) |
| Cannot be read, or is refused: outside its root, not a regular file, or larger than 2 MiB | As for an absent file | A rule problem that names the file and the reason, for a configuration file or a source of the policy root. For a source of a bundle layer, the finding `rule-pack-invalid` of validation. |
| Does not parse or compile | As for an absent file | As in the row above |
| Is the root `index.md` of a bundle, and cannot be read, is refused or has a bundle layer that does not decode | The plan of that bundle has no bundle layer: the plan of the policy root | No rule problem, as for a source of a bundle layer. Each reply for a document of that bundle has a problem of the merge that names the index and the reason, and `kb validate` reports the same problem. |

The round 3 review showed that the earlier table gave no result for the root `index.md` of a bundle, which decides the sources and the changes of the bundle layer. The bundle layer can only add rules with the weight zero, raise a weight or a severity, and, with the permit of the policy root, replace a rule, so a plan without it gives no score that the configuration did not permit. The Rules view of `add-rule-views` shows the same plan state and the same problem.

When a configuration file cannot be read or parsed, the server makes the plan without the settings of the configuration: the three sources that it always adds, and the bundle layers. Each scorecard of the workspace has the rule problem of that file, so the `Error Findings` gate of each item fails (SCORE-6). The scores are the scores of that plan, and the `Scoring` tab says that they are not complete.

The owner decided on 2026-12-08 that the CLI uses the same limits as the server for the size, the file type and the admission of the sources of the bundle layers and of the policy root, before it reads and compiles a source. The round 3 review showed the fault of the earlier text, which gave the CLI only the containment of a bundle source: a valid bundle pack of 2200134 bytes ran in `kb validate` and was refused by the server, so one bundle had two rule plans with no personal setting. The CLI does these checks:

| File | Its real path must be in | Other checks |
| --- | --- | --- |
| A configuration file that the CLI reads (`Configuration files` of `cli/configuration`: the system file, the user file, the project files and the local override) | No check: the CLI reads the files of the person | A regular file, at most 2 MiB |
| A rule pack or a standalone Rego policy that a project file names | The workspace root | A regular file, at most 2 MiB, then the loader of `add-rego-classifier-tier` (its task 2.9) |
| A rule pack or a standalone Rego policy that a bundle layer names | The root of that bundle | As in the row above |
| A rule pack or a standalone Rego policy that the system file, the user file, the local override or `--use` names | No check: the CLI reads the files of the person | As in the row above |

The two shells call one pure function of `pkgs/okf/packs` that checks the containment, the file type and the read limit of a file from its real path, its kind and the size that the file system gives, and each shell reads the text only after that check. A source that the CLI refuses gets `rule-pack-invalid` with the path and the reason, as in the server. The admission limits, with a size limit of a source of 256 KiB, come from the loader of `add-rego-classifier-tier`, which its tasks 2.9 (the CLI) and 5.5 (the server) wire after this check. So `kb validate` refuses a larger pack before it reads it. This is a breaking change for a bundle that names a pack outside its folder, for a project file that names a pack outside the workspace, and for a pack larger than 256 KiB. The configuration can name a pack outside the workspace through the user file.

This change owns the move. SRV-1 of `add-resource-read-model` says that its server uses only the built-in classifiers and reads no rule pack, because it has no rule plan, and that the server gets the plan when a later change needs it for scores. This is that change.

With the plan, the server makes each resource view with each classifier of the rule plan of the bundle of the document: the classifiers of the built-in profiles and the classifier rules of the packs of the workspace. After `add-rego-classifier-tier`, the Rego classifiers of the packs and of the policy files of the workspace are also classifiers of the plan, with the limits that the host sets in that change. The owner decided this on 2026-12-07: the server has one model, and `kb validate`, the reader and the score use the same view. The reason is the goal that one rule gives the finding of `kb validate` and the points of a score. A team rule that selects parts by a fact of a team classifier selects those parts in `kb validate`. With only the built-in classifiers, the same rule selects no part in the server, and the report and the score disagree. A second view only for the scores would let the `Scoring` tab name a part that the reader cannot show.

The server does the work of one request in this order:

1. It collects the paths and the texts of the workspace files.
2. It finds the live intent item of each document from its path (CONT-1).
3. It makes the rule plans.
4. It makes each view one time with `resource_view_of(text, context)` of `add-resource-read-model`, from the text, the classifiers of the plan of the document and the facts of the caller.
5. It gives the views to the intent adapter and to validation through a lookup that lives for this request only. The intent adapter makes the packets from the views (`add-rego-classifier-tier`), and the scoring core makes the scorecards from the same views, their texts, and the findings and the selections of validation.

The round 2 review of `add-rego-classifier-tier` showed that the two changes made the views two times: this design made each view in step 4, and that change let the adapter make the views from the raw texts. The adapter keeps its pure interface of paths and texts, and it gets the views of the request from the lookup. A test with a counting classifier verifies one evaluation for each document in one scoring request.

Cost: `read_resource_view` reads the configuration and the packs for each read, and a problem of the plan is in the problems of its reply. The requirement `Classifiers of the server` of `app/resource-views` names only the built-in profiles, so its text is not complete after this change. A delta is not possible now, because `add-resource-read-model` creates that capability and is not archived. The requirement `Classifier rules of the workspace in the server` of `app/scorecards-and-sdlc` states the behavior from the scoring side. The text of `app/resource-views` gets its update in wave B: after the pull request of wave A archives `add-resource-read-model`, this change gets a MODIFIED block for that requirement (task 6.5).

The requirement of `app/resource-views` for the origin of a fact in the reply needs no MODIFIED block. After the owner decisions of 2026-12-07, it says that the reply gives each fact with each origin that its producers have. That each fact of the server of wave A is of the resource or built-in is a scenario of wave A, and not a rule. This change adds the scenarios for a fact that only a pack gives and for a fact that a pack and built-in code both give (`Classifier rules of the workspace in the server`). The UI shows one tag for a fact of each origin (`Tags from facts` of `app/resource-views`), and this change does not change that: a tag says what the classifiers found, and the `Scoring` tab says which parts each scoring rule scores.

A problem of the merge, such as a refused change, is in the reply of each scoring command, in a list of problems. This list is not the list of rule problems (SCORE-6): a problem of the merge does not change the gates, also when the configuration gives a rule of the merge a weight (RULE-2). A source of the policy root that does not load is a rule problem, and not a problem of the merge.

Alternative: a second, simpler plan in the server, with only the built-in rules. A weight in the configuration then changes `kb validate` and not the score.

### SRV-2. One command changes its reply, and one command is new

| Command | Request | Reply |
| --- | --- | --- |
| `evaluate_workspace_sdlc` | workspace | `WorkspaceSdlc`, with an outcome in place of each integer score, and for each item the lowest member score, the number of scored members, the number of error findings, the number of rule problems and the digest of the rubric |
| `read_scorecard` | workspace, target | The scorecard of the target, with its entries, its findings, its rule problems, the fingerprint of the scored text of a document, the problems of the merge and the full rubric |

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
  "fingerprint": "fnv1a64:<16 hexadecimal digits>",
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
  "rule_problems": [],
  "problems": [],
  "rubric": {"digest": "fnv1a64:5d0c9a1b7e3f2a44", "base": "100", "bands": [], "formula": [], "rules": []}
}
```

An entry of a part has the file line where the part starts, counted from 1, as the line of a finding is. A part with a selector in a named scheme has no range of text (`Part selectors` of `resource/structure`), and its entry has no line. An entry of a member has no line.

The reply for a document has the fingerprint of the text that the server scored, in the form of the fingerprint of `read_document_text`. The reply for an item or for the workspace has none. The link of UI-3 uses the fingerprint and the lines.

A rule problem has the name of the rule when it has one, the subject as display text, the message and the number of findings that it stands for (SCORE-6). A rule problem of a file that did not load has no rule name.

`read_scorecard` is a read. It writes nothing and makes no binding: the subject of the view is bound or unbound as the read model found it. A scorecard does not go into a store, so an unbound subject is sufficient.

The command refuses a path that leaves the workspace root, with the containment rule that the commands for comments use (`pkgs/server/comments_files.mbt`).

`evaluate_workspace_sdlc` does not carry the full rubric for each item. It carries the digest. The `Scoring` tab reads the rubric with `read_scorecard`.

Alternative: the rubric in each reply of `evaluate_workspace_sdlc`. The UI calls this command for each change of the workspace, and the list of rules is the same text each time.

### WIRE-1. A score is decimal text on the wire

`moonrockz/mission-control-contracts` gets a dependency on `moonrockz/numerics`. A score, a points value and a weight are `Decimal` fields. The JSON form of `Decimal` is a string with its canonical text. For a decimal with a power of ten from -7 through 20, that text is the plain notation, with no exponent (`Plain notation` and `JSON form of a decimal` of `numerics/decimal`). Each value of this change is from 0 through 100 and has at most 6 decimal places (SCORE-1), so each such string is plain notation, such as `"97.17"` and `"0.000001"`. No side reads a score through a `Double`.

The decoder of each wire type refuses a score, a points value or a weight that is not from 0 through 100 or that has more than 6 decimal places. It tests the number and not the spelling, so `"97.170"` is 97.17. With the two limits, each text that the server writes is a text that the decoder accepts. A test of the contracts has the smallest score, `"0.000001"`, which a part with one finding of 99.999999 points has.

An outcome uses the union encoding rule: `{"Scored":{"score":"97.17","grade":"A"}}` or `"Unscored"`. A severity is `"Error"`, `"Warning"` or `"Info"`.

`WireScoreFinding` gets `rule` and `points`, and an optional `line`. Its field `scorer` goes: the rule name says more.

This is a breaking change of the published contracts module. Two commands return the changed types: `evaluate_workspace_sdlc`, and `save_workspace_workflow`, which returns the same reply after it saves the settings (`pkgs/server/operations.mbt:1073`).

The server and the UI of one release change together. But a page that is open during an upgrade is the UI of the release before, and it connects again to the new server (`apps/web/connection/connection.mbt:335`). That page cannot decode the new replies. For a save, the server writes `.mission-control/workflow.toml` before it makes the reply, so the page shows an error for a save that the server did. The adversarial review showed this with the decoder of `main`, which says `the field "score" is missing`.

The owner decided on 2026-12-07 that this campaign adds no version handshake. Two things reduce the damage:

- The note about the breaking change in the release notes names the two commands and says to load each open page again after the upgrade.
- From this release, the UI shows a notice that names the command and says to load the page again, when it cannot decode the reply of `evaluate_workspace_sdlc`, `save_workspace_workflow` or `read_scorecard`. The notice does not say that a save failed, because the UI cannot know that.

A test of the contracts decodes a reply in the form of the release before this change, with an integer score, and requires a validation error.

Alternative: new fields next to the integers. Each client must then know which of two scores is correct, and the integer cannot say "no score". Alternative: a version handshake between the UI and the server. It changes each command of the contracts, and it is out of the scope of this campaign.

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
| In the workspace tree, and the UI cannot decode the reply | A notice that names the command and says to load the page again (WIRE-1) |

The Knowledge Base reader gets the tab in this change, because a score is for each resource kind that has a view. A document from a mount outside the workspace tree gets no score. `read_scorecard` and `read_resource_view` take a path in the workspace and refuse a path that leaves its root, and the UI has no such path for that document (`kb_document_path`, `apps/web/state/comments.mbt:271`). The `Comments` tab has the same limit and says so in the same manner.

```text
Scoring                                                      A · 97.17

  3 scored parts, lowest 92
    100     Requirement: Show status
     92     Requirement: Hide status
              -8    openspec-requirement-no-scenario     error
    99.5    Requirement: Refresh status
              -0.5  requirement-scenario-limit           info
  Findings on the document: none

  In add-status                              A · 95.54   4 members, lowest 85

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

The numbers of the tab are the decimal text of the server, with no cut (UI-2).

A scorecard with a rule problem shows each problem one time, before the scored parts, and says that the score is not complete (SCORE-6):

```text
Scoring                                                      A · 97.17

  The score is not complete. 1 rule problem.
    runbook-has-owner     rules/runbooks.rego     evaluation reached its step limit

  3 scored parts, lowest 92
    ...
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

A finding can have a line, and an entry of a scored part has the line where the part starts, when the part has a range of text (SRV-2). The marks that exist are for comment threads. A click on a mark or a pin in the document selects the `Comments` tab (`Thread marks select the Comments tab` of `app/comments`). A click on the quote of a thread in that tab selects Source mode and moves the Source view to the mark (`QuoteChosen`, `apps/web/state/comments.mbt:1012`).

This change uses the second of these two behaviors and adds no mark:

- A click on a finding that has a line, or on an entry of a scored part that has a line, selects the Source mode of the reader and moves the Source view to that line. The `Scoring` tab stays selected.
- The document gets no highlight and no pin for a finding, in each reading mode. Thus no click in the document selects the `Scoring` tab, and each mark and each pin still selects the `Comments` tab.
- A finding or an entry without a line is text with no control. This applies also to each finding and each entry while the text of the document is not loaded.
- A finding or an entry whose line is after the last line of the text is text with no control. It keeps its points and shows its line. The round 2 review gave a Rego finding the line 99 in a document of three lines (`pkgs/okf/packs/rego_input.mbt:362`), and the Source view makes an element only for a line that exists (`apps/web/ui/source_view.mbt:529`).

A line is correct only for the text that the server scored. The scorecard of a document has the fingerprint of that text, and the reply of `read_document_text` has the fingerprint of the text that the reader shows (SRV-2). A finding or an entry is a control only while the two fingerprints are equal. An earlier version of this design had no such test: after a user added a paragraph to the file, a click moved the Source view to a line of the old text (adversarial review).

When the two fingerprints are different, the UI shows each finding and each entry as text, and it loads the text and the scorecard again one time. If the two are different after that load, the tab shows the scorecard with no control and a notice that the document changed. The UI does not load them again in a loop.

Source mode is the one mode where a line is exact. The rendered text of Structured and Preview has no source offsets. The requirement cards of Review are made from parsed data and not from lines, so a thread in a requirement has no mark there (`Thread marks in Structured and Preview modes`). A finding on a requirement is the most frequent finding of this change, and it could have no mark in the default mode.

Two facts of the Source view apply. A line has its index from 0 in `data-line` (`apps/web/ui/source_view.mbt:560`), and a finding counts its file line from 1, as `@okf` does (`pkgs/okf/document.mbt:142`). A long text shows only some of its lines (`source_kept_lines`, `apps/web/ui/source_view.mbt:300`), so the chosen line is one more line that the view keeps, as the line of the add-comment control is.

Alternative: a pin for each finding in Structured and Preview, from the line spans of the blocks that `main` has now. A pin of a finding and a pin of a thread then need two looks and two click rules in one margin, and a requirement card can have neither. Alternative: no link. The user must then find line 14 by hand, and a comment thread already has this link.

### TEST-1. The worked example is the acceptance test

The acceptance scenarios in `tests/okf-acceptance/` use the example of this design with its numbers: the three part scores, 97.17 for the spec, 95.54 for the change, the lowest member, the count, one error finding, and the weight that the configuration raised.

The laws in `tests/okf-laws/` are:

- A points text that the constructor accepts gives, through its text, a value that is equal to the first value. The law compares numbers and not texts: `0.50` gives the text `0.5`, and the two are the same value.
- A score is from 0 through 100 and has at most 6 decimal places. The owner confirmed the lower bound 0 and the largest weight 100 on 2026-12-07.
- One more finding never raises the score of its target.
- A resource with `n` equal scored parts has the score of a resource with one such part.
- The order of the parts, the members and the findings does not change a scorecard.
- The rounded mean of a resource or a container, before its own points, is not below the lowest of its entries rounded to two decimal places and not above the highest of them rounded in the same way. An earlier version said that the mean is not above its highest entry. That is false after rounding: one entry of 99.875 gives the mean 99.88 (adversarial review).
- A higher score never has a lower grade.
- An unscored member does not change the outcome of its container and the number of its scored members. It is in the entries of the container, and its error findings are in the error findings of the container. An earlier version said that such a member does not change its container, which is false for the entries and the gate (round 2 review).
- A view without a `member-of` fact for a container is not a member of it, and the order of the views does not change the members.
- Each finding of the two requirement rules of the OpenSpec profile is in a part that the function of the rule gives, and no such part is a requirement of a `REMOVED` section, for each fixture and for each generated spec delta.
- A merged weight is not below the weight of the policy root, unless the rule is overridable.
- A merged weight is above zero only when the weight of the policy root is above zero.
- A bundle layer never raises the score of a resource, for a plan in which no scoring rule is overridable, no scoring rule has the permit for the facts of lower layers (`trust-lower-facts`), and no bundle layer names a profile of the product: its classifiers, its rules, its replacements, its weights and the vocabulary of its packs give a score that is not above the score of the policy root alone. The law names the scoring rules, because the merge marks each rule of a built-in rule set as overridable. The generator makes also the replacements that RULE-4 refuses. This is the law of "What a bundle pack can do to a score" (RULE-2). The generator makes also a bundle pack with only a vocabulary, such as a vocabulary that defines a field which a rule of the policy root reports, and failed classifiers of a bundle with a weight on `rego-classifier-failed`.
- For a rule without the permit, the vocabulary of a rule pack or a standalone Rego policy of a layer that the rule does not trust changes no finding of the rule.
- A profile of the product gives each rule the same findings when a bundle layer names it as when the configuration names it, for the documents of that bundle.
- A finding of a rule of the merge itself takes no points and makes no target, whatever its weight, and its error is in the error findings of its document.
- For a scoring rule without the permit, a classifier of a bundle layer does not change the targets that the rule selects, its scored parts and the points of its findings.
- For a scoring rule with the permit, each part that the rule selects for validation is a scored part of the rule.
- A replacement names a rule that is active and earlier in the merge order, and a layer below the policy root turns off a rule only when the policy root marks the rule as overridable or the same layer defines it. A refused replacement leaves each earlier rule active (RULE-4).
- A `member-of` fact that does not have the built-in origin does not change the members of a container.
- The digest does not depend on the order in which the rules are defined. A change of a weight or of the name of a scoring rule changes the text that the digest hashes, and a change of only the selector or the check of a rule does not change that text. The law tests the text, and not the digest: a 64-bit digest has fewer values than the names of one rule, so two names can give one digest (round 2 review). Fixed test vectors check the digest of known texts.
- The selections that the scoring core reads are the selections of the validation run. A scoring rule with no finding on a document that validation did not select gives that document no score. A rule with a part selector that selects no part of a document has `NotSelected` for it.
- The scorecards are equal on the four targets for the same rule plan, views, texts, findings and selections. The selections are an input of this law, because equal views and findings alone do not give equal scores (the scenario of the default status of a bundle).
- A rule problem does not change a score. A scorecard has each pair of a rule and a subject at most one time, and each rule problem is one error finding of the scorecard.
- The JSON text of each score, each points value and each weight has no exponent.

Each case of the adversarial review is a test with its numbers: the mean of thirty values of 90 and one value just below 89.845 (a test of the mean function inside the scoring package, because no input of the public interface has 60 decimal places), the spec delta with one added and one removed requirement, the Rego rule that reaches its step limit, the message with no path, the TOML numbers, the replacement of a rule of the same layer, and the reply in the form of the release before this change. The cases of the round 2 review are tests too: the bundle that changes its default status, the list and its first list item on one line, the heading in a list item, the Rego finding on a document that the rule did not select, the weight on a refusal of the merge, the line after the end of the text, the Rego policy of the policy root that does not compile, the configuration that does not parse, and the pack rule that selects `member-of` in `kb validate` and in the server.

A law in `tests/web-laws/` says that a shown score is never above the exact score and never in a higher band.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Scores change for each workspace. A long document gets a higher score, and a floor can be too low or too high. | The release notes say so. The guide has a table with the old and the new result for the usual cases. The floor stays under the control of the user. |
| The `Error Findings` gate stops an item that passed before, such as a draft spec with a requirement without a scenario. | The configuration can lower the severity of a rule or turn it off. The gate detail names the number of error findings, and the `Scoring` tab names each one. |
| One scoring rule that cannot run fails the `Error Findings` gate of each live item of its rule plan (SCORE-6). | The owner decided this on 2026-12-07: a score that is not complete does not pass. The `Scoring` tab and the gate detail name the rule and its file. The configuration can turn the rule off or give it the weight zero. |
| A Prose Term Audit finding has no range, so it stays on the document, and many such findings still cost a document many points. | The lower limit is 0. A range for an audit finding is a later change, and the rule then selects parts with no change to the formula. |
| This design uses names and forms of changes that are not code yet: `div_round`, `add`, `sub` and `mul` with `raise DecimalError`, the case `TooManyDigits`, `to_string` as the plain notation for a power of ten from -7 through 20, and `trunc` with `places` of `moonrockz/numerics`, the selector key `part`, the check `parts`, `SpecModel::of_view(view, text, dialects?)`, `Finding::part`, `view.is_current`, `PlannedRule::counted_facts`, `resource_view_of` with the facts of the caller in its `ViewContext`, and the vocabulary of facts. | Each name agrees with the planning artifacts of those changes at the time of the owner decisions of 2026-12-07. Task 1.2 compares them with the code on the integration branch and stops when one does not hold. |
| This change has a MODIFIED block for a requirement that a change of wave A also modifies: `Knowledge settings` of `cli/configuration`, which `add-resource-read-model` modifies. An archive in the wrong order, or a block that does not have each scenario of that time, removes a scenario. | The copy of `Knowledge settings` has the scenario of wave A word for word. Task 8.3 archives the changes in their order in a copy of the repository and compares the result. Task 6.5 reads the requirement again before it adds its block. |
| The membership of a document in an item is a fact, and the membership of an item in the workspace is a list of the server (CONT-1). | An item is not a resource, so a fact about it needs a second kind of subject in the read model. The scoring core takes both as members, so a later fact changes no formula. The owner confirmed this on 2026-12-07. |
| `read_resource_view` gets the cost of the rule plan, and the text of `app/resource-views` is not complete until wave B (SRV-1). | The server makes the plan one time for a request. Task 6.5 adds the MODIFIED block after the archive of `add-resource-read-model`. |
| A check in code and a classifier of a pack can disagree on what a requirement is. | The two requirement rules score the requirements that their checks read, through `SpecModel::of_view`, and not the parts that have a fact of a pack (SCORE-2). A law says that each finding of the two rules is in such a part and that no such part is a removed requirement. |
| The server runs validation for a bundle on each scoring command, and the UI reads a scorecard for each document that a live reader opens (UI-1). | The work is the same order as the scoring of today for the OpenSpec tree. For a Knowledge Base bundle it is new work. Baseline of 2026-12-07, before this change: the load of the `openspec/` tree of this repository (418 Markdown files, 4.0 MB) and all OpenSpec checks take about 0.46 s on native on macOS. Task 7.4 measures one `read_scorecard` on that tree. If one read takes more than 1 second, the UI reads the scorecard only when the `Scoring` tab is selected, and the badge goes (owner decision of 2026-12-07, UI-1). |
| A TOML number is a `Double` before the weight is read. A number such as `100.00000000000000001` is the number 100 for each TOML reader. | The settings accept a text, and the guide recommends it. A number is read through the shortest decimal text that gives the same number (RULE-2), so `0.1` is 0.1. The pack reader takes the text of the YAML value. Tasks 2.2 and 2.4 verify both. |
| A team uses `replaces` to put a stricter rule of its bundle in the place of a rule of the policy root. After RULE-4, the two rules run, and one fault gives two findings. | The `rule-override-refused` finding names both rules and says that the configuration does not mark the rule as overridable. The guide says how to add the mark. No strictness is lost. |
| The policy root can replace a rule of the merge itself, which `main` refuses as `rule-pack-invalid` (RULE-4). | The owner decided this on 2026-12-07. `kb.disable` of the policy root already turns off such a rule. The requirement `Rule replacement permit` has a scenario for the policy root and one for a bundle layer, which stays refused. |
| A person reads an equal digest as "the same rules" (RUB-1). | The digest is a label of the formula, the bands and the rule names with their weights. This design and the guide say so, and no code uses it as a key. |
| A pack with the key `weight` does not load in a release before this change: the old pack reader refuses an unknown key of a rule and drops the full pack, also its rules without a weight (`pkgs/okf/packs/pack.mbt:456`). | The release notes say that the pack format gets a key. Before a rollback to an older release, a team removes each key `weight` from its packs (Migration Plan). |
| `kb validate` no longer reports a requirement heading inside a list item or a quote, because the two requirement rules read the projection (SCORE-2). | Decision 1 says that such a heading starts no section. The release notes name the change. |
| A bundle layer that names a pack outside its folder gets the source refused (SRV-1). | The configuration can name the pack. The finding names the path and the reason. |
| `kb validate` refuses a source that it ran before: a pack larger than 256 KiB, a file larger than 2 MiB or not a regular file, and a source that a project file names outside the workspace (SRV-1). | The owner decided this on 2026-12-08, so the CLI and the server have one rule plan for one bundle. The finding names the path and the limit, and the release notes name the change. The user file can name a pack outside the workspace for the CLI. |
| A personal setting in the local override file, the user file, the system file or a variable of the environment is not in the plan of the server, so a `kb validate` result can be different from the `Scoring` tab (SRV-1). | The owner decided this on 2026-12-07, so each person gets the same score. The rubric of the `Scoring` tab says that the score uses only the committed project configuration files, and the guide says so. |
| A person cannot try a weight in the UI with the local override file (SRV-1). | The owner decided this on 2026-12-07: two checkouts with different local overrides must not give different scores. The person edits the project file to try a weight, and the rubric says that the score does not use the local override file. |
| `kb validate` reports a field for a rule of the policy root that used the vocabulary of a bundle pack before (RULE-2). | The owner decided this on 2026-12-07. The configuration can name the vocabulary in its own pack or give the rule the permit. The release notes name the change. |
| A bundle that names a profile of the product changes the score of a rule of the policy root for its documents (RULE-2). | The owner decided this on 2026-12-08: a profile of the product is product code for each layer, and its facts have the origin `BuiltIn`. The law of TEST-1 states the exception, and the Rules view of `add-rule-views` says it. |
| A mean hides a weak part. | The scorecard has the lowest entry, the `Scoring` tab shows it, and the gate reads the error findings. |
| Two rules about `SHALL` stay: `openspec-requirement-no-shall` and `openspec-requirement-not-ears`. | Only the first has a default weight. The change `add-rego-classifier-tier` puts both on the facts of the read model. |
| The contracts change breaks a client that reads the integer score. A page that is open during the upgrade is such a client, and it shows an error for a save that the server did (WIRE-1). | The change is marked as breaking. The release notes name `evaluate_workspace_sdlc` and `save_workspace_workflow` and say to load each open page again. From this release, the UI shows a notice to load the page again when it cannot decode such a reply. The page of the release before does not have that notice. |

## Migration Plan

1. The changes `add-numerics-decimal` and `add-resource-read-model` are complete on the integration branch before the scoring core starts.
2. The weight in the pack format and in the merge lands first. It changes no behavior, because each weight is zero until a rule source or a setting gives one.
3. The scoring core, the default weights and `openspec-quality` land next. Nothing calls them yet.
4. The contracts, the server and the web UI change in one group of commits, because the wire form breaks.
5. After the upgrade of a server, a user loads each open page of the web UI again, because a page of the release before cannot decode the new replies (WIRE-1).
6. No data moves. The pack format and the `kb` settings get the key `weight`, which a file of a workspace can use after the upgrade. A rollback is a revert of the commits of step 4. Before a rollback, a team removes each key `weight` from its packs, because the pack reader of an older release refuses the pack. A key `weight` in the configuration gives an unknown-key finding in an older release and stops nothing.

## Open Questions

- Does `openspec-requirement-not-ears` get a default weight when the change `add-rego-classifier-tier` puts the EARS answer on the facts? The answer changes no interface of this change.
- Does `kb rules` show the weight of a rule? The merge result has it. The command is out of scope here.
- Is a cache of scorecards necessary? Measure first (task 7.4). A key of such a cache needs the effective definition of each rule of the plan, and not only the digest, which has only the names and the weights (RUB-1). This change makes no such value.
