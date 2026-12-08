# Spec Delta

## Purpose

Let a user see the policies and the rules of a workspace in the `Rules` view of the Knowledge perspective: where each rule comes from, what each layer did to it, whether it can change a score, and which findings it gives now. The view reads the rule plan that the server uses for validation and for scores, so it shows the rules that run.

## ADDED Requirements

### Requirement: Rule plan command
WHEN a client invokes `read_rule_plan` with a workspace and a scope, which is the policy root or one bundle of the workspace tree, the server SHALL reply with each rule of the rule plan of that scope, each policy of the workspace and the gate policy. The server SHALL make the plan with the merge that it uses for scores, and SHALL write no file for this command.

#### Scenario: Plan of the policy root
- **WHEN** the configuration sets the severity of `link-broken` to `error`, and a client invokes `read_rule_plan` with the scope of the policy root
- **THEN** the reply has `link-broken` with the effective severity error, the default severity warning and the policy root as the layer that set the severity, and no file of the workspace changes

#### Scenario: Plan of a bundle
- **WHEN** the configuration marks `decision-needs-owner` as overridable, a pack of the bundle layer of `design` defines `design-decision-needs-owner` with `replaces: decision-needs-owner`, and a client invokes `read_rule_plan` with the scope of the bundle `design`
- **THEN** the reply has `design-decision-needs-owner` as an active rule, and `decision-needs-owner` as a rule that `design-decision-needs-owner` replaces in the bundle layer of `design`

#### Scenario: Same rules as the score
- **WHEN** the configuration gives `requirement-scenario-limit` the weight 0.5, and a client invokes `read_rule_plan` and `read_scorecard` for the same workspace
- **THEN** the rule has the weight 0.5 in the reply of `read_rule_plan` and in the rubric of the reply of `read_scorecard`

### Requirement: Scope of the rule plan command
IF the scope of `read_rule_plan` names a bundle that is not a bundle of the workspace tree, THEN the server SHALL refuse the command with a message that names the bundle.

#### Scenario: Bundle of a mount
- **WHEN** a client invokes `read_rule_plan` with the scope of a bundle that is in a mount
- **THEN** the server refuses the command with a message that names the bundle

#### Scenario: Bundle that does not exist
- **WHEN** a client invokes `read_rule_plan` with the scope of the bundle `no-such-bundle`
- **THEN** the server refuses the command with a message that names `no-such-bundle`

### Requirement: Policies of a workspace
The server SHALL give in each reply of `read_rule_plan` each policy of the workspace, with its name, its kind, its layer and its number of rules: the configuration, each profile, each built-in rule set, the rules of the merge itself, and each rule pack and standalone Rego policy of the policy root; the settings, rule packs and Rego policies of each bundle layer; and the gate policy. The list SHALL be the same for each scope.

#### Scenario: Policies of the example
- **WHEN** the configuration uses the `openspec` profile, `rules/decisions.yaml` with two rules and `policies/review.rego` with one rule, and the bundle layer of `design` uses `rules/team-design.yaml` with three rules
- **THEN** the reply lists the configuration, the profile `openspec` and the built-in rule set `advisory` with the policy root as their layer, `rules/decisions.yaml` with 2 rules, `policies/review.rego` with 1 rule, `rules/team-design.yaml` with 3 rules and the bundle layer of `design` as its layer, and the gate policy

#### Scenario: Same policies for two scopes
- **WHEN** a client invokes `read_rule_plan` one time with the scope of the policy root and one time with the scope of the bundle `design`
- **THEN** the two replies have equal lists of policies

#### Scenario: Bundle layer without a pack
- **WHEN** the bundle layer of `design` sets the severity of `link-broken` to `error` and names no pack
- **THEN** the reply has the settings of the bundle layer of `design` as a policy with the number of changes 1 and no rule

### Requirement: Summary of a policy file
The server SHALL give for each rule pack and each standalone Rego policy the result of its check, the result of its tests and the digest of its text. The check and the tests SHALL be the check of `kb rules check` and the tests of `kb rules test`. The digest SHALL be the fingerprint that `read_document_text` gives for that file. The server SHALL give no check, no tests and no digest for a built-in policy.

#### Scenario: Pack with passing tests
- **WHEN** `rules/decisions.yaml` is valid and has six test cases that pass
- **THEN** the reply gives the pack a passed check, six passed tests, no failed test, and the fingerprint that `read_document_text` gives for `rules/decisions.yaml`

#### Scenario: Rego policy with a test file
- **WHEN** `policies/review_test.rego` defines three passing `test_` rules and one `todo_test_` rule
- **THEN** the reply gives `policies/review.rego` three passed tests and one skipped test

