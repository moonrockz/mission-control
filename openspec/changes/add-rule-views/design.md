# Design

## Context

See [proposal.md](proposal.md) for the motivation. This section has only the facts that shape the design.

**What the code does today (observed):**

- `RulePlan::merge` (`pkgs/okf/packs/layers.mbt:486`) gives a list of `PlannedRule` (`:111`). Each planned rule has its name, description, default and effective severity, the layer that set the severity (`severity_layer`, one value), its source as display text, the layer that defines it, the overridable mark, `replaces`, `replaced_by` and `disabled_by`. The merge keeps no record of each change that a layer asked for. A refused change is only a `rule-override-refused` issue with a message (`Merge::refuse`, `:307`), and a program must not read the text of a message.
- `RuleSource` (`:27`) has three cases: `ProfileSource`, `PackSource(PackLoad)` and `RegoSource(RegoPolicyLoad)`. A pack or a policy that does not parse is `Invalid(origin, error)`, and the merge keeps its one rule, `rule-pack-invalid` (`Merge::add_sources`, `:362`). The rules of the merge itself (`policy_rules`, `:197`) are not planned rules on `main`.
- The CLI shows rules with `kb rules list` and `kb rules show`, and checks and tests a pack with `kb rules check` and `kb rules test` (`openspec/specs/cli/kb-rules/spec.md`). The tests of a YAML pack are fixtures in the pack (`PackTest`, `pkgs/okf/packs/pack.mbt:318`). The tests of a standalone Rego policy are in `<stem>_test.rego` beside it.
- `KnowledgeView` (`apps/web/state/shell_types.mbt:39`) has two cases, `Dictionary` and `KnowledgeBase`. `view_switch` (`apps/web/knowledge/knowledge.mbt:6`) shows them as a group of two buttons with `aria-pressed`, and each button sends the message `KnowledgeViewChosen`. No `@state.Action` opens a Knowledge view, so the palette has no entry for one.
- The live Data Dictionary (`apps/web/knowledge/dictionary.mbt:41`) is a three-pane view in the four-slot shell: a navigation dock panel with the list, the canvas with the detail, and an inspector panel (`Audit`). A `PerspectiveView` (`apps/web/ui/components.mbt:377`) has these three parts.
- In a main area of at most 48rem, the dock slots stack in one column, with the navigation slot first and a height limit of 11rem (`apps/web/theme/styles/page.css:223`). Rabbita has `select`, `optgroup` and `option`.
- The gate policy is a constant Rego text, the package `mc.gates` (`pkgs/server/core/scorecards.mbt:333`). Its gates are `Scorecard Floor`, `Reading Packet Artifacts`, `Data Dictionary Hygiene` and `Task Completion`. The UI already has the result of each gate for each live item (`WireGateCheck`, `pkgs/contracts/app/sdlc.mbt`).

**What this design takes from the changes of wave B:**

| From | Requirement | Used for |
| --- | --- | --- |
| `score-resources-from-facts` | `Rule plan of a workspace` and `Rule plan of a document outside each bundle` of `app/scorecards-and-sdlc` | The plan of each scope (SRV-1), with the same settings, sources and merge as the scores |
| `score-resources-from-facts` | `Classifier rules of the workspace in the server` of `app/scorecards-and-sdlc` | The views that the validation of SRV-2 reads |
| `score-resources-from-facts` | `Rule weight layers` and `Rule weight in merge results` of `okf/rule-packs` | The default weight, the weight and the layer that set it, and the refused weight steps (LIB-1) |
| `score-resources-from-facts` | `Merge order of rules`, `Rule replacement permit` and `Rule replacement` of `okf/rule-packs` | The order of the rule list, and the replacement steps (LIB-1) |
| `score-resources-from-facts` | `Rule weight settings` of `cli/configuration` | The weight changes of the configuration and of a bundle layer |
| `score-resources-from-facts` | `Scoring rules that did not run` of `app/scorecards-and-sdlc`, and `Default gate policy for error findings and unscored items` | A finding without a document (SRV-2), and the gate `Error Findings` (UI-6) |
| `score-resources-from-facts` | `Scorecard values on the wire` of `contracts/commands` | The text form and the limits of a weight and of points (WIRE-1) |
| `score-resources-from-facts` | `Reply that the UI cannot decode` of `app/scorecards-and-sdlc` | The notice to load the page again (UI-2) |
| `add-resource-read-model` | `Trusted facts in merge results` and `Trusted facts of a rule` of `okf/rule-packs` | The line "Counts facts of" (UI-1) |
| `add-rego-classifier-tier` | `Rule pack check` of `cli/kb-rules`, and `Rego classifier failure finding` of `okf/rego-rules` | The check of a pack (SRV-3), and the rule `rego-classifier-failed` of the merge itself (UI-6) |

