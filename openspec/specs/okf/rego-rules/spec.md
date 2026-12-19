# okf/rego-rules Specification

## Purpose

Let OKF policy authors write custom validation rules and resource-view classifier rules in OPA Rego v1—either embedded inline inside YAML rule packs or as standalone `.rego` policy files annotated with `# METADATA`—and run them purely without I/O across all four targets under the same stricter-only layer model and bounded admission/host limits as YAML rule packs.

```rego
package okf.decisions

# METADATA
# title: Decision needs owner
# custom:
#   okf:
#     rule: decision-needs-owner
#     severity: error
deny contains finding if {
  some doc in input.documents
  doc.type == "Decision"
  not doc.fields.owner
  finding := {
    "bundle": doc.bundle,
    "path": doc.path,
    "message": "decision has no owner",
  }
}
```

## Requirements

### Requirement: Deterministic OKF knowledge projection to Rego input
The library SHALL project `ValidationContext` (`knowledge`, `graph`, and `now`) into an immutable, deterministic Rego `Value` containing sorted `documents`, `bundles`, and `links` arrays, and SHALL inject `ctx.now` into `@rego.Clock` without reading any host wall clock or performing I/O.

#### Scenario: Document metadata, headings and outbound links are projected
- **WHEN** a Rego rule evaluates against a bundle containing a `Decision` document with frontmatter fields, headings, and an outbound link
- **THEN** `input.documents` contains that document with its `bundle`, `path`, `type`, `status`, `tags`, `fields`, `headings`, `body`, and `links`

#### Scenario: Injected validation instant controls time.now_ns
- **WHEN** validation runs with a fixed `Instant` and a Rego rule calls `time.now_ns()`
- **THEN** `time.now_ns()` returns the exact nanosecond timestamp of `ctx.now` identically across all four targets

### Requirement: Embedded Rego check in YAML rule packs
WHEN a YAML rule pack defines a rule with a `rego` key (either an inline Rego source string or a mapping with `module`, optional `rule` defaulting to `"deny"`, and optional positive `budget`), the library SHALL parse and compile the Rego module once during `RulePack` parsing, SHALL reject rules that combine `rego` with another check, and SHALL evaluate the compiled rule for each selected document.

#### Scenario: Share Markdown analysis between checks on a selected document
- **WHEN** embedded checks set the optional boolean `markdown: true` alongside `module`
- **THEN** the host derives `input.document.markdown` once per selected document per validation and shares it across those checks
- **AND** `fences` holds the trimmed info strings in source order and `prose_segments` holds the text around the parsed fenced blocks, including empty segments, with CRLF normalized to LF
- **AND** `prose` joins those segments without a separator
- **AND** the raw body, collection entries and checks without the option keep their existing inputs

#### Scenario: Inline Rego string shorthand reports document findings
- **WHEN** a YAML rule pack rule has `select: { type: Decision }` and a `rego:` module whose `deny` rule emits a violation message for decisions without a valid semver `version` field
- **THEN** validation reports one finding with the pack rule name and severity for each matching decision whose `version` is invalid

#### Scenario: Rego check combined with another check fails parse
- **WHEN** a YAML rule pack rule specifies both `rego` and `require`
- **THEN** `RulePack` parsing raises `PackError` with `SeveralChecks` naming the rule

### Requirement: Reuse Rego modules within a YAML rule pack
WHEN a pack declares a `rego-libraries` list, the loader SHALL parse each inline module once, check that it compiles on its own and resolve direct library imports for embedded checks within that pack.

#### Scenario: Reject an invalid declaration or import
- **WHEN** the pack declares libraries twice, a library lacks a unique `package lib.NAME`, a check uses a package under `lib`, an import names an unknown library, or a classifier or library imports a library
- **THEN** the loader rejects the pack with a line number

#### Scenario: Preserve existing packs
- **WHEN** a pack omits `rego-libraries`
- **THEN** the loader compiles each check on its own without reserving `lib`

#### Scenario: Two checks select the same function
- **WHEN** a shorthand check and a mapping check import the same library with different aliases
- **THEN** each check compiles with its directly imported modules and runs with its own input and step budget
- **AND** all modules linked into that check share its Rego data namespace
- **AND** the check identity includes the linked source texts in first-import order

#### Scenario: Limit repeated linking
- **WHEN** the sum of imported module sizes across checks exceeds 262144 UTF-8 bytes, counting each package once per check
- **THEN** the loader refuses the pack with `AdmissionRefused` before compiling the check that exceeds the limit

### Requirement: Compile-time validation of embedded Rego checks
IF an embedded `rego` check fails Rego parsing, AST lowering, compilation, or does not define its target rule name, THEN the library SHALL raise a typed `PackError` during `RulePack` parsing naming the rule, the line, and the Rego diagnostic.

#### Scenario: Syntax error in embedded Rego module
- **WHEN** a YAML rule pack contains an embedded `rego:` module with invalid Rego v1 syntax
- **THEN** `RulePack` parsing raises `PackError` with `InvalidRego` and the line of the `rego` key

#### Scenario: Missing target rule in embedded Rego module
- **WHEN** a YAML rule pack specifies `rego: { module: "package p\nhelper := 1\n", rule: "deny" }`
- **THEN** `RulePack` parsing raises `PackError` naming the missing target rule `deny`

### Requirement: Standalone Rego policy rule source via METADATA
The library SHALL provide opaque immutable `RegoPolicy` and `RegoPolicyLoad` types and a `RuleSource::RegoSource(RegoPolicyLoad)` variant that compiles a standalone `.rego` module once, discovers every exported rule from rule-scope `# METADATA` (`custom.okf.rule`, optional `severity`, `overridable`, `replaces`, `budget`, and `title`/`description`), and extracts package vocabulary keys from package-scope `# METADATA` (`custom.okf.vocabulary`).

