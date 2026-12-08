# Design

## Context

See [proposal.md](proposal.md) for the reason. This section has the facts that the decisions use.

Observed in the code:

- `parse_spec` (`pkgs/okf/openspec/model.mbt:280`) and `parse_tasks` (`:476`) are public. They have seven call sites, all in `pkgs/okf/openspec` (PROJ-1), and three more in the tests of that package.
- In a `RENAMED` delta, `parse_spec` trims spaces, tabs and hyphens from a line, reads `FROM:` or `TO:`, and takes the name with `requirement_name` (`:216`). A `FROM:` line closes a `FROM:` line that waits. A `TO:` line pairs with the `FROM:` line that waits. One value, `pending_from`, holds the state between two lines.
- `parse_tasks` accepts `- [` and `* [`, with one character of any kind as the mark. The number is the first word when `TaskNumber` (`types.mbt`) accepts it. It counts UTF-16 code units, so an emoji is two characters (`model.mbt:484`), and only a space ends the number (`:492`). `parse_spec` does not end a delta section at a heading of level 1 (`:400`), and it reads a rename line in each line that it gets (`:407`).
- The profile gives the parsers the lines of `Document::prose_lines()`, which leaves out the lines of a fenced code block that starts with three backticks or three tildes (`pkgs/okf/index_doc.mbt:167`). It keeps the lines of an indented code block. A direct call of a parser with all the lines thus reads a fenced block, and `kb validate` does not (TEST-1).
- `check_scenario_headings` (`pkgs/okf/openspec/checks.mbt:91`) reads `prose_lines()` with no parser. It reports a scenario heading that is not of level 4, a list item that starts with `Scenario:` and a line that starts with `**Scenario` (PROJ-1).
- The server has its own readers, `extract_requirements` (`pkgs/server/core/openspec_adapter.mbt:249`) and `extract_tasks` (`:375`). They are private, they read raw lines, and they do not agree with `parse_spec` (ADP-1).
- A Rego check has two forms (`pkgs/okf/packs/pack.mbt:640`, `rego_policy.mbt:243`). `eval_rego_rule_issues` (`rego_input.mbt:403`) gives the engine the clock of the validation and a step budget. The default budget is 100000 steps (`pkgs/rego/vm/budget.mbt:60`). `@vm.EngineOptions` has `with_clock`, `with_random_seed` and `with_step_budget`, and `count` of a text counts code points (`pkgs/rego/builtins/core.mbt:17`).
- A policy sets its own step budget, a positive 32-bit number (`pkgs/okf/packs/rego_policy.mbt:351`, `pack.mbt:653`). The VM stops an evaluation at that number with `BudgetExceeded` (`pkgs/rego/vm/budget.mbt:22`), and `@vm.eval_rule` gives no count of the steps that an evaluation used. The host has no limit of its own.
- `Merge::add` refuses a second rule with a name that the plan already has, with `rule-override-refused` (`pkgs/okf/packs/layers.mbt:326`). The rules of the merge itself go into the plan before the sources. A check of a policy file with the name of a new rule of the merge itself thus stops (FMT-1).
- The reader of a policy file ignores a key of `custom.okf` that it does not know. A rule with `custom.okf.rule` and `custom.okf.classifier` loads now as one check, and a file with only `custom.okf.classifier` is refused (FMT-1).
- `IntentAdapter::project` is pure and gets the collected pairs of a path and a text (`pkgs/intent/adapter.mbt:13`). The walk of the server reads each Markdown file one time, with a cap of 1 MiB (`pkgs/server/core/openspec_adapter.mbt:773`).
- A native Scenario concept gets its name from the frontmatter field `scenario`, or from the display title of the document, and its line from the field `scenario` or the field `requirement` (`pkgs/okf/openspec/profile.mbt:310`, `:313`). The profile derives the fields `change` and `capability` from the path (`:69`).
- `pkgs/okf/packs` does not import `pkgs/okf/openspec`, so `openspec` can import `packs`.
- The rule plan has three kinds of layer, from the broadest to the most specific: `PolicyRoot`, `BundleLayer` and `CommandLine` (`pkgs/okf/packs/layers.mbt:4`). `RulePlan::merge` adds the sources of the policy root and then the sources of each layer (`:504`, `:521`). `policy_rules` (`:197`) lists the rules of the merge itself. A layer below the policy root that changes one of them or turns it off gets `rule-override-refused` (`:438`, `:456`).
- The Structured mode of Review draws a specification that has requirements in three parts (`apps/web/review/live.mbt:299`, `:807`): the section cards before the requirements, the requirement cards from the field `requirements` of the payload (`render_structured_spec_requirements`, `apps/web/review/ears_view.mbt:423`), and the section cards after them. `split_spec_narrative_sections` (`apps/web/ui/markdown_view.mbt:481`) makes the two groups of cards with the five section names of `is_requirements_section_heading` (`:467`). `analyze_requirement_text` (`ears_view.mbt:78`) parses EARS in the UI.
- `split_md_sections` (`apps/web/ui/markdown_view.mbt:425`) gives each section its title line and the line span of each block. `@ui.render_md_structured` (`:823`) uses it for Review and for the Structured mode of the Knowledge Base reader (`apps/web/knowledge/kb_live.mbt:1303`). The add-comment controls, the composers, the marks and the pins of `app/comments` are on these section cards.

Assumptions about `add-resource-read-model` and `score-resources-from-facts`, which are not built. The owner decisions of 2026-12-07, after the adversarial reviews, changed A1, A4 and A5 and added A9 and A10. The round 2 review of the same date added A11. Task 1.2 checks each of them against the code:

- A1. The classifier contract gives a classifier the classifier input and gets a read-only list of facts. A fact has a target, a key and a value, and no origin. The contract has no result for an error (its CLS-1). The wrapper of TIER-5 uses `ClassifierInput::without_key(key)` of `add-resource-read-model`, which gives a copy of a classifier input without the facts of that key and does not change the input. Task 1.2 checks it, and a test of task 2.3 outside the view package calls it and gives the copy to an unchanged classifier in code.
- A2. A profile gives its classifiers with a method `classifiers`. The `openspec` profile makes a part of them from a rule pack that is text in its package (its OSP-1).
- A3. `SpecModel::of_view(view, text, dialects)`, with the dialects of the profile, which include the project lexicon, gives the type that `parse_spec` returns, and it reads the rename lines from the text with code (its OSP-2).
- A4. The server has a pure function that makes a view from a text snapshot and a prepared context: the classifiers, the lexicon and the facts of the caller. The command `read_resource_view` and the intent adapter call it. The shell reads the lexicon, the plan and the bindings (its SRV-1).
- A5. After that change, the web UI has no EARS analysis, no `is_requirements_section_heading` and no `split_spec_narrative_sections`. Only `split_md_sections` stays, for a document without a view. The requirement cards and the scenario cards of Review come from the structured content of the built-in profile, and not from each part of the type `Requirement` (its UI-1).
- A6. A range has an inclusive start and an exclusive end, in code points of the text of the resource.
- A7. Its decision TRUST-1, which was written at the same time as this design. Each fact of a view has an origin: a rule layer, the resource itself or built-in code. The view builder gives a fact the origin of the place of its classifier in the rule plan, and a classifier cannot state one. A rule counts a fact only when its layer trusts the origin: its own layer, a higher layer, the resource itself or built-in code. The classifier input has only the facts that the layer of the classifier trusts, and a view keeps each fact with its origin. This design uses the id of that decision and none of its type names.
- A8. TRUST-1 gives a classifier and a projection of a built-in profile only the facts with the built-in origin and the facts of the resource itself (LAYER-1 has the reason).
- A9. The server has a rule plan for each bundle of a workspace, and it makes each view with the classifiers of that plan. A document outside each bundle gets the plan of the policy root (SRV-1 of `score-resources-from-facts`, which lands in wave B before this change).
- A10. The frontmatter block of a Markdown document is in no part, an outline can have no part, and a part can have a selector in a named scheme and no range of the text. The facts about the full resource have the fields that a profile derives from the path, and the facts that the caller gives.
- A11. The range of a list part starts at the marker of its first item. A list item starts after its marker (the read model says this), so the list is the deepest part that holds the full line of an item. If a list starts after the marker too, the deepest part is the section, and only the part keys of the worked example change. Task 2.3 makes the keys and the ranges of each fixture with the Markdown provider.