The owner decided on 2026-12-07 that this design names a type or a function of a different change only when that change gives the name. Each such name in this design is from those changes: `PlannedRule::counted_facts`, the fields `default_weight`, `weight`, `weight_layer` and `trusts_lower_facts` of `PlannedRule`, and `read_scorecard`. The function of the server that makes the plans of a workspace is not named in `score-resources-from-facts`, so this design calls it "the plan function of SRV-1 of `score-resources-from-facts`". Task 1.2 compares each row with the code.

**Constraints:** the core has no I/O. A wire DTO is a different type from a core type, and a wire union uses the union encoding rule of `CODING_STANDARDS.md`. `apps/web/state` and `apps/web/knowledge` have no `extern "js"`.

## Goals / Non-Goals

**Goals:**

- The view shows the rules that run, from the plan of the server, and not a second copy of the merge.
- Each layer that changed a rule, or asked to and was refused, is visible, with the reason.
- One read gives the panes all that they show for a scope.

**Non-Goals:**

- An editor for rules or settings.
- A view of classifiers.
- A cache of rule plans in the server.

## Decisions

One example goes through the decisions. It is the sample of the owner's mockup B1.

The configuration `mission-control.toml`:

```toml
[kb]
use = ["openspec", "rules/decisions.yaml", "policies/review.rego"]
overridable = ["decision-needs-owner"]
disable = ["frontmatter-unknown-key"]

[kb.severity]
link-broken = "error"

[kb.weight]
requirement-scenario-limit = "0.5"
```

| Policy | Layer | Rules |
| --- | --- | --- |
| `openspec` profile, `openspec-quality`, dictionary profile | Policy root, added by the server | `openspec-requirement-no-shall` (12), `openspec-requirement-no-scenario` (8), `openspec-requirement-not-ears`, the four quality rules, the two dictionary rules |
| `advisory` built-in rule set | Policy root | `concept-missing-title`, `link-broken`, `frontmatter-unknown-key` |
| `rules/decisions.yaml` | Policy root | `decision-needs-owner` (weight 5), `requirement-scenario-limit` (info, weight 0.25) |
| `policies/review.rego` | Policy root | `review-open-question` (weight 4) |
| `rules/team-design.yaml` of the bundle `design` | Bundle layer of `design` | `design-decision-needs-owner` (replaces `decision-needs-owner`), `design-diagram-needs-caption`, `design-requirement-wording` (replaces `openspec-requirement-no-shall`) |

The configuration has four changes. The merge applies the replacement of `decision-needs-owner`, because the configuration marks it as overridable. It refuses the replacement of `openspec-requirement-no-shall` (RULE-4 of `score-resources-from-facts`), so both rules run in the bundle `design`.

### PLACE-1. `Rules` is the third view of Knowledge

The owner decided this on 2026-12-07. `KnowledgeView` gets the case `Rules`, with the label `Rules`, after `Dictionary` and `KnowledgeBase`. `view_switch` shows three buttons.

The requirement `Knowledge perspective workbench` of `app/workspace-shell` gets no delta. It says that the user can switch between `Data Dictionary` and `Knowledge Base`, and that stays true. The new view has its own requirements in `app/rule-views`, in the manner of the `Scoring` tab in `score-resources-from-facts`.

Alternative: a fifth perspective `Policy` (mockup B2). The owner rejected it: it needs a perspective case, a shortcut, palette actions and one more item in the top bar.

### WAVE-1. This change is the one change of landing wave C

The server makes the rule plan of a workspace only after `score-resources-from-facts` (its SRV-1), and the steps of a replacement need RULE-4 of that change. Thus this change needs wave B on `main`. The owner decided on 2026-12-07 that it is the seventh change of the campaign, in a new landing wave C after wave B.

Its requirements are all `ADDED`, so the archive order needs no copy of a requirement of an earlier change. It archives after `add-rego-classifier-tier`. Task 8.3 archives the six changes in their order in a copy of the repository outside this worktree.

### SRV-1. One read command for one scope

