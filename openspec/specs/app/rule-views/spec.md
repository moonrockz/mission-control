# app/rule-views Specification

## Purpose

Let a user see the policies and the rules of a workspace in the `Rules` view of the Knowledge perspective: where each rule comes from, what each layer did to it, how it can change a score, and which findings it gives now. The view reads the rule plan that the server uses for validation and for scores, so it shows the rules that run.

## Requirements

### Requirement: Rule plan command
WHEN a client invokes `read_rule_plan` with a workspace and a scope, which is the policy root or one bundle of the workspace tree named by its source ID, the server SHALL reply with each rule of the rule plan of that scope, each bundle of the workspace tree, each policy of the workspace and the gate policy. The server SHALL make the plan with the merge that it uses for scores, and SHALL write no file for this command.

#### Scenario: Plan of the policy root
- **WHEN** the configuration sets the severity of `link-broken` to `error`, and a client invokes `read_rule_plan` with the scope of the policy root
- **THEN** the reply has `link-broken` with the effective severity error, the default severity warning and the policy root as the layer that set the severity, and no file of the workspace changes

#### Scenario: Plan of a bundle
- **WHEN** the configuration marks `decision-needs-owner` as overridable, a pack of the bundle layer of `design` defines `design-decision-needs-owner` with `replaces: decision-needs-owner`, and a client invokes `read_rule_plan` with the source ID of the bundle `design`
- **THEN** the reply has `design-decision-needs-owner` as an active rule, and `decision-needs-owner` as a rule that `design-decision-needs-owner` replaces in the bundle layer of `design`

#### Scenario: Same rules as the score
- **WHEN** the configuration gives `requirement-scenario-limit` the weight 0.5, and a client invokes `read_rule_plan` and `read_scorecard` for the same workspace
- **THEN** the rule has the weight 0.5 in the reply of `read_rule_plan` and in the rubric of the reply of `read_scorecard`

### Requirement: Scope of the rule plan command
IF the scope of `read_rule_plan` names a source ID that is not the source ID of a bundle of the workspace tree, THEN the server SHALL refuse the command with a message that names that source ID.

#### Scenario: Bundle of a mount at the same location
- **WHEN** the workspace tree and a mount each have a bundle at the location `design`, and a client invokes `read_rule_plan` one time with the source ID of each
- **THEN** the server replies with the plan of the bundle of the workspace tree, and refuses the source ID of the bundle of the mount with a message that names it

#### Scenario: Bundle that does not exist
- **WHEN** a client invokes `read_rule_plan` with the source ID `urn:mc:src:no-such-bundle-00000000`
- **THEN** the server refuses the command with a message that names `urn:mc:src:no-such-bundle-00000000`

### Requirement: Bundles of a rule plan reply
The server SHALL give in each reply of `read_rule_plan` each bundle of the workspace tree with its source ID, its location and whether it has a bundle layer, also for a bundle with no settings, no pack and no policy. The server SHALL order the list by the location key of each bundle, in code point order. The list SHALL be the same for each scope.

#### Scenario: Bundle without settings
- **WHEN** the workspace tree has the bundle `design` with a bundle layer and the bundle `notes` with no settings
- **THEN** the reply lists `design` with a bundle layer and `notes` without one, and the policies of the reply have no entry for `notes`

#### Scenario: Order of the bundles
- **WHEN** the workspace tree has the bundles `ops`, `design` and `design/api`
- **THEN** the reply lists `design`, `design/api` and `ops`, in that order

### Requirement: Plans of a policy
The server SHALL give for each policy whether the plan of the policy root has it, and the source ID of each bundle whose plan has it, in the order of the bundles of the reply.

#### Scenario: Built-in rule set of one OKF version
- **WHEN** the plan of the policy root does not have `okf-v0.2`, and the plans of the bundles `old` and `older` have it
- **THEN** the reply says that the plan of the policy root does not have `okf-v0.2`, and gives the source IDs of `old` and `older`, in that order

### Requirement: Policies of a workspace
The server SHALL give in each reply of `read_rule_plan` each policy of the workspace with a key, its name, its kind, its layer and the number of rules that it declares: the configuration, each source of the policy root, each built-in rule set of a plan, the rules of the merge itself, the gate policy, and the settings and each source of each bundle layer with its actual kind. The key SHALL be the same for one policy in each reply of the workspace. The list SHALL be the same for each scope.

#### Scenario: Policies of the example
- **WHEN** the configuration uses the `openspec` profile, `rules/decisions.yaml` with two rules and `policies/review.rego` with one rule, and the bundle layer of `design` uses `rules/team-design.yaml` with three rules
- **THEN** the reply lists the configuration, the profile `openspec`, the built-in rule set `openspec-quality`, the profile `dictionary`, the built-in rule sets `okf-v0.3` and `advisory` and the rules of the merge with the policy root as their layer, `rules/decisions.yaml` with 2 rules, `policies/review.rego` with 1 rule, `rules/team-design.yaml` with 3 rules and the bundle layer of `design` as its layer, and the gate policy

#### Scenario: Same policies for two scopes
- **WHEN** a client invokes `read_rule_plan` one time with the scope of the policy root and one time with the scope of the bundle `design`
- **THEN** the two replies have equal lists of policies with equal keys

#### Scenario: Bundle layer without a pack
- **WHEN** the bundle layer of `design` sets the severity of `link-broken` to `error` and names no pack
- **THEN** the reply has the settings of the bundle layer of `design` as a policy with the number of changes 1 and no rule

#### Scenario: Profile of a bundle that the policy root also uses
- **WHEN** the configuration uses the `openspec` profile and the bundle layer of `design` has `x-mission-control.use` with `openspec`
- **THEN** the reply lists the profile `openspec` of the bundle layer of `design` with the number of rules that it declares, the reply of the bundle `design` has no rule of that profile of the bundle layer, and the profile `openspec` of the policy root keeps its rules

#### Scenario: Root pack that a built-in rule wins in one plan
- **WHEN** a pack of the policy root defines only `concept-no-frontmatter`, the bundle `new` uses OKF v0.3, and the bundle `old` uses OKF v0.2, which also defines `concept-no-frontmatter`
- **THEN** each reply lists the pack with 1 declared rule, the reply of `new` has the rule of the pack, and the reply of `old` has the rule of `okf-v0.2` and a duplicate definition problem that names the pack

#### Scenario: Built-in rule sets of two OKF versions
- **WHEN** the bundle `old` uses OKF v0.2 and the bundle `new` uses OKF v0.3
- **THEN** the reply lists the built-in rule sets `okf-v0.2` and `okf-v0.3` as two policies

### Requirement: Summary of a policy file
The server SHALL give each readable rule pack or standalone Rego policy its check result (`kb rules check`), test result, and `read_document_text` digest, and SHALL give an unreadable or refused file the state unreadable with its path and reason, with no check, tests or digest. The server SHALL give no check, tests or digest for a built-in policy.

#### Scenario: Pack with passing tests
- **WHEN** `rules/decisions.yaml` is valid and has six test cases that pass with their fixtures
- **THEN** the reply gives the pack a passed check, six passed tests, no failed test, and the fingerprint that `read_document_text` gives for `rules/decisions.yaml`

