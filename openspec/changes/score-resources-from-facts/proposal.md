# Proposal

## Why

A team cannot change how Mission Control scores a document, and a user cannot see how a score was made. The server has three scorers in code, with fixed points for each finding. They read only OpenSpec documents, and the UI shows a grade and a number with at most four findings.

The numbers also have defects:

- A long document loses more points than a short one. Each requirement without a scenario costs 8 points with no limit, so a spec with thirteen such requirements gets 0, and so does a spec with thirty.
- The score of a change is a mean that the server cuts to an integer. Scores of 100 and 89 give 94, not 94.5.
- A finding has no points on the wire, so the UI cannot show the sum.
- The grade bands exist two times, in the server and in the web UI.

Example: the change `add-status` has four documents. Its proposal uses a deprecated term, which costs 15 points. Its spec has three requirements: `Hide status` has no scenario, and a rule of the team, with a weight of 0.5, reports `Refresh status`. Today the proposal gets 85, the spec gets 92, the team rule cannot exist, and the change gets 94. With this change, each requirement has its own score (100, 92 and 99.5), the spec gets their mean (97.17), and the change gets the mean of its four documents (95.54). The `Scoring` tab shows each number, the points of each finding, and the formula.

The read model of the change `add-resource-read-model` gives each resource its parts and its classification facts. This change is the first user of that model for a judgement: it scores each resource kind that has a view, from the same rules that validation uses.

## What Changes

- A rule gets a weight in points. A weight is an exact decimal number from 0 through 100, such as `8`, `0.5` or `0.125`. A rule with a weight of more than zero is a scoring rule.
- A weight follows the rule layers, as a severity does. The configuration sets a weight for each rule. Only the configuration makes a scoring rule. A bundle layer can raise the weight of a scoring rule. A bundle layer can lower a weight only when the configuration marks the rule as overridable. Thus a bundle layer does not raise a score.
- A new package of `moonrockz/okf` computes scores without I/O:
  - A part that a scoring rule selects has a score of 100 minus the points of its findings.
  - A resource has the mean of its scored parts minus the points of its own findings.
  - A container has the mean of its scored members minus the points of its own findings.
  - A target that no scoring rule selects, and that has no scored part or member, has no score. It does not get 100.
- A mean is rounded to two decimal places, with a tie away from zero. A grade uses the exact score.
- A containment fact, `member-of`, says that a resource is in a container. It uses the classification vocabulary of the change `add-resource-read-model`. The server states it for each document of a live intent item, and the scoring package takes the members of a container from it.
- A rule selects its scored parts, and a container gets its members, only from facts that are trusted (the decision TRUST-1 of the change `add-resource-read-model`). A classifier of a bundle does not add a scored part to a rule of the configuration, and a frontmatter field does not put a document into a container.
- A pack rule that selects parts scores those parts. A rule in profile code declares the parts that it scores. A rule with a Rego check scores the full resource.
- A scorecard has the lowest part or member, the number of scored parts or members, and the number of error findings.
- A rubric says how a score was made: the base, the grade bands, the formula and each scoring rule with its weight, its source and its layer. A digest names the rubric that made a score.
- The three scorers of the server become rules. Two of them are rules that the OpenSpec profile has now, with default weights. The others are a new rule set of the OpenSpec profile and two rules of the server for the Prose Term Audit.
- The gate input gets the exact score, the lowest member, the number of members and the number of error findings. The default gate policy fails an item that has an error finding.
- The server gets the rule plan of a workspace, with the same merge as `kb validate`. The settings of the plan move out of the CLI packages. With the plan, `read_resource_view` and the scores use the classifier rules of the packs of the workspace.
- A new command, `read_scorecard`, gives the scorecard of a document, of a live intent item or of the workspace, with the rubric.
- The web UI gets a `Scoring` tab in the inspector, after the `Comments` tab, in Review and in the Knowledge Base reader. It shows the score, the scored parts, each finding with its points and, at the end, the rubric and the formula. A click on a finding or on a part goes to its line in Source mode. A document from a mount outside the workspace tree has no score, and the tab says so. The UI cuts a shown score to one decimal place and never rounds it up. The UI computes no score and no grade.
- **BREAKING**: `moonrockz/mission-control-contracts`. The scores of `WorkspaceSdlc`, `WireItemEvaluation` and `WireDocumentScorecard` change from an integer to an outcome with a decimal score as text. `WireScoreFinding` gets the rule name and the points, and loses the field `scorer`.
- **BREAKING**: `moonrockz/mission-control-server`. The trait `DocumentScorer`, its three implementations, `default_document_scorers`, `score_document` and `score_to_grade` go.
- **BREAKING**: `moonrockz/okf`. A rule of a bundle layer or of the command line replaces a rule with `replaces` only when the policy root marks that rule as overridable, or when the same layer defines it. Without the mark, the two rules run and the merge reports a `rule-override-refused` finding. Today a bundle can turn off a rule of the configuration in this way, with its points and its error finding.
- Scores change for a user. A long document gets a higher score than today, and a floor in `.mission-control/workflow.toml` can need a new value. An item with an error finding fails its gates.