```json
{"workspace": {"project": "<ProjectId>", "workspace": "<WorkspaceId>"}, "scope": "PolicyRoot"}
{"workspace": {"project": "<ProjectId>", "workspace": "<WorkspaceId>"}, "scope": {"Bundle": {"root": "design"}}}
```

`read_rule_plan` takes a workspace and a scope. The scope is the policy root, or one bundle of the workspace tree, named by the location key of the bundle (`BundleLocation::key`: `.` for the root of the tree, else the tree path). A bundle of a mount has no plan in the server (SRV-1 of `score-resources-from-facts`), so the command refuses it, and it refuses a key that names no bundle.

The server calls the plan function of SRV-1 of `score-resources-from-facts`. For the policy root, that is the plan with no more specific layer, which a document in no bundle uses. For a bundle, it is the plan with the bundle layer of that bundle. The settings, the sources that the server adds, the order and the merge are the same as for a score, so the `Rules` view and the `Scoring` tab cannot disagree on a weight.

The reply has:

| Part | Content |
| --- | --- |
| `scope` | The scope of the request |
| `policies` | Each policy of the workspace, the same for each scope (SRV-3) |
| `rules` | Each planned rule of the scope, in the merge order, with its steps (LIB-1) and its findings (SRV-2) |
| `gates` | The gate policy: its digest and each gate with its name, its description and whether `allow` needs it (UI-6) |
| `problems` | The problems of the settings and of the files (SRV-4), and the issues of the merge |

The policy list is in each reply, so the first read fills all three panes. The UI then reads a second scope only when the user selects a policy of a different scope.

The command writes nothing. It makes no binding and no scorecard.

Alternative: one command for the whole workspace, with each plan. The reply then has each rule of the policy root one time for each bundle. Alternative: two commands, one for the policy list and one for the rules. The first view then needs two reads, and the owner asked for one command for a scope.

### SRV-2. The findings now come from the validation of the scores

The server already runs validation with each plan for the scores (SRV-1 of `score-resources-from-facts`). `read_rule_plan` runs the same validation for the documents of its scope and groups the findings by rule:

| Scope | Documents |
| --- | --- |
| The policy root | Each bundle of the workspace tree, with the plan of its bundle, and each document in no bundle, with the plan of the policy root |
| A bundle | Each document of that bundle |

A rule of the policy root runs in each plan, so its findings for the policy root come from each bundle. A finding has the points that its own plan gives it: a bundle layer can raise the weight of a scoring rule, so two findings of one rule can have different points. A finding of a rule with the weight zero has 0 points.

A finding whose subject is not a document, such as a Rego rule that reaches its step limit, has its subject as display text, no line and 0 points. This is the rule problem of `Scoring rules that did not run`, seen from the rule.

Each rule has the number of its findings and at most 50 findings, in the order of path, line and message. The limit keeps a reply small for a rule such as `openspec-requirement-not-ears`, which can report each requirement of a tree. The number tells the user how many the list does not show. `kb validate` gives each finding.

Guess: the cost of one read is near the cost of one `evaluate_workspace_sdlc`, plus the tests of SRV-3. Task 4.5 measures it.

### SRV-3. A policy summary has a check, tests, a digest and a score note

Each entry of `policies` has a name, a kind, a layer, a number of rules, a number of changes for a settings entry, and a score note.

| Kind | Name | Rules |
| --- | --- | --- |
| `Configuration` | The path of the configuration file | None. It has a number of changes |
| `Profile` | The name of the profile, such as `openspec` | The rules of its rule sets |
| `BuiltInRuleSet` | The name of the set, such as `advisory` | The rules of the set |
| `MergeRules` | `merge` | `rule-override-refused`, `rule-disabled` and, after wave B, `rego-classifier-failed` |
| `RulePack` | The path of the pack | The rules of the pack |
| `RegoPolicy` | The path of the policy | The rules of the policy |
| `BundleSettings` | The path of the `index.md` of the bundle | None. It has a number of changes |
| `GatePolicy` | `mc.gates` | None. It has gates |

A number of changes is the number of rules that the settings ask to change.

For a rule pack and a standalone Rego policy, the summary also has:

