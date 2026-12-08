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
- The gate policy is a constant Rego text, the package `mc.gates` (`pkgs/server/core/scorecards.mbt`). Its gates are `Scorecard Floor`, `Error Findings`, `Reading Packet Artifacts`, `Data Dictionary Hygiene` and `Task Completion`. The UI has the result of each gate for each live item from an earlier `evaluate_workspace_sdlc` (`WireGateCheck`, `pkgs/contracts/app/sdlc.mbt`), but that result can be older than a rule plan reply.
- `Merge::add` (`pkgs/okf/packs/layers.mbt:314`) refuses a second definition of a name before a second planned rule exists. A replacement whose target is absent, later in the merge order or not active gives `rule-pack-invalid`, and the new rule still runs. `Merge::apply_layer` (`:434`) refuses a change for a name with no active rule with the text "no active rule has that name". These outcomes are only issue text today.
- `RulePlan::merge` adds each rule of a built-in rule set with the overridable mark (`:501`), so a rule can be overridable with no setting.
- `kb rules test` runs each test of a YAML pack on a fixture folder relative to the pack (`run_fixture`, `apps/cli/command/rules.mbt:237`). For a standalone Rego policy, it compiles the policy with `<stem>_test.rego` when it can read that file, ignores a test file that it cannot read, and counts the tests of the policy itself. A compile error stops the suite before a test runs.
- `source_id_bundle` (`pkgs/server/core/urn.mbt:168`) gives a bundle a `SourceId` from the container and the location, so a bundle of the workspace tree and a bundle of a mount at the same location have different IDs. A location key alone does not.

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
| `add-resource-read-model` | `Trusted facts in merge results`, `Trusted facts of a rule` and `Trusted facts permit of a rule` of `okf/rule-packs` | The counted facts of a rule (LIB-1), and the two sources of a permit (LIB-1) |
| `add-rego-classifier-tier` | `Rule pack check` of `cli/kb-rules`, and `Rego classifier failure finding` and `Rego classifier failure finding without a trust test` of `okf/rego-rules` | The check of a pack (SRV-3), and the rule `rego-classifier-failed` of the merge itself, with the facts that it counts (LIB-1, UI-6) |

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