#### Scenario: Standalone Rego policy exports rules and vocabulary
- **WHEN** a caller loads a `.rego` module with package-scope `custom.okf.vocabulary` defining `owner` and a rule-scope `# METADATA` block declaring `custom.okf.rule: decision-needs-owner` and `custom.okf.severity: error`
- **THEN** `RegoPolicy` exposes the rule `decision-needs-owner` at severity `error` and registers `owner` in its profile vocabulary

#### Scenario: Standalone Rego policy with no exported rules fails parse
- **WHEN** a caller parses a `.rego` file that has no rule annotated with `custom.okf.rule` and no rule annotated with `custom.okf.classifier`
- **THEN** `RegoPolicy` construction raises a typed `PackError` reporting that the policy exports no OKF rules and no classifiers

### Requirement: Layer merge and stricter-only enforcement for Rego policies
The library SHALL merge `RuleSource::RegoSource` through `RulePlan::merge` under the same stricter-only layer rules as `RuleSource::PackSource`, supporting `replaces`, `overridable`, severity overrides, bundle scoping, and deterministic merge output.

#### Scenario: Bundle layer cannot disable a non-overridable Rego rule
- **WHEN** the policy root loads a standalone `.rego` rule without `overridable: true` and a bundle layer disables that rule
- **THEN** `RulePlan::merge` keeps the rule active and reports a `rule-override-refused` finding

#### Scenario: Rego rule replaces an inherited rule
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a standalone `.rego` rule of a bundle layer declares `custom.okf.replaces: decision-needs-owner`
- **THEN** `RulePlan::merge` disables `decision-needs-owner` in lower layers and runs the replacement Rego rule

#### Scenario: Rego rule cannot replace a rule that is not overridable
- **WHEN** the policy root defines `decision-needs-owner` without the overridable mark, and a standalone `.rego` rule of a bundle layer declares `custom.okf.replaces: decision-needs-owner`
- **THEN** `RulePlan::merge` keeps `decision-needs-owner` active, runs the Rego rule, and reports a `rule-override-refused` finding that names both rules

### Requirement: Structured finding conversion from Rego outputs
WHEN an embedded or standalone Rego rule returns strings, structured finding objects (`message`, optional `bundle`, `path`, `line`, `hint`), or boolean `true`, the library SHALL convert each output into an `@okf.Issue` targeting the matched document or policy origin.

#### Scenario: Structured finding object populates path, line and hint
- **WHEN** a standalone Rego rule emits `{"bundle": "docs", "path": "/decisions/0001.md", "line": 4, "message": "missing owner", "hint": "Add owner."}`
- **THEN** validation emits a finding for document `/decisions/0001.md` in bundle `docs` at line 4 with message `"missing owner"` and hint `"Add owner."`

### Requirement: Safe runtime error handling and step budgets
IF evaluating an embedded or standalone Rego rule raises `EvalError` (`BudgetExceeded`, `Conflict`, or `BuiltinFailure`), THEN the library SHALL report an error finding attributed to the pack or policy origin and SHALL continue running all remaining rules.

#### Scenario: Runaway Rego rule hits StepBudget cleanly
- **WHEN** a Rego rule exceeds its configured `StepBudget` during validation
- **THEN** validation records a finding explaining the exceeded budget on the rule origin and still reports findings from other rules

### Requirement: Rego classifier rules in YAML rule packs
WHEN a classifier rule of a YAML rule pack has the key `rego`, the library SHALL parse and compile its Rego module one time during the parse of the pack. The library SHALL read the key `rego` as the text of a module, or as a mapping with the keys `module`, `rule` and `budget`, with the default `facts` for the key `rule`. IF a classifier rule has the key `rego` and one of the keys `match`, `assert`, `where` or `ignore-case`, THEN the parse SHALL raise a typed error that names the rule.

#### Scenario: Rego classifier rule in a pack
- **WHEN** a caller parses a pack whose key `classify` has the rule `runbook-warning` with `in: { type: Runbook }` and a `rego` module that defines the rule `facts`
- **THEN** the pack has one classifier rule with the name `runbook-warning`, and the rule applies only to documents of the type `Runbook`

#### Scenario: Rego and a pattern in one rule
- **WHEN** a classifier rule has the key `rego` and the key `match`
- **THEN** the parse raises an error that names the rule and the line of the key `rego`

### Requirement: Compile-time validation of Rego classifiers
IF the module of a Rego classifier rule fails Rego parsing, lowering or compilation, or does not define its target rule, THEN the parse of the pack SHALL raise a typed `PackError` that names the classifier rule, the line and the Rego diagnostic.

#### Scenario: Module without the target rule
- **WHEN** a classifier rule has `rego: { module: "package p\nhelper := 1\n" }`
- **THEN** the parse raises `PackError` with `InvalidRego` that names the rule `facts`, which the module does not define

### Requirement: Rego classifiers in standalone policies
The library SHALL read each rule of a standalone `.rego` policy that has `custom.okf.classifier` in its rule-scope `# METADATA` as a Rego classifier with that name and with the optional `custom.okf.budget`. IF a rule has `custom.okf.classifier` together with `custom.okf.rule`, `severity`, `overridable` or `replaces`, THEN the construction of the policy SHALL raise a typed `PackError` that names the rule.

#### Scenario: Policy with a check and a classifier
- **WHEN** a caller loads a `.rego` module that has one rule with `custom.okf.rule: decision-needs-owner` and one rule with `custom.okf.classifier: decision-risk`
- **THEN** `RegoPolicy` exports the rule `decision-needs-owner` and the classifier `decision-risk`

#### Scenario: Policy with only classifiers
- **WHEN** a caller loads a `.rego` module whose only annotated rule has `custom.okf.classifier: decision-risk`
- **THEN** the policy loads with no error and exports no rule