#### Scenario: Pack without tests
- **WHEN** `rules/team-design.yaml` is valid and has no test case
- **THEN** the reply gives the pack a passed check and the result that the pack has no tests

#### Scenario: Built-in profile
- **WHEN** a client invokes `read_rule_plan` for a workspace whose configuration uses the `openspec` profile
- **THEN** the policy `openspec` has no check, no tests and no digest

### Requirement: Score note of a policy
The server SHALL give for each policy whether its rules can change a score. A rule pack, a standalone Rego policy, a profile and a built-in rule set of the policy root SHALL be able to change a score, and a rule pack or a standalone Rego policy of a bundle layer SHALL NOT.

#### Scenario: Weight in a pack of a bundle
- **WHEN** a rule of `rules/team-design.yaml` in the bundle layer of `design` has `weight: 2`
- **THEN** the reply says that the rules of `rules/team-design.yaml` cannot change a score, and gives that rule the default weight 2 and the effective weight 0

### Requirement: Rules in a rule plan reply
The server SHALL give for each rule of the plan its name, its description, its policy, the layer that defines it, its default and effective severity, its default and effective weight with the layer that set the weight, its state, whether it is overridable, whether it counts the facts of lower layers, and the text of its selector and of its check. The rules SHALL be in the merge order.

#### Scenario: Weight that the configuration changed
- **WHEN** `rules/decisions.yaml` gives `requirement-scenario-limit` the severity info and the weight 0.25, and the configuration sets the weight 0.5
- **THEN** the reply gives the rule the default weight 0.25, the effective weight 0.5, the policy root as the layer that set the weight, and the text of its selector and of its `parts` check

#### Scenario: Rule in profile code
- **WHEN** the reply has `openspec-requirement-no-scenario` of the `openspec` profile
- **THEN** the rule has no selector text, and the text of its check says that the check is in the code of the profile

#### Scenario: Rule that is turned off
- **WHEN** the configuration has `kb.disable` with `frontmatter-unknown-key`
- **THEN** the reply gives the rule the state turned off, with the policy root as the layer that turned it off

### Requirement: Layer steps in a rule plan reply
The server SHALL give for each rule one step for the policy root and one step for each bundle layer of the scope, in layer order. Each step SHALL name each change that the layer asked for the rule, and whether the merge applied it or refused it, with the reason of a refusal. WHEN the scope is the policy root, the server SHALL give one step for each bundle layer of the workspace tree.

#### Scenario: Refused replacement
- **WHEN** the configuration does not mark `openspec-requirement-no-shall` as overridable, and `rules/team-design.yaml` in the bundle layer of `design` defines `design-requirement-wording` with `replaces: openspec-requirement-no-shall`
- **THEN** in the reply for the bundle `design`, both rules are active, the step of the bundle layer of `design` of each rule names the refused replacement, and the reason is that the rule is not overridable

#### Scenario: Layer with no change
- **WHEN** the bundle layer of `design` asks no change for `requirement-scenario-limit`
- **THEN** the step of the bundle layer of `design` of that rule names no change

#### Scenario: Bundle layers in the plan of the policy root
- **WHEN** the workspace tree has the bundles `design` and `ops`, each with a bundle layer, and a client invokes `read_rule_plan` with the scope of the policy root
- **THEN** each rule has a step for the policy root, a step for the bundle layer of `design` and a step for the bundle layer of `ops`

### Requirement: Findings now of a rule
The server SHALL give for each rule the number of its findings in the scope now and at most 50 of them, ordered by path, line and message, each with its subject, its line, its severity, its message and its points. The findings of the policy root SHALL be those of each bundle of the workspace tree and of each document in no bundle, and the findings of a bundle SHALL be those of that bundle.

#### Scenario: Findings of a weighted rule
- **WHEN** `requirement-scenario-limit` has the weight 0.5 and reports four requirements in `openspec/specs/okf/rule-packs/spec.md`
- **THEN** the reply gives the rule the number 4 and four findings, each with that path, the line of its requirement and 0.5 points

#### Scenario: More findings than the limit
- **WHEN** `openspec-requirement-not-ears` reports 120 findings in the workspace
- **THEN** the reply gives the rule the number 120 and the first 50 findings in the order of path, line and message

#### Scenario: Rule without a weight
- **WHEN** `link-broken` has no weight and reports one finding
- **THEN** the finding has 0 points and the severity error

