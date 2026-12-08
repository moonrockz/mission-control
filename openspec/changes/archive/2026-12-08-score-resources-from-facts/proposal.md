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

- A rule gets a weight in points. A weight is an exact decimal number from 0 through 100 with at most 6 decimal places, such as `8`, `0.5` or `0.125`. A rule with a weight of more than zero is a scoring rule.
- A weight follows the rule layers, as a severity does. The configuration sets a weight for each rule. Only the configuration makes a scoring rule. A bundle layer can raise the weight of a scoring rule. A bundle layer can lower a weight only when the configuration marks the rule as overridable. Thus a bundle changes a score only through a replacement that the policy root permits, facts that a rule with the permit counts, or a profile of the product that it names (owner decision of 2026-12-08).
- A new package of `moonrockz/okf` computes scores without I/O:
  - A part that a scoring rule selects has a score of 100 minus the points of its findings.
  - A resource has the mean of its scored parts minus the points of its own findings.
  - A container has the mean of its scored members minus the points of its own findings.
  - A target that no scoring rule selects, and that has no scored part or member, has no score. It does not get 100.
- A mean is rounded to two decimal places in one operation from the exact sum, with a tie away from zero. A grade uses the exact score.
- A containment fact, `member-of`, says that a resource is in a container. It uses the classification vocabulary of the change `add-resource-read-model`. The server finds the live intent item of a document from the path of the document, and it states the fact before it makes the view. The scoring package takes the members of a container from the fact.
- A rule selects its scored parts with the facts that the rule counts (the decision TRUST-1 of the change `add-resource-read-model`): the facts that its layer trusts, and each fact when the rule has the permit for the facts of lower layers. Validation and the score use the same facts for one rule. Without the permit, a classifier of a bundle does not add a scored part to a rule of the configuration. A container gets its members only from a `member-of` fact with the built-in origin, so a frontmatter field does not put a document into a container.
- A pack rule that selects parts scores those parts. A rule in profile code declares, with a function, the parts that it scores. The two requirement rules of the OpenSpec profile score the requirements that their checks read, and never a requirement of a `REMOVED` section. A rule with a Rego check scores the full resource.
- A scoring rule that cannot run, or that reports a finding with no document, makes a rule problem. A rule problem takes no points. It is one time in each scorecard of its rule plan, it counts as an error finding, and the scorecard says that the score is not complete.
- A scorecard has the lowest part or member, the number of scored parts or members, the number of error findings and the rule problems. The scorecard of a resource has the fingerprint of the scored text.
- A rubric says how a score was made: the base, the grade bands, the formula and each scoring rule with its weight, its source and its layer. A digest is a label of the rubric for people. It changes with the formula, the bands, and the name and the weight of a scoring rule. It is not a key of a cache.
- The three scorers of the server become rules. Two of them are rules that the OpenSpec profile has now, with default weights. The others are a new rule set of the OpenSpec profile and two rules of the server for the Prose Term Audit.
- The gate input gets the exact score, the lowest member, the number of members, the number of error findings and the number of rule problems. The default gate policy fails an item that has an error finding or a rule problem.
- The server gets the rule plan of a workspace, with the same merge as `kb validate`. The settings of the plan move out of the CLI packages. The server adds a built-in profile only when the configuration does not name it, and a document in no bundle uses the plan of the policy root. With the plan, the server has one view of a document, made with each classifier of the plan. `read_resource_view`, the reader and the scores use that view.
- A new command, `read_scorecard`, gives the scorecard of a document, of a live intent item or of the workspace, with the rubric.
- The web UI gets a `Scoring` tab in the inspector, after the `Comments` tab, in Review and in the Knowledge Base reader. It shows the score, the scored parts, each finding with its points and, at the end, the rubric and the formula. A click on a finding or on a part that has a line goes to that line in Source mode, while the scorecard and the text of the reader have the same fingerprint. A document from a mount outside the workspace tree has no score, and the tab says so. The UI cuts a shown score to one decimal place and never rounds it up. The UI computes no score and no grade.
- **BREAKING**: `moonrockz/mission-control-contracts`. The scores of `WorkspaceSdlc`, `WireItemEvaluation` and `WireDocumentScorecard` change from an integer to an outcome with a decimal score as text. `WireScoreFinding` gets the rule name and the points, and loses the field `scorer`. The commands `evaluate_workspace_sdlc` and `save_workspace_workflow` return the changed types. A page of the web UI that is open during an upgrade of the server cannot decode them, so a user must load each open page again. From this release, the UI shows a notice to load the page again when it cannot decode such a reply.
- **BREAKING**: `moonrockz/mission-control-server`. The trait `DocumentScorer`, its three implementations, `default_document_scorers`, `score_document` and `score_to_grade` go.
- **BREAKING**: `moonrockz/okf`. A rule of a bundle layer or of the command line replaces a rule with `replaces` only when the policy root marks that rule as overridable, or when the same layer defines it. Without the mark, the two rules run and the merge reports a `rule-override-refused` finding. Today a bundle can turn off a rule of the configuration in this way, with its points and its error finding. A replacement names a rule that is earlier in the merge order. The policy root can replace each such rule, also a rule of the merge itself, which the merge refuses today.
- The validation run records which targets each scoring rule selected, and the scores read that record. A rule with a part selector that selects no part of a document has no selection for it (owner decision of 2026-12-08). A finding names its part when it has one (`add-resource-read-model`), and a score takes the points from that part.
- A finding of a scoring rule on a document that the rule did not select makes that document a target of the rule, and the document loses the points. This is a step after the record of validation (owner decisions of 2026-12-07 and 2026-12-08).
- A finding of a rule of the merge itself, such as `rego-classifier-failed`, stays visible and counts for the `Error Findings` gate. It never takes points, whatever its weight (owner decision of 2026-12-08).
- A built-in profile that a bundle layer or `--use` names is product code for each layer, and its facts have the origin `BuiltIn` (owner decision of 2026-12-08). A bundle that names such a profile can change the score of a rule of the policy root for its documents.
- `kb validate` gives a document of a live change the same containment fact as the server, so a rule that selects `member-of` gives the same result in the two places.
- A source of the policy root that does not load, and a configuration that the server cannot read or parse, make a rule problem, also in a container with no member, and the `Error Findings` gate fails. A root `index.md` of a bundle that cannot be read gives the plan of the policy root for that bundle and a problem that names the index. A scoring error refuses the whole command, so no reply has a partial score.
- The server reads each configuration file, rule pack and Rego policy of a plan with a bounded read: inside the workspace root, or inside the bundle root for a file that a bundle layer names, a regular file, at most 2 MiB. The server reads only the committed project configuration files of the workspace, and not the local override file `mission-control.local.toml`, the user file, the system file or the variables of the environment (owner decisions of 2026-12-07). So each person gets the same score. A personal setting can make a `kb validate` result different from the `Scoring` tab, and the rubric of the tab says that the score uses only the committed project configuration files.
- **BREAKING**: `mission-control kb validate` uses the limits of the server for the size, the file type and the admission of the sources of the bundle layers and of the policy root, before it reads and compiles a source (owner decision of 2026-12-08). It refuses a rule pack or a Rego policy of a bundle layer whose real path is outside the bundle root, a source that a project file names outside the workspace root, a file that is not a regular file or is larger than 2 MiB, and, with the admission limits of `add-rego-classifier-tier`, a pack larger than 256 KiB. The two requirement checks read the requirements of the resource view, so a requirement heading inside a list item or a quote gets no finding.
- **BREAKING**: `mission-control kb validate` gives a rule without the permit for the facts of lower layers the vocabulary of a rule pack or a standalone Rego policy only from the layers that the rule trusts (owner decision of 2026-12-07). A rule of the policy root whose result depended on the vocabulary of a bundle pack now reports the field that the bundle names. Thus a bundle pack with only a vocabulary does not raise a score. A profile of the product, also from `--use`, stays the same for each rule, so `kb validate --use openspec` keeps the findings of today.
- **BREAKING** for a rollback: a pack with the key `weight` does not load in an older release, which drops all the rules of that pack.
- Scores change for a user. A long document gets a higher score than today, and a floor in `.mission-control/workflow.toml` can need a new value. An item with an error finding or a rule problem fails its gates.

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
- A version handshake between the web UI and the server (owner decision of 2026-12-07).
- A cache of scorecards.