## Goals / Non-Goals

**Goals:**

- One reader of an OpenSpec file. `kb validate`, the server and the web UI get their answer from the resource view.
- A team can write a classifier that needs more than one part, with no MoonBit code.
- A Rego classifier is a pure function of one text and of the facts in its input. A failure of one classifier takes away no fact of a different classifier.
- The host, and not a policy, sets the bound on the work of the Rego classifiers of a view.
- The parsers go only after a test proves that the view gives the same result.

**Non-Goals:**

- A query language over views. A Rego classifier gives facts, and a rule about facts stays a check.
- A faster Rego engine, and classifiers in the OPA Wasm form of a policy.
- A memory limit for one evaluation of a Rego classifier. It needs a separate process, and issue `moonbase-t06` tracks it.

## Decisions

The worked example is the spec delta `openspec/changes/add-thing/specs/app/gates/spec.md` of `add-resource-read-model`. Ana adds a section to it:

| Line | Text | Range | Part |
| --- | --- | --- | --- |
| 21 | `## RENAMED Requirements` | 413 to 436 | section `0.1` |
| 22 | `- FROM: Old name` | 437 to 453 | list `0.1.0`. Its item `0.1.0.0` starts at 439, after `- ` |
| 23 | `- FROM: Legacy export` | 454 to 475 | list `0.1.0`. Its item `0.1.0.1` starts at 456 |
| 24 | `- TO: New export` | 476 to 492 | list `0.1.0`. Its item `0.1.0.2` starts at 478 |

The Part column is the deepest part that holds the full line (A11).