#### Scenario: Classifier with a severity
- **WHEN** a rule has `custom.okf.classifier: decision-risk` and `custom.okf.severity: error`
- **THEN** the construction of the policy raises `PackError` that names `decision-risk`

#### Scenario: Check and classifier on one rule
- **WHEN** one `# METADATA` block has `custom.okf.rule: decision-needs-owner` and `custom.okf.classifier: decision-risk`
- **THEN** the construction of the policy raises `PackError` that names the rule and the key `custom.okf.classifier`

### Requirement: Rego classifier names
The library SHALL accept the name of a Rego classifier of a standalone policy only when it is not empty, is in kebab case, and is not the name of another classifier or of a rule in the same policy.

#### Scenario: Name of a rule
- **WHEN** a policy has a rule and a classifier with the name `decision-needs-owner`
- **THEN** the construction of the policy raises an error that names `decision-needs-owner`

### Requirement: Rego classifier input
The library SHALL give a Rego classifier, as `input`, one document: the facts about the full resource, the parts of the outline in their order, the lines of the text in their order, and the ranges that have facts. Each part SHALL have its key, its kind and its facts. Each section SHALL also have its level and its title. Each line SHALL have its number, its range and its text.

#### Scenario: Parts and lines of a spec delta
- **WHEN** a proposed requirements specification has the heading `## RENAMED Requirements` on line 21 and the line `- FROM: Old name` on line 22
- **THEN** `input.parts` has a part with the kind `section`, the level 2, the title `RENAMED Requirements` and the first line 21, and `input.lines` has a line with the number 22 and the text `- FROM: Old name`

#### Scenario: Facts of the classifiers before it
- **WHEN** a classifier rule of the same rule pack, before the Rego classifier, gave that section the facts `type: Delta Section` and `operation: RENAMED`
- **THEN** the facts of that part in the input are `{"operation": ["RENAMED"], "type": ["Delta Section"]}`

### Requirement: Rego classifier input keys that can be absent
A part in the input SHALL have the key `parent`, with the key of its parent part, only when it has a parent part. A part in the input SHALL have its range, its first line and its last line only when its selector is a range of the text. A line in the input SHALL have the key `part`, with the key of the deepest part that has the full line, only when such a part exists. The input SHALL have no null value in the place of an absent key.

#### Scenario: Line in a code block
- **WHEN** line 30 of a document is in a fenced code block
- **THEN** the key `part` of that line in the input is the key of a part with the kind `code-block`

#### Scenario: Line of a frontmatter block
- **WHEN** a document has a frontmatter block on the lines 1 to 3 and the heading `# Title` on line 4
- **THEN** the lines 1 to 3 in the input have their number, their range and their text and no key `part`, and line 4 has the key `part`

#### Scenario: Document with only a frontmatter block
- **WHEN** a document has a frontmatter block and no other text
- **THEN** `input.parts` is an empty array, no line has the key `part`, and the classifier runs with no error

#### Scenario: Resource with an empty outline
- **WHEN** a text resource has no structure provider
- **THEN** `input.parts` is an empty array, and `input.lines` has each line of the text with no key `part`

#### Scenario: Part with a selector in a named scheme
- **WHEN** a provider gives a part with the scheme `office.selector/1`
- **THEN** that part in the input has its key, its kind and its facts, and it has no key `start`, `end`, `first_line` or `last_line`

#### Scenario: Part at the top of the outline
- **WHEN** an outline has the part `0`
- **THEN** that part in the input has no key `parent`

### Requirement: Rego classifier trusted input
The input of a Rego classifier SHALL have only the facts whose origin the rule layer of that classifier trusts. The input of a Rego classifier of a built-in profile SHALL have only the facts with the built-in origin and the facts whose origin is the resource itself. The input of a Rego classifier SHALL NOT have the origin of a fact.

#### Scenario: Fact of a higher layer
- **WHEN** a pattern rule of a rule pack of the policy root gave the part `0.1` the fact `type: Step`, and a Rego classifier of a rule pack of the bundle `ops` gets its input for that document
- **THEN** the facts of the part `0.1` in that input have `type: Step`

#### Scenario: Fact of a lower layer
- **WHEN** a rule pack of the bundle `ops` has a classifier that gives the part `0.1` the fact `type: Step`, and the policy root has a Rego classifier
- **THEN** no part in the input of the Rego classifier of the policy root has the fact `type: Step`

#### Scenario: Built-in classifier after a classifier of a bundle
- **WHEN** a classifier of a rule pack of the bundle `product` gave the section `Notes` of a proposed requirements specification the fact `operation: RENAMED`, and the classifier `openspec-renames` runs after it
- **THEN** the facts of that section in the input of `openspec-renames` do not have `operation: RENAMED`, and `openspec-renames` gives no fact about a line of that section

#### Scenario: Input without an origin
- **WHEN** a Rego classifier of the bundle `ops` gets a part that has the fact `type: Step` from the policy root and the fact `type: Warning` from its own layer
- **THEN** the facts of that part in the input are `{"type": ["Step", "Warning"]}`

### Requirement: Rego classifier isolation
The input of a Rego classifier SHALL NOT have a field for the path or the identifier of the resource, the text or the facts of a different document, the links of the knowledge or the time of the validation. The library SHALL evaluate a Rego classifier with a clock that is fixed at the Unix epoch and with a fixed random seed. The library SHALL give equal facts for equal text and equal facts in the input, which include the facts from the metadata and the facts of the caller.

#### Scenario: Time in a classifier
- **WHEN** a Rego classifier calls `time.now_ns()` in two validations that have different instants
- **THEN** the call gives 0 in the two validations, and the two views of the document are equal