- **The check**: the result of `PackLoad::read` or `RegoPolicyLoad::read` for the text of the file, which is the check of `kb rules check`. After `add-rego-classifier-tier`, that check also compiles the Rego classifiers (`Rule pack check` of `cli/kb-rules`). A failed check gives the line and the message of the `PackError`.
- **The tests**: the fixtures of the pack with `PackTest::compare`, and the `test_` and `todo_test_` rules of `<stem>_test.rego` for a policy, with the pure runners of `kb rules test`. The result is the number of passed, failed, skipped and erroneous tests, or "no tests", or "not run" for a file that did not pass its check or whose test file the server did not read.
- **The digest**: the fingerprint of the text of the file, in the form of the fingerprint of `read_document_text` (`fnv1a64:<16 hexadecimal digits>`).

A built-in policy has no check, no tests and no digest. The gate policy has a digest of its Rego text, so a user can see that it changed after an upgrade.

The score note says whether the rules of a policy can change a score. A policy of the policy root can: its rules can have a weight. A pack or a policy of a bundle layer cannot: a rule that a lower layer adds has the weight zero (RULE-2 of `score-resources-from-facts`). The UI writes the note from this value.

Guess: the runners of `kb rules test` take a step budget for each Rego test. The server uses the same budget. Task 1.2 checks it.

### SRV-4. Problems and refusals

| Input | The reply |
| --- | --- |
| A setting that is not valid, such as `link-broken = "loud"` | A problem that names the file and the key. The plan leaves out that setting, as `kb validate` does (`KbSettings::of_config`) |
| A configuration file that does not parse | A problem that names the file. The rules are the rules of the plan that the server uses for scores in the same state. The configuration entry shows the problem |
| A pack or a policy that does not pass its check | Its entry with the failed check, 0 rules and tests "not run". The rule `rule-pack-invalid` has its finding. Each other rule stays |
| A file that breaks a bounded read | A problem that names the file, and no content of the file is read |
| A scope that is not a bundle of the workspace tree | A refusal that names the bundle |
| A workspace that is not open | A refusal, as for each other workspace command |

The server reads each file with the bounded reads of the plan of a score (`Rule plan of a workspace`, and the bounded reads of C10 of the owner decisions). The test file beside a standalone Rego policy is the one new file, and it gets the same read as the policy. A configuration that does not parse is the case of SRV-1 of `score-resources-from-facts`, so this change does not decide a second behavior for it.

### LIB-1. The merge gives the steps of each layer

The UI must say what each layer did to a rule, also when the merge refused it. The merge result has only the last layer that set a severity, and a refusal is text. Thus the merge records a step where it decides.

```moonbit
/// One change that a layer asked for one rule, and what the merge did.
pub(all) enum RuleChange {
  SetSeverity(@okf.Severity)
  SetWeight(@okf.Points)
  TurnOff
  MarkOverridable
  PermitLowerFacts
  /// A rule of this layer asked to replace this rule.
  ReplacedBy(@okf.RuleName)
  /// This rule asked to replace the named rule.
  Replaces(@okf.RuleName)
}

pub(all) enum ChangeResult {
  Applied
  Refused(RefusalReason)
}

pub(all) enum RefusalReason {
  NotOverridable   // the policy root does not mark the rule
  RuleOfTheMerge   // only the policy root changes a rule of the merge itself
  NoWeightAtRoot   // a lower layer cannot give a weight to a rule without one
}

pub struct LayerStep {
  layer : LayerOrigin
  changes : ReadOnlyArray[(RuleChange, ChangeResult)]
}

/// The steps of the rule: one for the policy root and one for each more
/// specific layer of the merge, in layer order.
pub fn PlannedRule::steps(self : PlannedRule) -> ReadOnlyArray[LayerStep]
```

These are proposed interfaces of this change. `@okf.Points` is the type of `score-resources-from-facts`. `RefusalReason` has one case for each refusal of the merge after wave B: a lower severity, `disable`, a lower weight and a replacement need the overridable mark, a rule of the merge itself is refused for each layer below the policy root, and a weight for a rule with the weight zero at the policy root is refused (RULE-2 of that change).

The merge adds a step where it applies or refuses a change: in the loop over the settings of the policy root, in `Merge::apply_layer` and in `Merge::add` for a replacement. A replacement gives a step to both rules, in the layer of the rule that asks for it. The step of the policy root is there also when it has no change, so each rule has the same number of steps for one merge. The issue `rule-override-refused` stays as it is, so `kb validate` does not change.

The rules of the merge itself become planned rules of the kind `MergeRules` in the result, the first rules of the merge order (`Merge order of rules`). Guess: RULE-4 of `score-resources-from-facts` already makes them planned rules, because it gives them a place in the order. Task 1.2 checks it, and task 2.1 adds them when it is not so.

