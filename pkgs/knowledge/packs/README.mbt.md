# Rule packs

The `moonrockz/mission-control-knowledge/packs` package reads OKF validation rules from YAML rule
packs, so that a team can add its own rules without MoonBit code. The package
has no I/O: the caller reads the pack text, and the package parses it and runs
it as an okf profile. It builds on `wasm`, `wasm-gc`, `js` and `native`.

## The format

```yaml
pack: team-decisions            # the pack name (required)
description: Rules for decision records
vocabulary:                      # frontmatter keys that validation then knows
  - key: owner
    description: The team that owns the decision
    values: [platform, data]     # optional allowed values
rules:
  - name: decision-needs-owner   # kebab case, unique in the pack
    description: Each decision names its owner.
    severity: error              # error, warn or info; the default is warn
    weight: 8                    # optional exact decimal points from 0 through 100 (up to 6 decimal places); default 0
    select: { type: Decision }   # type, status, tag, bundle, or any frontmatter key
    require: { fields: [owner] } # the check (exactly one, see below)
    overridable: false           # in a configuration pack: bundles and flags may lower, replace, or turn it off
    replaces: other-rule         # replaces an active earlier rule (bundles need `overridable: true` unless same layer)
tests:
  - fixture: fixtures/missing-owner   # relative to the pack file
    expect:
      - { rule: decision-needs-owner, path: /decisions/0001.md, line: 1 }
```

A rule without `select` applies to every concept. Each rule has exactly one
check:

