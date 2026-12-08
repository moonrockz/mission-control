# Proposal

## Why

A user cannot see the policies and the rules of a workspace in Mission Control. After wave B, the server makes the rule plan of each workspace from its committed project files. That plan decides each point of a score, and each finding of `kb validate` when the command line has no other source or setting, such as `mission-control.local.toml`. But the only place that shows a rule is the command line (`kb rules list`, `kb rules show`), and the `Scoring` tab shows only the rules that have a weight.

Example: a configuration raises `link-broken` to `error`, turns off `frontmatter-unknown-key` and changes the weight of `requirement-scenario-limit` from 0.25 to 0.5. The bundle `design` has a pack whose rule `design-requirement-wording` asks to replace `openspec-requirement-no-shall`, and the merge refuses that replacement. Today the user must run three commands, read the configuration and the bundle index, and open the pack to find out why the two rules both run. With this change, the user opens `Knowledge`, then `Rules`, selects the pack, then the rule, and the `Layers` tab shows what each layer did.

## What Changes

- The Knowledge perspective gets a third view, `Rules`, after `Data Dictionary` and `Knowledge Base`. It has three panes:
  - A policy list: `All rules`; the group `Policy root` with the configuration, each profile, each built-in rule set, the rules of the merge itself, each rule pack and each standalone Rego policy of the configuration; one group for each bundle layer, with its settings and each of its sources (profiles, packs and Rego policies); and the group `Gates` with the gate policy. Each entry shows its name, its kind and its number of rules.
  - A rule list for the selected entry, with a header for the policy (kind, layer, result of the check, result of the tests, digest, and a note on how its rules can change a score) and the filter chips `All`, `Scoring`, `Changed` and `Not active`, each with a count. With `All rules`, the list is grouped by policy.
  - A rule detail with the name, pills, and the tabs `Rule`, `Layers` and `Findings N`.
- A new read command, `read_rule_plan`, gives the rule plan of one scope of a workspace (the policy root, or one bundle of the workspace tree) as wire types: each rule with its layers, its state and its findings now, each bundle of the workspace tree, each policy of the workspace with its summary, and the gate policy with the live items that fail each gate. The server makes the plan with the merge that it uses for scores. The command writes nothing.
- The merge of rule layers gives, for each rule, each change that each layer asked for, with its source and the result: applied, refused with the reason, or not applied because the named rule is not valid. A refused replacement is in the result of both rules. The merge also gives the text of the selector and of the check of a pack rule.
- The command palette gets `Open Data Dictionary`, `Open Knowledge Base` and `Open Rules`. The switch of the Knowledge views and the palette use the same action.
- In a narrow main area, the policy list becomes a picker, and the rule list and the rule detail are in one column.

Out of scope:

- A change to a rule, a pack, a setting or the gate policy from the UI. The view is read-only.
- Classifier rules of a pack and Rego classifiers. The view shows rules, not classifiers.
- The command-line layer. The server has no command-line layer.
- A bundle of a mount. The server makes rule plans only for the workspace tree.
- A history of rule plans, and a comparison of two plans.
- A change to `kb rules list` and `kb rules show`.
- A new perspective. The owner decided on 2026-12-07 that `Rules` is a view of `Knowledge`.

## Mockups

The owner selected this layout on 2026-12-07 from three mockups. The screenshots use sample data: some rule names, pack paths, counts and findings are invented. Where a screenshot and a requirement do not agree, the requirement is correct. The mockups do not show the narrow main area.

A rule pack of the policy root is selected. The header of the pack shows its check, its tests and its digest. The `Rule` tab shows the rule `requirement-scenario-limit`, with the weight that the configuration changed.

![The Rules view with the pack rules/decisions.yaml and the rule requirement-scenario-limit selected](mockups/1-policy-and-rule.png)

`All rules` is selected. The rules are in groups by policy, and the chips filter them. The rule `openspec-requirement-no-shall` has a refused replacement, and the detail tells why the two rules run.

![The Rules view with All rules selected and the rule openspec-requirement-no-shall in the detail](mockups/2-all-rules.png)

The `Layers` tab shows what each layer did to the rule `decision-needs-owner`: the pack defines it, the policy root marks it as overridable, and the bundle `design` replaces it.

![The Layers tab of the rule decision-needs-owner](mockups/3-layers.png)

The `Findings` tab shows the findings of a rule of a standalone Rego policy now, with the document and the points of each finding.

![The Findings tab of the rule review-open-question](mockups/4-findings.png)

## Capabilities

### New Capabilities

- `app/rule-views`: The read command of the rule plan of a workspace, and the `Rules` view of the Knowledge perspective with its policy list, rule list and rule detail.

### Modified Capabilities

- `contracts/commands`: The command `read_rule_plan` with its request, its reply and the wire form of its values.
- `okf/rule-packs`: The result of a merge gives the change that each layer asked for a rule and its result, and the text of the selector and of the check of a pack rule.
- `app/command-palette`: Three actions open the views of the Knowledge perspective.

## Tracking

- Epic `moonbase-1g5` tracks the campaign. This change is its seventh change.
- A bead for the planning artifacts of this change is created when the owner approves them.

## Impact

- `moonrockz/okf`: `pkgs/okf/packs` gives the steps of each layer for a rule and the display text of a selector and a check. A new field of a public result type. No change to the pack format or to a merge decision.
- `moonrockz/mission-control-contracts`: the command `read_rule_plan` and its wire types. No change to an existing type.
- `moonrockz/mission-control-server`: the operation of `read_rule_plan`, the summaries of the policy files (check, tests, digest), the findings now of each rule, and a description of each gate next to the gate policy.
- `moonrockz/mission-control-web`: the `Rules` view in `apps/web/knowledge`, its state in `apps/web/state`, the transport call in `apps/web/connection`, the actions of the palette, and the styles for the narrow main area. `pkgs/server/ui/bundle.mbt` changes with it.
- `moonrockz/mission-control-tests`: laws for the steps of a merge and for the filters of the rule list, and a browser scenario in `tests/launch-browser/`.
- Dependencies between changes: this change needs the rule plan of the server of `score-resources-from-facts` (its requirement `Rule plan of a workspace`) and the weights, the replacement permit and the merge order of that change. It is the seventh change of the campaign, in a new landing wave C after wave B, and it archives after `add-rego-classifier-tier`.
- No file of a workspace changes its format.