Example: `openspec-requirement-no-shall` in the plan of the bundle `design` has a step of the policy root with no change and a step of the bundle layer of `design` with `(ReplacedBy(design-requirement-wording), Refused(NotOverridable))`. `design-requirement-wording` has a step of the policy root with no change and a step of the bundle layer with `(Replaces(openspec-requirement-no-shall), Refused(NotOverridable))`.

Alternative: the server finds the steps from the inputs of the merge. It must then repeat each rule of the merge, and two copies of the stricter-only rule can disagree. Alternative: the server reads the messages of `rule-override-refused`. A program must not read the text of a message.

`PlannedRule` is a `pub struct` that only the library makes, so a new field breaks no caller. A law of `tests/okf-laws/` says that the steps agree with the result: the effective severity is the severity of the last applied `SetSeverity`, or the default; a rule is turned off only when a step has `(TurnOff, Applied)`; and a refused step changes no value.

### LIB-2. The merge gives the text of a selector and of a check

The detail shows what a rule applies to and what it checks. A pack rule has a `Selector` and a `Check`. The merge result gives two display texts for each planned rule:

| Rule | Selector text | Check text |
| --- | --- | --- |
| A pack rule | The YAML flow form of `select`, with the keys in a fixed order: the document keys, then `part` | The YAML flow form of the check key and its value, such as `parts: { of: { type: Scenario }, min: 0, max: 3 }` |
| A rule of a profile | None | `Check in the code of the profile <name>` |
| A rule of a standalone Rego policy | None | `Rego rule <rule> of <path>` |
| A rule of a built-in rule set or of the merge | None | `Check in the code of <set>` |

The text is made from the parsed value, not copied from the file, so two spellings of one selector give one text. The text is for people. No program reads it.

### WIRE-1. The wire types are separate from the core

The contracts get `pkgs/contracts/app/rules.mbt` with these types. They are proposed names of this change.

| Wire type | Fields |
| --- | --- |
| `ReadRulePlan` | `workspace : WorkspaceRef`, `scope : WireRuleScope` |
| `WireRuleScope` | `"PolicyRoot"` or `{"Bundle":{"root":"<location key>"}}` |
| `WorkspaceRulePlan` | `scope`, `policies`, `rules`, `gates`, `problems` |
| `WirePolicy` | `name`, `kind : WirePolicyKind`, `layer : WireRuleLayer`, `rule_count`, `change_count?`, `can_score : Bool`, `check : WirePolicyCheck?`, `tests : WirePolicyTests?`, `digest?` |
| `WirePolicyCheck` | `"Passed"` or `{"Failed":{"line":12,"message":"..."}}` |
| `WirePolicyTests` | `"NoTests"`, `"NotRun"` or `{"Ran":{"passed":6,"failed":0,"skipped":0,"errors":0}}` |
| `WirePlannedRule` | `name`, `description?`, `policy` (the index of its entry in `policies`), `defined_in : WireRuleLayer`, `default_severity`, `severity`, `severity_layer?`, `default_weight`, `weight`, `weight_layer?`, `state : WireRuleState`, `overridable`, `trusts_lower_facts`, `selector_text?`, `check_text`, `steps`, `finding_count`, `findings` |
| `WireRuleState` | `"Active"`, `{"TurnedOff":{"by":<layer>}}` or `{"Replaced":{"by":"<rule>"}}` |
| `WireLayerStep` | `layer : WireRuleLayer`, `changes : [{"change": <WireRuleChange>, "result": "Applied" or {"Refused":"NotOverridable"}}]` |
| `WireRuleFinding` | `subject` (`{"Document":{"path":"...","line":14}}` or `{"Other":{"text":"policies/review.rego"}}`), `severity`, `message`, `points` |
| `WireGatePolicy` | `digest`, `gates : [{"name":"Error Findings","description":"...","in_allow":true}]` |
| `WireRulePlanProblem` | `{"Setting":{"path":"mission-control.toml","key":"kb.severity.link-broken","message":"..."}}`, `{"File":{"path":"...","reason":"..."}}` or `{"Merge":{"rule":"rule-override-refused","message":"..."}}` |

A layer is `"PolicyRoot"` or `{"BundleLayer":{"label":"design"}}`, which is the form of the origin of a fact in the reply of `read_resource_view`. A severity is `"Error"`, `"Warning"` or `"Info"`, and a weight or a points value is a decimal text with the limits of `Scorecard values on the wire`. An optional field is absent when it has no value.