| Check | Reports each selected concept that |
| --- | --- |
| `require: { fields: [a, b] }` | has no value, or an empty value, for a listed field (one finding for each field) |
| `field: status` and `one-of: [a, b]` | has a value of the field that is not in the list, without letter case |
| `links: { to: SELECTOR, min: 1, max: 2 }` | links to fewer than `min` or more than `max` documents that match `to` (`min` defaults to 1, `max` to no limit) |
| `unique: title` | shares a value of the field with another selected concept, without letter case |
| `section: Consequences` | has no heading with that text |
| `parts: { of: FACTS, min: 1, max: 9 }` | has fewer than `min` or more than `max` matching parts inside the target (`min` defaults to 1, `max` to no limit); works on document targets and `select: { part: FACTS }` targets |
| `rego: \| ...` or `rego: { module: ..., rule: deny, budget: 50000 }` | triggers a Rego v1 rule against `input.document` and the projected knowledge graph |
| `extension: team-checks` | gets one or more findings from the export `check_v1` of the declared extension, which gets one request for each selected document. A finding can state its points, and it costs the lower of its points and the weight of the rule. See the [extensions guide](../../../docs/guides/extensions.md#a-check) |

## Use a pack

```mbt check
///|
test "validate with a rule pack" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/decisions.yaml"),
    (
      #|pack: team-decisions
      #|rules:
      #|  - name: decision-needs-owner
      #|    severity: error
      #|    select: { type: Decision }
      #|    require: { fields: [owner] }
      #|
    ),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("decisions/0001.md", "---\ntype: Decision\n---\n"),
    ]),
  )
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.okf_v03_conformance()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[pack.profile()],
  )
  let finding = report.findings()[0]
  assert_eq(finding.rule.to_string(), "decision-needs-owner")
  assert_eq(finding.subject.path_text(), Some("/decisions/0001.md"))
  assert_true(report.fails())
}
```

`RulePack::RulePack` raises `PackError(line~, problem~)` for the first rule of
the format that the text breaks; `problem.message()` says what is wrong.
`PackLoad::read` never raises: a pack that does not parse becomes a profile
whose only rule, `rule-pack-invalid`, reports the problem with the pack path
(`PackSubject`) and the line, so the other packs still run.

```mbt check
///|
test "an invalid pack becomes a rule-pack-invalid finding" {
  let load = @packs.PackLoad::read(
    @packs.PackOrigin("rules/bad.yaml"),
    "pack: bad\nrules:\n  - name: Bad_Name\n    section: A\n",
  )
  guard load is Invalid(_, PackError(line=3, problem~)) else { fail("parsed") }
  assert_eq(problem.message(), "`Bad_Name` is not a rule name in kebab case")
}
```

`PackTest::compare` compares the findings of a fixture run with what a test
case expects. Only the findings of the pack's own rules count.

## Run a test case

`PackTest::run(pack, knowledge, clock, extensions?, limits?, step_budget?)`
runs one test case on the knowledge of its fixture and gives a `PackTestRun`:

- `outcome`: the comparison of `PackTest::compare`.
- `faults`: at most 8 `ExtensionFault` values, in the order of the findings of
  the run. Each one has a cause (`ExtensionFaultCause`) and the message of the
  finding that reports it.
- `more_faults`: the number of the faults after the first 8.
  `PackTestRun::fault_messages()` gives the messages and then the text
  `12 more faults`, or `1 more fault` for one.
- `loads`: the extension loads of the test case, one for each extension that
  the admitted pack names.

A test case passes (`PackTestRun::passed()`) only when the outcome passed and
it has no fault.

A pack that names no extension runs as a profile, with the step budget of the
caller, and the run asks `extensions` nothing. A pack that names an extension
runs in a new rule plan for each test case: no built-in rule set, the pack alone
in the policy root without settings, no other rule layer and no scope. So a rule
runs at its default severity and weight, also a rule that a configuration
turns off, and the test case gets new call ports from `extensions`. The plan
uses the Rego classifier limits `limits`, and its Rego rule checks and Rego
classifiers share `step_budget`.

A finding of that plan is a fault when it shows that an extension did not run or
failed:

| Cause | Finding |
| --- | --- |
| `Unavailable` | `extension-unavailable`: the extension is unavailable or has no declaration |
| `Stopped` | `extension-stopped`: the host stopped a call port |
| `CheckFailed` | a finding about the pack of a rule with an extension check: a call failed or its reply is not valid |
| `ClassifierFailed` | `rego-classifier-failed`: an extension classifier or a Rego classifier of the pack failed |
| `PackRefused` | `rule-pack-invalid`: the merge refused the pack, for example for more than 64 extension checks |

`PackTest::extension_loads(pack)` gives the loads of a test case without a run
and without a question to a source. A caller with a limit of loads asks it
before the run.

```mbt check
///|
test "a test case of a program without an extension host" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/notes.yaml"),
    (
      #|pack: team-notes
      #|rules:
      #|  - name: release-note-fix-has-ticket
      #|    select: { type: Release Note }
      #|    extension: team-checks
      #|tests:
      #|  - fixture: fixtures/open-ticket
      #|    expect:
      #|      - { rule: release-note-fix-has-ticket, path: /releases/1.4.md }
      #|
    ),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("notes/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("notes/releases/1.4.md", "---\ntype: Release Note\n---\nPAY-1042 Fix.\n"),
    ]),
  )
  // The source of a program without a host: the declared extension is
  // unavailable.
  let extensions = @packs.ExtensionSource(() => {
    @extension.ExtensionSet(_ => Some(Unavailable(NoHost)))
  })
  let test_case = pack.tests()[0]
  let run = test_case.run(
    pack,
    knowledge,
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    extensions~,
  )
  assert_false(run.passed())
  assert_eq(run.loads, test_case.extension_loads(pack))
  inspect(
    run.outcome.missing.length(),
    content=(
      #|1
    ),
  )
  inspect(
    run.fault_messages().join("\n"),
    content=(
      #|the extension `team-checks` is unavailable: the program has no extension host
    ),
  )
}
```

## Shared Rego libraries

Use the optional top-level `rego-libraries` list to include Rego modules
in a YAML pack. Each module starts with a unique `package lib.NAME`.
In an embedded check, use `import data.lib.NAME` or
`import data.lib.NAME as alias` to select the whole package. Both the
string and mapping forms of `rego` support imports.

```yaml
pack: guide-review
rego-libraries:
  - |
    package lib.words
    total(s) := count(regex.find_n("\\S+", s, -1))
rules:
  - name: brief-guide
    rego:
      markdown: true
      module: |
        package check
        import data.lib.words as words
        deny contains "Add a worked example." if {
          words.total(input.document.markdown.prose) < 30
        }
```

**Scope.** The loader parses the modules once and checks each one even if
unused. Each check compiles with its direct imports only. No file or network
lookup occurs. Library modules and classifiers cannot import these packages.
Standalone policies keep their existing behavior. With this key present,
`lib` is reserved for libraries in check packages. The aliases `data` and
`input` are reserved.

**Visibility.** Linked modules share the check's Rego `data`, `input` and
step budget. A direct `data.lib.words` reference does not load a module.
It can resolve if the check imports that package, and can be undefined
otherwise. Pass values as function arguments for predictable results.
Each check evaluates its own calls. The host shares no results across checks.

**Limits.** Each package counts once per importing check, even with several
aliases. A pack can link up to 262,144 UTF-8 bytes of library source in
total, in addition to the usual admission check on the YAML file.
`RegoCheck::source()` returns the entry module and `library_sources()`
returns the linked sources in first-import order. Older readers reject
`rego-libraries`. Upgrade the reader before you enable the pack.

## Embedded Rego check in a rule pack

Set `markdown: true` beside `module` to read `input.document.markdown`.
The host shares the analysis across checks on the same document during
one validation. The default is off. Older readers reject the unknown key.

| Field | What the check receives |
| --- | --- |
| `prose` | The Markdown body with fenced code blocks removed. Inline code and indented code remain. |
| `prose_segments` | Text before, between and after the fences, including empty strings. One more segment than fences. |
| `fences` | The trimmed info string of each opening fence in source order, including any attributes. An empty string means there is no label. |

Use `concat("\n\n", input.document.markdown.prose_segments)` to separate
paragraphs at every fence. The segments preserve surrounding newlines and
normalize CRLF to LF. The Markdown parser determines the boundaries, including
the end of an unclosed block. Without a parse tree the whole body is one segment.

Only the selected document gets these fields. The raw `input.document.body`,
`input.documents`, standalone policies and classifiers keep their existing
shape. Match documents by bundle and path when comparing the two projections.

```mbt check
///|
test "validate a decision with an embedded rego check" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/semver.yaml"),
    (
      #|pack: version-checks
      #|vocabulary:
      #|  - { key: version, description: Semantic version of the decision }
      #|rules:
      #|  - name: decision-valid-semver
      #|    severity: error
      #|    select: { type: Decision }
      #|    rego: |
      #|      package check
      #|      deny contains msg if {
      #|        v := input.document.fields.version
      #|        not semver.is_valid(v)
      #|        msg := $"version `{v}` is not valid semver"
      #|      }
      #|
    ),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("decisions/0001.md", "---\ntype: Decision\nversion: 1.02.3\n---\n"),
      ("decisions/0002.md", "---\ntype: Decision\nversion: 1.2.3\n---\n"),
    ]),
  )
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.okf_v03_conformance()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[pack.profile()],
  )
  let found = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "decision-valid-semver")
    .collect()
  assert_eq(found.length(), 1)
  assert_eq(found[0].subject.path_text(), Some("/decisions/0001.md"))
}
```

## Classifier rules, part selectors, and layer trust

A pack can declare classifier rules under `classify:` to attach facts to outline
parts (such as sections or code blocks) using templates with named captures,
without writing MoonBit code. Rules can then select parts with `select: { part: { ... } }`
and count matching descendant parts with `parts: { of: { ... }, min, max }`.

Each fact carries its `FactOrigin`: frontmatter (`OfResource`), built-in code
and profiles (`BuiltIn`), the configuration (`PolicyRoot`), a bundle layer
(`BundleLayer`), or the command line (`CommandLine`). A rule counts only facts
from origins that its defining layer trusts (`OfResource`, `BuiltIn`, its own
layer, and higher layers) unless the rule has `trust-lower-facts: true` or the
configuration lists it in `kb.trust_lower_facts`.

For example, if the configuration defines `requirement-needs-scenario` without
the permit and bundle `team-x` adds a classifier naming every list a `Scenario`,
the configuration rule still reports requirements without real scenarios and
notes how many extra parts were untrusted from `the bundle team-x`.

```mbt check
///|
test "classify parts and enforce layer trust" {
  let root_pack = @packs.PackLoad::read(
    @packs.PackOrigin("rules/specs.yaml"),
    (
      #|pack: root-specs
      #|classify:
      #|  - name: req
      #|    match: { kind: section, level: 3, title: "Requirement:{name}" }
      #|    assert: { type: Requirement, name: "{name}" }
      #|rules:
      #|  - name: requirement-needs-scenario
      #|    severity: error
      #|    select: { part: { type: Requirement } }
      #|    parts: { of: { type: Scenario }, min: 1 }
      #|
    ),
  )
  let team_x_pack = @packs.PackLoad::read(
    @packs.PackOrigin("team-x/.rules/pack.yaml"),
    (
      #|pack: team-x
      #|classify:
      #|  - name: each-list-is-a-scenario
      #|    match: { kind: list, inside: { type: Requirement } }
      #|    assert: { type: Scenario }
      #|
    ),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("team-x/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      (
        "team-x/spec.md", "---\ntype: Spec\n---\n### Requirement: Score floor\nThe gate SHALL fail.\n\n- bullet\n",
      ),
    ]),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(root_pack)]),
    [
      @packs.Layer::bundle(@okf.BundleLabel("team-x"), sources=[
        PackSource(team_x_pack),
      ]),
    ],
  )
  let report = @knowledge.validate(
    knowledge,
    plan.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=plan.config(),
    profiles=plan.profiles(),
  )
  let findings = report.of_rule(
    @knowledge.RuleName("requirement-needs-scenario"),
  )
  assert_eq(findings.length(), 1)
  assert_true(findings[0].message.contains("the bundle team-x"))
}
```

## Rego classifiers

A classifier rule can also run a Rego v1 rule instead of a part pattern. It has
two forms:

1. **In a YAML rule pack (`classify:`):** set `rego:` to a Rego module text or
   a mapping `{ module, rule, budget }` (default `rule: facts`, default
   `budget: 100000`). A rule with `rego:` cannot combine `match`, `assert`,
   `where`, or `ignore-case`.
2. **In a standalone `.rego` policy:** annotate a rule with rule-scope
   `# METADATA` containing `custom.okf.classifier: <kebab-case-name>` and
   optional `custom.okf.budget`. A policy file that exports only classifiers is
   valid. A classifier rule cannot declare `custom.okf.rule`, `severity`,
   `overridable`, or `replaces`.

### Input and output

Each Rego classifier evaluates one document with a clock fixed at the Unix
epoch (`time.now_ns() == 0`) and a fixed random seed. Its `input` has four keys:

- `resource.facts`: full-resource metadata and caller facts trusted by the
  classifier's rule layer (never includes `classifier-problem`).
- `parts`: outline parts in document order (`key`, `kind`, `facts`, plus
  optional `parent` when nested, `level` for sections/headings, `title` when
  present, and `start`, `end`, `first_line`, `last_line` only when the part
  selector is a text range).
- `lines`: each line of the text once (`number`, `start`, `end`, `text`, plus
  optional `part` for the deepest part whose range holds the full line).
- `ranges`: text ranges with trusted facts (`part`, `start`, `end`, `facts`).

Absent optional keys are omitted rather than set to `null`. The input has no
path, identifier, origin, link, or second document.

The target rule returns a set or array of fact objects
`{"part": "...", "key": "...", "value": "..."}` (with optional `"start"` and
`"end"` code-point offsets inside a text-range part). The library assigns each
fact the `FactOrigin` of the classifier's rule layer (or `BuiltIn` for a
built-in profile); an `"origin"` key in the output is rejected as invalid.