The pattern rule of the profile gives the part `0.1` the facts `type: Delta Section` and `operation: RENAMED`. No pattern can pair line 23 with line 24, because a pattern sees one part. [Path of an OpenSpec file](#path-of-an-openspec-file) shows where the Rego tier is.

#### Path of an OpenSpec file

```mermaid
flowchart LR
  T["Text of the file"] --> P["Markdown provider: outline"]
  P --> C1["Pack of the profile: pattern rules, then openspec-renames and openspec-tasks"]
  C1 --> C2["Classifiers in code: clauses, EARS"]
  C2 --> V["Resource view"]
  V --> J["Projection: SpecModel, TaskGroup"]
  J --> K["OpenSpec checks of kb validate"]
  J --> A["OpenSpec adapter of the server"]
  A --> W["Document payload: requirements, tasks"]
  V --> U["Structured mode of the web UI"]
  W --> U
```

### TIER-1. A Rego classifier has the two forms of a Rego check

```yaml
classify:
  - name: runbook-warning
    in: { type: Runbook }
    rego: |
      package runbook
      facts contains {"part": p.key, "key": "type", "value": "Warning"} if {
        some p in input.parts
        p.kind == "quote"
        some l in input.lines
        l.number == p.first_line
        startswith(l.text, "> Warning")
      }
```

```rego
# METADATA
# custom:
#   okf:
#     classifier: decision-risk
#     budget: 200000
facts contains fact if { ... }
```

- In a pack, `rego` takes the place of `match` and `assert`. Its value is the text of a module, or a mapping with `module`, `rule` (default `facts`) and `budget`, as for a Rego check. `in` selects the documents, and the name follows the name rule of `add-resource-read-model`.
- In a policy file, `custom.okf.classifier` gives the name. `severity`, `overridable` and `replaces` are an error there (LAYER-1). A file with only classifiers is valid, so one scenario of `okf/rego-rules` changes.
- The module compiles one time, at the parse. An error names the rule and the line, with `PackError` and `InvalidRego`.

Alternative: a new file type for classifiers. The two forms are in the code, authors know them, and the layers read them.

### FMT-1. The key `custom.okf.classifier` is reserved from this change

The format of a policy file changes for a file that has the key. The first version that reads the key is the version of `moonrockz/okf` that has this change. The release of wave B sets its number, and task 2.7 writes the number into the guides.

| Policy file | Reader before this change | Reader with this change |
| --- | --- | --- |
| One rule with `custom.okf.rule` and `custom.okf.classifier` | Loads one check and ignores the second key | Refuses the file, and the error names the rule and the key |
| A check rule and a separate classifier rule | Loads the check and no classifier, with no message | Loads the check and the classifier |
| Only classifier rules | Refuses the file, because it exports no rule | Loads the classifiers |

The refusal of the first row stays: one rule cannot be a check and a classifier. The owner confirmed the refusal on 2026-12-07 as a breaking item of wave B, and `proposal.md` has its `BREAKING` line. A test of task 2.2 records the middle column with the reader of `main`, before the reader changes, and a second test proves the right column. A pack with the key `rego` in a classifier rule has no silent case, because the pack parser of `add-resource-read-model` refuses an unknown key.

The rule name `rego-classifier-failed` is also reserved from this change, because it is a rule of the merge itself. A current policy file can have a check with that name, and it loads now. With this change, the plan has the rule of the merge before the sources, so `Merge::add` refuses the check with `rule-override-refused`, and the check does not run (Context). This is a breaking item of wave B, and `proposal.md` has its `BREAKING` line. The migration is a new name for the check. A test of task 2.5 runs such a policy file with the plan of `main` and with the new plan.

### TIER-2. The input is one resource: trusted facts, parts, lines and ranges

For the worked example, a Rego classifier of a rule pack of the bundle, which runs after the `openspec` profile, gets this input:

```json
{"resource": {"facts": {"type": ["Spec Delta"]}},
 "parts": [{"key": "0.1", "parent": "0", "kind": "section", "level": 2, "title": "RENAMED Requirements",
            "start": 413, "end": 492, "first_line": 21, "last_line": 24,
            "facts": {"operation": ["RENAMED"], "type": ["Delta Section"]}}],
 "lines": [{"number": 22, "part": "0.1.0", "start": 437, "end": 453, "text": "- FROM: Old name"}],
 "ranges": [{"part": "0.0.0.0", "start": 66, "end": 97, "facts": {"ears-role": ["trigger"]}}]}
```

- The parts are in the order of the outline. `facts` maps each key to the sorted list of its values, so `"Delta Section" in p.facts.type` is a test.
- Each line is in the input one time. The input then grows with the text, not with the depth of the outline. `part` is the key of the deepest part whose range has the full line, so a fact about the range of a line always fits the outline.
- Three keys can be absent (A10). A line in no part, such as a line of a frontmatter block, has no `part`. A part at the top of the outline has no `parent`. A part with a selector in a named scheme has no `start`, `end`, `first_line` and `last_line`. The input has no `null`: a reference to an absent key is undefined in Rego, so a rule body that uses it gives nothing, and `kind_of[l.part]` of REN-1 skips a line in no part.
- The input has no field for the path or the identifier. It has the context facts: `resource.facts` has the fields that a profile derives from the path, such as `change` of a `tasks.md`, and the facts that the caller gives (A10). A view thus depends on the text and on its context facts, and a document that moves to a different change can get different facts. `add-resource-read-model` owns the identity of a classification and the list of the context facts. `score-resources-from-facts` owns the rule that `kb validate` and the server give a classifier the same facts of the caller for a document of a live change, the containment fact of an intent item included, or neither gives it (owner contract of 2026-12-07). This change adds no second rule, and task 5.4 runs a classifier that reads the containment fact through `kb validate`, `read_resource_view` and the scorecard.
- A view also depends on the rule plan, the lexicon and the rest of the total steps. A change of `openspec/ears.yaml` can change the EARS facts that a later Rego classifier reads. The isolation law holds these fixed and changes only the text of an unrelated document (TEST-1).
- The metadata and the types of a document come from the profiles. A profile of the product, such as `openspec`, is product code for each layer, also when only a bundle turns it on, so its facts have the built-in origin and each classifier gets them. A type that the vocabulary of a rule pack defines is in the input only when the layer of the classifier trusts the layer of that pack. The owner decided this on 2026-12-08, after the round 3 review: without the second rule, a classifier of the policy root keeps a type that only a bundle pack defines, and a check of the policy root then selects a part with that fact.
- The input is not the input of a Rego check (`documents`, `bundles`, `links`). A classifier that reads a second document makes the fingerprint of one text insufficient to say that a view is current.
- The engine gets a clock that is fixed at the Unix epoch and a fixed random seed. `time.now_ns()` gives 0.
- The input has only the facts that the layer of the classifier trusts (A7), and a built-in classifier gets only built-in facts and the facts of the resource itself (A8). The input never has the key `classifier-problem` (TIER-5).
- The input does not show the origin of a fact. A classifier gets only facts that its layer trusts, so it needs no origin to decide, and `"Delta Section" in p.facts.type` stays a test. Cost: a classifier of a bundle cannot tell a fact of its own layer from a fact of the policy root with the same key and value.

The facts of the example and three more, in the input of three classifiers. "In" applies when the classifier that made the fact ran before (TIER-4):

| Fact | Origin | `openspec-renames` | Classifier of the policy root | Classifier of the bundle layer |
| --- | --- | --- | --- | --- |
| `type: Spec Delta` about the resource, from the profile | Built-in | In | In | In |
| `operation: RENAMED` about `0.1`, from the pattern rule of the profile | Built-in | In | In | In |
| `status: draft` about the resource, from the frontmatter | The resource itself | In | In | In |
| `owner: Platform` about `0.1`, from a pattern rule of a pack of the policy root | Policy root | Not in | In | In |
| `operation: RENAMED` about a section `Notes`, from a classifier of a pack of the bundle | Bundle layer | Not in | Not in | In |

A classifier of the policy root thus cannot copy a fact of a bundle into a fact of the policy root. When the order of trust is the order of the layers, each classifier before a classifier of a layer is of that layer, of a higher layer or built-in, and the filter removes a fact only for a built-in classifier. The rule stays for each classifier, because the order of the pass and the order of trust are two decisions of `add-resource-read-model`, and the guarantee must not need the two to be equal.

Alternative: the text of each part in the part. A section then repeats the text of its paragraphs, and the input grows with the depth. Alternative: parts only. `parse_spec` also reads a rename line in a paragraph without list marks, and a rule must then split text and count code points. With lines, the rule copies a range.

### TIER-3. The output is a list of fact objects about parts and ranges

`{"part": "0.1.0", "start": 437, "end": 453, "key": "rename-from", "value": "Old name"}` is a fact about a range. Without `start` and `end`, the fact is about the part.

- A value is text. The classification holds a plain literal, and a number has more than one text form.
- A Rego classifier gives no fact about the full resource. The type of a document stays with the frontmatter and the profile, as for a pattern rule.
- The library checks each object before the view builder gets a fact. One fact that does not fit the outline makes the view builder return an error and no view ("Facts fit the outline" of `resource/classification`). A rule of a team must not take the view away.
- A range fact needs a part that has a range of the text and holds the range. A fact about a full line therefore names the part of that line in the input, and not the list item, whose range does not have the marker. The task classifier has the same rule.
- A range fact needs a part that has a range of the text. A fact with no `start` and no `end` about a part with a selector in a named scheme is valid.
- An object has no origin. Each fact gets the origin of the place of its classifier in the rule plan (A7): the layer of the pack or of the policy file, and the built-in origin for `openspec-renames` and `openspec-tasks`, also when a bundle uses the profile. A key `origin` in an object is an unknown key, so the output is not valid and the classifier fails (TIER-5). The library does not drop the key in silence, because an author who writes it expects an effect.

### TIER-4. A Rego classifier runs at its place in its rule source

`add-resource-read-model` runs the classifiers in one pass, in the order of the layers and, in a source, in the order of the source. A Rego classifier rule of a pack runs at its place in `classify`. The Rego classifiers of a policy file run at the place of the file, in the order of their lines. Each reads the facts of the classifiers before it that its layer trusts (TIER-2). In the example, `openspec-renames` is after the pattern rule for delta sections in the pack of the profile, so it finds `operation: RENAMED` on the part `0.1`.

Alternative: all Rego classifiers in a last phase, as an earlier form of the proposal had. A pattern rule then cannot read a fact of a Rego classifier with `inside`, and an author must learn two order rules.

### TIER-5. A failure is a fact, and a classifier gives all of its facts or none

A classifier fails when the engine raises `EvalError` (budget, conflict, builtin, and `DecimalLimit`, which `add-numerics-decimal` adds in the default and the strict mode for a number above the digit limit), when its output is not valid (TIER-3), or at a host limit (LIMIT-1). Then:

- the view has no fact of that classifier for that document. A part of the renames is worse than none, because a `FROM:` line without its `TO:` fact reads as an incomplete rename;
- the full resource gets one fact, for example `classifier-problem: openspec-renames in profile openspec: step budget of 100000 exceeded`. The value names the classifier and its rule source, the path of its pack or policy file as the rule plan names it, or the built-in profile. A name is unique only in one source, so two classifiers with one name in two sources of a bundle give two different values;
- the pass continues with the next classifier.

The failure is a fact because the contract has no result for an error (A1), and a profile gives its classifiers as values of that contract (A2). A second channel does not reach a classifier of a profile. `add-resource-read-model` already records a problem as a fact, with `ears-problem`. The fact stays with the view, so each reader sees the failure: validation reports `rego-classifier-failed`, and the server records a `ParseProblem` diagnostic (ADP-1).

Validation makes the view of each document that a Rego classifier of a pack or of a policy file applies to. The finding then does not depend on a different rule that reads parts. The `openspec` profile makes the view of each of its documents for its checks.

The fact `classifier-problem` has the origin of its classifier, as each other fact of that classifier: the layer of its pack or of its policy file, or the built-in origin. The owner confirmed this on 2026-12-07. A classifier has no way to state an origin (A7), and a special origin for one key gives a lower layer a fact that each layer trusts. The failure is not hidden, because its two readers use no trust test. The finding `rego-classifier-failed` and the `ParseProblem` diagnostic give one result for each origin of the fact that is not the resource itself, so a frontmatter field `classifier-problem` is a field of the document and not a failure. The merge of a classification keeps one fact for equal facts and keeps each origin, so a count of facts is not sufficient: a frontmatter field equal to a problem gives one fact with two origins and one finding, and an equal problem from the policy root and a bundle gives one fact with two origins and two findings. `rego-classifier-failed` joins the rules of the merge itself (`policy_rules`), with the severity error by default.

The finding follows the effective settings of the policy root:

| Settings | Finding for each origin of a fact `classifier-problem` that is not the resource itself |
| --- | --- |
| Default | One error finding |
| The policy root sets a severity for the rule | One finding with that severity |
| The policy root turns the rule off | No finding |
| A bundle layer or the command line turns the rule off or changes its severity | The finding of the policy root, and `rule-override-refused` |

In each row the fact stays in the view. The `ParseProblem` diagnostic of the server reads the fact and not the settings of the rule.

No classifier of each tier gets the fact. `pkgs/okf` gives each classifier of a document to the view builder in a wrapper, and the wrapper removes each fact with the key `classifier-problem` from the classifier input (A1). The keys `in` and `inside` of a classifier rule read that input, so they do not read the fact. The filter is in this one place, and not in the encoder of the Rego input, so it applies to a pattern rule, to a classifier in code and to a Rego classifier. Each classifier after a failure thus gets the same input as without the failure. The view builder of `moonrockz/resource` does not change and knows no key.

Alternative: a list of hidden keys as an argument of the view builder. It changes a requirement of `resource/classification` for one key of one library.

Alternative: raise an error from the view function. One bad rule then stops each check that reads parts. Alternative: the built-in origin for `classifier-problem`. Each layer then trusts a fact that a classifier of a bundle causes, with a value that has text of that classifier, and the view builder of `add-resource-read-model` needs a special case for one key.

### LIMIT-1. The host sets the limits for the Rego classifiers of a view

A policy sets its own budget, and a plan can have many classifiers for each document (Context). The owner decided on 2026-12-07 that the host sets the bound. The caller of the library gives the limits when it makes the classifiers of a rule plan, and the library has the defaults. For the output, the caller gives two bases, and each limit grows with the text from its base, so the value of the caller is a floor and not a ceiling. `kb validate` and the server use the defaults. No key of a pack, of a policy file or of a layer changes a limit.

| Limit | Default | The classifier fails when | Value of `classifier-problem` | What continues |
| --- | --- | --- | --- | --- |
| Steps for one classifier | 1000000 | An evaluation needs more steps than the effective budget, which is the lower of its own budget and the limit | `<name> in <source>: step budget of <n> exceeded`, or `<name> in <source>: host limit of <n> steps for one classifier exceeded` when the limit is the lower number | The pass |
| Total steps for one view | 4000000 | The rest of the total is 0, or an evaluation needs more steps than the rest | `<name> in <source>: host limit of <n> steps for one view exceeded` | The pass. Each later Rego classifier of a pack or of a policy file fails in the same way |
| Output of one classifier for one document | The larger of the base of 10000 fact objects and 4 for each line of the text, and the larger of the base of 1048576 code points and 4 for each code point of the text, for the keys and the values of the fact objects | The decoder counts one more | `<name> in <source>: output has more than <n> fact objects`, or `<name> in <source>: output has more than <n> code points` | The pass |

The owner accepted the three defaults on 2026-12-07 as first values, with no measurement behind them. Task 3.4 measures the Rego classifiers of this repository and records the numbers before wave B lands. If the measurement shows that a limit is too low, the limit changes in this design, in the scenario "Default values" and in the code before wave B lands.

- A failure at a limit is a failure of TIER-5: no fact of that classifier, one fact `classifier-problem`, and the view is made. Validation reports the finding, the reply of `read_resource_view` has the fact, and the adapter records a `ParseProblem` diagnostic.
- A budget above the limit is not an error at the load. A pack that loads in `kb validate` must also load in the server.
- The total counts the effective budget of each classifier, and not the steps that the classifier used, because the VM gives no count of used steps (Context). The bound is safe, and a classifier with a large budget takes more of the total than it uses. A classifier that fails also keeps its grant, so a later Rego classifier of a pack or of a policy file can fail at the limit for one view because of it. The isolation law of TEST-1 thus compares a failed classifier with a classifier that gives no fact and takes the same grant, and not with a plan without the classifier. With the defaults, 40 classifiers with the default budget run for one document. The owner accepted on 2026-12-07 that the total counts granted budgets, and not used steps.
- The total is for the Rego classifiers of packs and of policy files. A Rego classifier of a built-in profile has the budget that its profile sets, up to the limit for one classifier, and takes nothing from the total. Without this rule, a classifier of a bundle that runs before the profile uses the total, `openspec-renames` fails, and facts that each layer trusts go (LAYER-1). The classifiers run in the order of the layers, so a classifier takes steps only from the classifiers after it, which are of its own layer or of a lower layer.
- The output limit is a limit on what the library keeps, and the decoder stops at the limit. The owner decided on 2026-12-07 that the limit of fact objects grows with the text: 4 for each line, when that is more than 10000. The round 2 review showed that a task list of 5001 lines needs 10002 facts from `openspec-tasks`, and a flat limit erased the whole list. The two built-in classifiers give at most 2 facts for each line.
- The round 3 review showed that the flat limit of code points erased a supported task list: 5001 tasks with a label of 200 characters are 1035207 bytes, below the read cap of 1 MiB, and their facts have at least 1115223 code points. The owner decided on 2026-12-08 that the limit of code points grows with the text too, and left the factor to this design. The factor is 4 for each code point, with the floor of 1048576: that file then has the limit 4140828. For a task line of `L` code points, `openspec-tasks` gives at most `L + 17` code points (`task-done`, `false`, `task-text` and the label), which is not more than `4 L` for each task line of 6 or more code points. A rename line `- FROM: a` of 9 code points gives at most 22. A supported document thus passes. Task 3.4 tests the shortest task line and the shortest rename line at the limit.
- A step count does not bound the memory of one evaluation in the VM. The owner decided on 2026-12-07 that a memory limit for one evaluation needs a separate process, and issue `moonbase-t06` tracks it. This campaign bounds the work before the evaluation with ADMIT-1 (Risks).

- The step limits and the output limits start after the load, and ADMIT-1 applies before it. Each read of a rule pack or a standalone policy for a rule plan, in the CLI and in the server, goes through the loader of ADMIT-1, with the same limits (owner decision of 2026-12-08). Before the loader, the checks of `score-resources-from-facts` apply: the containment of the real path in the bundle or the workspace that owns the file, where its table of the reads of the CLI requires it, a regular file and at most 2 MiB (owner contract of 2026-12-07). This change owns the loader and its wiring in the two entry points (tasks 2.9 and 5.5), and `score-resources-from-facts` does not wire it a second time.

Alternative: count the used steps. It needs a new function of `moonrockz/rego`, which this change does not change. A later change can add it, and more classifiers then run with the same limits. Alternative: refuse a budget above the limit at the load. A pack is then valid for one host and not for a different host.

### ADMIT-1. The library limits the sources and the classifiers that a plan admits

The owner decided on 2026-12-07 that this campaign adds limits on admission, because the step limits start only after a policy is parsed and compiled, and the problem facts of a used total grow with the number of classifiers. The library sets these limits, and no caller, pack, policy file or layer changes them. It takes the sources in the order of the rule plan:

| Limit | Value | At the limit |
| --- | --- | --- |
| Rule packs and standalone policies in one rule plan | 256 | The loader admits the 256th source and refuses each later source with `rule-pack-invalid`, which names the limit, with no read |
| Text of one rule pack or standalone policy | 262144 bytes | The loader reads and compiles a text of 262144 bytes, and refuses a text of 262145 bytes or more with `rule-pack-invalid`, with no read |
| Rego classifiers of rule packs and standalone policies in one rule plan | 128 | The library refuses the source that goes above the limit, with each rule and each classifier of that source |

- The round 3 review showed that a check at the merge comes after each read and each compilation, and that the CLI reads the sources of the command line before the sources of the bundle. The owner decided on 2026-12-08 that one rule applies in the CLI and the server, before the reads and the compilation. One loader in `pkgs/okf/packs` takes the sources in the order of the plan: the policy root, each bundle layer, then the command line. Each source uses one of the 256 slots, also a refused source, so the loader opens at most 256 sources. It checks the count before it opens a source, the size that the file system gives before it reads the text, and the count of classifiers from the metadata of the source before it compiles the source. The CLI calls it in task 2.9, and the server plan calls it in task 5.5. The checks of containment and of the file type stay the bounded reads of `score-resources-from-facts`, and the limit of 2 MiB for a configuration file stays.
- A source is admitted with all of its rules or not at all, as a source that does not compile. The sources before it stay. A refused source of the policy root is in `RulePlan::failed_root_sources()` of `score-resources-from-facts`, so a scoring gate sees it.
- A source above the size limit is not read, so it has no text and no digest. The rule views of `add-rule-views` show it as "too large", with its path, the limit and the finding.
- The limits change the findings of a current file: `kb validate` refuses a rule pack or a policy file of more than 262144 bytes, and each source after the 256th, also with only checks. This is a breaking item of wave B (`proposal.md`).
- The problem facts of a view are at most 128 from the admitted classifiers of rule packs and policy files, also when the total steps are used, plus one for each Rego classifier of a built-in profile that applies to the document and fails. Task 2.6 checks the two counts apart.
- A built-in profile is code, so its classifiers do not count.
- The values are first values. On 2026-12-07 the project of this repository uses no rule pack and no policy file outside its tests: `git ls-files` finds 26 `.rego` files, all below `pkgs/` and `tests/`. The round 3 review measured the tracked fixtures: the largest standalone policy has 1015 bytes, the largest module of the OPA conformance fixtures has 16535 bytes, and no fixture needs a higher value. Task 3.4 records the numbers with the step limits, and a limit that is too low changes before wave B lands, as for LIMIT-1.

Alternative: a limit for the memory of one evaluation. It needs a separate process for the VM (`moonbase-t06`).

### LAYER-1. A layer adds classifiers and cannot take one away

The stricter-only rule compares the severity of a rule and its on or off state. A classifier has no severity and reports no finding, so the rule does not apply in that form. The rule for a classifier is: the facts only grow. A layer adds classifiers. No layer turns off, replaces or changes a classifier of a different source, and a classifier of a bundle layer applies only to the documents of that bundle. This is the rule of the pattern classifiers, so `replaces` and `overridable` are errors on a Rego classifier. A layer that turns off the name of a classifier gets `rule-override-refused`, as it does now for a name with no active rule.

More facts are not always stricter. A new fact makes a check apply to more parts, which is stricter, but it can also satisfy a `parts` check that has a minimum, which is less strict. TRUST-1 of `add-resource-read-model` closes that way: a fact has the origin of the layer of its classifier (TIER-3), and a rule counts a fact for its selector and for its checks only when its layer trusts that origin. Example: the policy root has a `parts` check that needs one part of the type `Warning` in each runbook, and the bundle `ops` adds the classifier `runbook-warning` of TIER-1. The facts of that classifier have the origin of the bundle layer of `ops`. The check of the policy root does not count them, and it reports each runbook as before, with a note about the part that it does not count.

The claim: a classifier of a rule layer changes no fact that a higher layer trusts. For a rule of a higher layer that has no permit, it thus changes no selected target, no pass or fail result and no severity. The adversarial review of 2026-12-07 attacked the claim, and the owner set its limit: the note of a finding that names the parts that the rule does not count can change, because `add-resource-read-model` requires that note. `score-resources-from-facts` has the same law for the scored parts and the points. What is left:

- The facts of a layer count for the rules of that layer and of each lower layer. This is the direction of the rule plan, in which a higher layer controls a lower one.
- The layer that owns a rule can permit the facts of lower layers for that rule (TRUST-1). The way is then open for that rule, by the decision of its owner. A Rego classifier gets no such permission, because a classifier of the policy root that reads a fact of a bundle makes a fact of the policy root from it. The owner confirmed this on 2026-12-07.
- A classifier of a bundle that fails causes the finding `rego-classifier-failed` for a document of its bundle (TIER-5). One more finding is stricter.
- A classifier of a layer can use the total steps of a view. A Rego classifier after it then fails, and that classifier is of the same layer or of a lower layer (LIMIT-1).
- Each layer trusts the frontmatter of a document, which its author writes, as now.

The claim needs A8, which TRUST-1 now has. With the trust of the layer of its profile, `openspec-renames` reads the last row of the table of TIER-2 and makes rename facts with the built-in origin from the section `Notes`. The projection has the same rule (PROJ-1). Points of attack for the review: a built-in classifier or a classifier in code that reads a fact of a layer, a classifier of a higher layer that runs after a classifier of a lower layer, a fact with an equal target, key and value from two origins, a key for an origin in the output, the fact `classifier-problem`, and the total steps of a view.

### REN-1. The rename classifier pairs lines by their neighbours

"A `FROM:` line waits" is equal to "the rename line before this line is a `FROM:` line", because each `TO:` line and each `FROM:` line ends the wait of the line before it. The state of `parse_spec` becomes a test on the neighbour, and Rego needs no loop. A sketch of the module, which is text in `pkgs/okf/openspec`:

```rego
package openspec.renames
kind_of[p.key] := p.kind if some p in input.parts
rename_lines[s.key] := [e |
  some l in input.lines
  l.number > s.first_line
  l.number <= s.last_line
  kind_of[l.part] != "code-block"
  e := entry(l)
] if {
  some s in input.parts
  renamed(s)
}
renamed(s) if {
  some op in s.facts.operation
  upper(op) == "RENAMED"
}
facts contains fact(e.line, "rename-from", e.name) if {
  some list in rename_lines
  some e in list
  e.side == "from"
}
facts contains fact(e.line, "rename-to", list[i + 1].name) if {
  some list in rename_lines
  some i, e in list
  e.side == "from"
  list[i + 1].side == "to"
}
facts contains fact(e.line, "rename-to", e.name) if {
  some list in rename_lines
  some i, e in list
  e.side == "to"
  not list[i - 1].side == "from"
}
fact(l, key, value) := {"part": l.part, "start": l.start, "end": l.end, "key": key, "value": value}
```

`entry` trims spaces, tabs and hyphens, reads `FROM:` or `TO:`, and takes the name as `requirement_name` does. A line with an empty name is not a rename line. `renamed` is the one place of the module that reads the operation, and it compares with no letter case: the fact `operation` of `add-resource-read-model` can keep the letter case of the heading, and `parse_spec` reads `## renamed requirements`. A section of level 2 ends at the next heading of level 1 or 2, so a pair on two sides of a heading of level 1 is not a pair (TEST-1). For the example:

| Range | Facts | Projection |
| --- | --- | --- |
| Line 22, 437 to 453 | `rename-from: Old name` | Incomplete rename without `TO:`. Validation reports `openspec-rename-incomplete` on line 22 |
| Line 23, 454 to 475 | `rename-from: Legacy export`, `rename-to: New export` | Rename, with line 23 |
| Line 24, 476 to 492 | None | |

A range with the two facts is a rename, and a range with one fact is an incomplete rename. No `type` fact is necessary, and the two facts of a pair are on one target, so two renames with equal names stay apart. The code of `add-resource-read-model` that reads the rename lines from the text goes (A3).

### TASK-1. The task classifier marks lines, and the projection reads the number

`openspec-tasks` gives the range of each task line `task-done` (`true` or `false`) and `task-text` (the text after the mark). The projection takes the number from the first word of `task-text` with `TaskNumber`, and the group from the last section of level 2 that starts before the line. A section of level 2 with no task is a group with no task, as in `parse_tasks`. A character is one code point, and the first word ends at the first space or tab. `parse_tasks` counts code units and reads only a space, so three results change (TEST-1).

The number rule stays in one place, the smart constructor. Cost: no fact `task-number`, so a pack rule cannot select tasks by their number. Alternative: the number rule as a regular expression in the Rego module. Two copies of one rule can then differ.

### PROJ-1. The typed views are projections, and each caller moves

`SpecModel`, `Requirement`, `Scenario`, `DeltaSection`, `Rename`, `Task` and `TaskGroup` keep their fields. `SpecModel::of_view` and a new `task_groups_of_view` are the only way to make them.

| Call site | Now | After |
| --- | --- | --- |
| `profile.mbt:290`, `:364` (`view`, specifications and spec deltas) | `parse_spec(cap, doc.prose_lines())` | `SpecModel::of_view` of the view of the document |
| `profile.mbt:297`, `:318` (native Requirement and Scenario concepts) | `parse_spec` of a made-up heading line and the body | Projection of the view of the concept (PROJ-2) |
| `profile.mbt:357` (`view`, tasks) | `parse_tasks(d.prose_lines())` | `task_groups_of_view` |
| `checks.mbt:39` (`model_of`) for `main_specs` and the checks `openspec-modified-unknown`, `openspec-delta-unknown-capability`, `openspec-rename-incomplete` and `openspec-invalid-name` (`:125`, `:144`, `:176`, `:198`, `:276`) | `parse_spec` | `SpecModel::of_view`. The checks do not change |
| `check_no_scenario` and `check_no_shall` (`checks.mbt:49`, `:73`) | `model_of` | No step of this change. Task 4.1 of `score-resources-from-facts`, which archives before this change, moves the two checks `openspec-requirement-no-scenario` and `openspec-requirement-no-shall` to the projection |
| `ears.mbt:155`, `:169` (`check_not_ears`) | `parse_spec`, `model_of` | The projection of the concept, and `model_of` |
| `checks.mbt:91` (`check_scenario_headings`) | Its own scan of `prose_lines()` | The parts of the view: a section or a heading part of a level other than 4 whose title starts with `Scenario:`, a list item whose text starts with `Scenario:`, and a paragraph whose text starts with `**Scenario`, each at its first line. The finding, its text and its line do not change |
| `openspec_test.mbt:473`, `:547`, `:660` | Call the parsers | Make a view of the same text and call the projection |
| `openspec_adapter.mbt:483`, `:487`, `:538` (server) | `extract_requirements`, `extract_tasks` | ADP-1 |

The projection is code of a built-in profile, so it reads only the facts with the built-in origin and the facts of the resource itself (A8). A classifier of a pack that gives `task-done: true` about a task line changes no task of the projection, and thus no finding of an OpenSpec check and no task item of the server.

The requirement "EARS sentences in the view" of `okf/openspec` stays. The projection gives the EARS requirements and the diagnostics of a requirement from a call to the EARS library with the requirement text that the view marks and the dialects of the profile. The facts hold only the name of a problem, and the finding of `openspec-requirement-not-ears` needs the words. Cost: the EARS parser runs two times for a requirement when a caller makes the view with the EARS classifier and then the projection.

### PROJ-2. A native concept has its own view

A native Requirement concept has no `### Requirement:` heading. Its name is in the frontmatter, and its body is the text and the scenarios. `parse_spec` reads it from a text with a made-up heading line. The profile gets classifier rules for the documents of the types `Requirement` and `Scenario`: a section `Scenario:<name>` of level 4 in a Requirement concept, and the clauses of the body of a Scenario concept. The projection takes the name and its line from the frontmatter, with the rules of `profile.mbt`: a Requirement concept has the name and the line of its field `requirement`. A Scenario concept has the name of its field `scenario`, or the display title of the document, and the line of the field `scenario`, or of the field `requirement`.

The import of this repository does not prove these rules, because it keeps each requirement and each scenario in its specification document. A native bundle that a person wrote, with the concepts in separate files and one Scenario without the field `scenario`, is a fixture of the comparison (TEST-1). The test `export merges native Requirement and Scenario concepts` (`pkgs/okf/openspec/openspec_test.mbt:311`) is its start.

Alternative: a view of the made-up text. Its ranges are not ranges of the document, so a comment or a highlight cannot use them.

### ADP-1. The server adapter maps the projection

The adapter makes the view of each spec delta, each main specification and each task list from the text snapshot that `project` gets, with the pure view function of the server and a prepared context (A4). It maps the projection to the types of `moonrockz/intent`. The shell makes the context one time for a projection: the classifiers of the rule plan of each bundle (A9), the lexicon and the host limits (LIMIT-1). The adapter value holds the context, so the trait `IntentAdapter` does not change. The adapter reads no file and does not call `read_resource_view`, so a view and its payload come from one text, also when the file changes after the walk. In a request that also scores, `score-resources-from-facts` makes each view one time from the same snapshot, and the adapter value gets these views in a lookup of the request. The adapter makes a view itself only for a document with no view in the lookup. A counting classifier proves one evaluation for each document in each request (task 5.1). The walk keeps its cap of 1 MiB.

The views have the facts of the Rego classifiers of the packs and the policy files of the workspace, as in `kb validate`, in the reader and in the scores (owner decision of 2026-12-07). The projection reads only built-in facts (PROJ-1), so a classifier of a workspace changes a payload only through a `ParseProblem` diagnostic when it fails. The wire types do not change, and `sanitize_title_text` stays for a title and a label. `extract_heading_title` and `extract_summary` stay, because they read no structure of OpenSpec.

| Projection | Intent type |
| --- | --- |
| Requirement of a delta section, or of the main list | `RequirementDelta` with the kind of the operation, or `Added` |
| `text` | `text`, with each line break as one space |
| `Scenario` | `ScenarioEntry`. The clauses of one kind are joined with ` AND ` |
| `Task` with a text | `TaskItem(code, label, completed)` |
| Rename | None. The wire has no field |
| Fact `classifier-problem` whose origin is not the resource itself | `IntentDiagnostic` of the kind `ParseProblem`, with no trust test (TIER-5) |

Results that change for a user of Plan, Build and Review. After the change, each line agrees with `kb validate`:

| Text | Now | After |
| --- | --- | --- |
| `## added requirements`, in a different letter case | Its requirements are not read | Read |
| `### Requirement:` below a different heading of level 2, or before the first one | Not read | Read, with the kind `Added` |
| `### Requirement:` with no name | A card with the title `Requirement` | No card. Validation reports the heading |
| A requirement heading or a task line in a fenced code block | Read | Not read |
| `- WHEN ...` with no `**` marks | Read | Not read |
| `- **when** ...` in lower case, and `- **GIVEN** ...` | Not read | Read as a WHEN clause |
| Two `- **WHEN**` items in one scenario | Joined with a space | Joined with ` AND ` |
| `* [x] 2.1 ...`, and `- [~] 2.2 ...` | Not a task | A task. The second is not done |
| `- [ ] 1. Write the docs` | Code `1.` | No code, and the label has `1.` |
| A spec delta with only renames | `EmptySpec` diagnostic | No diagnostic |
| A task line inside an HTML comment (`<!-- ... -->`) | Ignored | Read (agrees with `kb validate`) |
| An inline HTML comment inside a requirement heading | Stripped from title | Kept in title (agrees with `kb validate`) |

The owner decided on 2026-12-07 that only the bold form `- **WHEN** ...` is a scenario clause. On that date, the `spec.md` files below `openspec/` in the working tree of the campaign branch had 7070 clause lines with the bold form, of which 3535 are `WHEN` lines, and no line with the plain form. The command for the bold form is `grep -rihE '^\s*[-*]\s+\*\*(when|then|given|and)\*\*' --include=spec.md openspec | wc -l`.

The list comes from a reading of the two readers. Task 5.2 runs both on this repository and on the fixtures, and adds each difference that the list does not have.

The fields `requirements` and `tasks` of the document payload stay, and the counts of Plan, Build and Review read them. After `add-resource-read-model`, the requirement cards and the scenario cards of Review come from the structured content of the built-in profile (A5). The adapter fills the payload from the same projection, so a card and a count agree:

| Text | Card | Count |
| --- | --- | --- |
| `### Requirement:` with no name | No card | Not counted |
| A section that only a pack of the workspace gives `type: Requirement` and a name | No card. The section card has the tag | Not counted |

### UI-1. The web UI keeps the Markdown split and has no reader of an OpenSpec file

`add-resource-read-model` removes the readers of the format from the UI: `is_requirements_section_heading`, `split_spec_narrative_sections`, the EARS analysis and the dependency on `moonrockz/ears` (A5). This change removes nothing more from the UI, and it decides what that change left open:

- `split_md_sections` stays. It knows no format. The Structured mode of the Knowledge Base reader (`app/knowledge-base`) uses it, the marks and the pins of `app/comments` read its title lines and its block spans, and the requirement "Document without a resource view" of `add-resource-read-model` needs cards from the lines.
- Task 7.1 verifies that no reader of the format is left in `apps/web`, and removes what is left. It accepts that `split_spec_narrative_sections` and its callers are gone.
- Each section card keeps its add-comment control, its composer, its marks and its pins, and each requirement card keeps its add-comment control.

This change has no requirement for `app/ui`. The requirements of `app/resource-views`, `app/comments` and `app/knowledge-base` say what the UI shows.

### TEST-1. Equality first, then recorded views and laws

- Comparison, in `tests/okf-openspec-acceptance/`, which `mise run validate:openspec` runs. For each specification, spec delta and task list below `openspec/` and in the fixtures, the projection is equal to the result of the public profile, which loads the document and calls `parse_spec` and `parse_tasks` with `prose_lines()`, and the OpenSpec checks give equal findings with the two. The test uses the real path of `kb validate` to load a document, and not a direct call of a parser. The condition of `add-resource-read-model` applies (each line with `#` marks is a heading). For a text with a form of the table below, the test requires the difference of the table and not equality, and each row has a fixture that states the two results. The owner approved these differences on 2026-12-07.
- A native bundle that a person wrote is a fixture of the comparison (PROJ-2).
- Laws, in `tests/okf-laws/`. For each list of rename lines, the projection of the facts is equal to a fold with one waiting `FROM:` line. For each list of task lines, the projection is equal to a model of the task rule. A Rego classifier gives equal facts for equal input. The input of each Rego classifier and the view of a document do not change when the text of an unrelated document changes, with the rule plan, the structure provider, the lexicon, the facts of the caller and the host limits fixed. A second test changes the lexicon and expects a different view. A view with a classifier that fails is equal to the view in which that classifier gives no fact and takes the same grant from the total, plus the fact `classifier-problem`, for each sequence of a Rego classifier, a pattern rule and a classifier in code. No output of a Rego rule makes the view builder return an error. The facts of a view that the policy root trusts are equal with and without the Rego classifiers of each lower layer. The input of a Rego classifier has no fact that its layer does not trust, no origin and no key `classifier-problem`. For each list of Rego classifiers and each total, the sum of the effective budgets that the library takes from the total, which has no budget of a built-in profile, is not more than the total, and the facts that a layer trusts do not change when a lower layer uses the total.
- After the removal, the comparison cannot run. The laws keep the rules, and the test keeps the views of the fixtures as recorded values.

Intended differences from `parse_spec` and `parse_tasks`:

| Text | Direct call of the line parser | Public profile (`kb validate`) | Projection |
| --- | --- | --- | --- |
| A rename line in a fenced code block of a `RENAMED` section | A rename line | Not a rename line | Not a rename line |
| A rename line in an indented code block of a `RENAMED` section | A rename line | A rename line | Not a rename line |
| A task line in a fenced code block | A task | No task | No task |
| A task line in an indented code block | A task | A task | No task |
| `level-one-heading`: the line `# Appendix` after `## ADDED Requirements` and before `### Requirement: Save` | `Save` is a requirement of the delta section `ADDED` | The same | The section `Appendix` ends the delta section, and `Save` is in no delta section |
| `FROM:` and `TO:` on two sides of a heading of level 1 | One rename | One rename | An incomplete rename for the `FROM:` line, and nothing for the `TO:` line |
| `- [😀] ab`, an emoji in the check box | No task | No task | A task that is not done |
| `- [ ]😀`, one emoji after the check box | A task with the text `😀` | A task with the text `😀` | No task |
| `- [ ] 1.1`, a tab and `Task` | No number, and the text has `1.1` and the tab | The same | The number `1.1` and the text `Task` |
| `sibling-heading`: the line `### Notes` after the text of the requirement `Save`, then the line `Keep this.` and the scenario `Example` | The text of `Save` has `### Notes` and `Keep this.`, and `Example` is a scenario of `Save` | The same | The section `Notes` ends `Save`, and `Example` is a part of `Notes` and no scenario of `Save` |
| `### Scenario: x` in an indented code block of a specification | Not read | A finding of `check_scenario_headings` | No finding |

A fenced block is thus no difference for `kb validate`: the comparison requires equality for it, and the fixture keeps the result of a direct call as a record. The server has its own reader, and the table of ADP-1 has its results. The owner approved the results of the Projection column on 2026-12-07, and the round 2 review corrected the baseline columns.

`## renamed requirements` in lower case is not a difference: the two read it (REN-1), and it has a fixture.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An assumption A1 to A11 is false | Task 1.2 checks each one before the code. A false assumption changes this design with `openspec-update-change` |
| TRUST-1 was written at the same time as this design, and its names can change | A7 and A8 state what this design needs, and this design names no type of TRUST-1. Task 1.2 checks the two against `add-resource-read-model` and against the code |
| The default budget of 100000 steps is small for a long document | The key `budget`, up to the host limit. The failure is a finding, not silence. Each built-in classifier sets its budget, and a test runs it on a text ten times as long as the longest file below `openspec/` |
| The defaults of LIMIT-1 are too low or too high | Task 3.4 finds the least budget with which each built-in classifier passes, for the longest file below `openspec/` and for the long text, and records the numbers in the issue of its group before wave B lands. A limit that the measurement shows as too low changes before wave B lands (LIMIT-1, owner decision of 2026-12-07) |
| The total counts budgets and not used steps, so a pack with large budgets runs fewer classifiers than it could | The problem names the limit for one view. A later change can count the used steps (LIMIT-1) |
| One evaluation uses much memory in the VM with few steps | Not bounded by this change (issue `moonbase-t06`). ADMIT-1 bounds the sources and the classifiers, the text of a document has a read cap, and the output limit bounds what the library keeps |
| A policy file that has the key `custom.okf.classifier` now changes its result | FMT-1 has each case, the guides name the key and the first version, and `pkgs/okf/README.md` names the breaking case |
| A view for each spec file costs more than the line readers of the server, and the views now run the Rego classifiers of the workspace | Task 5.3 measures the load of this repository before and after and records the times. The server makes one view for a text and uses it for the payload and for the score (A9), and LIMIT-1 bounds the steps of each view |
| A bundle layer adds a classifier whose facts satisfy a `parts` check of the policy root | TRUST-1 closes this way: the check does not count a fact with the origin of a bundle layer. LAYER-1 has the claim, its limit and what is left |
| A built-in classifier or a projection reads a fact of a layer and makes a trusted result from it | A8, with the requirements "Rego classifier trusted input" and "OpenSpec projection and the origin of a fact". `add-resource-read-model` has the same rule for its classifiers in code and for `SpecModel::of_view` |
| A current policy file has a check with the name `rego-classifier-failed` | FMT-1: the plan refuses it with `rule-override-refused`, the guides and `pkgs/okf/README.md` name the breaking case, and the migration is a new name |
| A document has the frontmatter field `classifier-problem` | The field has the origin of the resource itself, so it gives no finding and no diagnostic (TIER-5). The guide names the key as reserved |
| The outline and `prose_lines()` do not agree for a text | The comparison lists each such text and its count. A new kind of difference stops the removal (Migration Plan) |
| The UI cleanup breaks an add-comment control, a composer, a mark or a pin of `app/comments` on a card of a specification | The cards stay cards of `render_md_section_cards`, with the same `card_comments` and `marks` values. Task 7.1 has a test for a composer and a mark on a section card of a specification, and task 8.1 checks the two in the browser |
| A user has scenarios with `- WHEN` and no `**` marks | Review shows empty clauses for them. The table of ADP-1 and the changelog say this. The owner decided on 2026-12-07 that only the bold form is a clause |

## Migration Plan

Each step is one or more commits on the working branch, and each step passes its tests before the next starts.

1. The Rego tier in `pkgs/okf/packs`, with the host limits and its laws. A rule plan that has a Rego classifier runs it, in `kb validate` and in the server plan.
2. `openspec-renames`, `openspec-tasks` and the projections. The comparison of TEST-1 runs with renames, tasks, native concepts and findings. The parsers are the reference and all callers still use them.
3. The callers in `pkgs/okf/openspec` move to the projection (PROJ-1). The findings are equal.
4. The server adapter maps the projection of views from text snapshots (ADP-1). A test in `pkgs/server/core` compares the new result with `extract_requirements` and `extract_tasks`, and accepts only the differences of the table.
5. `parse_spec`, `parse_tasks`, `extract_requirements`, `extract_tasks` and the comparison go. The test records the views. The UI cleanup, the bundle and the documents follow.

A comparison failure. When step 2, 3 or 4 finds a difference that the design does not list, step 5 does not start. If the parser is correct, correct the classifier or the projection. If the view is correct, add the case to the list with a fixture and update this design. A difference that changes what a user sees needs the decision of the owner. Steps 1 to 3 change no result for a user, so they can merge into the integration branch while step 5 waits.

Rollback before the landing. Steps 1 to 4 remove nothing, so a revert of the commits of a step, in the reverse order of the steps, is sufficient. A revert of step 5 gives the parsers back.

Rollback after the landing. The integration pull request of wave B is one squashed commit, so each rollback is a new pull request that applies the reverse of the commits of the steps from the working branch. Keep the working branch until the next release for this purpose. A rollback has one of two meanings:

| Meaning | Steps to reverse, in this order | State after it |
| --- | --- | --- |
| Give back the old display of the server | 5, then 4 | Plan, Build and Review show the results of `extract_requirements` and `extract_tasks`. `kb validate` still reads the projection, the built-in Rego classifiers still run, and a workspace can still have Rego classifiers |
| Remove the tier | 5, 4, 3, 2, then 1 | No Rego classifier runs. `parse_spec`, `parse_tasks` and the code of `add-resource-read-model` that reads the rename lines are back |

To remove the tier, do these things with the reverse of the steps:

- Reverse of step 2: give back the code of `SpecModel::of_view` that reads the rename lines from the text, which step 2 removed.
- Reverse of step 1: the views of the server plan lose the facts of the Rego classifiers of the workspace, so a score of `score-resources-from-facts` that counts such a fact changes. A pack with the key `rego` in a classifier rule and a policy file with only classifiers are then refused at the load, so each workspace must change such a file before the rollback. The host limits go with the tier.
- The archived deltas of `okf/rego-rules`, `okf/openspec`, `app/openspec-adapter` and `cli/kb-rules` need a new OpenSpec change that reverses them.

## Open Questions

- The requirement "Structured content from the resource view" of `add-resource-read-model` compares the view with "the structured content that the profile gives from the lines of the text". It has no reference after step 5. A `MODIFIED` block is not possible now, because the requirement is not in the main specs. `add-resource-read-model` lands in wave A and this change in wave B, so after the pull request of wave A merges, this change gets a normal `MODIFIED` block on the integration branch of wave B.
- This design keeps the fields `requirements` and `tasks` of the document payload and fills them from the projection, because the counts of Plan, Build and Review read them and a removal changes a wire type. The design of `add-resource-read-model` says the same. The owner confirmed on 2026-12-07 that the fields stay. A later change can remove them.
- The requirement `Classifier rules in packs` of `add-resource-read-model` says that each classifier rule has a part pattern. After this change, a rule has a pattern or a Rego module. It gets a `MODIFIED` block in the same way and at the same time as the requirement above.
- The Purpose of `okf/rego-rules` names only validation rules. The text is not wrong, but it is not complete. Update it at the archive.