#### Scenario: Finding without a document
- **WHEN** the rule `review-open-question` of `policies/review.rego` reaches its step limit
- **THEN** the finding of that rule names `policies/review.rego` as its subject, has no line and has 0 points

### Requirement: Bounded reads for a rule plan
The server SHALL read each file of `read_rule_plan` with the bounded reads that it uses for the rule plan of a score, and SHALL read the test file beside a standalone Rego policy with the same read as that policy. IF a file is outside the workspace, is not a regular file or is larger than the limit of its read, THEN the server SHALL read no content of that file, and the reply SHALL have a problem that names the file.

#### Scenario: Test file that is a link out of the workspace
- **WHEN** `policies/review_test.rego` is a symbolic link to a file outside the workspace
- **THEN** the server reads no content of that file, the reply gives `policies/review.rego` no test result, and the reply has a problem that names `policies/review_test.rego`

### Requirement: Rule plan with settings that are not valid
IF the configuration or a bundle layer cannot be read or has a setting that is not valid, THEN the reply of `read_rule_plan` SHALL have a problem that names the file and the key, and SHALL have the rules of the plan that the server uses for scores in the same state.

#### Scenario: Severity that is not valid
- **WHEN** the configuration has `kb.severity` with `link-broken = "loud"`
- **THEN** the reply has a problem that names `mission-control.toml` and `link-broken`, and `link-broken` has its default severity

#### Scenario: Configuration that does not parse
- **WHEN** `mission-control.toml` has a TOML syntax error
- **THEN** the reply has a problem that names `mission-control.toml`, and the configuration policy shows the problem

### Requirement: Rule plan with a policy file that is not valid
IF a rule pack or a standalone Rego policy does not pass its check, THEN the reply of `read_rule_plan` SHALL give that policy the failed check with its line and its message, no rule and no test result, and SHALL give each other rule of the plan.

#### Scenario: Rule name that is not valid
- **WHEN** a rule of `rules/decisions.yaml` has the name `Decision_Owner`
- **THEN** the reply gives `rules/decisions.yaml` a failed check with the line of that name and 0 rules, the rule `rule-pack-invalid` has a finding that names the pack, and the rule of `policies/review.rego` is in the reply

### Requirement: Rules view of the Knowledge perspective
WHILE a project is open, the UI SHALL offer the view `Rules` in the Knowledge perspective after `Data Dictionary` and `Knowledge Base`. WHEN a user selects `Rules` for a live workspace, the UI SHALL show the policy list, the rule list and the rule detail. WHILE no live workspace is open, the view SHALL state that it needs a live workspace.

#### Scenario: Open the Rules view
- **WHEN** a user opens a live workspace, selects `Knowledge` and selects `Rules`
- **THEN** the UI reads the rule plan of the policy root and shows the three panes, with `All rules` selected

#### Scenario: Sample workspace
- **WHEN** no live workspace is open and a user selects `Rules`
- **THEN** the view states that it needs a live workspace and calls no command

### Requirement: Policy list of the Rules view
The UI SHALL show in the policy list the entry `All rules` first, then the group `Policy root`, then one group for each bundle layer, and then the group `Gates`. Each entry SHALL show its name, its kind and its number of rules, and the configuration and the settings of a bundle layer SHALL show their number of changes.

#### Scenario: Policy list of the example
- **WHEN** the reply has the policies of the example
- **THEN** the policy list shows `All rules`, the group `Policy root` with `mission-control.toml`, `openspec`, `advisory`, `merge`, `rules/decisions.yaml` with 2 rules and `policies/review.rego` with 1 rule, the group of the bundle `design` with `rules/team-design.yaml` with 3 rules, and the group `Gates`

### Requirement: Rule list and policy header
WHEN a user selects a policy, the UI SHALL show a header with its kind, its layer, the result of its check and of its tests, its digest and a note on whether its rules can change a score, and SHALL show the rules of that policy in the merge order.

#### Scenario: Pack of the policy root
- **WHEN** a user selects `rules/decisions.yaml`
- **THEN** the header shows the kind rule pack, the policy root, a passed check, `6 of 6 tests pass`, the digest and the note that its rules can change a score, and the list shows `decision-needs-owner` and `requirement-scenario-limit`

#### Scenario: Pack of a bundle layer
- **WHEN** a user selects `rules/team-design.yaml`
- **THEN** the header shows the bundle layer of `design` and the note that its rules cannot change a score

#### Scenario: Short digest
- **WHEN** a user selects `rules/decisions.yaml`, whose digest is `fnv1a64:9f2c41e07b3d5a18`
- **THEN** the header shows `9f2c41e`, and the full digest is the accessible name and the title of that text