The rule of the example, shortened:

```json
{"name": "requirement-scenario-limit", "policy": 6, "defined_in": "PolicyRoot",
 "default_severity": "Info", "severity": "Info",
 "default_weight": "0.25", "weight": "0.5", "weight_layer": "PolicyRoot",
 "state": "Active", "overridable": false, "trusts_lower_facts": false,
 "selector_text": "{ type: Spec Delta, part: { type: Requirement } }",
 "check_text": "parts: { of: { type: Scenario }, min: 0, max: 3 }",
 "steps": [
   {"layer": "PolicyRoot", "changes": [{"change": {"SetWeight": {"weight": "0.5"}}, "result": "Applied"}]},
   {"layer": {"BundleLayer": {"label": "design"}}, "changes": []}],
 "finding_count": 4,
 "findings": [{"subject": {"Document": {"path": "openspec/specs/okf/rule-packs/spec.md", "line": 102}},
               "severity": "Info", "message": "...", "points": "0.5"}]}
```

Explicit mappers in `pkgs/server` make the wire types from `PlannedRule`, `LayerStep` and the findings. The core types have no `ToJson`. The change is additive: no existing type or command changes.

### UI-1. Three panes in the slots of the shell

| Pane | Slot | Content |
| --- | --- | --- |
| Policy list | The navigation dock panel, id `policies`, icon `Shield`, label `Policies` | `All rules`, then the groups |
| Rule list | The first column of the canvas | The header of the selected policy, the filter chips and the rows |
| Rule detail | The second column of the canvas, the widest | The name, the pills and the three tabs |

The view has no inspector panel. This is the layout of mockup B1, where the detail is the widest column. A row of the rule list has a severity mark with a text alternative, the name, and at the end the weight, or `off`, `replaced` or `refused`.

The `Rule` tab of the example rule `requirement-scenario-limit`:

```text
requirement-scenario-limit                 [info] [0.5 points]
Rule   Layers   Findings 4

A requirement has more than three scenarios.

Applies to       { type: Spec Delta, part: { type: Requirement } }
Check            parts: { of: { type: Scenario }, min: 0, max: 3 }
Defined in       Policy root, rule pack rules/decisions.yaml
Counts facts of  The document, built-in code and the policy root
Severity         info (default)
Weight           0.5 for each finding, default 0.25
```

"Counts facts of" comes from `defined_in` and `trusts_lower_facts` (TRUST-1 of `add-resource-read-model`): a rule of the policy root counts the facts of the document, of built-in code and of the policy root; a rule of a bundle layer also counts the facts of its bundle; a rule with the permit counts each fact.

The `Layers` tab of the same rule:

```text
o  Rule pack rules/decisions.yaml   Defines the rule: info, weight 0.25
*  Policy root                      Weight 0.5
o  Bundle design                    No change
```

A refused change shows as "Asked for the severity warning. Refused: the configuration does not mark the rule as overridable."

Alternative: the detail in the inspector, with `Rule`, `Layers` and `Findings` as three inspector panels. It reuses the tabs of the dock. But the inspector is a narrow slot, and the `Layers` tab and the findings with long paths need the width.

### UI-2. State and reads in `apps/web/state`

The model gets, for each workspace, the loads of the rule plan by scope, and one selection for the view:

```moonbit
pub(all) enum RulePlanLoad {
  Loading
  Ready(@app.WorkspaceRulePlan)
  Refused(String)
  Undecodable       // the notice of `Reply that the UI cannot decode`
}

pub(all) enum PolicyChoice {
  AllRules
  Policy(Int)       // the index in `policies`
}

pub(all) enum RuleFilter {
  AnyRule
  ScoringRules
  ChangedRules
  InactiveRules
}

pub(all) enum RuleTab {
  RuleTab
  LayersTab
  FindingsTab
}
```

These are proposed names of this change. The selection has the scope, the policy choice, the selected rule name, the filter and the tab. One pure function gives the rows of the rule list and the count of each chip from a reply, a choice and a filter, so the chips and the rows cannot disagree.

| Event | Transition |
| --- | --- |
| The view opens | Read the scope of the selection, the policy root by default, unless the model has its reply |
| A policy of another scope | Change the scope, read it unless the model has its reply |
| `Refresh` | Read the scope again |
| A reply | Keep it for its scope. Keep the selected rule when the reply has it, else select the first row |
| A filter | Keep the selected rule when the filter shows it, else select the first row |
| A rule | Keep the tab |
| A different workspace | Drop the loads of the old workspace |

