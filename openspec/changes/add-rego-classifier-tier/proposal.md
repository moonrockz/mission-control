# Proposal

## Why

Two parsers read each OpenSpec file, and they do not agree. `parse_spec` in `moonrockz/okf` is the parser that `kb validate` uses. The server has a second parser for Plan, Build and Review. The change `add-resource-read-model` gives each document one read model, and a comparison test proves that a projection of that model is equal to the result of `parse_spec`. The two parsers stay in that change, because two parts of an OpenSpec file are not facts of the read model: the pairs of a `RENAMED Requirements` section and the tasks of a `tasks.md`. A pair needs the line before it, and a pattern sees one part at a time. The projection of that change reads the pairs from the text with code.

Example: a spec delta has the lines `- FROM: Old name`, `- FROM: Legacy export` and `- TO: New export`. The first line has no pair, and the two other lines are one rename. `kb validate` reports `openspec-rename-incomplete` for `Old name`. The server reads the same file, finds no `### Requirement:` heading, and records the diagnostic "Spec delta contains no parsed requirements". The same file also has `## added requirements` in lower case. `kb validate` reads that section. Review shows nothing for it.

This change adds the third tier of classifiers, a classifier rule in Rego, which can read the parts of a resource in their order. With that tier the read model has all of an OpenSpec file, and the two parsers can go.

## What Changes

- A classifier can be a Rego rule. It has the two forms that a Rego check has: a `rego` key in a classifier rule of a YAML rule pack, and a rule in a standalone `.rego` policy file with `custom.okf.classifier` in its `# METADATA`.
- A Rego classifier gets one resource as its input: the parts of the outline in their order, the lines of the text, and the facts of the classifiers before it that its rule layer trusts. It returns facts about a part or about a range of text in a part. It reads no other resource and no clock, and its input has no field for a path. The input has the facts from the metadata of the document and the facts of the caller, so equal text and equal facts in the input give equal facts.
- A Rego classifier runs at its place in its rule source, in the one pass of `add-resource-read-model`: a classifier rule of a pack in the order of the pack, and the classifiers of a policy file in the order of their lines. It reads the facts of each classifier before it.
- A Rego classifier that fails gives none of its facts for that resource. The facts of each other classifier stay. The view gets one fact with the key `classifier-problem`, and validation reports the finding `rego-classifier-failed` with the name of the classifier, as an error by default. The finding uses no trust test, and it follows the settings of the policy root: only the policy root can turn it off or change its severity, so a bundle cannot hide a failed classifier of its own. The fact stays in the view in each case, and no classifier of each tier gets it in its input.
- The host sets limits for the Rego classifiers of a view: the steps for one classifier, the total steps for one view, and the size of the output of one classifier. A classifier at a limit fails as each other classifier that fails, with a problem that names the limit, and the pass continues. The output limit grows with the text, 4 fact objects for each line and 4 code points for each code point of the text, so a long task list keeps its tasks. A rule plan also admits at most 256 rule packs and policy files, each of at most 262144 bytes, with at most 128 Rego classifiers. The CLI and the server apply these admission limits before they read or compile a source. No pack, policy file or layer changes a limit.
- The server makes each resource view with the classifiers of the rule plan of the bundle of the document, which `score-resources-from-facts` gives it. The Rego classifiers of the packs and the policy files of a workspace thus run in `kb validate`, in the reader, in the scores and in the OpenSpec adapter, with the same limits.
- Rego classifiers use the rule layers of the rule plan as the pattern classifiers do. A layer can add a classifier, and a classifier of a bundle layer applies only to the documents of that bundle. No layer can turn off or replace a classifier, and a classifier has no severity. The design says what the stricter-only rule means for a classifier.
- Each fact of a Rego classifier has the origin of the rule layer of its pack or of its policy file, as decision TRUST-1 of `add-resource-read-model` says. The facts of the built-in classifiers have the built-in origin, and a classifier cannot state an origin in its output. A rule of a higher layer does not count a fact of a lower layer, so a bundle cannot satisfy a check of the policy root with a classifier of its own. For a rule of a higher layer with no permit, a classifier of a lower layer changes no selected target, no pass or fail result and no severity. Only the note of a finding that names the parts that the rule does not count can change.
- The `openspec` profile gets two built-in Rego classifiers: `openspec-renames` for the pairs of a `RENAMED Requirements` section, and `openspec-tasks` for the task lines of a `tasks.md`. The profile makes its renames and its tasks from their facts. A native Requirement concept and a native Scenario concept also get a view.
- The typed views of the `openspec` profile (`SpecModel`, `Requirement`, `Scenario`, `DeltaSection`, `Rename`, `Task`, `TaskGroup`) stay. Each of them is a projection of the resource view. Each caller of `parse_spec` and `parse_tasks` reads the projection.
- The OpenSpec adapter of the server makes its requirement deltas and its task items from the same projection, with views from the text snapshots that it already has. Plan, Build and Review then show what `kb validate` reads, and a requirement card and a count come from one projection. The design lists each result that changes for a user.
- **BREAKING**: `parse_spec` and `parse_tasks` go from the public API of `moonrockz/okf/openspec`. `extract_requirements` and `extract_tasks` go from the server. They go only after the comparison test passes with the renames and the tasks. The design has the table of the intended differences, with a fixture for each.
- **BREAKING**: `custom.okf.classifier` is a reserved key of a policy file. A rule that has this key and `custom.okf.rule` loaded as a check before, and the library now refuses its file.
- **BREAKING**: `kb validate`, `kb rules check` and the server refuse a rule pack or a policy file of more than 262144 bytes, and each source after the 256th source of a rule plan, also when it has only checks. Such a file loads now.
- **BREAKING**: `rego-classifier-failed` is a reserved rule name, because it is a rule of the merge itself. A current check with that name loads now, and the rule plan refuses it with `rule-override-refused`. The migration is a new name for the check.
- The web UI keeps no reader of its own for an OpenSpec file. `add-resource-read-model` removes `is_requirements_section_heading`, `split_spec_narrative_sections` and the EARS analysis of the UI. This change verifies that none of them is left and removes what is left. `split_md_sections` stays: it knows no format, and the Structured mode of the Knowledge Base reader and the comment marks use it. Each card keeps its add-comment control, its composer, its marks and its pins.