#### Scenario: Change of an unrelated document
- **WHEN** a caller makes the view of a document, changes the text of a different document of the same bundle, keeps the rule plan, the structure provider, the lexicon, the facts of the caller and the host limits, and makes the view again
- **THEN** the input of each Rego classifier and the two views are equal

#### Scenario: Change of the lexicon
- **WHEN** a caller makes the view of a specification, adds to the lexicon a system noun that a requirement of the specification uses, and makes the view again
- **THEN** the EARS facts in the input of a Rego classifier that runs after the EARS classifier can be different, and the two views can be different

#### Scenario: Document that moves to a different change
- **WHEN** a caller makes the view of a `tasks.md` of the change `add-thing`, moves the file to the change `add-gate` with no change to its text and makes the view again
- **THEN** `input.resource.facts` has `"change": ["add-thing"]` for the first view and `"change": ["add-gate"]` for the second view, and a classifier that reads that fact can give different facts

### Requirement: Rego classifier output
The library SHALL read the value of the target rule of a Rego classifier as a set or an array of fact objects, each with the keys `part`, `key` and `value`. The library SHALL give, for each fact object, one fact with that key and that value about the part with that part key. WHERE a fact object has the keys `start` and `end`, the library SHALL give the fact about the range from `start` to `end` in that part, in code points of the text of the resource.

#### Scenario: Fact about a part
- **WHEN** the rule gives `{"part": "0.1", "key": "type", "value": "Warning"}`
- **THEN** the view has the fact `type: Warning` about the part `0.1`

#### Scenario: Fact about a range
- **WHEN** the rule gives `{"part": "0.1", "start": 437, "end": 453, "key": "rename-from", "value": "Old name"}`, and the range of the section `0.1` is 413 to 492
- **THEN** the view has the fact `rename-from: Old name` about the range 437 to 453 in the part `0.1`

#### Scenario: Full line that starts with a list marker
- **WHEN** the rule gives a fact about the range 437 to 453 of the line `- FROM: Old name` in the list item `0.1.0.0`, whose range starts at 439 after the marker `- `
- **THEN** the view has no fact from that classifier

#### Scenario: Fact about a part with a selector in a named scheme
- **WHEN** the rule gives `{"part": "2", "key": "type", "value": "Slide"}`, and the selector of the part `2` is in a named scheme
- **THEN** the view has the fact `type: Slide` about the part `2`

#### Scenario: Rule without a value
- **WHEN** the target rule of a Rego classifier has no value for a document
- **THEN** the classifier gives no fact for that document, and the view has no problem from that classifier

### Requirement: Rego classifier fact origin
The library SHALL give each fact of a Rego classifier of a rule pack or of a standalone policy the origin of the rule layer that has that rule source. The library SHALL give each fact of a Rego classifier of a built-in profile the built-in origin. The library SHALL read no origin from the output of a Rego classifier.

#### Scenario: Policy file of a bundle
- **WHEN** the bundle `design` uses a policy file whose Rego classifier `decision-risk` gives the fact `type: Risk` about the part `0.1`
- **THEN** that fact has the origin of the bundle layer of `design`

#### Scenario: Rule pack of the policy root
- **WHEN** a rule pack of the policy root has the Rego classifier rule `runbook-warning`, which gives the fact `type: Warning` about the part `0.1`
- **THEN** that fact has the origin of the policy root

#### Scenario: Built-in classifier in a bundle
- **WHEN** the bundle `product` uses the `openspec` profile, and the classifier `openspec-renames` gives the fact `rename-from: Old name` about a range
- **THEN** that fact has the built-in origin

### Requirement: Rego classifier output that is not valid
IF the value of the target rule is not a set or an array of fact objects, THEN the library SHALL give no fact of that classifier for that document. IF a fact object has a part key that the outline does not have, a range that is not inside a text range of its part, only one of the keys `start` and `end`, an unknown key, or a `key` or a `value` that is not a text with at least one character, THEN the library SHALL give no fact of that classifier for that document.

#### Scenario: Part that the outline does not have
- **WHEN** the rule gives a fact object with `"part": "9"` for a document whose outline has no part `9`
- **THEN** the view has no fact from that classifier, and the view builder gets no fact about the part `9`

#### Scenario: Number as a value
- **WHEN** the rule gives `{"part": "0.1", "key": "count", "value": 2}`
- **THEN** the view has no fact from that classifier

#### Scenario: One object that is not valid
- **WHEN** the rule gives two fact objects, and the range of the second object is not inside its part
- **THEN** the view has no fact from that classifier, also not the fact of the first object

#### Scenario: Range in a part with a selector in a named scheme
- **WHEN** the rule gives `{"part": "2", "start": 0, "end": 5, "key": "type", "value": "Slide"}`, and the selector of the part `2` is in a named scheme
- **THEN** the view has no fact from that classifier

#### Scenario: Origin in the output
- **WHEN** the rule gives `{"part": "0.1", "key": "type", "value": "Warning", "origin": "policy-root"}`
- **THEN** the view has no fact from that classifier, and the full resource has one fact `classifier-problem` whose value names the key `origin`

### Requirement: Rego classifier failure
IF a Rego classifier raises `EvalError`, gives an output that is not valid or fails at a host limit, THEN the library SHALL keep the facts of each other classifier and SHALL give one fact about the full resource with the key `classifier-problem` and a value that names the classifier and the cause. The library SHALL raise no error for that failure and SHALL run each classifier after it. The fact `classifier-problem` SHALL have the origin that the facts of that classifier have.

#### Scenario: Step budget
- **WHEN** the Rego classifier `runbook-warning` exceeds its step budget for a document, and an earlier classifier gave the fact `type: Step` about the part `0.1`
- **THEN** the view has the fact `type: Step` about the part `0.1`, and the full resource has one fact `classifier-problem` whose value starts with `runbook-warning in rules/team.yaml:`, where `rules/team.yaml` is the pack of the classifier