## Capabilities

### New Capabilities

- `okf/scoring`: Points, scoring rules, the scores of a part, a resource and a container, grades, scorecards, rule problems and the rubric.

### Modified Capabilities

- `app/scorecards-and-sdlc`: The scorer pipeline goes. The server scores from the rule plan of the workspace, uses the classifier rules of its packs, states the containment facts of the live intent items from their paths, reports each scoring rule that did not run, gives the gates more input, has the command `read_scorecard`, and the UI has the `Scoring` inspector tab.
- `app/resource-views`: `Classifiers of the server` includes each classifier of the rule plan of the document.
- `okf/rule-packs`: A pack rule has a weight, and the layers merge weights. The rules of a merge have an order. A replacement names a rule that is earlier in that order, and a more specific layer needs the overridable mark for it, unless the same layer defines the rule. A rule without the permit for the facts of lower layers gets the vocabulary of a pack only from the layers that it trusts, and a profile of the product applies to each rule.
- `okf/openspec`: Two OpenSpec checks get default weights and their scored parts, and the profile gets the rule set `openspec-quality`.
- `cli/configuration`: The `kb` section and the bundle layer accept the key `weight`, as a text or as a number. A bundle layer source must be in the bundle root. A replacement is one of the changes that the stricter-only layers refuse.
- `okf/rego-rules`: A standalone Rego rule replaces a rule only with the same permit.
- `cli/kb-validate`: `kb validate` gives a document of a live change the containment fact, a rule of the policy root without the permit does not use the vocabulary of a bundle pack, and the command reads its policy files with the limits of the server.
- `cli/kb-rules`: `kb rules show` prints no replaced rule for a refused replacement.
- `contracts/commands`: The command `read_scorecard`, with the fingerprint and the rule problems, and the wire form of scores and points.