### Requirement: Filters of the rule list
The UI SHALL show the filter chips `All`, `Scoring`, `Changed` and `Not active`, each with the number of rules of the selected entry that it shows. The chip `Scoring` SHALL show each rule with a weight above zero, the chip `Changed` each rule that a layer asked to change, and the chip `Not active` each rule that is turned off or replaced. WHEN a filter hides the selected rule, the UI SHALL select the first rule that the filter shows.

#### Scenario: Counts of the chips
- **WHEN** a user selects `rules/decisions.yaml`, and the configuration marks `decision-needs-owner` as overridable and changes the weight of `requirement-scenario-limit`
- **THEN** the chips show `All 2`, `Scoring 2`, `Changed 2` and `Not active 0`

#### Scenario: Filter that hides the selected rule
- **WHEN** `link-broken` is selected and a user selects `Not active`
- **THEN** the rule list shows `frontmatter-unknown-key` and the detail shows `frontmatter-unknown-key`

### Requirement: All rules and the scope
WHEN a user selects `All rules`, the UI SHALL show each rule of the plan of the current scope, grouped by policy in the merge order, and SHALL offer the scopes of the workspace: the policy root and each bundle of the workspace tree. WHEN a user selects an entry of a bundle group, the UI SHALL use the plan of that bundle; for each other entry, the plan of the policy root.

#### Scenario: Scope from a pack of a bundle
- **WHEN** a user selects `rules/team-design.yaml`, and then selects `All rules`
- **THEN** the UI reads the plan of the bundle `design`, and `All rules` shows the rules of that plan with `decision-needs-owner` in the state replaced

#### Scenario: Choice of the scope
- **WHEN** `All rules` shows the plan of the bundle `design`, and a user selects the scope of the policy root
- **THEN** `All rules` shows the rules of the plan of the policy root, and `decision-needs-owner` is active

### Requirement: Rule detail
The UI SHALL show for the selected rule its name, the pills of its effective severity, of its weight or `no weight`, of its state when it is not active, `overridable` when the configuration marks it, and `replacement refused` when the merge refused its replacement, and the tabs `Rule`, `Layers` and `Findings` with the number of its findings.

#### Scenario: Weighted rule of the configuration
- **WHEN** a user selects `requirement-scenario-limit`
- **THEN** the detail shows the pills `info` and `0.5 points`, and the tab `Findings 4`

#### Scenario: Refused replacement
- **WHEN** a user selects `design-requirement-wording` in the plan of the bundle `design`
- **THEN** the detail shows the pills `warning`, `no weight` and `replacement refused`

### Requirement: Rule tab of the rule detail
The `Rule` tab SHALL show the description of the rule, a note for a rule that is not active or whose replacement the merge refused, and then the selector, the check, the policy and its layer, the facts that the rule counts, the severity with its default, and the weight with its default.

#### Scenario: Rule that is turned off
- **WHEN** a user selects `frontmatter-unknown-key`, which the configuration turns off
- **THEN** the `Rule` tab shows a note that the configuration turns the rule off and that the rule does not run

#### Scenario: Raised severity
- **WHEN** a user selects `link-broken`, which the configuration raises to `error`
- **THEN** the `Rule` tab shows the severity error with the default warning, and the weight `none`

#### Scenario: Rule whose replacement the merge refused
- **WHEN** a user selects `openspec-requirement-no-shall` in the plan of the bundle `design`
- **THEN** the `Rule` tab shows a note that `design-requirement-wording` asked to replace the rule, that the rule is not overridable, and that the two rules run

### Requirement: Layers tab of the rule detail
The `Layers` tab SHALL show what each layer did to the rule, in layer order: the policy that defines the rule with its default severity and weight, then the step of the policy root, then the step of each bundle layer of the reply, each with each change and whether the merge applied or refused it.

#### Scenario: Weight of the configuration
- **WHEN** a user selects `requirement-scenario-limit` in the plan of the policy root, and the workspace has the bundle layer of `design`
- **THEN** the `Layers` tab shows `rules/decisions.yaml` with info and the weight 0.25, the policy root with the weight 0.5, and the bundle layer of `design` with no change

### Requirement: Findings tab of the rule detail
The `Findings` tab SHALL show each finding of the reply for the rule with its document path and its points, or its severity for a rule without a weight. WHEN the rule has more findings than the reply gives, the tab SHALL show the number of findings that it does not show.

#### Scenario: Findings with points
- **WHEN** a user selects `requirement-scenario-limit` and opens `Findings 4`
- **THEN** the tab shows four findings, each with its path and `-0.5`