#### Scenario: Digit limit in a classifier
- **WHEN** the Rego classifier `runbook-size` of the pack `rules/team.yaml` multiplies a number of 10000000 digits for `/runbooks/restart.md`, and the engine raises `DecimalLimit` for the multiplication with 10000001 digits
- **THEN** the view has no fact of that classifier and has one fact `classifier-problem` whose value starts with `runbook-size in rules/team.yaml:` and names the multiplication and the number 10000001, and validation reports one finding `rego-classifier-failed` with that value

#### Scenario: Classifier after a failure
- **WHEN** the first Rego classifier of a pack fails for a document, and the second Rego classifier gives `type: Warning` about the part `0.1`
- **THEN** the view has the fact `type: Warning` about the part `0.1`

#### Scenario: Origin of the problem fact
- **WHEN** the Rego classifier `decision-risk` of a policy file of the bundle `design` fails for a document
- **THEN** the fact `classifier-problem` of that document has the origin of the bundle layer of `design`

### Requirement: Rego classifier problem value
The value of a fact `classifier-problem` SHALL start with the name of the classifier, the word `in` and its rule source, which is the path of its rule pack or standalone policy as the rule plan names it, or the word `profile` and the name of its built-in profile. The value SHALL then have a colon, a space and the cause.

#### Scenario: Two classifiers with one name in two sources
- **WHEN** the policy files `rules/a.rego` and `rules/b.rego` of the bundle `design` each have the Rego classifier `decision-risk`, and the two classifiers exceed their step budgets for `/decisions/adr-1.md`
- **THEN** the view has two facts `classifier-problem`, one with a value that starts with `decision-risk in rules/a.rego:` and one with a value that starts with `decision-risk in rules/b.rego:`

#### Scenario: Classifier of a built-in profile
- **WHEN** the classifier `openspec-renames` exceeds its step budget for a proposed requirements specification
- **THEN** the value of the fact `classifier-problem` starts with `openspec-renames in profile openspec:`

### Requirement: Rego classifier problem fact and other classifiers
The library SHALL give no classifier, of each tier, a fact with the key `classifier-problem` in its input. A classifier rule SHALL NOT read a fact with the key `classifier-problem` for its keys `in` and `inside`. The view SHALL keep each fact with the key `classifier-problem` for the readers of diagnostics.

#### Scenario: Rego classifier after a failure
- **WHEN** the first Rego classifier of a pack fails for a document, and the second Rego classifier of that pack reads `input.resource.facts`
- **THEN** that mapping has no key `classifier-problem`

#### Scenario: Pattern rule that selects on the problem
- **WHEN** a Rego classifier fails for a document, and a pattern classifier rule after it has the key `classifier-problem` in its key `in`
- **THEN** the pattern rule gives no fact for that document

#### Scenario: Classifier in code after a failure
- **WHEN** a Rego classifier fails for a document, and a classifier in code of a profile runs after it
- **THEN** the input of the classifier in code has no fact with the key `classifier-problem`

#### Scenario: Sequence of the three tiers
- **WHEN** a Rego classifier, then a pattern classifier rule, then a classifier in code run for a document, and the Rego classifier fails
- **THEN** the view is equal to the view in which the Rego classifier gives no fact and takes the same steps from the total for one view, plus the fact `classifier-problem` of that classifier

### Requirement: Rego classifier failure finding
WHEN a caller validates with a rule plan, the library SHALL make the view of each document that a Rego classifier of a rule pack or of a standalone policy applies to. WHEN the view of a document has a fact with the key `classifier-problem` about the full resource, the library SHALL report one finding with the rule `rego-classifier-failed` at the path of that document for each origin of that fact that is not the resource itself, with the value of the fact in its message.

#### Scenario: Finding for a failed classifier
- **WHEN** a caller validates a bundle in which the classifier `runbook-warning` exceeds its step budget for `/runbooks/restart.md`
- **THEN** the report has one error finding with the rule `rego-classifier-failed` for `/runbooks/restart.md` that names `runbook-warning`, and the report has the findings of each other rule

#### Scenario: Two failed classifiers
- **WHEN** the classifiers `runbook-warning` and `runbook-owner` fail for `/runbooks/restart.md`
- **THEN** the report has two findings with the rule `rego-classifier-failed` for `/runbooks/restart.md`, one for each classifier

#### Scenario: Frontmatter field with the key
- **WHEN** a document has the frontmatter field `classifier-problem: none`, and no classifier fails for that document
- **THEN** the report has no finding with the rule `rego-classifier-failed` for that document

#### Scenario: Frontmatter field equal to a failure
- **WHEN** the classifier `runbook-warning` of a pack of the policy root fails for `/runbooks/restart.md`, and the frontmatter of that document has the field `classifier-problem` with the same value as the problem
- **THEN** the report has one finding with the rule `rego-classifier-failed` for `/runbooks/restart.md`

#### Scenario: Equal problem from two rule layers
- **WHEN** the policy root and the bundle `ops` each use a pack at the path `rules/team.yaml` with the Rego classifier `runbook-warning`, and the two classifiers fail with the same cause for `/runbooks/restart.md`
- **THEN** the report has two findings with the rule `rego-classifier-failed` for `/runbooks/restart.md`

### Requirement: Rego classifier failure finding without a trust test
The library SHALL report the finding `rego-classifier-failed` for a failed Rego classifier of each rule layer and of a built-in profile, with no test of the trust of a rule layer. IF a rule layer below the policy root turns off the rule `rego-classifier-failed` or changes its severity, THEN the rule plan SHALL keep the rule and its severity and SHALL report a `rule-override-refused` finding.