#### Scenario: Pack without tests
- **WHEN** `rules/team-design.yaml` is valid and has no test case
- **THEN** the reply gives the pack a passed check and the result that the pack has no tests

#### Scenario: Built-in profile
- **WHEN** a client invokes `read_rule_plan` for a workspace whose configuration uses the `openspec` profile
- **THEN** the policy `openspec` has no check, no tests and no digest

### Requirement: Policy file that is too large
IF a rule pack or a standalone Rego policy is larger than 262144 bytes in the size that the file system gives, THEN the server SHALL read none of its text and SHALL give it the state too large with its path, its size and the limit, with no check, no tests, no digest and no line.

#### Scenario: Pack that is too large
- **WHEN** `rules/huge.yaml` of the policy root has 262145 bytes
- **THEN** the server reads 0 bytes of its text, the reply gives the pack the state too large with the path, the size 262145 and the limit 262144, and no digest, and the reply of the policy root has the finding of `rule-pack-invalid` that names the limit

### Requirement: Tests of a rule pack
The server SHALL run the tests of a rule pack with the fixture folder of each test, relative to the pack, read with the bounded reads of the policy files of a rule plan inside the bundle or the workspace that owns the pack. IF a fixture is absent, cannot be read, is outside that bundle or workspace, or breaks a bounded read, THEN the server SHALL give that test an error result and a problem that names the fixture.

#### Scenario: Passing fixture
- **WHEN** a test of `rules/decisions.yaml` names the fixture `tests/owner` with an index and `a.md`, and the findings agree with the test
- **THEN** the reply counts that test as passed

#### Scenario: Missing fixture
- **WHEN** a test of `rules/decisions.yaml` names the fixture `tests/owner`, and that folder does not exist
- **THEN** the reply counts that test as an error, and has a problem that names `tests/owner`

#### Scenario: Fixture that cannot be read
- **WHEN** the file `tests/owner/a.md` of a fixture cannot be read
- **THEN** the reply counts that test as an error, and has a problem that names `tests/owner/a.md`

#### Scenario: Fixture outside the workspace
- **WHEN** the fixture `tests/owner` is a symbolic link to a folder outside the workspace
- **THEN** the server reads no content of that folder, counts that test as an error, and has a problem that names `tests/owner`

### Requirement: Tests of a standalone Rego policy
The server SHALL find the tests of a standalone Rego policy in its own text and in the test file `<stem>_test.rego` beside it, when that file is present. IF the test file breaks a bounded read, THEN the server SHALL run no test of the policy and SHALL give a problem that names it. IF the policy and its test file do not compile together, THEN the server SHALL give a suite error with its message and no test case.

#### Scenario: Test file beside the policy
- **WHEN** `policies/review_test.rego` defines three passing `test_` rules and one `todo_test_` rule
- **THEN** the reply gives `policies/review.rego` three passed tests and one skipped test

#### Scenario: Test in the policy and no test file
- **WHEN** `policies/review.rego` defines the passing rule `test_main`, and no test file is beside it
- **THEN** the reply gives `policies/review.rego` one passed test

#### Scenario: Test file that does not compile
- **WHEN** `policies/review_test.rego` has a Rego syntax error
- **THEN** the reply gives `policies/review.rego` a passed check, a suite error with the message of the compiler and no test case

### Requirement: Score note of a policy
The server SHALL give for each policy whether its own rules can have a weight, and for a source of a bundle layer each scoring rule that one of its rules replaces in an applied step. A rule that a bundle layer defines SHALL have the weight zero. The server SHALL NOT say that a source of a bundle layer cannot change a score. WHERE a bundle layer names a profile of the product, the server SHALL say that the profile is product code that can change a score.

#### Scenario: Pack of the policy root with no weighted rule
- **WHEN** `rules/zero.yaml` of the policy root has one rule with the weight zero
- **THEN** the reply says that the rules of `rules/zero.yaml` can have a weight, and gives that rule the effective weight 0

#### Scenario: Profile of the product of a bundle
- **WHEN** the bundle layer of `design` has `x-mission-control.use` with the profile `openspec`
- **THEN** the reply says that the profile `openspec` of the bundle layer of `design` is product code that can change a score

#### Scenario: Weight in a pack of a bundle
- **WHEN** a rule of `rules/team-design.yaml` in the bundle layer of `design` has `weight: 2`
- **THEN** the reply says that the rules of `rules/team-design.yaml` have no weight, and gives that rule the default weight 2 and the effective weight 0

#### Scenario: Replacement of a scoring rule
- **WHEN** the configuration marks `decision-needs-owner`, with the weight 5, as overridable, and `design-decision-needs-owner` of `rules/team-design.yaml` replaces it
- **THEN** the reply gives `rules/team-design.yaml` the replaced scoring rule `decision-needs-owner` with the weight 5

#### Scenario: Score that the replacement changes
- **WHEN** `rules/decisions.yaml` gives `decision-needs-owner` the weight 5, the configuration marks it as overridable, `rules/team-design.yaml` of the bundle layer of `design` defines `design-decision-needs-owner` with `replaces: decision-needs-owner`, and a document of `design` has one finding of `decision-needs-owner` in the plan of the policy root
- **THEN** the score of that document in the bundle `design` does not lose the 5 points of that finding, and the reply names `decision-needs-owner` as a scoring rule that `rules/team-design.yaml` replaces

### Requirement: Rules in a rule plan reply
The server SHALL give for each rule of the plan its name, its description, the key of its policy, the layer that defines it, its default and effective severity, its default and effective weight with the layer that set the weight, its state, whether it is overridable, the facts that it counts, and the text of its selector and of its check. The rules SHALL be in the merge order.

#### Scenario: Weight that the configuration changed
- **WHEN** `rules/decisions.yaml` gives `requirement-scenario-limit` the severity info and the weight 0.25, and the configuration sets the weight 0.5
- **THEN** the reply gives the rule the default weight 0.25, the effective weight 0.5, the policy root as the layer that set the weight, and the text of its selector and of its `parts` check

#### Scenario: Rule in profile code
- **WHEN** the reply has `openspec-requirement-no-scenario` of the `openspec` profile
- **THEN** the rule has no selector text, and the text of its check says that the check is in the code of the profile

#### Scenario: Rule that is turned off
- **WHEN** the configuration has `kb.disable` with `frontmatter-unknown-key`
- **THEN** the reply gives the rule the state turned off, with the policy root as the layer that turned it off

### Requirement: Counted facts of a rule
The server SHALL give for each rule one of these kinds of counted facts: the facts that its layer trusts, with that layer; each fact, for a rule with the permit for the facts of lower layers; the `classifier-problem` facts of each origin that is not the resource, for `rego-classifier-failed`; or the decisions of the merge, for each other rule of the merge itself.

#### Scenario: Rule of the policy root
- **WHEN** the reply has `requirement-scenario-limit` of `rules/decisions.yaml` without the permit
- **THEN** the rule counts the facts that the policy root trusts