The effect `ReadRulePlan(WorkspaceRef, scope)` goes to a new transport call in `apps/web/connection`. A reply that does not decode gives `Undecodable` and the notice that names `read_rule_plan`.

### UI-3. Keyboard and focus

- The policy list and the rule list are each a `listbox` with `option` items, `aria-selected` and one tab stop (roving `tabindex`). ArrowUp, ArrowDown, Home and End move the selection and the focus, and the detail follows. A group heading is a `group` with `aria-label`, and it is not a stop. The `option` of a policy has its name, its kind and its number of rules in its accessible name.
- A change of the policy that needs a read keeps focus in the policy list. The rule list shows a loading state, with `aria-busy`.
- Enter on a rule moves focus to the name of the rule in the detail, a heading with `tabindex="-1"`.
- The filter chips are buttons with `aria-pressed`, and their accessible name has the count, such as `Scoring, 2 rules`.
- The tabs of the detail are a `tablist` with roving `tabindex`, `aria-selected` and `aria-controls`, and ArrowLeft, ArrowRight, Home and End select a tab, as the perspective tabs do (`Perspective::move_tab`).
- The tab order is: the policy list, the scope choice of `All rules`, the chips, the rule list, the tabs, the panel.
- When a reply or a filter removes the focused option, the effect `Focus` puts focus on the option that the transition selects, in the same list. When the list is empty, focus goes to the heading of the list. `KeepFocus` stays the last fallback.
- The key handlers are pure functions of the key fields, as `palette_msg` is, and they have unit tests.

### UI-4. A narrow main area

In a main area of at most 48rem, the dock slots stack, and the navigation slot has a height limit (Context). A list of twenty policies in 11rem is hard to use. Thus the navigation panel shows a native `select` with one `optgroup` for each group, and `All rules` first. The canvas puts the rule list above the detail in one column.

The pure view renders the list and the picker, and a container query of `page.css` shows one of them. The model needs no width. The list that the query hides has `display:none`, so it is not in the accessibility tree. The picker sends the same message as the list.

Alternative: one pane at a time, with a control to go back. That needs a state for the narrow case in the model, and the width of the main area is not in the model.

### UI-5. One action opens a Knowledge view

`@state.Action` gets `SetKnowledgeView(KnowledgeView)`. The palette lists `Open Data Dictionary`, `Open Knowledge Base` and `Open Rules` while a project is open, and `Action::enabled` decides one time. The three buttons of `view_switch` send `ActionChosen(SetKnowledgeView(view))`, which follows rule 4 of `apps/web/AGENTS.md`. The transition activates `Knowledge` and the view, and records a step of navigation history, as `KnowledgeViewChosen` does now. `KnowledgeViewChosen` goes.

Cost: the view switch of the two existing views changes its message. The diagnostics key `ui.knowledge_view` stays.

### UI-6. The settings entries, the merge entry and the gate policy

The mockup shows the configuration and the gate policy as entries that a user cannot select. The owner decided these entries on 2026-12-07 (VIEW-2 to VIEW-5).

- **The configuration**: the header names the files of the configuration, the number of changes and each problem of the settings. The rule list shows each rule with a change in the step of the policy root, applied or refused.
- **The settings of a bundle layer**: the same, for the step of that bundle layer, in the plan of that bundle. The group of a bundle layer has this entry when the layer has settings.
- **The rules of the merge itself**: an entry `merge` of the group `Policy root`. Its header says that only the configuration can change these rules.
- **The gate policy**: the rule list shows each gate. The detail of a gate has its description, whether `allow` needs it, and each live intent item that fails it now, from the `WireGateCheck` results of `evaluate_workspace_sdlc` that the UI has. The server gives a description for each gate in a table next to the Rego text, with a test that each gate of the text has one row. The UI matches a gate by its name.

### VIEW-1 to VIEW-9. Owner decisions on the choices of the mockup

The owner decided each of these on 2026-12-07. Each was a choice of the mockup or of this design that the owner had not decided. The owner accepted the recommendation of this design for each.