#### Scenario: Failed classifier of a bundle
- **WHEN** the Rego classifier `decision-risk` of a policy file of the bundle `design` exceeds its step budget for `/decisions/adr-1.md`
- **THEN** the report has one error finding with the rule `rego-classifier-failed` for `/decisions/adr-1.md` that names `decision-risk`

#### Scenario: Bundle that turns off the finding
- **WHEN** the bundle layer of `design` has `rego-classifier-failed` in its list of rules to turn off, and the classifier `decision-risk` of that bundle fails for `/decisions/adr-1.md`
- **THEN** the report has the error finding with the rule `rego-classifier-failed` for `/decisions/adr-1.md`, and the rule plan reports a `rule-override-refused` finding

#### Scenario: Bundle that lowers the severity
- **WHEN** the bundle layer of `design` sets the severity `info` for `rego-classifier-failed`, and the classifier `decision-risk` of that bundle fails for `/decisions/adr-1.md`
- **THEN** the report has the error finding with the rule `rego-classifier-failed` for `/decisions/adr-1.md`, and the rule plan reports a `rule-override-refused` finding

### Requirement: Rego classifier failure finding and the policy root
The rule `rego-classifier-failed` SHALL have the severity error by default. WHERE the policy root sets a severity for the rule `rego-classifier-failed`, the library SHALL report each finding of that rule with that severity. WHERE the policy root turns off the rule `rego-classifier-failed`, the library SHALL report no finding of that rule and SHALL keep each fact `classifier-problem` in the view.

#### Scenario: Policy root that turns off the finding
- **WHEN** the policy root has `rego-classifier-failed` in its list of rules to turn off, and the classifier `runbook-warning` fails for `/runbooks/restart.md`
- **THEN** the report has no finding with the rule `rego-classifier-failed`, and the view of `/runbooks/restart.md` has the fact `classifier-problem`

#### Scenario: Policy root that sets a severity
- **WHEN** the policy root sets the severity `warning` for `rego-classifier-failed`, and the classifier `runbook-warning` fails for `/runbooks/restart.md`
- **THEN** the report has one warning finding with the rule `rego-classifier-failed` for `/runbooks/restart.md`

### Requirement: Rego classifier host limits
The library SHALL take from its caller the host limits for the Rego classifiers of a rule plan: the steps for one classifier, the total steps for one view, and the base of fact objects and the base of code points for the output of one classifier. The library SHALL use its default values when the caller gives no limit. A rule pack, a standalone policy and a rule layer SHALL NOT change a host limit.

#### Scenario: Default values
- **WHEN** a caller makes the classifiers of a rule plan and gives no host limit
- **THEN** the limits are 1000000 steps for one classifier, 4000000 steps for one view, a base of 10000 fact objects and a base of 1048576 code points

#### Scenario: Low base of fact objects from the caller
- **WHEN** a caller gives a base of 4 fact objects, and a Rego classifier gives an output for a document of 2 lines
- **THEN** the object limit is 8, an output of 8 fact objects passes, and an output of 9 fact objects fails with a problem that names the limit of 8 fact objects

#### Scenario: Budget above the limit for one classifier
- **WHEN** a Rego classifier has `budget: 5000000`, and the host limit for one classifier is 1000000 steps
- **THEN** the policy loads with no error, and the host limit stays 1000000 steps

### Requirement: Rego classifier step limit for one classifier
The library SHALL evaluate a Rego classifier with an effective budget, which is the lower of its own step budget and the host limit for one classifier. IF an evaluation needs more steps than the effective budget, THEN the classifier SHALL fail for that document. The problem SHALL name the number of steps, and it SHALL name the host limit when the host limit is the lower number.

#### Scenario: Evaluation at the limit
- **WHEN** an evaluation of a Rego classifier needs 5000 steps, its own budget is higher, and the host limit for one classifier is 5000 steps
- **THEN** the classifier gives its facts

#### Scenario: Evaluation one step above the limit
- **WHEN** the same evaluation runs with a host limit of 4999 steps for one classifier
- **THEN** the classifier gives no fact, and the value of the fact `classifier-problem` names the classifier and the host limit of 4999 steps for one classifier

#### Scenario: Own budget below the host limit
- **WHEN** a Rego classifier with `budget: 2000` needs 5000 steps, and the host limit for one classifier is 1000000 steps
- **THEN** the value of the fact `classifier-problem` names the step budget of 2000 and does not name a host limit

### Requirement: Rego classifier step total for one view
The library SHALL take the effective budget of each Rego classifier of a rule pack or of a standalone policy from the total steps for one view, in the order of the pass. WHEN the rest of the total is lower than the effective budget of a classifier, the library SHALL evaluate that classifier with the rest as its budget. IF the rest is zero, or an evaluation needs more steps than the rest, THEN the classifier SHALL fail for that document with a problem that names the host limit for one view.

#### Scenario: Rest that is sufficient
- **WHEN** the total for one view is 10000 steps, the first Rego classifier has the budget 5000 and needs 100 steps, and the second Rego classifier needs 5000 steps
- **THEN** the second classifier gives its facts

#### Scenario: Rest that is one step too low
- **WHEN** the same classifiers run with a total of 9999 steps for one view
- **THEN** the second classifier gives no fact, and the value of its fact `classifier-problem` names the host limit of 9999 steps for one view

#### Scenario: No rest
- **WHEN** the total for one view is 5000 steps, and the first Rego classifier has the budget 5000
- **THEN** the library does not evaluate the second Rego classifier, and the second classifier fails with a problem that names the host limit of 5000 steps for one view

#### Scenario: Failed classifier that used the total
- **WHEN** the total for one view is 5000 steps, the first Rego classifier of a pack has the budget 5000 and gives an output that is not valid, and the second Rego classifier of that pack gives its facts when it runs alone
- **THEN** the second classifier fails with a problem that names the host limit of 5000 steps for one view, and the view is equal to the view in which the first classifier gives no fact with the same budget, plus the two facts `classifier-problem`