#### Scenario: Failed classifier of a bundle
- **WHEN** the reply has `rego-classifier-failed`
- **THEN** the rule counts the `classifier-problem` facts of each origin that is not the resource, also the facts of a bundle layer without a permit

#### Scenario: Rule of the merge
- **WHEN** the reply has `rule-override-refused`
- **THEN** the rule counts the decisions of the merge, and no fact of a document

### Requirement: Layer steps in a rule plan reply
The server SHALL give for each rule one step for the policy root, and, when the scope is a bundle, one step for the bundle layer of that bundle. Each step SHALL name each change that the layer asked for the rule, the source of the request, and the result of the merge. The server SHALL give no step of a bundle layer for the scope of the policy root.

#### Scenario: Refused replacement
- **WHEN** the configuration does not mark `openspec-requirement-no-shall` as overridable, and `rules/team-design.yaml` in the bundle layer of `design` defines `design-requirement-wording` with `replaces: openspec-requirement-no-shall`
- **THEN** in the reply for the bundle `design`, both rules are active, the step of the bundle layer of `design` of each rule names the refused replacement and `rules/team-design.yaml` as its source, and the reason is that the rule is not overridable

#### Scenario: Layer with no change
- **WHEN** the bundle layer of `design` asks no change for `requirement-scenario-limit`
- **THEN** in the reply for the bundle `design`, the step of the bundle layer of `design` of that rule names no change

#### Scenario: Different decisions of two bundles
- **WHEN** `kb.severity` of `mission-control.toml` sets `link-broken` to `warn` and the configuration marks it as overridable, the bundle layer of `design` sets it to `error`, the bundle layer of `ops` asks no change, and a client invokes `read_rule_plan` with the scope of the policy root
- **THEN** `link-broken` has the effective severity warning and only the step of the policy root, which has the severity warning from `kb.severity` of `mission-control.toml`, applied

#### Scenario: Rule that names itself
- **WHEN** `rules/team-design.yaml` defines `self-check` with `replaces: self-check`
- **THEN** in the reply for the bundle `design`, `self-check` is active, and its step of the bundle layer of `design` has one replacement of `self-check`, not applied because the rule names itself

#### Scenario: Two sources of one permit
- **WHEN** `rules/decisions.yaml` gives `decision-needs-owner` the key `trust-lower-facts: true`, and the configuration names the same rule in `kb.trust_lower_facts`
- **THEN** the step of the policy root has two changes that permit the facts of lower layers, one with `rules/decisions.yaml` as its source and one with the key of the configuration as its source

### Requirement: Merge problems in a rule plan reply
WHEN the merge refuses a rule definition with a name that is already defined, or a layer asks a change for a name that no rule has, the server SHALL give a problem in the reply that names the rule, the source and the kind of the problem.

#### Scenario: Change for a rule that does not exist
- **WHEN** the bundle layer of `design` sets the severity of `no-such-rule`
- **THEN** the reply has a problem that names `no-such-rule`, the settings of the bundle layer of `design` and an unknown rule

#### Scenario: Duplicate rule definition
- **WHEN** `rules/team-design.yaml` defines `decision-needs-owner`, which `rules/decisions.yaml` also defines
- **THEN** the reply has a problem that names `decision-needs-owner`, `rules/team-design.yaml` and a duplicate definition, and has one rule `decision-needs-owner` of `rules/decisions.yaml`

### Requirement: Findings now of a rule
The server SHALL give for each rule the number of its findings in the scope now and the first 50 of them, ordered by path, line and message, each with its subject, its optional line, its scope of evaluation, its severity, its message and its points. The server SHALL group findings by the policy that defines the rule and the name of the rule. The findings of the policy root SHALL be those of each bundle of the workspace tree and of each document in no bundle.

#### Scenario: Findings of a weighted rule
- **WHEN** `requirement-scenario-limit` has the weight 0.5 and reports four requirements in `openspec/specs/okf/rule-packs/spec.md`
- **THEN** the reply gives the rule the number 4 and four findings, each with a document subject with that path, the line of its requirement and 0.5 points

#### Scenario: More findings than the limit
- **WHEN** `openspec-requirement-not-ears` reports 120 findings in the workspace
- **THEN** the reply gives the rule the number 120 and the first 50 findings in the order of path, line and message

#### Scenario: Rule without a weight
- **WHEN** `link-broken` has no weight and reports one finding
- **THEN** the finding has 0 points and the severity error

#### Scenario: Finding without a document
- **WHEN** the rule `review-open-question` of `policies/review.rego` reaches its step limit
- **THEN** the finding of that rule has a policy file subject with `policies/review.rego`, no line and 0 points

#### Scenario: Pack error on a line
- **WHEN** `rules/team-design.yaml` has a parse error on line 3
- **THEN** the finding of `rule-pack-invalid` has a policy file subject with `rules/team-design.yaml` and the line 3

#### Scenario: Finding of a bundle in the policy root
- **WHEN** the bundle layer of `design` raises the weight of `requirement-scenario-limit` to 2, and the rule reports one requirement in the bundle `design`
- **THEN** in the reply of the policy root, that finding has the bundle `design` as its scope of evaluation and 2 points

#### Scenario: Points of a finding of an extension check
- **WHEN** `release-note-fix-has-ticket` has the weight 8, and its extension check reports one finding with 2 points and one finding with no points
- **THEN** the reply gives the first finding 2 points and the second finding 8 points, which are the points of these findings in the scorecard of the document

### Requirement: Findings of a rule outside the plan of the policy root
WHILE the scope is the policy root, the server SHALL NOT give a finding of a rule that the plan of the policy root does not have. WHEN the scope is a bundle whose plan has that rule, the server SHALL give its findings in that bundle.

#### Scenario: Rule of one OKF version
- **WHEN** the plan of the policy root does not have `concept-no-frontmatter`, the bundle `old` uses OKF v0.2, and that rule reports one document of `old`
- **THEN** the reply of the policy root has no row of `okf-v0.2` for that rule, and the reply of the bundle `old` gives the rule one finding

#### Scenario: Same rule name in two OKF versions
- **WHEN** `frontmatter-invalid` of `okf-v0.2` reports `old/index.md`, and `frontmatter-invalid` of `okf-v0.3` reports `new/index.md`
- **THEN** the reply of the bundle `old` gives `old/index.md` to the row of `frontmatter-invalid` of `okf-v0.2`, and the reply of the bundle `new` gives `new/index.md` to the row of `frontmatter-invalid` of `okf-v0.3`

### Requirement: Findings of the rules of the merge
The server SHALL give each finding of a rule of the merge itself, `rego-classifier-failed` included, 0 points, also when a layer asks a weight for that rule. The server SHALL count each such finding with the severity error for the gate `Error Findings`.

#### Scenario: Failed classifier with a weight of the configuration
- **WHEN** the configuration gives `rego-classifier-failed` the weight 5, and a classifier of the bundle `design` fails for `design/adr-1.md` of the live change `add-status`
- **THEN** the reply gives the finding of `rego-classifier-failed` for `design/adr-1.md` the severity error and 0 points, the rule the effective weight 0, and `add-status` as an item that fails `Error Findings`