The applied replacement changes scores. `decision-needs-owner` has the weight 5, and `design-decision-needs-owner` has the weight zero, because a bundle layer defines it (RULE-2 of `score-resources-from-facts`). A document of `design` with a finding of `decision-needs-owner` in the plan of the policy root does not lose those 5 points in the plan of `design`. The view says this on each affected rule and in the header of the pack (SRV-3). C15 of the owner decisions, as decision 15 of 2026-12-08 changed it, reads: "A bundle changes a score only through a replacement that the policy root permits, facts that a rule with the permit counts, or a profile of the product that it names." This change owns the text of the view for C15, and `score-resources-from-facts` owns the law.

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
{"workspace": {"project": "<ProjectId>", "workspace": "<WorkspaceId>"}, "scope": {"Bundle": {"source": "urn:mc:src:design-3f9a12c0"}}}
```

`read_rule_plan` takes a workspace and a scope. The scope is the policy root, or one bundle of the workspace tree, named by its `SourceId` (`source_id_bundle`). The ID has the container, so a bundle of a mount at the same location as a bundle of the workspace tree has a different ID. A bundle of a mount has no plan in the server (SRV-1 of `score-resources-from-facts`), so the command refuses its ID, and it refuses an ID that names no bundle.

The server calls the plan function of SRV-1 of `score-resources-from-facts`. For the policy root, that is the plan with no more specific layer, which a document in no bundle uses. For a bundle, it is the plan with the bundle layer of that bundle. The settings, the sources that the server adds, the order and the merge are the same as for a score, so the `Rules` view and the `Scoring` tab cannot disagree on a weight. The settings come only from the committed project configuration files of the workspace root: `mission-control.toml`, `.mission-control/mission-control.toml`, `.config/mission-control/config.toml` and their YAML forms. The server does not read the local override file `mission-control.local.toml`, the system file, the user file or the environment (decisions 9 and 13 of the third batch of owner decisions of 2026-12-07, which `score-resources-from-facts` applies). So a setting of one of these is in a result of `kb validate` and not in the view, and `kb validate` can give a different list of findings for the same scope.

The reply has:

| Part | Content |
| --- | --- |
| `scope` | The scope of the request |
| `bundles` | Each bundle of the workspace tree with its `SourceId`, its location, its label and whether it has a bundle layer, also a bundle with no settings. The list is in the code point order of the location keys, so `design` comes before `design/api` and `ops`. This order is the meaning of "first bundle" in VIEW-11. The UI makes the scope choice from this list. The same for each scope |
| `policies` | Each policy of the workspace with its key, the same for each scope (SRV-3) |
| `rules` | Each planned rule of the scope, in the merge order, with its steps (LIB-1) and its findings (SRV-2) |
| `gates` | The gate policy: its digest and each gate with its name, its description, whether `allow` needs it and its failing items (SRV-5) |
| `problems` | The problems of the settings and of the files (SRV-4), the typed merge problems (LIB-1), and the issues of the merge |
| `completeness` | `Complete`, or `Incomplete` with the work that a limit omitted (SRV-6) |

The reply of `read_rule_plan` is a union: `Plan` with these parts, or `TooLarge` when the parts without findings and without test results are larger than the limit on the size of the reply (SRV-6).

The steps of a rule are the steps of the merge of the scope: the step of the policy root, and for a bundle scope the step of its bundle layer. The reply of the policy root has no step of a bundle layer, because the merge of the policy root has no bundle layer. A step of a sibling bundle would say a change that the plan of the policy root did not make. In the scope of the policy root, the `Layers` tab shows a hint to select the scope of a bundle, and the `Findings` tab shows the bundle of each finding (VIEW-10).

The policy list is in each reply, so the first read fills all three panes. The UI then reads a second scope only when the user selects a policy of a different scope.

The command writes nothing. It makes no binding and no scorecard.

Alternative: the location key as the scope. The third review showed that a bundle of the workspace tree and a bundle of a mount can have the same key. Alternative: one command for the whole workspace, with each plan. The reply then has each rule of the policy root one time for each bundle. Alternative: two commands, one for the policy list and one for the rules. The first view then needs two reads, and the owner asked for one command for a scope.

### SRV-2. The findings now come from the validation of the scores

The server already runs validation with each plan for the scores (SRV-1 of `score-resources-from-facts`). `read_rule_plan` runs the same validation for the documents of its scope and groups the findings by rule:

| Scope | Documents |
| --- | --- |
| The policy root | Each bundle of the workspace tree, with the plan of its bundle, and each document in no bundle, with the plan of the policy root |
| A bundle | Each document of that bundle |

A finding of a rule of the merge itself, `rego-classifier-failed` included, has 0 points, also when a layer asks a weight for the rule, and an error finding of such a rule counts for the gate `Error Findings` (decision 16 of 2026-12-08). The view shows it with its severity and the pill `no points`.

The findings of a scope come from the evaluation of that scope only. A pack of the sibling bundle `ops` that does not pass its check is in the policy list of each reply with its failed check and a problem, but its finding of `rule-pack-invalid` is only in the replies whose evaluation reports it: the reply of `ops` and the reply of the policy root, and not the reply of `design`. When a pack of the policy root replaces `rule-pack-invalid`, the evaluation reports no finding of that rule, and the reply has none; the failed check and the problem stay.

The server groups the findings by the identity of the rule: the key of the policy that defines it and its name. A name alone is not enough: two bundles with different OKF versions can each have a rule `frontmatter-invalid`, one of `okf-v0.2` and one of `okf-v0.3`. A rule of the policy root runs in each plan, so its findings for the policy root come from each bundle. A finding has the scope of its evaluation (the policy root or a bundle) and the points that its own plan gives it: a bundle layer can raise the weight of a scoring rule, so two findings of one rule can have different points. A finding of a rule with the weight zero has 0 points.

The reply of the policy root has only the rules of the plan of the policy root. Because `root_plan` merges `okf-v0.3` and `advisory`, a rule that only the plan of a bundle has is e.g. a rule of `okf-v0.2` (`concept-no-frontmatter` or `concept-missing-type`) or a rule of a bundle pack; its findings are in the reply of that bundle, and not in the reply of the policy root. In the policy root scope, `root_plan` non-document findings (`PolicyFile`, `Configuration`, `Other`) are evaluated once with `evaluated_in: PolicyRoot` (avoiding N× duplication across bundles and surfacing them even on an empty workspace), while each bundle's own non-document findings are evaluated once per bundle with `evaluated_in: Bundle(source)`. Each policy entry says whether the plan of the policy root has it (`in_root_plan`) and gives the source ID of each bundle whose plan has it, in the order of `bundles` (`in_bundle_plans`). When a user selects a policy that the plan of the policy root does not have, the view opens the plan of the first bundle of `in_bundle_plans` (VIEW-11).

A finding has a subject and an optional line. The subject is a document with its path relative to the workspace, a policy file with its path, a configuration file with its path, or a different subject with a label. The line does not depend on the kind of subject: a document finding can have no line, and a parse error of a pack has the pack as its subject and a line. A Rego rule that reaches its step limit gives a finding with the policy file as its subject, no line and 0 points. This is the rule problem of `Scoring rules that did not run`, seen from the rule.

Each rule has the number of its findings and the first 50 findings, in the order of path, line and message. The limit keeps a reply small for a rule such as `openspec-requirement-not-ears`, which can report each requirement of a tree. The number tells the user how many the list does not show. `kb validate` gives each finding of its own run, but its run can have more sources and settings than the plan of the server: a command-line option, `mission-control.local.toml`, the user file, the system file and the environment (SRV-1). With the same committed files and no such input, its list for the same scope is the list of the server. The server gives fewer than the first 50 findings of a rule only when the size limit of the reply omits findings (SRV-6).

Guess: the cost of one read is near the cost of one `evaluate_workspace_sdlc`, plus the tests of SRV-3. Task 4.5 measures it. The limits of SRV-6 stop the worst case.

### SRV-3. A policy summary has a check, tests, a digest and a score note

Each entry of `policies` has a key, a name, a kind, a layer, the number of rules that it declares (`declared_rule_count`), a number of changes for a settings entry, and a score note. The declared number is the same in each reply. The number of rules of a policy in one plan can be smaller: a built-in rule of `okf-v0.3` can win the name of a rule of a root pack in the plan of a v0.3 bundle and not in the plan of a v0.2 bundle (`Merge::add`, `layers.mbt:326`). The UI counts the rules of the reply with the key of the policy, and the header shows the two numbers when they differ. The key is a text that the server makes from the kind, the layer and the name, such as `root:rules/decisions.yaml` or `bundle:urn:mc:src:design-3f9a12c0:rules/team-design.yaml`. It is the same for one policy in each reply of the workspace, so the UI keeps a selection by its key and not by its index (UI-2). A rule names its policy by the key.

| Kind | Name | Rules |
| --- | --- | --- |
| `Configuration` | The path of the configuration file | None. It has a number of changes |
| `Profile` | The name of the profile, such as `openspec` or `dictionary` | The rules of its rule sets. Because the server always includes `openspec` in the policy root and skips re-adding `openspec` to bundle `RuleSource` lists (`pkgs/server/scorecards.mbt`), a bundle layer that names `openspec` in `x-mission-control.use` activates the profile's vocabulary/classifiers on that bundle (`BuiltIn` facts per C15) and appears in that bundle's policy group with its declared rule count and 0 rules in the bundle plan (no spurious duplicate-definition problem) |
| `BuiltInRuleSet` | The name of the set, such as `advisory`, `openspec-quality`, `okf-v0.2` or `okf-v0.3` | The rules of the set. Each set of a plan of the workspace has an entry, also a set that only the plan of a bundle has (such as `okf-v0.2`). `openspec-quality` is added by the server as a policy-root `BuiltInRuleSet` |
| `MergeRules` | `merge` | Each rule of the catalog of the merge itself: `rule-override-refused`, `rule-disabled`, `rule-pack-invalid` and, after `add-rego-classifier-tier`, `rego-classifier-failed`. The server takes the list from the catalog of the library, not from a list in the server |
| `RulePack` | The path of the pack | The rules of the pack |
| `RegoPolicy` | The path of the policy | The rules of the policy |
| `BundleSettings` | The path of the `index.md` of the bundle | None. It has a number of changes |
| `GatePolicy` | `mc.gates` | None. It has gates |

A number of changes is the number of rules with a change whose source is a setting of that settings entry (LIB-1). A pack rule with `overridable: true` or a default mark of a built-in set is not a change of the configuration. A source of a bundle layer has its actual kind: a bundle can name a profile in `x-mission-control.use`, as well as a pack or a policy.

For a rule pack and a standalone Rego policy, the summary also has:

- **The check**: the result of `PackLoad::read` or `RegoPolicyLoad::read` for the text of the file, which is the check of `kb rules check`. After `add-rego-classifier-tier`, that check also compiles the Rego classifiers (`Rule pack check` of `cli/kb-rules`). A failed check gives the line and the message of the `PackError`.
- **The tests of a pack**: each test with `PackTest::compare`, on the findings of a run on its fixture folder. The shell collects each fixture folder relative to the pack using a dedicated recursive bounded fixture-directory reader implementing C14: resolving relative paths with `@core.FolderPath::resolve` (handling Windows drive-relative and UNC paths safely), verifying real-path containment inside the bundle or workspace that owns the pack for every folder and file after resolving symbolic links, checking regular file type, enforcing the per-file byte limit (262,144 bytes) and the cumulative SRV-6 limits (2,000 files and 16 MiB), and giving the snapshot to the pure runner. A fixture that is absent, cannot be read, is outside that bundle or workspace, or breaks a read gives that test an error and a problem that names the fixture. The CLI loader of `run_fixture` has no such checks, so the server does not copy it.
- **The tests of a standalone Rego policy**: the `test_` and `todo_test_` rules of the policy text and of `<stem>_test.rego` when that file is present, with the pure runner of `kb rules test`. An absent test file is not an error: the tests of the policy itself run. A test file that breaks a bounded read gives "not run" and a problem that names it, because a run without it can hide its tests. A test file that does not compile with the policy gives a suite error with the message of the compiler and no test case.
- **The result of the tests**: `NoTests`, `Ran` with the number of passed, failed, skipped and erroneous tests and, when a limit of SRV-6 stopped the suite, the number of tests that did not run with the reason, `SuiteError` with a message, or `NotRun` with the reason: the check failed, an input is not available, or a limit of SRV-6 stopped the work before the first test.
- **The digest**: the fingerprint of the text of the file, in the form of the fingerprint of `read_document_text` (`fnv1a64:<16 hexadecimal digits>`).

A file larger than 262144 bytes, in the size that the file system gives, has the state `TooLarge` with its path, its size and the limit, and no check, no tests, no digest and no line. The loader of `add-rego-classifier-tier` (`Rego classifier admission before reads`) reads none of its text, so no text and no digest exist for it, and the plan reports a `rule-pack-invalid` finding that names the limit (decision 17 of 2026-12-08). The view shows `too large`. A test of the server checks that the read of such a file reads 0 bytes.

A built-in policy has no check, no tests and no digest. The gate policy has a digest of its Rego text, so a user can see that it changed after an upgrade.

The score note has two values. The first, `rules_can_have_weight`, says whether the own rules of the policy can have a weight: yes for a source of the policy root, also when each of its rules has the weight zero, and no for a source of a bundle layer, because a rule that a lower layer defines has the weight zero (RULE-2 of `score-resources-from-facts`). The field states eligibility, not the weights of the plan: the rows show the actual weights. The second is, for a source of a bundle layer, each scoring rule that one of its rules replaces in an applied step, with the weight of that rule. The UI writes the note from these values. The note says that the own findings of the rules of a bundle source cost no points, and names each replaced scoring rule. It does not say that a bundle source cannot change a score: an applied replacement removes the points of the rule that it replaces, and a rule with the permit counts the whole validation context of the bundle (classifier facts, vocabulary, derived metadata, the document set and links). For a profile of the product that a bundle layer names, the note says that the profile is product code and can change a score in that bundle: its facts keep the origin `BuiltIn`, which the policy root trusts (C15 as decision 15 changed it). This change owns the text of the view, and `score-resources-from-facts` owns the law.

Verified against `pkgs/rego/vm/budget.mbt` and `apps/cli/command/rules.mbt`: `@rego.run_tests` runs each test with an isolated `@vm.StepBudget::default()` (`100,000` steps per test). The server runs each Rego test with that same per-test step budget (`100,000`) and enforces the SRV-6 total Rego test step budget across a request (`10,000,000`, tuned in Task 4.5).

### SRV-4. Problems and refusals

| Input | The reply |
| --- | --- |
| A setting that is not valid, such as `link-broken = "loud"` | A problem that names the file and the key. The plan leaves out that setting, as `kb validate` does (`KbSettings::of_config`) |
| A configuration file that does not parse | A problem that names the file. The rules are the rules of the plan that the server uses for scores in the same state. The configuration entry shows the problem |
| A pack or a policy that does not pass its check | In each reply, its entry with the failed check, 0 rules, tests "not run" and a problem that names the file. The rule `rule-pack-invalid` of the entry `merge` has a finding for it only when the evaluation of the scope reports it (SRV-2). Each other rule stays |
| A pack or a policy larger than 262144 bytes | Its entry in the state `TooLarge`, with no content read (SRV-3) |
| A file that breaks a bounded read | A problem that names the file, and no content of the file is read |
| A root `index.md` of a bundle that cannot be read, is refused or has a bundle layer that does not decode | The plan and the problem that `Bundle layer that cannot be read` of `app/scorecards-and-sdlc` gives for that bundle, so the view and the scores agree. The bundle stays in `bundles`, and the policy list has no group for its layer |
| A fixture that is absent, cannot be read or is outside its bundle or workspace | An error for that test, and a problem that names the fixture |
| A second definition of a rule name, or a change for a name that no rule has | A typed merge problem with the rule, the source and the kind (LIB-1) |
| A limit of SRV-6 | The tests that did not run are counted as not run, and `completeness` names the omitted work |
| A plan whose parts without findings and test results are larger than the size limit | The reply `TooLarge` with the limit, the size and the numbers of policies and rules (SRV-6) |
| A scope that is not a bundle of the workspace tree | A refusal that names the source ID |
| A workspace that is not open | A refusal, as for each other workspace command |

The server reads each file with the bounded reads of the policy files of a rule plan. C14 of the owner decisions of 2026-12-07 gives `score-resources-from-facts` that contract: a bounded read inside the bundle or the workspace that owns the file, with a check of containment after the symbolic links are resolved, of the file type and of the size, and a result for an absent, unreadable, refused or invalid file. The test file beside a standalone Rego policy and the files of a fixture folder are the new files, and they get the same reads, in the same form. A configuration that does not parse is the case of SRV-1 of `score-resources-from-facts`, so this change does not decide a second behavior for it.

### SRV-5. The failing items of a gate come from the same inputs

The detail of a gate shows the live items that fail it now. The earlier `WireGateCheck` results of the UI can be older than the reply, or absent. Thus the server evaluates the gate policy for each live intent item with the same snapshot as the plan of the reply, and gives each gate the IDs of the items that fail it. When the server cannot evaluate the gates, for example when the evaluation of an item fails, the gate has `Unavailable` with the reason, and the UI shows that the failing items are not available.

The server gives a description for each gate in a table next to the Rego text, with a test that each gate of the text has one row.

Alternative: the UI reads `evaluate_workspace_sdlc` again on `Refresh` and shows the failures only when the two replies have the same snapshot. That needs a snapshot ID in two replies and two reads for one view.

### SRV-6. Limits of one read

One read runs the tests of each policy file, and each Rego test has its own step budget. A workspace with many tests or many rules can make a read slow or a reply large. Thus each request has three limits:

| Limit | Value (confirmed by Task 4.5 measurement) |
| --- | --- |
| Fixture files read | 2,000 files and 16 MiB in all |
| Rego steps of all tests | 10,000,000 |
| Size of the reply | 8 MiB (8,388,608 bytes) |

Task 4.5 measurement on this repository (`d289793`, macOS Darwin arm64 native release CLI, 5 runs of `read_rule_plan` with `scope: "PolicyRoot"`): median `23,837.2 ms` (`[23665.1, 23837.2, 23828.1, 23865.0, 23922.2]` ms), reply size `90,844` bytes (~1.08% of 8 MiB), `0` fixture files read, `0` Rego test steps. The confirmed limits remain `2,000` fixture files / `16 MiB`, `10,000,000` Rego test steps, and `8 MiB` reply size.

When a limit stops work, a test that ran keeps its result, and the server counts each test that did not run with the reason of the limit: a suite that ran in part is `Ran` with `not_run`, and a suite that did not start is `NotRun`. The reply has `{"Incomplete":{"omitted":[...]}}` with each kind of omitted work: `Tests` with the keys of the policies, or `Findings` when the server stopped adding findings for the size of the reply. A rule has fewer than `min(finding_count, 50)` findings only when `Findings` is omitted; a reply that omits only tests has all of them.

The texts that each reply must have, such as the check texts of the rules, can be larger than the size limit by themselves: forty packs with one section heading of 225 KiB each pass `kb rules check` and give 9,216,000 bytes of check text. Then no omission helps, and the server replies `{"TooLarge":{"limit_bytes":"8388608","size_bytes":"9300000","policies":40,"rules":40}}` with no plan (byte sizes are `Int64` JSON strings so 64-bit sizes round-trip losslessly across JS and native). The decoder accepts it, and the view shows a notice with these numbers and no pane. The values are a guess. Task 4.5 measures one read and sets them.

### LIB-1. The merge gives the steps of each layer

The UI must say what each layer did to a rule, who asked for it, and also when the merge refused it or could not apply it. The merge result has only the last layer that set a severity, and a refusal is text. Thus the merge records a step where it decides.

```moonbit
/// One change that a layer asked for one rule.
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