#### Scenario: View of the next document
- **WHEN** the Rego classifiers use the total for the view of one document
- **THEN** the view of the next document starts with the full total

### Requirement: Rego classifier step total and built-in classifiers
The library SHALL NOT take the budget of a Rego classifier of a built-in profile from the total steps for one view. WHEN the total steps for one view have no rest, the library SHALL run each pattern classifier, each classifier in code and each Rego classifier of a built-in profile that comes after.

#### Scenario: Bundle classifiers that use the total
- **WHEN** the Rego classifiers of a rule pack of the bundle `product` use the total steps for the view of a proposed requirements specification, and the classifier `openspec-renames` runs after them
- **THEN** `openspec-renames` gives its facts, and the view has no fact `classifier-problem` that names `openspec-renames`

#### Scenario: Pattern rule after the total is used
- **WHEN** the total steps for one view have no rest, and a pattern classifier rule comes after the last Rego classifier
- **THEN** the pattern rule gives its facts

### Requirement: Rego classifier output limit
The library SHALL accept the output of a Rego classifier for one document only when it has no more fact objects than the larger of the base of fact objects and 4 for each line of the text, and no more code points in the keys and values of its fact objects than the larger of the base of code points and 4 for each code point of the text. IF an output is above one of the two limits, THEN the classifier SHALL fail for that document with a problem that names the limit, and SHALL give no fact.

#### Scenario: Fact objects at the limit
- **WHEN** the output of a Rego classifier for a document of 2000 lines has 10000 fact objects, and the host limit is 10000 fact objects
- **THEN** the view has the 10000 facts

#### Scenario: One fact object above the limit
- **WHEN** the output of a Rego classifier for a document of 2000 lines has 10001 fact objects, and the host limit is 10000 fact objects
- **THEN** the view has no fact from that classifier, and the value of the fact `classifier-problem` names the limit of 10000 fact objects

#### Scenario: Task list of 5001 tasks
- **WHEN** a `tasks.md` has 5001 lines `- [ ] Task` and no other line, and `openspec-tasks` gives one `task-done` fact and one `task-text` fact for each line
- **THEN** the output of 10002 fact objects is below the object limit of 20004, and the view has the 5001 tasks

#### Scenario: Fact objects above 4 for each line
- **WHEN** the output of a Rego classifier for a document of 5001 lines has 20005 fact objects, and the host limit is 10000 fact objects
- **THEN** the view has no fact from that classifier, and the value of the fact `classifier-problem` names the limit of 20004 fact objects

#### Scenario: Code points at the limit
- **WHEN** the keys and the values of the fact objects of an output for a text of 100000 code points have 1048576 code points, and the base of code points is 1048576
- **THEN** the view has the facts of that output

#### Scenario: One code point above the limit
- **WHEN** the keys and the values of the fact objects of an output for a text of 100000 code points have 1048577 code points, and the base of code points is 1048576
- **THEN** the view has no fact from that classifier, and the value of the fact `classifier-problem` names the limit of 1048576 code points

#### Scenario: Task list with long labels
- **WHEN** a `tasks.md` of 1035207 bytes has 5001 lines, each with `- [ ] `, a label of 200 ASCII characters and a line feed, and `openspec-tasks` gives a `task-done` fact and a `task-text` fact for each line
- **THEN** the code point limit is 4140828, the output of at least 1115223 code points passes, and the view has the 5001 tasks with their labels

#### Scenario: Code points above 4 for each code point of the text
- **WHEN** the keys and the values of the fact objects of an output for a text of 300000 code points have 1200001 code points, and the base of code points is 1048576
- **THEN** the view has no fact from that classifier, and the value of the fact `classifier-problem` names the limit of 1200000 code points

### Requirement: Rego classifier admission limits
The library SHALL admit into one rule plan, in the order of the plan, at most 256 rule packs and standalone policies, each with a text of at most 262144 bytes, with at most 128 Rego classifiers in them. IF a source is above the size limit, or makes the plan go above the count of sources or of Rego classifiers, THEN the library SHALL refuse that source with a `rule-pack-invalid` finding that names the source and the limit, and SHALL keep each source before it.

#### Scenario: Pack with only checks above the size limit
- **WHEN** a rule pack of 262145 bytes has only check rules, with no classifier and no reserved key or rule name
- **THEN** the library refuses the pack with a `rule-pack-invalid` finding that names the limit of 262144 bytes, and its checks do not run

#### Scenario: Sources at the limit
- **WHEN** a rule plan has 256 rule packs and standalone policies
- **THEN** the plan has the rules and the classifiers of each of them

#### Scenario: One source above the limit
- **WHEN** a rule plan has 257 rule packs and standalone policies
- **THEN** the library refuses the last source with a `rule-pack-invalid` finding that names the limit of 256 sources, and the plan has the rules of the other 256

#### Scenario: Policy file at the size limit
- **WHEN** a standalone policy has a text of 262144 bytes
- **THEN** the library parses and compiles it

#### Scenario: Policy file one byte above the size limit
- **WHEN** a standalone policy has a text of 262145 bytes
- **THEN** the library does not parse it, and reports a `rule-pack-invalid` finding that names the policy and the limit of 262144 bytes

#### Scenario: Source that goes above the classifier limit
- **WHEN** the sources before a policy file have 127 Rego classifiers, and that policy file has 2 Rego classifiers and 1 check
- **THEN** the library refuses that policy file with its check and its 2 classifiers, and the plan keeps the 127 Rego classifiers before it

#### Scenario: Refused source of the policy root
- **WHEN** the library refuses a standalone policy of the policy root at an admission limit
- **THEN** `RulePlan::failed_root_sources()` has that policy, as for a policy that does not compile