### Requirement: Gates in a rule plan reply
The server SHALL give for each gate of the gate policy its name, its description, whether `allow` needs it, and the IDs of the live intent items that fail it, from an evaluation with the same inputs as the plan of the reply. IF the server cannot evaluate the gates, THEN the reply SHALL say that the failing items are not available, with the reason.

#### Scenario: Item that starts to fail
- **WHEN** the live change `add-status` passes the gate `Error Findings`, one of its documents gets an error finding, and a client invokes `read_rule_plan` again
- **THEN** the new reply gives `add-status` as an item that fails `Error Findings`

#### Scenario: Item that starts to pass
- **WHEN** the live change `add-status` fails the gate `Error Findings`, the error finding goes, and a client invokes `read_rule_plan` again
- **THEN** the new reply does not give `add-status` as an item that fails `Error Findings`

### Requirement: Bounded reads for a rule plan
The server SHALL read each committed project configuration file, rule pack, standalone Rego policy, Rego test file and fixture file with the bounded reads of the policy files of a rule plan, inside the bundle or the workspace that owns it. IF a file is outside that bundle or workspace after the symbolic links are resolved, is not a regular file or is larger than the limit of its read, THEN the server SHALL read no content of that file, and the reply SHALL have a problem that names the file.

#### Scenario: Test file that is a link out of the workspace
- **WHEN** `policies/review_test.rego` is a symbolic link to a file outside the workspace
- **THEN** the server reads no content of that file, the reply gives `policies/review.rego` the result that its tests did not run, and the reply has a problem that names `policies/review_test.rego`

### Requirement: Work limits of a rule plan read
The server SHALL apply to each `read_rule_plan` request a limit on the fixture files that it reads, a limit on the Rego steps of all tests, and a limit on the size of the reply. WHEN a limit stops work, the server SHALL keep the result of each test that ran, SHALL give the number of tests of each policy that did not run with the reason, and the reply SHALL name the omitted work. The server SHALL give fewer than the first 50 findings of a rule only when the size limit omits findings.

#### Scenario: Limit of test steps in a suite
- **WHEN** `policies/review.rego` has two tests and no other policy has a Rego test, and the limit of Rego steps of a request is larger than the steps of the first test and smaller than the steps of the two tests
- **THEN** the reply gives `policies/review.rego` one passed test and one test that did not run because of the limit, and names the tests of `policies/review.rego` as omitted work

#### Scenario: Omitted tests and many findings
- **WHEN** a limit omits the tests of `policies/review.rego`, the size limit omits no finding, and `link-broken` has 51 findings
- **THEN** the reply gives `link-broken` the number 51 and 50 findings

#### Scenario: Size limit that omits findings
- **WHEN** the size limit of the reply stops the findings of `link-broken` after 49 of its 51 findings
- **THEN** the reply gives `link-broken` the number 51 and 49 findings, and names findings as omitted work

### Requirement: Rule plan larger than the reply limit
IF the reply without findings and without test results is larger than the limit on the size of the reply, THEN the server SHALL reply with a result that gives that limit, the size of that reply and the numbers of policies and rules, and SHALL give no plan.

#### Scenario: Rule texts larger than the limit
- **WHEN** the limit on the size of the reply is 1000 bytes, and the check texts of the rules of the plan have 2000 bytes
- **THEN** the server replies with the result that the plan is too large, with the limit 1000, the size and the numbers of policies and rules

### Requirement: Rule plan with settings that are not valid
IF the configuration cannot be read, or the configuration or a bundle layer has a setting that is not valid, THEN the reply of `read_rule_plan` SHALL have a problem that names the file and the key, and SHALL have the rules of the plan that the server uses for scores in the same state.

#### Scenario: Severity that is not valid
- **WHEN** the configuration has `kb.severity` with `link-broken = "loud"`
- **THEN** the reply has a problem that names `mission-control.toml` and `link-broken`, and `link-broken` has its default severity

#### Scenario: Configuration that does not parse
- **WHEN** `mission-control.toml` has a TOML syntax error
- **THEN** the reply has a problem that names `mission-control.toml`, and the configuration policy shows the problem

### Requirement: Rule plan of a bundle layer that cannot be read
WHEN the server makes the plan of a bundle without its bundle layer under the requirement `Bundle layer that cannot be read` of `app/scorecards-and-sdlc`, the reply of `read_rule_plan` for the scope of that bundle SHALL have that same plan and the same problem, and SHALL have no group and no settings entry for that bundle layer.

#### Scenario: Bundle index larger than the limit in the view
- **WHEN** the root `index.md` of the bundle `design` is larger than 2 MiB, and a client invokes `read_rule_plan` with the scope of `design`
- **THEN** the reply has the rules of the plan of the policy root, the bundle `design` in its bundles, no policy of the bundle layer of `design`, and the problem that `read_scorecard` gives for a document of `design`, which names `design/index.md` and the limit

### Requirement: Rule plan with a policy file that is not valid
IF a rule pack or a standalone Rego policy does not pass its check, THEN each reply of `read_rule_plan` SHALL give that policy the failed check with its line and its message, no rule, no test result and a problem that names the file, and SHALL give each other rule of the plan. The reply SHALL give a finding of `rule-pack-invalid` for that policy only when the evaluation of the scope reports it.

#### Scenario: Rule name that is not valid
- **WHEN** a rule of `rules/decisions.yaml` has the name `Decision_Owner`
- **THEN** the reply of the policy root gives `rules/decisions.yaml` a failed check with the line of that name and 0 rules, the rule `rule-pack-invalid` of the rules of the merge has one finding that names the pack, and the rule of `policies/review.rego` is in the reply

#### Scenario: Replaced rule for packs that are not valid
- **WHEN** `rules/own-invalid.yaml` of the policy root defines `team-pack-invalid` with `replaces: rule-pack-invalid`, and `rules/decisions.yaml` does not pass its check
- **THEN** the reply gives `rules/decisions.yaml` the failed check and a problem that names it, and gives no finding of `rule-pack-invalid`

#### Scenario: Pack of a sibling bundle that is not valid
- **WHEN** `rules/ops.yaml` of the bundle layer of `ops` does not pass its check, and a client invokes `read_rule_plan` with the scope of the bundle `design`
- **THEN** the reply lists `rules/ops.yaml` with the failed check, and gives no finding of `rule-pack-invalid` that names `rules/ops.yaml`

### Requirement: Rules view of the Knowledge perspective
WHILE a project is open, the UI SHALL offer the view `Rules` in the Knowledge perspective after `Data Dictionary` and `Knowledge Base`. WHEN a user selects `Rules` for a live workspace, the UI SHALL show the policy list, the rule list and the rule detail. WHILE no live workspace is open, the view SHALL state that it needs a live workspace.

#### Scenario: Open the Rules view
- **WHEN** a user opens a live workspace, selects `Knowledge` and selects `Rules`
- **THEN** the UI reads the rule plan of the policy root and shows the three panes, with `All rules` selected

#### Scenario: Sample workspace
- **WHEN** no live workspace is open and a user selects `Rules`
- **THEN** the view states that it needs a live workspace and calls no command