/// Who asked for the change.
pub(all) enum ChangeSource {
  /// A key of a settings file, such as `kb.weight` of `mission-control.toml`.
  Setting(file~ : String, key~ : String)
  /// An option of the command line of the CLI, such as `--severity`.
  CommandLineOption(option~ : String)
  /// A key of the rule definition in a pack or a policy, such as
  /// `overridable: true`, `trust-lower-facts: true` or `replaces:`.
  RuleDefinition(source~ : String)
  /// A default of a built-in policy, such as the overridable mark that
  /// `RulePlan::merge` gives each rule of a built-in rule set.
  Default(source~ : String)
}

pub(all) enum ChangeResult {
  Applied
  /// The layer does not have the permit.
  Refused(RefusalReason)
  /// The change names no rule that it can act on.
  NotApplied(NotAppliedReason)
}

pub(all) enum RefusalReason {
  NotOverridable   // the policy root does not mark the rule
  RuleOfTheMerge   // only the policy root changes a rule of the merge itself
  NoWeightAtRoot   // a lower layer cannot give a weight to a rule without one
  MergeRuleTakesNoPoints // a rule of the merge itself keeps the weight zero
}

pub(all) enum NotAppliedReason {
  TargetAbsent     // no rule has the name that `replaces` gives
  TargetIsSelf     // `replaces` names the rule that asks
  TargetLater      // the named rule is later in the merge order
  TargetNotActive  // the named rule is turned off or replaced
  RuleNotActive    // the change is for a rule that is turned off or replaced
}