### Failure, `classifier-problem`, and host limits

A Rego classifier is all-or-nothing. On an `EvalError`, invalid output, or host
limit violation, it emits zero normal facts and one full-resource fact with the
reserved key `classifier-problem` (valued `<name> in <source>: <cause>`), and
the pass continues. No classifier of any tier receives `classifier-problem` in
its input. Validation reports each non-`OfResource` origin of
`classifier-problem` under the built-in policy rule `rego-classifier-failed`
(default severity `error`; only the policy root may change or disable it, and
user checks named `rego-classifier-failed` are refused with
`rule-override-refused`).

Host defaults (`RegoClassifierLimits::default()`):

| Limit | Default | Problem text |
| --- | --- | --- |
| Steps for one classifier | `1000000` | `step budget of <n> exceeded` or `host limit of <n> steps for one classifier exceeded` |
| Total steps for one view (non-built-in classifiers) | `4000000` | `host limit of <n> steps for one view exceeded` |
| Output fact objects | `max(10000, 4 * lines)` | `output has more than <n> fact objects` |
| Output key + value code points | `max(1048576, 4 * text_code_points)` | `output has more than <n> code points` |

Plan admission limits (`ADMIT-1`), checked before reading or compiling sources
in plan order (`PolicyRoot`, bundle layers, then `CommandLine`): at most `256`
rule packs and standalone policies, at most `262144` bytes per source, and at
most `128` Rego classifiers.