### Requirement: Policy list of the Rules view
The UI SHALL show in the policy list the entry `All rules` first, then the group `Policy root`, then one group for each bundle with a bundle layer, and then the group `Gates`. Each entry SHALL show its name, its kind and the number of rules that it declares, or `too large`, and the configuration and the settings of a bundle layer SHALL show their number of changes.

#### Scenario: Policy list of the example
- **WHEN** the reply has the policies of the example
- **THEN** the policy list shows `All rules`, the group `Policy root` with `mission-control.toml`, `openspec`, `openspec-quality`, `dictionary`, `okf-v0.3`, `advisory`, `merge`, `rules/decisions.yaml` with 2 rules and `policies/review.rego` with 1 rule, the group of the bundle `design` with `rules/team-design.yaml` with 3 rules, and the group `Gates`

### Requirement: Rule list and policy header
WHEN a user selects a policy, the UI SHALL show a header with its kind, its layer, the result of its check and of its tests, its digest and its score note, and SHALL show the rules of that policy in the merge order. The score note of a source of a bundle layer SHALL say that its own rules have no weight, and SHALL name each scoring rule that its rules replace. The score note of a profile of the product that a bundle layer names SHALL say that the profile is product code that can change a score.

#### Scenario: Pack of the policy root
- **WHEN** a user selects `rules/decisions.yaml`
- **THEN** the header shows the kind rule pack, the policy root, a passed check, `6 of 6 tests pass`, the digest and the note that its rules can have a weight, and the list shows `decision-needs-owner` and `requirement-scenario-limit`

#### Scenario: Pack of a bundle layer
- **WHEN** a user selects `rules/team-design.yaml`
- **THEN** the header shows the bundle layer of `design`, the note that the rules of the pack have no weight, and the note that the pack replaces the scoring rule `decision-needs-owner` with the weight 5

#### Scenario: Profile of the product in a bundle
- **WHEN** a user selects the profile `openspec` of the bundle layer of `design`
- **THEN** the header says that the profile is product code and can change a score in the bundle `design`

#### Scenario: Short digest
- **WHEN** a user selects `rules/decisions.yaml`, whose digest is `fnv1a64:9f2c41e07b3d5a18`
- **THEN** the header shows `9f2c41e`, and the full digest is the accessible name and the title of that text

### Requirement: Policy that is too large
WHEN a user selects a policy in the state too large, the UI SHALL show `too large`, its size and the limit in its header, and SHALL show no digest, no check result and no test result.

#### Scenario: Header of a pack that is too large
- **WHEN** the reply gives `rules/huge.yaml` the state too large with the size 262145 and the limit 262144, and a user selects it
- **THEN** the header shows `too large`, 262145 bytes and the limit 262144 bytes, and no digest

### Requirement: Rule list counts in the plan of the scope
WHEN a selected policy has fewer rules in the plan of the scope than it declares, the UI SHALL show the two numbers in the header of the policy.

#### Scenario: Declared rules of a bundle profile
- **WHEN** the profile `openspec` of the bundle layer of `design` declares 3 rules, and the plan of `design` has none of them
- **THEN** the header shows that the profile declares 3 rules and has 0 rules in this plan

### Requirement: Filters of the rule list
The UI SHALL show the filter chips `All`, `Scoring`, `Changed`, `With definition` and `Not active` with live counts: `Scoring` shows active rules with weight above zero, `Changed` rules changed by a setting or replacement, `With definition` rules with a declarative YAML or Rego definition, and `Not active` rules turned off or replaced. WHEN a filter hides the selected rule, the UI SHALL select the first visible rule.

#### Scenario: Counts of the chips
- **WHEN** a user selects `rules/decisions.yaml`, and the configuration marks `decision-needs-owner` as overridable and changes the weight of `requirement-scenario-limit`
- **THEN** the chips show `All 2`, `Scoring 2`, `Changed 2`, `With definition 2` and `Not active 0`

#### Scenario: Marks that are not changes
- **WHEN** `rules/decisions.yaml` gives `requirement-scenario-limit` the key `overridable: true`, the built-in rule set `advisory` marks `concept-missing-title` as overridable, and no setting and no replacement names either rule
- **THEN** the chip `Changed` shows neither rule

#### Scenario: Refused replacement in the chip
- **WHEN** `All rules` shows the plan of the bundle `design`, and the merge refused the replacement of `openspec-requirement-no-shall` by `design-requirement-wording`
- **THEN** the chip `Changed` shows the two rules

#### Scenario: Weighted rules that do not run
- **WHEN** the configuration gives `link-broken` the weight 8 and turns it off, and the bundle `design` replaces `decision-needs-owner`, with the weight 5, and `All rules` shows the plan of the bundle `design`
- **THEN** the chip `Scoring` shows neither rule, and its rules are the scoring rules of the rubric of that plan

#### Scenario: Filter that hides the selected rule
- **WHEN** `link-broken` is selected and a user selects `Not active`
- **THEN** the rule list shows `frontmatter-unknown-key` and the detail shows `frontmatter-unknown-key`

### Requirement: All rules and the scope
WHEN a user selects `All rules`, the UI SHALL show each rule of the plan of the current scope, grouped by policy in the merge order, and SHALL offer the scope of the policy root and of each bundle of the reply, also a bundle without a bundle layer. WHEN a user selects an entry of a bundle group, the UI SHALL use the plan of that bundle; for each other entry that the plan of the policy root has, the plan of the policy root.

#### Scenario: Scope from a pack of a bundle
- **WHEN** a user selects `rules/team-design.yaml`, and then selects `All rules`
- **THEN** the UI reads the plan of the bundle `design`, and `All rules` shows the rules of that plan with `decision-needs-owner` in the state replaced

#### Scenario: Choice of the scope
- **WHEN** `All rules` shows the plan of the bundle `design`, and a user selects the scope of the policy root
- **THEN** `All rules` shows the rules of the plan of the policy root, and `decision-needs-owner` is active

#### Scenario: Scope of a bundle without settings
- **WHEN** the reply lists the bundle `design` with a bundle layer and the bundle `notes` with no bundle layer, and a user opens the scope choice of `All rules`
- **THEN** the choice offers the policy root, `design` and `notes`

### Requirement: Policy outside the plan of the policy root
WHEN a user selects a policy that the plan of the policy root does not have, the UI SHALL use the plan of the first bundle in the bundle list of the reply whose plan has that policy, and SHALL show that bundle in a scope choice in the header of the policy.

#### Scenario: Policy that only the plans of bundles have
- **WHEN** the plan of the policy root does not have `okf-v0.2`, the reply gives the bundles `old` and `older` for it, and a user selects `okf-v0.2`
- **THEN** the UI uses the plan of the bundle `old`, and the header of `okf-v0.2` has a scope choice whose visible value is `old`

### Requirement: Rule detail
The UI SHALL show for the selected rule its name, the pills of its effective severity, of its weight, or `no weight`, or `no points` for a rule of the merge itself, of its state when it is not active, `overridable` when the policy root marks it, and `replacement refused` when the merge refused its replacement, and the tabs `Rule`, `Definition` (when the rule has a declarative YAML or Rego definition), `Layers` and `Findings` with the number of its findings.