pub struct StepChange {
  change : RuleChange
  source : ChangeSource
  result : ChangeResult
}

pub struct LayerStep {
  layer : LayerOrigin
  changes : ReadOnlyArray[StepChange]
}

/// A decision of the merge that has no planned rule to own its step.
pub(all) enum MergeProblem {
  DuplicateDefinition(rule~ : @okf.RuleName, source~ : String, layer~ : LayerOrigin)
  UnknownRule(rule~ : @okf.RuleName, source~ : ChangeSource, layer~ : LayerOrigin)
}

/// The facts that a planned rule counts.
pub(all) enum CountedFacts {
  /// The facts that this layer trusts: the resource, built-in code, this
  /// layer and each layer above it.
  TrustedBy(LayerOrigin)
  /// Each fact of the view, for a rule with the permit.
  EachFact
  /// The `classifier-problem` facts of each origin that is not the resource,
  /// with no test of trust, for `rego-classifier-failed`.
  ClassifierProblems
  /// The decisions of the merge, for each other rule of the merge itself.
  MergeDecisions
}

/// The steps of the rule: one for the policy root and one for each more
/// specific layer of this merge, in layer order.
pub fn PlannedRule::steps(self : PlannedRule) -> ReadOnlyArray[LayerStep]
pub fn PlannedRule::counted(self : PlannedRule) -> CountedFacts
pub fn RulePlan::merge_rules(self : RulePlan) -> ReadOnlyArray[PlannedRule]
pub fn RulePlan::problems(self : RulePlan) -> ReadOnlyArray[MergeProblem]
```

These are proposed interfaces of this change. `@okf.Points` is the type of `score-resources-from-facts`. `RefusalReason` has one case for each refusal for a permit after wave B: a lower severity, `disable`, a lower weight and a replacement need the overridable mark, a rule of the merge itself is refused for each layer below the policy root, a weight for a rule with the weight zero at the policy root is refused (RULE-2 of that change), and a weight for a rule of the merge itself is refused for each layer, because such a rule takes no points (decision 16 of 2026-12-08). `NotAppliedReason` has one case for each change that the merge cannot apply to a rule that exists: today these give `rule-pack-invalid` or a `rule-override-refused` with the text "no active rule has that name" (Context). A program can now tell a refused permit from a target that is not valid. A rule with `replaces:` that names itself passes `kb rules check` today, and the merge keeps it active with a `rule-pack-invalid` finding (`pack.mbt:701`, `layers.mbt:332`). Its one step has `Replaces(self-check)` with `NotApplied(TargetIsSelf)`, and no second step, because the target is the same rule. In `Merge::apply_layer`, severity overrides check `draft.active()` so a severity override on a disabled or replaced rule records `NotApplied(RuleNotActive)`. In `Merge::add`, when a lower-layer pack rule declares `default_weight > 0`, the rule keeps effective weight zero and records `StepChange(SetWeight(default_weight), RuleDefinition(source), Refused(NoWeightAtRoot))`.

The source of a setting must reach the merge. Wave B moved `KbSettings` and `SettingOrigin` to `pkgs/okf/packs/settings.mbt`. Task 2.1 extends `KbSettings::of_json` to record per-rule provenance keys (`kb.disable.<rule>`, `kb.overridable.<rule>`, `kb.trust_lower_facts.<rule>` alongside `kb.severity.<rule>` and `kb.weight.<rule>`), passes provenance into `PolicyLayer` and `Layer` (normalizing the setting key in `ChangeSource::Setting(file~, key~)` to the section key such as `kb.severity`, `kb.weight`, `kb.disable`, `kb.overridable`, `kb.trust_lower_facts`), and passes `CommandLineOption` provenance for CLI `--severity` / `--skip` options. The server has no command-line layer.

The merge adds a step where it applies, refuses or cannot apply a change: in the loop over the settings and the sources of the policy root, in `Merge::apply_layer`, in `Merge::add` for a replacement, and where a built-in set gives its default mark. A replacement gives a step to the rule that asks for it, and to the named rule only when the plan has a rule with that name, in the layer of the request. A definition with a name that is already defined, and a change for a name that no rule has, have no planned rule to own the step, so they are a `MergeProblem`. The step of the policy root is there also when it has no change, so each rule has the same number of steps for one merge. The issues `rule-override-refused` and `rule-pack-invalid` stay as they are, so `kb validate` does not change. Where a `ConfigSubject` issue has a known setting file origin from `SettingOrigin`, the merge records that file rather than hardcoding `"mission-control.toml"`.

The steps are those of one merge. The merge of the policy root has no bundle layer, so its rules have only the step of the policy root. The merge of a bundle has the step of its bundle layer too. The server shows no step of a layer that is not in the merge of the scope (SRV-1).

`CountedFacts` comes from `defined_in` and `trusts_lower_facts` of `PlannedRule` (TRUST-1 of `add-resource-read-model`) for a rule that reads document facts. `rego-classifier-failed` reads the `classifier-problem` facts of each origin that is not the resource, with no test of trust (`Rego classifier failure finding` of `add-rego-classifier-tier`), and the other rules of the merge read the decisions of the merge. One label for all rules was not true for these two kinds. Two sources can give one permit, a pack key `trust-lower-facts: true` and the list `kb.trust_lower_facts` of the policy root (`Trusted facts permit of a rule`). The step of the policy root has one change for each source, so the view can show both.

The rules of the merge itself (`rule-override-refused`, `rule-disabled`, `rule-pack-invalid`, and `rego-classifier-failed`) are exposed in merge order by `RulePlan::merge_rules()` as `PlannedRule` values (leaving `RulePlan::rules()` unchanged so `kb rules list` and `kb rules show` preserve their existing output per `proposal.md`). The server builds the `MergeRules` policy entry (`merge`) directly from `RulePlan::merge_rules()`, placing them first in the rule list's merge order.

Example: `openspec-requirement-no-shall` in the plan of the bundle `design` has a step of the policy root with no change and a step of the bundle layer of `design` with `ReplacedBy(design-requirement-wording)`, the source `RuleDefinition(rules/team-design.yaml)` and `Refused(NotOverridable)`. `design-requirement-wording` has a step of the policy root with no change and a step of the bundle layer with `Replaces(openspec-requirement-no-shall)`, the same source and the same result. `decision-needs-owner` has a step of the policy root with `MarkOverridable`, the source `Setting(mission-control.toml, kb.overridable)` and `Applied`.

Alternative: the server finds the steps from the inputs of the merge. It must then repeat each rule of the merge, and two copies of the stricter-only rule can disagree. Alternative: the server reads the messages of `rule-override-refused`. A program must not read the text of a message.

`PlannedRule` is a `pub struct` that only the library makes, so a new field breaks no caller. A law of `tests/okf-laws/` says that the steps agree with the result: the effective severity is the severity of the last applied `SetSeverity`, or the default; a rule is turned off only when a step has an applied `TurnOff`; a refused or not applied change changes no value; a rule of the merge itself has the weight zero; and a target-side step exists only when the plan has a different rule with the target name.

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
| `WireRuleScope` | `"PolicyRoot"` or `{"Bundle":{"source":"<SourceId>"}}` |
| `WireRulePlanReply` | `{"Plan":<WorkspaceRulePlan>}` or `{"TooLarge":{"limit_bytes":"8388608","size_bytes":"9300000","policies":40,"rules":40}}` (`Int64` byte sizes encode as JSON strings) |
| `WorkspaceRulePlan` | `scope`, `bundles`, `policies`, `rules`, `gates`, `problems`, `completeness` |
| `WireRuleBundle` | `source : SourceId`, `location`, `label`, `has_layer : Bool` |
| `WirePolicy` | `key`, `name`, `kind : WirePolicyKind`, `layer : WireRuleLayer`, `declared_rule_count`, `change_count?`, `files?` (the files of a settings entry), `rules_can_have_weight : Bool`, `replaces_scoring : [{"rule":"...","weight":"5"}]`, `in_root_plan : Bool`, `in_bundle_plans : [SourceId]` (in the order of `bundles`), `file : WirePolicyFile?` (only for a rule pack and a standalone Rego policy) |
| `WirePolicyFile` | `{"Read":{"check":<WirePolicyCheck>,"tests":<WirePolicyTests>,"digest":"fnv1a64:..."}}`, `{"TooLarge":{"path":"rules/huge.yaml","size_bytes":"262145","limit_bytes":"262144"}}`, or `{"Unreadable":{"path":"rules/missing.yaml","reason":"..."}}`. A file in the state `TooLarge` or `Unreadable` (absent, symlink refused, non-regular file, or I/O error) has no check, no tests, no digest and no line |
| `WirePolicyCheck` | `"Passed"` or `{"Failed":{"line":12,"message":"..."}}` |
| `WirePolicyTests` | `"NoTests"`, `{"Ran":{"passed":1,"failed":0,"skipped":0,"errors":0,"not_run":{"count":1,"reason":"LimitReached"}}}` (`not_run` is absent when each test ran), `{"SuiteError":{"message":"..."}}` or `{"NotRun":"CheckFailed"}`, `{"NotRun":"InputUnavailable"}`, `{"NotRun":"LimitReached"}` |
| `WirePlannedRule` | `name`, `description?`, `policy` (the key of its entry in `policies`), `defined_in : WireRuleLayer`, `default_severity`, `severity`, `severity_layer?`, `default_weight`, `weight`, `weight_layer?`, `state : WireRuleState`, `overridable`, `counted : WireCountedFacts`, `selector_text?`, `check_text`, `steps`, `finding_count`, `findings` |
| `WireRuleState` | `"Active"`, `{"TurnedOff":{"by":<layer>}}` or `{"Replaced":{"by":"<rule>"}}` |
| `WireCountedFacts` | `{"TrustedBy":<layer>}`, `"EachFact"`, `"ClassifierProblems"` or `"MergeDecisions"` |
| `WireLayerStep` | `layer : WireRuleLayer`, `changes : [{"change": <WireRuleChange>, "source": <WireChangeSource>, "result": <WireChangeResult>}]` |
| `WireChangeSource` | `{"Setting":{"file":"mission-control.toml","key":"kb.weight"}}`, `{"CommandLineOption":{"option":"--severity"}}`, `{"RuleDefinition":{"source":"rules/team-design.yaml"}}` or `{"Default":{"source":"advisory"}}`. The server never sends `CommandLineOption`; the type is the type of the library |
| `WireChangeResult` | `"Applied"`, `{"Refused":"NotOverridable"}` (or `RuleOfTheMerge`, `NoWeightAtRoot`, `MergeRuleTakesNoPoints`) or `{"NotApplied":"TargetAbsent"}` (or `TargetIsSelf`, `TargetLater`, `TargetNotActive`, `RuleNotActive`) |
| `WireRuleFinding` | `subject : WireFindingSubject`, `line?`, `evaluated_in : WireRuleScope`, `severity`, `message`, `points` |
| `WireFindingSubject` | `{"Document":{"path":"..."}}`, `{"PolicyFile":{"path":"..."}}`, `{"Configuration":{"path":"..."}}` or `{"Other":{"label":"..."}}` |
| `WireGatePolicy` | `digest`, `gates : [{"name":"Error Findings","description":"...","in_allow":true,"failing":<WireGateFailures>}]` |
| `WireGateFailures` | `{"Evaluated":["<item id>", ...]}` or `{"Unavailable":{"reason":"..."}}` |
| `WireRulePlanProblem` | `{"Setting":{"path":"mission-control.toml","key":"kb.severity.link-broken","message":"..."}}`, `{"File":{"path":"...","reason":"..."}}`, `{"DuplicateDefinition":{"rule":"...","source":"...","layer":<layer>}}`, `{"UnknownRule":{"rule":"...","source":<WireChangeSource>,"layer":<layer>}}` or `{"Merge":{"rule":"rule-override-refused","message":"..."}}` |
| `WireCompleteness` | `"Complete"` or `{"Incomplete":{"omitted":[{"Tests":["<policy key>", ...]}, "Findings"]}}` |

A layer is `"PolicyRoot"` or `{"BundleLayer":{"label":"design"}}`, which is the form of the origin of a fact in the reply of `read_resource_view`. A severity is `"Error"`, `"Warning"` or `"Info"`, and a weight or a points value is a decimal text with the limits of `Scorecard values on the wire`. An optional field is absent when it has no value.

The decoder checks the references before it makes the decoded plan: each policy key is unique, each rule names a key of `policies`, each source ID of `in_bundle_plans` is in `bundles`, and the number of findings of a rule is `min(finding_count, 50)` in a reply whose `completeness` does not omit `Findings`, also when it omits `Tests`, and at most that number in a reply that omits `Findings`. Each index into an array is local to one decoded reply, so no index goes into the model (UI-2).

The rule of the example, shortened:

```json
{"name": "requirement-scenario-limit", "policy": "root:rules/decisions.yaml", "defined_in": "PolicyRoot",
 "default_severity": "Info", "severity": "Info",
 "default_weight": "0.25", "weight": "0.5", "weight_layer": "PolicyRoot",
 "state": "Active", "overridable": false, "counted": {"TrustedBy": "PolicyRoot"},
 "selector_text": "{ type: Spec Delta, part: { type: Requirement } }",
 "check_text": "parts: { of: { type: Scenario }, min: 0, max: 3 }",
 "steps": [
   {"layer": "PolicyRoot", "changes": [{"change": {"SetWeight": {"weight": "0.5"}},
     "source": {"Setting": {"file": "mission-control.toml", "key": "kb.weight"}}, "result": "Applied"}]}],
 "finding_count": 4,
 "findings": [{"subject": {"Document": {"path": "openspec/specs/okf/rule-packs/spec.md"}}, "line": 102,
               "evaluated_in": "PolicyRoot", "severity": "Info", "message": "...", "points": "0.5"}]}