### Reserved key `custom.okf.classifier` (`FMT-1`)

`custom.okf.classifier` is reserved starting with the `add-rego-classifier-tier`
release of `moonrockz/okf` (development version `0.10.0`).

| Policy file | Earlier reader | Current reader |
| --- | --- | --- |
| One rule with `custom.okf.rule` and `custom.okf.classifier` | Loads one check and ignores `custom.okf.classifier` | Refuses the file (`PackError` naming the rule and `custom.okf.classifier`) |
| Separate check rule and classifier rule | Loads the check and ignores the classifier | Loads both the check and the classifier |
| Only classifier rules | Refuses the file (no exported rules) | Loads the classifiers |

## Layer steps, merge rules, and selector/check text

`RulePlan::merge` records what each layer asked to do to every rule, with its
source (`Setting`, `CommandLineOption`, `RuleDefinition`, or `Default`) and its
outcome (`Applied`, `Refused`, or `NotApplied`):

- `PlannedRule::steps()` returns one `LayerStep` for `PolicyRoot` and one for
  each more specific layer in the merge, in layer order.
- `PlannedRule::counted()` reports which facts the rule counts (`TrustedBy`,
  `EachFact`, `ClassifierProblems`, or `MergeDecisions`).
- `PlannedRule::selector_text()` returns the canonical YAML flow form of a pack
  rule's `select` (document keys in fixed order, then `part`), or `None` for
  non-pack rules.
