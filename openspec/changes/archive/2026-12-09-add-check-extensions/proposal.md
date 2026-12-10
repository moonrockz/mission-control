# Proposal

## Why

A rule of a rule pack has one check, and a team can write its own check only in Rego. A check in Rego cannot use a library of the team. A finding of each rule costs the full weight of the rule, so a rule cannot say that one problem is small and a different problem is large.

The owner asked early in the campaign of issue #106 for scoring by extensions: a check in a different language, whose findings can carry their own points.

Example: the team of the repository `notes` has a rule that a fix in a release note names a ticket that exists and is closed. The ticket table is in the repository, and the code that reads it is in Scala. A fix with no ticket is a large problem, and a fix whose ticket is still open is a small one. With this change the rule is:

```yaml
rules:
  - name: release-note-fix-has-ticket
    severity: warn
    weight: 8
    select: { type: Release Note, part: { type: Fix } }
    extension: team-checks
```

The extension gives a finding with 8 points for a fix with no ticket and a finding with 2 points for an open ticket.

This change is in landing wave B. It needs the contract and the host of wave A, and it uses the view document of the change `add-classifier-extensions`.

## What Changes

- A rule of a YAML rule pack can have the check `extension`, with the name of an extension. The check can read a document, and it can read a part, so the rule can have a part selector.
- The library calls the export `check_v1` one time for each selected document, in the order of the bundles and the paths, through the call port of the rule layer of the rule. A rule plan with a scope calls only for the documents of its scope, so a run of the command costs one call for a document and a rule. The request has the name of the rule, the view of the document with the facts that the rule counts, and the keys of the selected parts.
- The reply has a list of findings. A finding has a message and can have a part, a line, a hint and points. The rule gives the name and the severity, and the document of the call is the subject. An extension cannot report a different document. A message and a hint cannot have a control character.
- A finding on a part can have a line inside that part, from an extension check. The sentences about the line of such a finding move into a new requirement of `okf/rule-packs`.
- A finding keeps the points that the check gave. For a scoring rule, the points of a finding are the lower of these points and the weight of the rule. A finding without points costs the weight, as today.
- A report sorts its findings also by the hint and the points, so the order of a reply does not reach a report.
- A failed call gives an error finding on the rule pack under the name of the rule, as a failed Rego check does. Each other rule still runs. A call through a call port that the host stopped gives no finding, and the rule plan reports the one finding `extension-stopped`.
- A rule that names an extension is a use of that extension. An extension that is unavailable gives the one finding `extension-unavailable`, and the rule reports nothing.
- A rule plan admits at most 64 rules with an extension check.
- The conformance fixtures get the folder `kits/contract/v1/check/`.

Out of scope:

- A network call or a model call from a check. The owner decided to start without them.
- A check that reads a different document or the links of the knowledge.
- A check that sets the severity or the subject of a finding.
- Points in the output of `mission-control kb validate`. The points are in a scorecard, as today.
- A mark in the rubric that a rule takes points from its check. The rubric shows the weight, which is the most that a finding costs.
- Parameters from a rule pack to an extension.

## Capabilities

### New Capabilities

- `okf/extension-checks`: the check of a pack rule that asks an extension for its findings: the key, the calls, the request, the reply, the points of a finding, the limits and the failure.

### Modified Capabilities

- `okf/rule-packs`: the requirement "Checks of a rule with a part selector" states that the check `extension` reads a part; the sentences about the line of a finding move from "Part selectors of a rule" into the new requirement "Line of a finding on a part", which allows a line of the part from an extension check.
- `okf/scoring`: the requirement "Scoring rules" gives a finding the lower of the points of its check and the weight of its rule.
- `okf/validation`: the requirement "Findings" gets optional points, and the requirement "Finding order" gets the part, the hint and the points.
- `app/rule-views`: the requirement "Findings now of a rule" gets a scenario for the points of a finding of an extension check, which are the points of the scorecard.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave B, after `add-classifier-extensions`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module `moonrockz/okf`: `pkgs/okf/packs` parses the check, makes the request, reads the reply and makes the findings; `pkgs/okf` gives `Issue` and `Finding` an optional points value and sorts a report also by the hint and the points; `pkgs/okf/scoring` uses the points, and gives the public function `finding_points`, which is the one place that decides the points of a finding; `pkgs/okf/packs` gives `PlannedRule::is_scoring`.
- Published modules `moonrockz/mission-control-cli` and `moonrockz/mission-control-server`: they collect the extension names of the rules before the merge. No new wire type: a scored finding already has its points. The reply of `read_rule_plan` gives a finding of an extension check the points of its check when they are lower than the weight, where it gave the weight before.
- `kits/contract/v1/check/` and the generated fixture file.
- Tests: a guest `team_checks` in `tests/extension-guests/`, laws in `tests/okf-laws/`, scenarios in `tests/okf-acceptance/` and a launch scenario in `tests/launch-acceptance/`.
- Documents: `docs/guides/extensions.md` and the guide of the rule packs.
- `pkgs/server/ui/bundle.mbt` changes if a package that `apps/web` uses changes. `mise run web:bundle` makes it.