Out of scope:

- Scores, weights, points and the rubric (`score-resources-from-facts`).
- Word documents and other formats (`add-docx-format-adapter`).
- A new OpenSpec check, and a change to what a current OpenSpec check reports for a file.
- A fact about a full resource from a Rego classifier rule. The type of a document comes from its frontmatter or from a profile, as in `add-resource-read-model`. Only the library gives such a fact, for a failure.
- A Rego classifier that reads a second resource, the links of the knowledge, or the time. A rule about more than one document stays a check.
- A card for a rename in Review. The wire type has no field for the old name of a requirement.
- A change to the wire types `WirePacketDocument`, `WireRequirementDelta`, `WireScenario` and `WireTaskItem`. The fields `requirements` and `tasks` of the document payload stay, with values from the projection.
- A new built-in function of Rego, a count of the steps that an evaluation used, and a classifier in the OPA Wasm form of a policy.
- A setting of a workspace that changes a host limit.
- A memory limit for one evaluation of a Rego classifier, which needs a separate process (issue `moonbase-t06`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `okf/classifiers`: The requirement `Classifier rules in packs` changes: a classifier rule in a pack has either a part pattern with `assert` or a Rego module under `rego`.
- `okf/rego-rules`: A classifier rule in Rego, in a YAML rule pack and in a standalone policy file, with its input, its output, the origin of its facts, its order, its failure rule, its host limits and its layers. The requirement `Standalone Rego policy rule source via METADATA` changes: a policy file that exports only classifiers is valid.
- `cli/kb-rules`: The requirement `Rule pack check` changes: a policy file with only classifiers is valid, and a rule that is a check and a classifier is an error.
- `okf/openspec`: The structured view is a projection of the resource view, with no line parser, also for native concepts. The profile gets the Rego classifiers `openspec-renames` and `openspec-tasks`. The projection reads only the facts with the built-in origin and the facts of the resource itself.
- `app/openspec-adapter`: The server makes requirement deltas and task items from the OpenSpec projection, and no longer from a parser of its own. It makes each view from the text snapshot of the document, with the classifiers of the rule plan and the host limits.

The cleanup of the web UI adds no requirement. The requirements of `app/resource-views` in `add-resource-read-model`, and of `app/comments` and `app/knowledge-base` in the main specs, say what the UI shows.

## Tracking

- Change: `moonbase-1g5.4`, in the campaign epic `moonbase-1g5`.
- The task groups get their own issues when the tasks are approved.

## Impact

- `moonrockz/okf`: `moonrockz/okf/packs` reads the `rego` key of a classifier rule and the key `custom.okf.classifier` of a policy file, and it runs the Rego classifiers with the host limits of its caller. `moonrockz/okf/openspec` gets the two Rego classifiers and the projections of renames and tasks, and it loses `parse_spec` and `parse_tasks`. This is a breaking change of its public API. `moonrockz/okf/openspec` gets an import of the package that runs classifiers.
- `moonrockz/mission-control-server`: `pkgs/server/core/openspec_adapter.mbt` maps the OpenSpec projection to the types of `moonrockz/intent`, with views from the pure view function of the server. `extract_requirements`, `extract_tasks` and their helper functions go. The views of the server run the Rego classifiers of the rule plan of the workspace. The server already depends on `moonrockz/okf`.
- `moonrockz/mission-control-web`: `add-resource-read-model` removes the functions of the UI that read an OpenSpec file. This change removes each one that is left, and `pkgs/server/ui/bundle.mbt` changes when it does.
- `moonrockz/mission-control-cli`: no new command and no new option. `kb validate --use` and `kb rules check` accept a policy file that exports only classifiers, and refuse a rule that is a check and a classifier, because the library does. `kb validate` uses the default host limits.
- `moonrockz/mission-control-tests`: laws for the Rego tier in `tests/okf-laws/`, scenarios in `tests/okf-acceptance/` and `tests/workspace-acceptance/`, and the comparison of the projection with `parse_spec` and `parse_tasks` in `tests/okf-openspec-acceptance/`, until the parsers go. The comparison reads the real `openspec/` folder, so `mise run validate:openspec` runs it.
- `moonrockz/rego`, `moonrockz/resource`, `moonrockz/intent` and `moonrockz/mission-control-contracts`: used, with no change to their API.
- The format of a policy file changes in one way: the key `custom.okf.classifier` is reserved. A policy file without that key and with no check named `rego-classifier-failed`, and a current rule pack, give the same findings when the rule plan is inside the admission limits. The design has the table of the three cases of a file with the key, and the guides name the first version that reads it.
- This change needs `add-resource-read-model` and the rule plan of the server of `score-resources-from-facts`. It archives after `score-resources-from-facts`, as the last change of wave B.
- A user of Plan, Build and Review sees the result of `kb validate` for a file that the two parsers read in different ways. The design has the table of these results.
