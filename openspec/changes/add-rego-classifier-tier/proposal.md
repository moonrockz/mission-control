# Proposal

## Why

Two parsers read each OpenSpec file, and they do not agree. `parse_spec` in `moonrockz/okf` is the parser that `kb validate` uses. The server has a second parser for Plan, Build and Review. The change `add-resource-read-model` gives each document one read model, and a comparison test proves that a projection of that model is equal to the result of `parse_spec`. The two parsers stay in that change, because two parts of an OpenSpec file are not facts of the read model: the pairs of a `RENAMED Requirements` section and the tasks of a `tasks.md`. A pair needs the line before it, and a pattern sees one part at a time. The projection of that change reads the pairs from the text with code.

Example: a spec delta has the lines `- FROM: Old name`, `- FROM: Legacy export` and `- TO: New export`. The first line has no pair, and the two other lines are one rename. `kb validate` reports `openspec-rename-incomplete` for `Old name`. The server reads the same file, finds no `### Requirement:` heading, and records the diagnostic "Spec delta contains no parsed requirements". The same file also has `## added requirements` in lower case. `kb validate` reads that section. Review shows nothing for it.

This change adds the third tier of classifiers, a classifier rule in Rego, which can read the parts of a resource in their order. With that tier the read model has all of an OpenSpec file, and the two parsers can go.

## What Changes

- A classifier can be a Rego rule. It has the two forms that a Rego check has: a `rego` key in a classifier rule of a YAML rule pack, and a rule in a standalone `.rego` policy file with `custom.okf.classifier` in its `# METADATA`.
- A Rego classifier gets one resource as its input: the parts of the outline in their order, the lines of the text, and the facts of the classifiers before it that its rule layer trusts. It returns facts about a part or about a range of text in a part. It reads no path, no other resource and no clock, so equal text gives equal facts.
- A Rego classifier runs at its place in its rule source, in the one pass of `add-resource-read-model`: a classifier rule of a pack in the order of the pack, and the classifiers of a policy file in the order of their lines. It reads the facts of each classifier before it.
- A Rego classifier that fails gives none of its facts for that resource. The facts of each other classifier stay. The view gets one fact with the key `classifier-problem`, and validation reports the error finding `rego-classifier-failed` with the name of the classifier. The finding uses no trust test, and a layer below the policy root cannot turn it off, so a failed classifier of a bundle is reported.
- Rego classifiers use the rule layers of the rule plan as the pattern classifiers do. A layer can add a classifier, and a classifier of a bundle layer applies only to the documents of that bundle. No layer can turn off or replace a classifier, and a classifier has no severity. The design says what the stricter-only rule means for a classifier.
- Each fact of a Rego classifier has the origin of the rule layer of its pack or of its policy file, as decision TRUST-1 of `add-resource-read-model` says. The facts of the built-in classifiers have the built-in origin, and a classifier cannot state an origin in its output. A rule of a higher layer does not count a fact of a lower layer, so a bundle cannot satisfy a check of the policy root with a classifier of its own.
- The `openspec` profile gets two built-in Rego classifiers: `openspec-renames` for the pairs of a `RENAMED Requirements` section, and `openspec-tasks` for the task lines of a `tasks.md`. The profile makes its renames and its tasks from their facts. A native Requirement concept and a native Scenario concept also get a view.
- The typed views of the `openspec` profile (`SpecModel`, `Requirement`, `Scenario`, `DeltaSection`, `Rename`, `Task`, `TaskGroup`) stay. Each of them is a projection of the resource view. Each caller of `parse_spec` and `parse_tasks` reads the projection.
- The OpenSpec adapter of the server makes its requirement deltas and its task items from the same projection. Plan, Build and Review then show what `kb validate` reads. The design lists each result that changes for a user.
- **BREAKING**: `parse_spec` and `parse_tasks` go from the public API of `moonrockz/okf/openspec`. `extract_requirements` and `extract_tasks` go from the server. They go only after the comparison test passes with the renames and the tasks.
- The web UI keeps no reader of its own for an OpenSpec file. `is_requirements_section_heading` in `apps/web/ui/markdown_view.mbt`, which holds the names of the requirement sections, goes. `split_spec_narrative_sections` goes, or it gets its sections from the view when Review still calls it after `add-resource-read-model`. `infer_fallback_pattern` and `analyze_requirement_text` go when a part of them is still there after that change. `split_md_sections` stays: it knows no format, and the Structured mode of the Knowledge Base reader and the comment marks use it. Each card keeps its add-comment control, its composer, its marks and its pins.