| ID | Decision | Cost |
| --- | --- | --- |
| VIEW-1 | `All rules` shows the plan of the current scope, the policy root by default, with a choice of the scope in the header of the list. The mockup has one bundle, and its `All rules` shows the plan of that bundle. | One more control in the header of `All rules`. A rule of a bundle layer is in `All rules` only when the scope is its bundle. |
| VIEW-2 | The user can select the configuration entry. It shows the rules with a change of the policy root, applied or refused (UI-6). | One more header and one more filter of the rule list. |
| VIEW-3 | The user can select the gate policy entry. It shows the gates with their description and the live items that fail each gate now (UI-6). | A table of descriptions next to the Rego text in the server, with a test that each gate has one row. The UI matches a gate by its name. |
| VIEW-4 | The group of a bundle layer has an entry for the settings of that layer, when the layer has settings. | One more kind of policy, `BundleSettings`, in the reply. |
| VIEW-5 | The rules of the merge itself are an entry `merge` in the group `Policy root`. | One more kind of policy, `MergeRules`. These rules become planned rules when RULE-4 of `score-resources-from-facts` does not make them so (LIB-1). |
| VIEW-6 | The chip `Changed` counts each rule with a change of the policy root or of the bundle layer of the scope, and a refused change also counts. | A rule can be in `Changed` with no change to its values. The `Layers` tab says why. |
| VIEW-7 | The reply gives at most 50 findings for each rule, and the `Findings` tab shows each of them, with the number that it does not show. The mockup shows 8. | A longer tab for a rule with many findings. A finding past the limit is only in `kb validate`. |
| VIEW-8 | The header shows the first 7 hexadecimal digits of the digest, with the full text as the accessible name and the title. | A user cannot read the full digest without the title or a screen reader. |
| VIEW-9 | The view has a `Refresh` control. It does not read the plan again on each change of a file of the workspace. | The view can show an old plan until the user selects `Refresh`. A read on each change can come later, when its cost is measured (task 4.5). |

### TEST-1. Tests

- `pkgs/okf/packs`: a test for each scenario of `Layer steps in merge results`, `Replacement steps in merge results` and `Selector and check text in merge results`.
- `tests/okf-laws`: the steps agree with the result (LIB-1); the same layers give the same steps; a refused step changes no value; each rule has one step for the policy root and one for each more specific layer.
- `pkgs/contracts/app`: a round trip of a reply with each case of each union, and the decode failures of `Rule plan values on the wire`.
- `pkgs/server` and `pkgs/server/core`: the example as an operation test, with each scenario of `app/rule-views` for the server.
- `apps/web/state`, `apps/web/knowledge`, `apps/web/chrome`: the transitions of UI-2, the key handlers of UI-3, the views of each state, and the palette.
- `tests/web-laws`: the count of a chip is the number of rows that the chip shows; the selected rule is a row of the list, or the list is empty; the order of the rows is the merge order.
- `tests/launch-browser/launch.spec.cjs`: a workspace with the packs of the example; open `Rules` with the keyboard, select `rules/team-design.yaml`, select `design-requirement-wording`, open `Layers`, and see the refused replacement; at 40rem, select the pack in the picker.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| One read runs validation for the scope and the tests of each policy file, so it can be slow for a large tree. | The read is only for the open view, and the UI keeps the reply of each scope. Task 4.5 measures one read of the policy root on this repository and records it in the issue of the campaign. A cache is a later change, measured first. |
| The names and the forms of wave B in this design are from its planning artifacts, not from code. | Task 1.2 compares each row of the table in Context with the code on `main` after wave B and stops when one does not hold. |
| The steps add a record to each merge. | A merge has tens of rules and at most a few layers. The steps are values that the merge already decides. |
| The limit of 50 findings hides findings. | The tab shows the number of each finding and the number that it does not show. `kb validate` gives each finding. |
| A reply of the policy root has a step for each bundle layer for each rule. For a workspace with many bundles, the reply is large. | Guess: a workspace has few bundles with a bundle layer. A step without a change is short. |
| A finding of a rule of the policy root can have different points in two bundles. | Each finding has its own points, so the list shows what each finding costs. |
| `KnowledgeViewChosen` goes, and a test or a saved navigation step can use it. | Navigation history keeps the view, not the message. The tests change with the action. |

## Migration Plan

1. The planning artifacts go into a requirements pull request, or into the integration pull request of wave C with the code, when the requirements pull request of the campaign has merged.
2. The integration branch of wave C starts from `main` after the pull request of wave B merges.
3. The library steps land first. They change no behavior of `kb validate`.
4. The contracts, the server and the web UI land next, with `pkgs/server/ui/bundle.mbt`.
5. No file of a workspace changes its format, and no existing wire type changes. A rollback is a revert of the commits of wave C.