```

Explicit mappers in `pkgs/server` make the wire types from `PlannedRule`, `LayerStep` and the findings. The core types have no `ToJson`. The change is additive: no existing type or command changes.

### UI-1. Three panes in the slots of the shell

| Pane | Slot | Content |
| --- | --- | --- |
| Policy list | The navigation dock panel, id `policies`, icon `Shield`, label `Policies` | `All rules`, then the groups |
| Rule list | The first column of the canvas | The header of the selected policy, the filter chips and the rows |
| Rule detail | The second column of the canvas, the widest | The name, the pills and the three tabs |

The view has no inspector panel. This is the layout of mockup B1, where the detail is the widest column. A row of the rule list has a severity mark with a text alternative, the name, and at the end the weight, or `off`, `replaced` or `refused`. The pills of a rule of the merge itself have `no points` in place of the points (decision 16 of the campaign): its findings show with no weight effect, and its error findings count for the gate `Error Findings`.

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

"Counts facts of" comes from `counted` (LIB-1): `TrustedBy(PolicyRoot)` gives "The document, built-in code and the policy root", `TrustedBy` of a bundle layer adds that bundle, `EachFact` gives "Each fact, with the permit for the facts of lower layers", `ClassifierProblems` gives "The classifier problems of each origin that is not the document", and `MergeDecisions` gives "The decisions of the merge".

The `Layers` tab of the same rule:

```text
o  Rule pack rules/decisions.yaml   Defines the rule: info, weight 0.25
*  Policy root                      Weight 0.5 (kb.weight of mission-control.toml)
```

The plan of the policy root has no bundle layer, so the tab has no line for a bundle (SRV-1). Below the steps, the tab shows the hint "Select the scope of a bundle to see its layer" (VIEW-10). In a bundle scope, the tab shows the step of that bundle layer and no hint.

Each change names its source. A `Setting` source shows as "<key> of <file>", such as "kb.overridable of mission-control.toml". A `RuleDefinition` source shows as "definition in <path>", such as "definition in rules/team-design.yaml". A `Default` source shows as "default of <policy>", such as "default of advisory". A `CommandLineOption` source shows as "option <option>", such as "option --severity". An applied change shows its text and its source. In the plan of the bundle `design`, the tab of `decision-needs-owner` is:

```text
o  Rule pack rules/decisions.yaml   Defines the rule: warning, weight 5
*  Policy root                      Marked the rule as overridable (kb.overridable of mission-control.toml)
*  Bundle design                    Replaced by design-decision-needs-owner (definition in rules/team-design.yaml)
```
 A refused change shows as "Asked for the severity warning (bundle settings of design). Refused: the policy root does not mark the rule as overridable." A change that the merge cannot apply shows as "Asked to replace no-such-rule. Not applied: no rule has that name." A rule that names itself shows as "Asked to replace self-check. Not applied: the rule names itself." A weight for a rule of the merge itself shows as "Asked for the weight 5 (kb.weight of mission-control.toml). Refused: a rule of the merge takes no points."

The note of a refused replacement gives the result of the step, and then says which of the two named rules run, from their final states. In the example, both rules are active, so the note says that the two rules run. When a later rule C of the same bundle replaces the rule B that asked to replace a protected rule A, the note of A says that the merge refused the replacement by B, that A runs, and that B does not run.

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
  Policy(PolicyKey) // the key of the policy, the same in each reply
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

These are proposed names of this change. The selection has the scope, the policy choice, the selected rule (the policy key and the name), the filter and the tab. One pure function gives the rows of the rule list and the count of each chip from a reply, a choice and a filter, so the chips and the rows cannot disagree. The chip `Scoring` uses the predicate of the rubric of `score-resources-from-facts`: an active rule with an effective weight above zero. A rule of the merge itself always has the weight zero (LIB-1), so it is never a scoring rule. A rule that is turned off or replaced is not a scoring rule, also with a weight. The chip `Changed` counts a rule with a change whose source is a `Setting` of the policy root or of the bundle layer of the scope, applied or refused, or with a `Replaces` or `ReplacedBy` change, applied, refused or not applied. A `RuleDefinition` mark (`overridable: true`, `trust-lower-facts: true`) and a `Default` mark do not count (VIEW-12).

Each read has a generation number. The model keeps, for each workspace and scope, the generation of the last request, and keeps a reply only when its generation is that number. A reply for a workspace that is not open goes. A reply of a scope that is not the scope of the selection changes no selection and no focus: for example, the user selects `Refresh` in the scope of the policy root, changes to the scope of `design` and selects a rule, and then the reply of the policy root arrives. The model keeps that reply for later, and the detail of the rule stays.

| Event | Transition |
| --- | --- |
| The view opens | Read the scope of the selection, the policy root by default, only when the model has no reply of that scope |
| A policy of another scope | Change the scope, and read it only when the model has no reply of that scope |
| A policy that the plan of the policy root does not have | Change the scope to the first bundle of `in_bundle_plans`, and read it only when the model has no reply of that scope (VIEW-11). The decoder makes sure that this bundle is in `bundles` of the reply (WIRE-1). The header of the policy shows the scope choice with that bundle selected |
| `Refresh` | Read the scope of the selection again, with a new generation, also when the model has its reply. The `Refresh` button of the header of the rule list sends it |
| A reply | Keep it only when its generation is the last of its workspace and scope. When its scope is not the scope of the selection, keep it and change nothing else. When its scope is the scope of the selection, keep the selected policy by its key, else select `All rules`, and keep the selected rule when the reply has it, else select the first row and move focus with `Focus` (UI-3) |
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
- The tab order is: the policy list, the scope choice of the header, `Refresh`, the chips, the rule list, the tabs, the panel. The header of `All rules` and the header of a policy that the plan of the policy root does not have show the scope choice.
- When a reply or a filter removes the focused option, the effect `Focus` puts focus on the option that the transition selects, in the same list. When the list is empty, focus goes to the heading of the list. `KeepFocus` stays the last fallback.
- The key handlers are pure functions of the key fields, as `palette_msg` is, and they have unit tests.

### UI-4. A narrow main area

In a main area of at most 48rem, the dock slots stack, and the navigation slot has a height limit (Context). A list of twenty policies in 11rem is hard to use. Thus the navigation panel shows a native `select` with one `optgroup` for each group, and `All rules` first. The canvas puts the rule list above the detail in one column.

The pure view renders the list and the picker, and a named container query `@container mc-shell-main (max-width:48rem)` in `page.css` (with `container-name: mc-shell-main` added to `.mc-shell-main` so `.mc-perspective-stage` does not shadow it) shows one of them. The model needs no width. The list that the query hides has `display:none`, so it is not in the accessibility tree. The picker sends the same message as the list.

Alternative: one pane at a time, with a control to go back. That needs a state for the narrow case in the model, and the width of the main area is not in the model.

### UI-5. One action opens a Knowledge view

`@state.Action` gets `SetKnowledgeView(KnowledgeView)` with `Action::category` returning `Some(Navigation)` (matching `SetPerspective`, `NavigateBack`, and `NavigateForward`). The palette lists `Navigation: Open Data Dictionary`, `Navigation: Open Knowledge Base` and `Navigation: Open Rules` while a project is open, and `Action::enabled` decides one time. The three buttons of `view_switch` send `ActionChosen(SetKnowledgeView(view))`, which follows rule 4 of `apps/web/AGENTS.md`. The transition activates `Knowledge` and the view, and records a step of navigation history, as `KnowledgeViewChosen` does now. `KnowledgeViewChosen` goes.

Cost: the view switch of the two existing views changes its message. The diagnostics key `ui.knowledge_view` stays.

### UI-6. The settings entries, the merge entry and the gate policy

The mockup shows the configuration and the gate policy as entries that a user cannot select. The owner decided these entries on 2026-12-07 (VIEW-2 to VIEW-5).

- **The configuration**: the header names each committed project configuration file of the workspace root that has a setting (`files`), such as `mission-control.toml` and `mission-control.yaml` beside it, and never `mission-control.local.toml`, a system file, a user file or the environment (SRV-1), the number of changes and each problem of the settings. The rule list shows each rule with a change whose source is a `Setting` of the policy root, applied or refused. A pack key `overridable: true` and a default of a built-in set are not settings, so the entry does not show or count them. The `Layers` tab shows them with their source.
- **The settings of a bundle layer**: the same, for the `Setting` changes of that bundle layer, in the plan of that bundle. The group of a bundle layer has this entry when the layer has settings.
- **The rules of the merge itself**: an entry `merge` of the group `Policy root`, with the rules of the catalog of the merge (SRV-3). The header has no sentence about who can change these rules: a pack of the policy root can replace a rule of the merge (RULE-4 of `score-resources-from-facts`), and the `Layers` tab of each rule shows what each layer did. A pack that does not pass its check has its own entry with 0 rules, its failed check and a problem in each scope. The finding of `rule-pack-invalid` shows here only when the evaluation of the scope reports it: the pack is a source of that plan and the merge has not replaced the rule. The findings of these rules take no points and show `no points`, and their error findings count for the gate `Error Findings` (decision 16).
- **A policy that is too large**: the entry shows `too large` in place of the number of rules. The header gives the path, the size and the limit of 262144 bytes, with no digest, no check and no tests (decision 17). The finding of `rule-pack-invalid` names the limit.
- **The gate policy**: the rule list shows each gate of the reply. The detail of a gate has its description, whether `allow` needs it, and each live intent item of `failing` (SRV-5). When `failing` is `Unavailable`, the detail says that the failing items are not available, and shows no item.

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

The third review changed how three of these decisions are made, not the decisions. VIEW-3: the failing items of a gate come from the reply (SRV-5), and the UI does not match a gate of the earlier `WireGateCheck` results by its name. VIEW-2 and VIEW-4: a settings entry shows only the changes whose source is a setting (UI-6). VIEW-12 makes the sources of VIEW-6 exact. The second review qualified the cost of VIEW-7: `kb validate` gives a finding past the limit only when it makes the same plan from the same sources, settings and scope (Risks), and the size limit of SRV-6 can also omit findings.

### VIEW-10 to VIEW-12. Owner decisions after the third review

The owner decided each of these on 2026-12-07 (decisions 10 to 12 of the third batch). Each was an open question of this design after the third review, and the owner accepted the recommendation of this design for each.

| ID | Decision | Cost |
| --- | --- | --- |
| VIEW-10 | In the scope of the policy root, the `Layers` tab shows no step of a bundle layer. It shows the hint "Select the scope of a bundle to see its layer", and the `Findings` tab shows the bundle of each finding (its scope of evaluation). | To compare bundles, a user changes the scope one bundle at a time. |
| VIEW-11 | When a user selects a policy that the plan of the policy root does not have, such as the rule set `okf-v0.2`, the view opens the plan of the first bundle whose plan has it. The first bundle is the first of `in_bundle_plans`, which is in the order of `bundles`: the code point order of the location keys. | Each policy entry has `in_root_plan` and `in_bundle_plans`. |
| VIEW-12 | The chip `Changed` counts a rule with a change from a setting of the policy root or of the bundle layer of the scope, or with a replacement, applied, refused or not applied. A mark that the definition of the rule gives, and the overridable mark that a built-in rule set gives each of its rules, do not count. | A rule with only such a mark is not in `Changed`. Its `Layers` tab shows the mark with its source. |

### Corrections that change a screenshot

The screenshots of the proposal stay as they are until the owner takes them again. The second review found three details in them that the requirements forbid, and the mockup now agrees with the requirements:

| Screenshot | Correction |
| --- | --- |
| `1-policy-and-rule.png` | The `Applies to` and `Check` lines show the YAML flow text of LIB-2, `{ type: Spec Delta, part: { type: Requirement } }` and `parts: { of: { type: Scenario }, min: 0, max: 3 }`, not a sentence. The rule has the severity `info`, as in the example of UI-1. The note of the pack says that its rules can have a weight. |
| `2-all-rules.png` and `3-layers.png` | The groups of `All rules` follow the merge order: the built-in rule set `advisory` first, then the profile `openspec`, the dictionary rules, the packs of the policy root and the bundle packs. The dictionary rules show the kind profile. A step of the policy root names its setting and file, such as "(kb.weight of mission-control.toml)". |
| `4-findings.png` | The policy `policies/review.rego` is a source of the policy root, and the scope is the policy root, so each finding shows its scope of evaluation beside its path (VIEW-10), such as `design` for a document of the bundle `design` and `policy root` for a document in no bundle. A finding shows its line when it has one. |

The earlier corrections of the third review stay: the chips of the bundle `design` are `All 17`, `Scoring 9`, `Changed 7` and `Not active 2`; the header of `All rules` has the scope choice with `design` selected; the group `Policy root` has the entry `merge`; and the `Layers` tab of `decision-needs-owner` has the steps of UI-1.

No screenshot shows the scope of the policy root with a bundle, the hint of VIEW-10, a policy that is too large, a rule of the merge with `no points`, the `Refresh` button, or the failing items of a gate.

### TEST-1. Tests

- `pkgs/okf/packs`: a test for each scenario of `Layer steps in merge results`, `Replacement steps in merge results`, `Weight of a rule of the merge`, `Merge problems in merge results`, `Counted facts in merge results` and `Selector and check text in merge results`, with targets that are later, absent, not active and the rule itself next to a replacement of the same layer and a protected replacement; settings of `mission-control.toml` and `mission-control.yaml` with the file of each key; and the source of a command-line option.
- `tests/okf-laws`: the steps agree with the result (LIB-1); the same layers give the same steps; a refused or not applied change changes no value; each rule has one step for the policy root and one for each more specific layer of the merge; a target-side step exists only when the plan has the target and it is a different rule; a rule of the merge itself has the effective weight zero for each layer.
- `pkgs/contracts/app`: a round trip of a reply with each case of each union, and the decode failures of `Rule plan values on the wire` and `Rule plan references on the wire`, with the finding counts 0, 50 and 51 in a reply that omits tests and in a reply that omits findings; a suite that ran in part with `not_run`; a policy in the state `TooLarge`; the reply `TooLarge`; and a bundle of `in_bundle_plans` that is not in `bundles`.
- `pkgs/server` and `pkgs/server/core`: the example as an operation test, with each scenario of `app/rule-views` for the server; two siblings with different decisions and a document in no bundle (SRV-1); equal locations in two containers; a bundle without settings; the order of the bundles; two OKF versions with `in_root_plan` and `in_bundle_plans`; a weight in the user configuration file that is not in the plan; fixtures that pass, are absent, cannot be read or are outside; a Rego policy with tests in its own text, a test file that is refused and a test file that does not compile, compared with `kb rules test`; gates from pass to fail and from fail to pass; a small limit of SRV-6 with the results of the tests that ran; a pack above 262144 bytes, read with 0 bytes of content; a reply above the size limit with no findings; a root pack with the weight zero; a finding of `rego-classifier-failed` with 0 points that counts for `Error Findings`; a pack that is not valid in a sibling bundle and in the policy root when its rule is replaced; and a bundle `index.md` that cannot be read, with the same plan and problem as `read_scorecard`. The tests of the fixture reads and of the gate evaluation are in `pkgs/server/rule_plan_wbtest.mbt`, which the smoke tests also run on Windows and macOS (task 4.3).
- `apps/web/state`, `apps/web/knowledge`, `apps/web/chrome`: the transitions of UI-2, with a policy added and removed before the selection, replies in the reverse order, a reply after a change of workspace, a reply of the policy root that arrives after the user changed to the scope of a bundle and selected a rule (UI-2), and a policy that only the plans of two bundles have, with the scope choice in its header (VIEW-11); the `Refresh` button from the rendered view; the states `too large` and `no points`; the chip `Changed` with a setting, a refused replacement, a pack mark and a built-in mark (VIEW-12); the hint of VIEW-10; the key handlers of UI-3; the views of each state; and the palette.
- `tests/web-laws`: the count of a chip is the number of rows that the chip shows; the rows of `Scoring` are the scoring rules of the rubric predicate; a rule is in `Changed` only with a `Setting` change or a replacement; the selected rule is a row of the list, or the list is empty; the order of the rows is the merge order.
- `tests/launch-browser/launch.spec.cjs`: a workspace with the packs of the example; open `Rules` with the keyboard, select `rules/team-design.yaml`, select `design-requirement-wording`, open `Layers`, and see the refused replacement; at 40rem, select the pack in the picker.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| One read runs validation for the scope, the tests of each policy file and the gates, so it can be slow for a large tree. | The read is only for the open view, and the UI keeps the reply of each scope. The limits of SRV-6 stop the worst case with a typed incomplete reply. Task 4.5 measures one read of the policy root on this repository, records it in the issue of the campaign and sets the limits. A cache is a later change, measured first. |
| The limits of SRV-6 are a guess. | Task 4.5 sets them from a measurement. A test with small limits checks the incomplete reply. |
| The names and the forms of wave B in this design are from its planning artifacts, not from code. | Task 1.2 compares each row of the table in Context with the code on `main` after wave B and stops when one does not hold. |
| The steps add a record to each merge. | A merge has tens of rules and at most a few layers. The steps are values that the merge already decides. |
| The limit of 50 findings hides findings. | The tab shows the number of each finding and the number that it does not show. `kb validate` gives each finding of the plan that it makes from the same sources, settings and scope. A local override file or a personal setting can make that plan different, so the guide of task 7.1 says so. |
| In the scope of the policy root, the view does not show what each bundle layer did to a rule. | The hint of VIEW-10 tells the user to select a bundle scope, and the `Findings` tab shows the bundle of each finding. |
| A setting of `mission-control.local.toml`, a user file, a system file or the environment changes `kb validate` and not the view. | The configuration entry names only the committed project files, and the guide of task 7.1 says so. |
| A finding of a rule of the policy root can have different points in two bundles. | Each finding has its own points and its scope of evaluation, so the list shows what each finding costs and where. |
| The fixture reads and the gate evaluation are new reads of the server. | They use the bounded reads of C14 and the inputs of the plan. Their tests are in one operation test file, and task 4.3 adds it to `.github/workflows/smoke-tests.yml`, so CI runs them on Linux and Windows, and the Release workflow on macOS. |
| `KnowledgeViewChosen` goes, and a test or a saved navigation step can use it. | Navigation history keeps the view, not the message. The tests change with the action. |

## Migration Plan

1. The planning artifacts go into a requirements pull request, or into the integration pull request of wave C with the code, when the requirements pull request of the campaign has merged.
2. The integration branch of wave C starts from `main` after the pull request of wave B merges.
3. The library steps land first. They change no behavior of `kb validate`.
4. The contracts, the server and the web UI land next, with `pkgs/server/ui/bundle.mbt`.
5. No file of a workspace changes its format, and no existing wire type changes. A rollback is a revert of the commits of wave C.