Out of scope:

- The read model: structure providers, parts, classification facts, resource views, the selector of a rule for parts and the check `parts`. They are in the change `add-resource-read-model`.
- A second check that can read a part. A pack rule that selects parts has the check `parts`.
- A containment fact for a thing that is not a resource. The live intent items of a workspace are a list of the server.
- Classifier rules in Rego and the removal of the two OpenSpec parsers. They are in the change `add-rego-classifier-tier`.
- Word documents. They are in the change `add-docx-format-adapter`.
- A setting for the aggregation, such as the lowest member as the score of a container.
- A setting for the grade bands or for the base score.
- A gate policy that a user supplies.
- A history of scores, and a store of scorecards.
- A command of the CLI that shows a score or a weight, and a weight option on the command line of `kb validate`.
- A range for a Prose Term Audit finding. Such a finding stays on its document.
- A new kind of check in a rule pack. This change adds a weight to a rule and adds no check.
- A highlight or a pin in the document for a finding. The marks of a document stay the marks of comment threads.
- A score for a document from a mount outside the workspace tree.

## Capabilities

### New Capabilities

- `okf/scoring`: Points, scoring rules, the scores of a part, a resource and a container, grades, scorecards and the rubric.

### Modified Capabilities

- `app/scorecards-and-sdlc`: The scorer pipeline goes. The server scores from the rule plan of the workspace, uses the classifier rules of its packs, states the containment facts of the live intent items, gives the gates more input, has the command `read_scorecard`, and the UI has the `Scoring` inspector tab.
- `okf/rule-packs`: A pack rule has a weight, and the layers merge weights. A replacement of a rule by a more specific layer needs the overridable mark.
- `okf/openspec`: Two OpenSpec checks get default weights, and the profile gets the rule set `openspec-quality`.
- `cli/configuration`: The `kb` section and the bundle layer accept the key `weight`. A replacement is one of the changes that the stricter-only layers refuse.
- `okf/rego-rules`: A standalone Rego rule replaces a rule only with the same permit.
- `cli/kb-rules`: `kb rules show` prints no replaced rule for a refused replacement.
- `contracts/commands`: The command `read_scorecard`, and the wire form of scores and points.

## Tracking

- Bead `moonbase-1g5.3` tracks the planning artifacts of this change.
- Epic `moonbase-1g5` tracks the campaign.
- The task groups get their own issues when the tasks are approved.

## Impact

- `moonrockz/okf`: a new package `pkgs/okf/scoring`, on four targets, without I/O. The root package gets the type for points. A new dependency on `moonrockz/numerics`. The dependency on `moonrockz/resource` comes from the change `add-resource-read-model`. `pkgs/okf/packs` gets the weight of a rule in the pack format and in the merge. `pkgs/okf/openspec` gets default weights, the scored parts of two checks and the rule set `openspec-quality`. `pkgs/okf/packs` also gets the decoder of the `kb` settings and the type `RuleSourceRef`, which move from the CLI packages.
- `moonrockz/mission-control-contracts`: a new dependency on `moonrockz/numerics`, the command `read_scorecard`, and the breaking change to the SDLC wire types.
- `moonrockz/mission-control-server`: the rule plan of a workspace, the classifier rules of its packs in each resource view, the containment facts, the dictionary hygiene rules, the new gate input, the operation for `read_scorecard`, and the removal of the scorer pipeline.
- `moonrockz/mission-control-cli`: the key `weight` in the `kb` settings. The settings of the rule plan move to `pkgs/okf/packs`, so the server can also use them. The behavior of the CLI does not change.
- `moonrockz/mission-control-web`: a new dependency on `moonrockz/numerics`, the `Scoring` inspector tab, the new wire types in each place that shows a score, and the removal of the grade bands. `pkgs/server/ui/bundle.mbt` changes with it.
- `moonrockz/mission-control-tests`: laws for points, the merge of weights, the scores and the digest, and acceptance scenarios for the worked example.
- `moonrockz/numerics` and `moonrockz/resource`: used. No change to their API.
- `moonrockz/rego`: used for the gates. No change to its API.
- Dependencies between changes: this change needs `add-numerics-decimal` and `add-resource-read-model`. The requirement `Classifiers of the server` of `app/resource-views` gets a MODIFIED block in this change on the integration branch of wave B, after the pull request of wave A archives `add-resource-read-model`, because that change creates the capability.
- No file in a workspace changes its format. `.mission-control/workflow.toml` keeps its integer floor.