#### Scenario: Weighted rule of the configuration
- **WHEN** a user selects `requirement-scenario-limit`
- **THEN** the detail shows the pills `info` and `0.5 points`, and the tab `Findings 4`

#### Scenario: Refused replacement
- **WHEN** a user selects `design-requirement-wording` in the plan of the bundle `design`
- **THEN** the detail shows the pills `warning`, `no weight` and `replacement refused`

### Requirement: Definition tab of the rule and gate detail
WHEN a user selects the `Definition` tab on a rule with a declarative YAML or Rego definition, or on a gate of `mc.gates`, the UI SHALL invoke `read_rule_definition` on demand, cache the result per workspace and target, invalidate cached definitions on refresh or workspace reset, and show the source file path (or `mc.gates`), 1-based line span, digest, and syntax-highlighted YAML or Rego code viewer.

#### Scenario: Declarative YAML rule definition
- **WHEN** a user selects `decision-needs-owner` from `rules/decisions.yaml` and opens the `Definition` tab
- **THEN** the UI invokes `read_rule_definition` once for that rule and shows `rules/decisions.yaml`, its 1-based line span, and the syntax-highlighted YAML rule entry

#### Scenario: Built-in engine rule omits the Definition tab
- **WHEN** a user selects a rule of a built-in profile, built-in rule set, or `merge`
- **THEN** the rule detail tablist omits `Definition` and shows `Rule`, `Layers` and `Findings`

#### Scenario: Built-in gate definition
- **WHEN** a user selects a gate under `mc.gates` and opens the `Definition` tab
- **THEN** the UI invokes `read_rule_definition` for that gate and shows the syntax-highlighted Rego definition from `mc.gates`

### Requirement: Rule tab of the rule detail
The `Rule` tab SHALL show the description of the rule, a note for a rule that is not active or whose replacement the merge refused, and then the selector, the check, the policy and its layer, the facts that the rule counts, the severity with its default, and the weight with its default. The note SHALL give the result of the step, and SHALL say which named rules run from their final states.

#### Scenario: Rule that is turned off
- **WHEN** a user selects `frontmatter-unknown-key`, which the configuration turns off
- **THEN** the `Rule` tab shows a note that the configuration turns the rule off and that the rule does not run

#### Scenario: Raised severity
- **WHEN** a user selects `link-broken`, which the configuration raises to `error`
- **THEN** the `Rule` tab shows the severity error with the default warning, and the weight `none`

#### Scenario: Rule whose replacement the merge refused
- **WHEN** a user selects `openspec-requirement-no-shall` in the plan of the bundle `design`
- **THEN** the `Rule` tab shows a note that `design-requirement-wording` asked to replace the rule, that the merge refused it because the rule is not overridable, and that the two rules run

#### Scenario: Later replacement of the rule that asked
- **WHEN** the policy root does not mark rule A as overridable, rule B of the bundle `design` asks to replace A, and rule C of the same bundle replaces B
- **THEN** the `Rule` tab of A in the plan of `design` shows that the merge refused the replacement by B, that A runs and that B does not run

### Requirement: Layers tab of the rule detail
The `Layers` tab SHALL show what each layer of the reply did to the rule, in layer order: the policy that defines the rule with its default severity and weight, then each step of the reply, each with each change, the source of the request, and whether the merge applied it, refused it or did not apply it. WHILE the scope is the policy root, the tab SHALL show no step of a bundle layer, and SHALL show a hint to select the scope of a bundle.

#### Scenario: Weight of the configuration
- **WHEN** a user selects `requirement-scenario-limit` in the plan of the policy root
- **THEN** the `Layers` tab shows `rules/decisions.yaml` with info and the weight 0.25, and the policy root with the weight 0.5 from `kb.weight` of `mission-control.toml`, and no bundle layer

#### Scenario: Change that is not applied
- **WHEN** a user selects `self-check`, which names itself in `replaces`, in the plan of the bundle `design`
- **THEN** the `Layers` tab shows the replacement of `self-check` from `rules/team-design.yaml`, not applied because the rule names itself

#### Scenario: Hint in the scope of the policy root
- **WHEN** the bundle layer of `design` raises the weight of `requirement-scenario-limit`, and a user opens the `Layers` tab of that rule in the plan of the policy root
- **THEN** the tab shows no step of `design`, and shows the hint `Select the scope of a bundle to see its layer`

#### Scenario: Overridable mark of the configuration
- **WHEN** a user selects `decision-needs-owner` in the plan of the bundle `design`
- **THEN** the `Layers` tab shows the overridable mark from `kb.overridable` of `mission-control.toml`, and the replacement by `design-decision-needs-owner` of `rules/team-design.yaml`, applied

### Requirement: Findings tab of the rule detail
The `Findings` tab SHALL show each finding of the reply for the rule with its subject, its line when it has one, its scope of evaluation in the plan of the policy root, and its points, or its severity for a rule without a weight. WHEN the rule has more findings than the reply gives, the tab SHALL show the number of findings that it does not show.

#### Scenario: Findings with points
- **WHEN** a user selects `requirement-scenario-limit` and opens `Findings 4`
- **THEN** the tab shows four findings, each with its path, its line and `-0.5`

#### Scenario: Findings over the limit
- **WHEN** a user selects `openspec-requirement-not-ears` with 120 findings
- **THEN** the tab shows 50 findings and the text `and 70 more`

#### Scenario: Bundle of a finding in the scope of the policy root
- **WHEN** a user opens the `Findings` tab of `requirement-scenario-limit` in the plan of the policy root, and one of its findings has the bundle `design` as its scope of evaluation
- **THEN** the tab shows `design` next to that finding

#### Scenario: Finding about the configuration
- **WHEN** a finding of `rule-override-refused` has a configuration subject with `mission-control.toml`
- **THEN** the tab shows `mission-control.toml` as its subject, and no document link

### Requirement: Configuration entry of the policy list
WHEN a user selects the configuration in the policy list, the UI SHALL show a header with each committed project configuration file of the workspace root that has a setting, the number of changes and each problem of the settings, and SHALL show each rule with a change whose source is a setting of the policy root. The number of changes SHALL count only these rules.

#### Scenario: Changes of the configuration
- **WHEN** the configuration raises `link-broken`, turns off `frontmatter-unknown-key`, marks `decision-needs-owner` as overridable and changes the weight of `requirement-scenario-limit`, and a user selects `mission-control.toml`
- **THEN** the header shows 4 changes, and the list shows these four rules

#### Scenario: Overridable mark of a pack
- **WHEN** `rules/decisions.yaml` gives `requirement-scenario-limit` the key `overridable: true`, and the configuration has no setting for that rule
- **THEN** the configuration entry does not show `requirement-scenario-limit`, and does not count it as a change

#### Scenario: Two files of the configuration
- **WHEN** `mission-control.toml` sets the severity of `link-broken`, and `mission-control.yaml` beside it turns off `frontmatter-unknown-key`
- **THEN** the header names the two files, and the `Layers` tab of each rule names the file of its setting