Out of scope:

- Scores, weights, points and the rubric (`score-resources-from-facts`).
- Word documents and other formats (`add-docx-format-adapter`).
- A new OpenSpec check, and a change to what a current OpenSpec check reports for a file.
- A fact about a full resource from a Rego classifier rule. The type of a document comes from its frontmatter or from a profile, as in `add-resource-read-model`. Only the library gives such a fact, for a failure.
- A Rego classifier that reads a second resource, the links of the knowledge, or the time. A rule about more than one document stays a check.
- Rego classifiers from the rule packs of a workspace in the server. The server uses the built-in classifiers, as in `add-resource-read-model`. The library and `kb validate` use the classifiers of each pack and each policy file.
- A card for a rename in Review. The wire type has no field for the old name of a requirement.
- A change to the wire types `WirePacketDocument`, `WireRequirementDelta`, `WireScenario` and `WireTaskItem`. The fields `requirements` and `tasks` of the document payload stay, with values from the projection.
- A new built-in function of Rego, and a classifier in the OPA Wasm form of a policy.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `okf/rego-rules`: A classifier rule in Rego, in a YAML rule pack and in a standalone policy file, with its input, its output, the origin of its facts, its order, its failure rule and its layers. The requirement `Standalone Rego policy rule source via METADATA` changes: a policy file that exports only classifiers is valid.
- `okf/openspec`: The structured view is a projection of the resource view, with no line parser, also for native concepts. The profile gets the Rego classifiers `openspec-renames` and `openspec-tasks`. The projection reads only the facts with the built-in origin and the facts of the resource itself.
- `app/openspec-adapter`: The server makes requirement deltas and task items from the OpenSpec projection, and no longer from a parser of its own.

The cleanup of the web UI adds no requirement. The requirements of `app/resource-views` in `add-resource-read-model`, and of `app/comments` and `app/knowledge-base` in the main specs, say what the UI shows.

## Tracking

- Change: `moonbase-1g5.4`, in the campaign epic `moonbase-1g5`.
- The task groups get their own issues when the tasks are approved.

## Impact

- `moonrockz/okf`: `moonrockz/okf/packs` reads the `rego` key of a classifier rule and the key `custom.okf.classifier` of a policy file, and it runs the Rego classifiers. `moonrockz/okf/openspec` gets the two Rego classifiers and the projections of renames and tasks, and it loses `parse_spec` and `parse_tasks`. This is a breaking change of its public API. `moonrockz/okf/openspec` gets an import of the package that runs classifiers.
- `moonrockz/mission-control-server`: `pkgs/server/core/openspec_adapter.mbt` maps the OpenSpec projection to the types of `moonrockz/intent`. `extract_requirements`, `extract_tasks` and their helper functions go. The server already depends on `moonrockz/okf`.
- `moonrockz/mission-control-web`: the functions of the UI that read the section names of an OpenSpec file go. `pkgs/server/ui/bundle.mbt` changes with them. The dependency on `moonrockz/ears` goes when no import is left.
- `moonrockz/mission-control-cli`: no new command and no new option. `kb validate --use` and `kb rules check` accept a policy file that exports only classifiers, because the library does.
- `moonrockz/mission-control-tests`: laws for the Rego tier in `tests/okf-laws/`, scenarios in `tests/okf-acceptance/` and `tests/workspace-acceptance/`, and the comparison of the projection with `parse_spec` and `parse_tasks` in `tests/okf-openspec-acceptance/`, until the parsers go. The comparison reads the real `openspec/` folder, so `mise run validate:openspec` runs it.
- `moonrockz/rego`, `moonrockz/resource`, `moonrockz/intent` and `moonrockz/mission-control-contracts`: used, with no change to their API.
- No file in a workspace changes its format. A current rule pack and a current policy file give the same findings.
- This change needs `add-resource-read-model`. It is the fourth change of the campaign in the order of the archive.
- A user of Plan, Build and Review sees the result of `kb validate` for a file that the two parsers read in different ways. The design has the table of these results.