### Requirement: Rego classifier admission before reads
The loader of a rule plan SHALL take the sources in the order of the plan: the policy root, each bundle layer, then the command line. The loader SHALL count each source as one of the 256 sources, also a refused source. The loader SHALL check the count before it opens a source, SHALL check the size that the file system gives before it reads the text, and SHALL count the classifiers of a source from its metadata before it compiles that source. The CLI and the server SHALL use this loader.

#### Scenario: Last slot and the command line
- **WHEN** the policy root has 255 policy files, the bundle has 1 policy file, and the command line names 1 policy file
- **THEN** the plan admits the 255 files of the policy root and the file of the bundle, the loader does not open the file of the command line, and the loader reads and compiles 256 files

#### Scenario: File above the size limit is not read
- **WHEN** a policy file of the policy root has 262145 bytes
- **THEN** the loader reads none of its text, compiles nothing of it, and the plan reports a `rule-pack-invalid` finding that names the limit of 262144 bytes

#### Scenario: Refused sources use slots
- **WHEN** the sources before them have 128 Rego classifiers, and the policy root then has 200 policy files with one Rego classifier each
- **THEN** the loader compiles none of the 200 files, and it opens no source after the 256th source of the plan

#### Scenario: Same limits in the CLI and the server
- **WHEN** `kb validate` and the server make the rule plan of one bundle that has a policy file of 262145 bytes
- **THEN** the two plans refuse that file with the same finding, and neither reads its text

### Requirement: Rego classifier input and profile metadata
The input of a Rego classifier SHALL have the metadata and the types that a profile of the product derives for the document, also when only a bundle turns on that profile. The input of a Rego classifier SHALL have a type that the vocabulary of a rule pack defines only when the rule layer of the classifier trusts the rule layer of that pack.

#### Scenario: Profile of the product that a bundle turns on
- **WHEN** only the bundle `product` turns on the `openspec` profile, the profile derives `type: Requirements Specification` for a document of that bundle, and a Rego classifier of the policy root reads `input.resource.facts.type`
- **THEN** that input has `Requirements Specification`

#### Scenario: Type from the vocabulary of a bundle pack
- **WHEN** a rule pack of the bundle `ops` defines the type `Runbook` for a document, and a Rego classifier of the policy root reads `input.resource.facts.type`
- **THEN** that input has no `Runbook`

#### Scenario: Root check and a type of a bundle pack
- **WHEN** a Rego classifier of the policy root marks a part when the document has the type `Runbook`, a check of the policy root reads that part fact, and only a rule pack of the bundle `ops` defines `Runbook`
- **THEN** the check gives the same result with and without that rule pack of the bundle

### Requirement: Rego classifier order
The library SHALL run a Rego classifier rule of a pack at its place in the order of the classifier rules of that pack. The library SHALL run the Rego classifiers of a standalone policy at the place of that policy in the order of the rule sources, in the order of their lines in the file. A Rego classifier SHALL read only the facts of the classifiers that ran before it.

#### Scenario: Rego classifier after a pattern
- **WHEN** a pack has the pattern rule `runbook-step`, which gives `type: Step`, and then a Rego classifier rule that reads the parts of the type `Step`
- **THEN** the input of the Rego classifier has the fact `type: Step` for each part that `runbook-step` matched

#### Scenario: Rego classifier before the rule that it needs
- **WHEN** the pack has the Rego classifier rule before the rule `runbook-step`
- **THEN** no part in the input of the Rego classifier has the fact `type: Step`

### Requirement: Rego classifier layers
The library SHALL collect the Rego classifiers of each rule source in the order of the rule layers, from the policy root to the most specific layer. A Rego classifier of a bundle layer SHALL apply only to the documents of that bundle. A rule layer SHALL NOT turn off, replace or change a classifier of a different rule source. The facts that a rule layer trusts SHALL be equal with and without the Rego classifiers of each lower rule layer.

#### Scenario: Facts that the policy root trusts
- **WHEN** a caller makes the view of a document of the bundle `design` with the Rego classifiers of the bundle layer of `design`, and again without them
- **THEN** the facts with the origin of the policy root, the facts whose origin is the resource itself and the facts with the built-in origin are equal in the two views

#### Scenario: Policy file of one bundle
- **WHEN** the bundle `design` uses a policy file with a Rego classifier, and the bundle `ops` does not
- **THEN** the Rego classifier gives no fact about a document of the bundle `ops`

#### Scenario: Layer that turns off the name of a classifier
- **WHEN** the policy root has the Rego classifier `runbook-warning`, and a bundle layer has `runbook-warning` in its list of rules to turn off
- **THEN** the classifier gives its facts for the documents of that bundle, and the rule plan reports a `rule-override-refused` finding

### Requirement: Rego classifier of a lower layer and a rule of a higher layer
WHEN a rule has no permit for the facts of lower rule layers, a Rego classifier of a lower rule layer SHALL change no selected target, no pass or fail result and no severity of that rule. The note of a finding that names the parts that the rule does not count SHALL be the only text of a finding of that rule that such a classifier changes.

#### Scenario: Minimum of the policy root that stays unmet
- **WHEN** the policy root has a `parts` check that needs one part of the type `Warning` in each runbook, and the Rego classifier `runbook-warning` of the bundle `ops` gives the fact `type: Warning` to a quote of `/runbooks/restart.md`
- **THEN** the check reports `/runbooks/restart.md` with the same severity as without the classifier, and the finding has the note that one more part has that fact from the bundle `ops`

#### Scenario: Selected parts of a rule of the policy root
- **WHEN** a rule of the policy root selects the parts of the type `Step`, and a Rego classifier of the bundle `ops` gives the fact `type: Step` to one more part
- **THEN** the rule of the policy root selects the same parts as without the classifier