- `PlannedRule::check_text()` returns the canonical YAML flow form of a pack
  rule's check, or a check description for profile, built-in rule set,
  standalone Rego, and merge rules.
- `RulePlan::merge_rules()` returns the six rules of the merge itself
  (`rule-override-refused`, `rule-disabled`, `rule-pack-invalid`,
  `rego-classifier-failed`, `extension-unavailable`, and `extension-stopped`)
  in merge order, without adding them to
  `RulePlan::rules()`. Merge rules always keep effective weight zero.
- `RulePlan::problems()` returns typed `MergeProblem` values for duplicate rule
  definitions and settings that name unknown rules.

```mbt check
///|
test "inspect layer steps, merge rules, and selector/check text" {
  let root_pack = @packs.PackLoad::read(
    @packs.PackOrigin("rules/decisions.yaml"),
    (
      #|pack: decisions
      #|rules:
      #|  - name: requirement-scenario-limit
      #|    severity: info
      #|    weight: 0.25
      #|    select: { part: { type: Requirement }, type: Requirements Specification }
      #|    parts: { of: { type: Scenario }, min: 0, max: 3 }
      #|
    ),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[PackSource(root_pack)],
      weights=[
        (
          @knowledge.RuleName("requirement-scenario-limit"),
          @knowledge.Points("0.5"),
        ),
        (@packs.rule_rego_classifier_failed(), @knowledge.Points("5")),
      ],
      provenance=[
        (
          "kb.weight.requirement-scenario-limit",
          Setting(file="mission-control.toml", key="kb.weight"),
        ),
        (
          "kb.weight.rego-classifier-failed",
          Setting(file="mission-control.toml", key="kb.weight"),
        ),
      ],
    ),
    [],
  )
  let rule = plan
    .rule(@knowledge.RuleName("requirement-scenario-limit"))
    .unwrap()
  assert_eq(
    rule.selector_text(),
    Some("{ type: Requirements Specification, part: { type: Requirement } }"),
  )
  assert_eq(
    rule.check_text(),
    "parts: { of: { type: Scenario }, min: 0, max: 3 }",
  )
  assert_eq(rule.steps().length(), 1)
  assert_eq(
    rule.steps()[0].changes[0],
    @packs.StepChange(
      change=SetWeight(@knowledge.Points("0.5")),
      source=Setting(file="mission-control.toml", key="kb.weight"),
      result=Applied,
    ),
  )
  let rego_failed = plan.merge_rules()[3]
  assert_eq(rego_failed.weight, @knowledge.Points::zero())
  assert_eq(rego_failed.counted(), ClassifierProblems)
  assert_eq(
    rego_failed.steps()[0].changes[0].result,
    Refused(MergeRuleTakesNoPoints),
  )
}
```