#### Scenario: Findings over the limit
- **WHEN** a user selects `openspec-requirement-not-ears` with 120 findings
- **THEN** the tab shows 50 findings and the text `and 70 more`

### Requirement: Configuration entry of the policy list
WHEN a user selects the configuration in the policy list, the UI SHALL show a header with the files of the configuration, the number of changes and each problem of the settings, and SHALL show each rule that the policy root asked to change.

#### Scenario: Changes of the configuration
- **WHEN** the configuration raises `link-broken`, turns off `frontmatter-unknown-key`, marks `decision-needs-owner` as overridable and changes the weight of `requirement-scenario-limit`, and a user selects `mission-control.toml`
- **THEN** the header shows 4 changes, and the list shows these four rules

### Requirement: Gate policy entry of the policy list
WHEN a user selects the gate policy, the UI SHALL show each gate of the policy in the rule list, and SHALL show for the selected gate its description, whether `allow` needs it, and each live intent item that fails it now.

#### Scenario: Gate that an item fails
- **WHEN** the live change `add-status` has one error finding, and a user selects the gate policy and the gate `Error Findings`
- **THEN** the detail shows the description of the gate, that `allow` needs it, and `add-status` as an item that fails it

### Requirement: Reads of the Rules view
The UI SHALL read the rule plan of a scope when the view opens, when the scope changes and when the user selects `Refresh`, and SHALL keep the last reply of each scope of the open workspace. WHEN the reply has a problem, the UI SHALL show a notice that names it. IF the server refuses the read or the UI cannot decode the reply, THEN the view SHALL show the message of the server or a notice to load the page again.

#### Scenario: Problem in the reply
- **WHEN** the reply has a problem that names `mission-control.toml`
- **THEN** the view shows the panes and a notice that names `mission-control.toml`

#### Scenario: Reply that the UI cannot decode
- **WHEN** the UI cannot decode the reply of `read_rule_plan`
- **THEN** the view shows a notice that names `read_rule_plan` and says to load the page again

#### Scenario: Scope that was read before
- **WHEN** a user selects `rules/team-design.yaml`, then `rules/decisions.yaml`, then `rules/team-design.yaml` again
- **THEN** the UI reads the plan of the bundle `design` one time and the plan of the policy root one time

### Requirement: Kept tab of the rule detail
WHEN a user selects a different rule, the UI SHALL keep the selected tab of the rule detail.

#### Scenario: Layers tab for the next rule
- **WHEN** the `Layers` tab is selected and a user selects the next rule
- **THEN** the detail shows the `Layers` tab of that rule

### Requirement: Keyboard use of the Rules view
The UI SHALL give the policy list and the rule list one tab stop each, SHALL move the selection with ArrowUp, ArrowDown, Home and End in each list, and SHALL show the detail of the selected rule. The tabs of the rule detail SHALL be a tab list with one tab stop, and ArrowLeft, ArrowRight, Home and End SHALL select a tab.

#### Scenario: Next rule with the keyboard
- **WHEN** focus is on `decision-needs-owner` in the rule list and a user presses ArrowDown
- **THEN** `requirement-scenario-limit` is selected and has focus, and the detail shows it

#### Scenario: Next tab with the keyboard
- **WHEN** focus is on the tab `Rule` and a user presses ArrowRight
- **THEN** the tab `Layers` is selected and has focus

#### Scenario: Enter on a rule
- **WHEN** focus is on a rule in the rule list and a user presses Enter
- **THEN** focus moves to the name of the rule in the rule detail

### Requirement: Focus when a list changes
WHEN a new reply or a filter removes the rule or the policy that has focus, the UI SHALL move focus to the list that held it, on the entry that the UI selects.

#### Scenario: Reply without the focused rule
- **WHEN** focus is on `design-diagram-needs-caption`, a user selects `Refresh`, and the new reply does not have that rule
- **THEN** the first rule of the list is selected and has focus

### Requirement: Rules view in a narrow main area
WHILE the main area is at most 48rem wide, the UI SHALL show the policy list as a picker with one group of options for each group of the list, and SHALL show the rule list above the rule detail in one column.

#### Scenario: Narrow window
- **WHEN** a user opens `Rules` in a main area of 40rem
- **THEN** the policy list is a picker with the groups `Policy root`, `design` and `Gates`, and the rule detail is below the rule list

#### Scenario: Policy from the picker
- **WHEN** a user selects `rules/team-design.yaml` in the picker
- **THEN** the rule list shows the rules of `rules/team-design.yaml` from the plan of the bundle `design`