## Tracking

- Bead `moonbase-1g5.3` tracks the planning artifacts of this change.
- Epic `moonbase-1g5` tracks the campaign.
- The task groups get their own issues when the tasks are approved.

## Impact

- `moonrockz/okf`: a new package `pkgs/okf/scoring`, on four targets, without I/O. The root package gets the type for points. A new dependency on `moonrockz/numerics`. The dependency on `moonrockz/resource` comes from the change `add-resource-read-model`. `pkgs/okf/packs` gets the weight of a rule in the pack format and in the merge. `pkgs/okf/openspec` gets default weights, the function for the scored parts of two checks and the rule set `openspec-quality`. `pkgs/okf/packs` also gets the decoder of the `kb` settings and the type `RuleSourceRef`, which move from the CLI packages.
- `moonrockz/mission-control-contracts`: a new dependency on `moonrockz/numerics`, the command `read_scorecard`, and the breaking change to the SDLC wire types.
- `moonrockz/mission-control-server`: the rule plan of a workspace, each classifier of the plan in each resource view, the function that gives the live intent item of a path, the containment facts, the dictionary hygiene rules, the rule problems, the new gate input, the operation for `read_scorecard`, and the removal of the scorer pipeline.
- `moonrockz/mission-control-cli`: the key `weight` in the `kb` settings. The settings of the rule plan move to `pkgs/okf/packs`, so the server can also use them. The move does not change the behavior of the CLI.
- `moonrockz/mission-control-web`: a new dependency on `moonrockz/numerics`, the `Scoring` inspector tab, the new wire types in each place that shows a score, the notice for a reply that the UI cannot decode, and the removal of the grade bands. `pkgs/server/ui/bundle.mbt` changes with it.
- `moonrockz/mission-control-tests`: laws for points, the merge of weights, the replacements, the scores, the rule problems and the digest, and acceptance scenarios for the worked example and for each case of the adversarial review.
- `moonrockz/numerics` and `moonrockz/resource`: used, with the API that `add-numerics-decimal` and `add-resource-read-model` give them. No change to their API.
- `moonrockz/rego`: used for the gates. No change to its API.
- Dependencies between changes: this change needs `add-numerics-decimal` and `add-resource-read-model`. The requirement `Classifiers of the server` of `app/resource-views` gets a MODIFIED block in this change on the integration branch of wave B, after the pull request of wave A archives `add-resource-read-model`, because that change creates the capability.
- The pack format and the `kb` settings get the key `weight`. No data moves. `.mission-control/workflow.toml` keeps its integer floor.