#### Scenario: Setting of the local override file
- **WHEN** `rules/decisions.yaml` gives `requirement-scenario-limit` the weight 0.25, no committed project configuration file sets that weight, and `mission-control.local.toml` beside `mission-control.toml` gives it the weight 3
- **THEN** the rule has the effective weight 0.25 in the rule plan, and the view does not name `mission-control.local.toml`

#### Scenario: Setting of the user file
- **WHEN** the user configuration file gives `requirement-scenario-limit` the weight 3, and no committed project configuration file sets that weight
- **THEN** the header does not name the user file, and the rule has its weight from the plan of the server

### Requirement: Merge entry of the policy list
WHEN a user selects the entry `merge`, the UI SHALL show the rules of the merge itself from the reply: `rule-override-refused`, `rule-disabled`, `rule-pack-invalid` and `rego-classifier-failed`.

#### Scenario: Pack that is not valid
- **WHEN** `rules/decisions.yaml` does not pass its check, and a user selects `merge` in the scope of the policy root
- **THEN** the list shows `rule-pack-invalid` with one finding that names `rules/decisions.yaml`, and the entry `rules/decisions.yaml` shows 0 rules

#### Scenario: Rule of the merge with no points
- **WHEN** a user selects `rego-classifier-failed`, and the configuration gives it the weight 5
- **THEN** the detail shows the pill `no points`, and the `Layers` tab shows the weight 5, refused because a rule of the merge takes no points

### Requirement: Gate policy entry of the policy list
WHEN a user selects the gate policy, the UI SHALL show each gate of the reply in the rule list, and SHALL show for the selected gate its description, whether `allow` needs it, and each live intent item of the reply that fails it. WHEN the reply says that the failing items are not available, the UI SHALL say so and SHALL show no item.

#### Scenario: Gate that an item fails
- **WHEN** the reply gives the live change `add-status` as an item that fails the gate `Error Findings`, and a user selects the gate policy and that gate
- **THEN** the detail shows the description of the gate, that `allow` needs it, and `add-status` as an item that fails it

#### Scenario: Failing items that are not available
- **WHEN** the reply says that the failing items of the gates are not available
- **THEN** the detail of each gate says that the failing items are not available, and shows no item

### Requirement: Reads of the Rules view
The UI SHALL read the rule plan of a scope when the view opens or the scope changes and the UI keeps no reply of that scope, and each time the user selects `Refresh`. The UI SHALL keep the last reply of each scope of the open workspace. WHEN the reply has a problem, the UI SHALL show a notice that names it. IF the server refuses the read or the UI cannot decode the reply, THEN the view SHALL show the message of the server or a notice to load the page again.

#### Scenario: Problem in the reply
- **WHEN** the reply has a problem that names `mission-control.toml`
- **THEN** the view shows the panes and a notice that names `mission-control.toml`

#### Scenario: Reply that the UI cannot decode
- **WHEN** the UI cannot decode the reply of `read_rule_plan`
- **THEN** the view shows a notice that names `read_rule_plan` and says to load the page again

#### Scenario: Scope that was read before
- **WHEN** a user selects `rules/team-design.yaml`, then `rules/decisions.yaml`, then `rules/team-design.yaml` again
- **THEN** the UI reads the plan of the bundle `design` one time and the plan of the policy root one time

#### Scenario: Refresh of a scope that was read
- **WHEN** the UI keeps a reply of the policy root, and a user selects `Refresh`
- **THEN** the UI reads the plan of the policy root again

### Requirement: Replies in the order of the requests
The UI SHALL keep a reply only when it is the reply of the last request for its workspace and scope, and SHALL drop a reply for a workspace that is not open. WHEN a new reply of the selected scope comes, the UI SHALL keep the selected policy by its key, and SHALL select `All rules` when the reply does not have that key. A reply of a different scope SHALL change no selection and no focus.

#### Scenario: Replies in the reverse order
- **WHEN** a user selects `Refresh` two times, and the reply of the second request comes before the reply of the first
- **THEN** the UI keeps the reply of the second request

#### Scenario: Reply after a change of workspace
- **WHEN** a read of the workspace `main` is open, and a user opens the workspace `review` before the reply comes
- **THEN** the UI drops the reply of `main`

#### Scenario: Late reply of a scope that is not selected
- **WHEN** a user selects `Refresh` in the scope of the policy root, selects `rules/team-design.yaml` and the rule `design-diagram-needs-caption`, and then the reply of the policy root comes
- **THEN** the UI keeps the reply of the policy root, and `design-diagram-needs-caption` stays selected and has focus

#### Scenario: Policy added before the selection
- **WHEN** `policies/review.rego` is selected, a user adds `rules/extra.yaml` before it in the configuration and selects `Refresh`
- **THEN** `policies/review.rego` stays selected

#### Scenario: Policy removed
- **WHEN** `policies/review.rego` is selected, a user removes it from the configuration and selects `Refresh`
- **THEN** `All rules` is selected

### Requirement: Rule plan that is too large for a reply
WHEN the reply says that the plan of the scope is larger than the reply limit, the view SHALL show a notice with the limit, the size and the numbers of policies and rules, and SHALL show no pane of that plan.

#### Scenario: Notice of a plan that is too large
- **WHEN** the reply of the policy root says that the plan has 40 policies and 40 rules and is larger than the limit of 8388608 bytes
- **THEN** the view shows a notice with the limit, the size, 40 policies and 40 rules, and no rule list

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

### Requirement: Extensions of a workspace
The server SHALL read the declarations of the extensions of a workspace only from the committed project configuration files of that workspace, and SHALL treat each of them as a declaration of a project. The server SHALL take the permit `extensions.project` from the program that starts it, and SHALL NOT read the permit from a file of a workspace.

#### Scenario: Workspace that gives the permit to itself
- **WHEN** the committed project configuration of a workspace has `extensions.project = "allow"` and declares `team-notes`, the program that starts the server gives the permit `deny`, and a client invokes `read_rule_plan` for the workspace
- **THEN** the server reads no content of the file of `team-notes`, and the reply has a problem that names `team-notes` and says that it has no permit

#### Scenario: Declaration in a local override file
- **WHEN** only the file `mission-control.local.toml` of a workspace declares `team-notes`
- **THEN** the rule plan of the workspace has no declaration of `team-notes`

#### Scenario: Permit of the user file
- **WHEN** the user file has `extensions.project = "allow"`, a user starts the server with the native release form of the command, and the committed project configuration of a workspace declares and uses `team-notes`
- **THEN** the server loads `team-notes` for the rule plan of that workspace

#### Scenario: Permit of the environment
- **WHEN** `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` is set in the environment of the native release form of `mission-control serve`, the user file does not have the key, and the committed project configuration of a workspace declares and uses `team-notes`
- **THEN** the server loads `team-notes` for the rule plan of that workspace

### Requirement: Bounded read of an extension file
The server SHALL read the bytes of the file of an extension with a bounded read inside the workspace, with the limit of 67108864 bytes, and only WHEN the permit is `allow` and a request has a use of the extension. IF the file is outside the workspace after the symbolic links are resolved, is not a regular file or is larger than the limit, THEN the server SHALL read no content of that file, and the extension SHALL be unavailable with the reason of a refused file.

#### Scenario: Link out of the workspace
- **WHEN** `extensions/team-notes.wasm` is a symbolic link to a file outside the workspace, and the rule plan uses `team-notes`
- **THEN** the server reads no content of that file, and the reply has a problem that names `team-notes` and the path

#### Scenario: Declaration that nothing uses
- **WHEN** the workspace declares `team-notes`, and the rule plan does not use it
- **THEN** the server reads no file for `team-notes`, and the reply has no problem about it

#### Scenario: Bytes that are not text
- **WHEN** the file of `team-notes` has bytes that are not valid UTF-8, as each WebAssembly module has, and the rule plan uses `team-notes`
- **THEN** the host gets bytes whose SHA-256 digest is equal to the digest of the file

### Requirement: Uses of an extension in the server
The server SHALL treat as a use of an extension a rule plan that uses it, and each other use that a requirement of this capability or of the capability `app/resource-views` states.

#### Scenario: Rule plan that uses an extension
- **WHEN** a client invokes `read_rule_plan` for a workspace whose rule plan uses `team-notes`, and the permit is `allow`
- **THEN** the server reads the file of `team-notes` for that request

### Requirement: Extensions of each rule plan read
The server SHALL load the extensions that a rule plan uses again for each rule plan that it makes, and SHALL NOT use the call port of an extension for two rule plans.

#### Scenario: Two rule plans of one workspace
- **WHEN** the server makes the rule plan of one workspace two times, and the guest of `team-notes` counts its calls in its memory
- **THEN** the guest starts its count from zero for each of the two rule plans

#### Scenario: Same findings as the command
- **WHEN** a workspace has two bundles, a rule of the policy root names an extension whose guest adds the number of its earlier calls to each message, and a user runs `mission-control kb validate` and a client reads the findings of the workspace from the server
- **THEN** the two programs give equal findings for each document

### Requirement: Extensions in the tests of a rule pack
WHEN the server runs a test case of a rule pack that names an extension, the server SHALL load that extension with the declarations of the committed project configuration and the permit that the program gave, SHALL use the Rego classifier limits of its rule plans, and SHALL read the file of each such extension at most one time for a request.

#### Scenario: Test case of an extension check
- **WHEN** the program gave the permit `allow`, the committed `mission-control.toml` declares `team-checks`, and the one test case of `rules/notes.yaml` expects the finding that `team-checks` gives on `/releases/1.4.md`
- **THEN** the reply gives `rules/notes.yaml` one passed test and no error

#### Scenario: Server without the permit
- **WHEN** the program gave the permit `deny`, and the one test case of `rules/notes.yaml` expects no finding
- **THEN** the server reads no content of the file of `team-checks`, the reply gives `rules/notes.yaml` one test with an error and no passed test, and the reply has a problem that names the fixture and the permit

#### Scenario: Classifier limits of the server
- **WHEN** the server has a limit of Rego classifier steps that a Rego classifier of `rules/notes.yaml` goes above in its fixture
- **THEN** the reply counts that test as an error, as the scorecard of the same document has the failed classifier

### Requirement: Tests of a rule that the configuration turns off
WHEN the configuration turns off a rule with an extension check and the server runs a test case of its pack, the server SHALL run that rule and SHALL read the file of its extension, because a test case runs the pack alone.

#### Scenario: Turned-off rule in a test case
- **WHEN** the committed `mission-control.toml` has `disable = ["release-note-fix-has-ticket"]`, and the one test case of `rules/notes.yaml` expects the finding of that rule on `/releases/1.4.md`
- **THEN** the server reads the content of the file of `team-checks`, and the reply gives `rules/notes.yaml` one passed test

### Requirement: Extension fault in the tests of a rule pack
IF a test case of a rule pack has an extension fault, THEN the server SHALL count that test case as an error and not as passed or failed, and the reply SHALL have a problem that names the fixture and gives the message for each fault. The reply SHALL have each equal problem one time.

#### Scenario: Call that reaches a limit
- **WHEN** the call of `team-checks` for `/releases/1.5.md` of the fixture `fixtures/open` reaches the instruction limit
- **THEN** the reply counts that test as an error, and has a problem that names `fixtures/open` and gives the message ``/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit``

#### Scenario: Two test cases on one fixture
- **WHEN** two test cases of `rules/notes.yaml` name the fixture `fixtures/open`, and `team-checks` is unavailable
- **THEN** the reply counts two tests as errors, and has one problem that names `fixtures/open` and the reason

#### Scenario: More than eight faults
- **WHEN** the guest of `team-checks` reports an error for each of the 20 release notes of the fixture `fixtures/many`
- **THEN** the reply has 8 problems with the messages of the first 8 release notes and one problem `12 more faults`, each naming `fixtures/many`

#### Scenario: Server without a host
- **WHEN** the server has no extension host, as in the desktop app
- **THEN** the reply counts each test case of `rules/notes.yaml` as an error, with a problem that says that the program has no extension host

### Requirement: Limit of the extension loads of a request
The server SHALL apply to each `read_rule_plan` request a limit of 32 extension loads, where one load is one extension for one test case, and SHALL count no load for a test case whose fixture fails or has no bundle, or whose pack has no admitted extension. WHEN a test case needs more loads than remain, the server SHALL run no later test case of a pack that names an extension, and SHALL give such a test case the result not run because a limit was reached.

#### Scenario: Limit of four loads
- **WHEN** the limit is 4, `rules/notes.yaml` names `team-facts` and `team-checks` and has three test cases, and no other pack names an extension
- **THEN** the reply gives `rules/notes.yaml` the results of two test cases and one test that did not run because of the limit, and names the tests of `rules/notes.yaml` as omitted work

#### Scenario: Fixture that cannot be read
- **WHEN** the limit is 1, and the first test case of `rules/notes.yaml` names a fixture that does not exist and the second names a fixture that exists
- **THEN** the reply counts the first test as an error and runs the second test

#### Scenario: Pack without an extension after the limit
- **WHEN** the limit stopped the tests of `rules/notes.yaml`, and `rules/decisions.yaml` names no extension and has six test cases
- **THEN** the reply gives `rules/decisions.yaml` six passed tests

### Requirement: Inspect the effective selection
The UI SHALL show effective targets and exclusions in Rule and their origins, accepted changes and refusals in Layers. The server SHALL count and list only eligible findings.

#### Scenario: Shared exclusion
- **WHEN** the project excludes a generated tree for all rules
- **THEN** Rule shows the exclusion and Layers identifies the project file

### Requirement: Open a finding
WHEN a user activates a finding by pointer, Enter or Space, the UI SHALL resolve its typed subject and line as Problems does, including when destination lists are cold. The UI SHALL show subjects without a destination as text.

#### Scenario: Cold reader
- **WHEN** a user presses Enter on a specification finding at line 14 before opening Problems
- **THEN** Review opens in Source mode at line 14 after the text loads

#### Scenario: Stray file
- **WHEN** a user clicks a stray file finding with no specific destination
- **THEN** the read-only workspace source reader opens that file

#### Scenario: Stray file with a known reader
- **WHEN** a user opens a stray finding for a current specification from Findings or Problems
- **THEN** Review opens the specification in both cases
