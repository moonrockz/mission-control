# Spec Delta

## ADDED Requirements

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

### Requirement: Rego classifier names
The library SHALL accept the name of a Rego classifier of a standalone policy only when it is not empty, is in kebab case, and is not the name of another classifier or of a rule in the same policy.

#### Scenario: Name of a rule
- **WHEN** a policy has a rule and a classifier with the name `decision-needs-owner`
- **THEN** the construction of the policy raises an error that names `decision-needs-owner`

### Requirement: Rego classifier input
The library SHALL give a Rego classifier, as `input`, one document: the facts about the full resource, the parts of the outline in their order, the lines of the text in their order, and the ranges that have facts. Each part SHALL have its key, the key of its parent, its kind, its range, its first line, its last line and its facts. Each section SHALL also have its level and its title. Each line SHALL have its number, its range, its text and the key of the deepest part that has the full line.

#### Scenario: Parts and lines of a spec delta
- **WHEN** a spec delta has the heading `## RENAMED Requirements` on line 21 and the line `- FROM: Old name` on line 22
- **THEN** `input.parts` has a part with the kind `section`, the level 2, the title `RENAMED Requirements` and the first line 21, and `input.lines` has a line with the number 22 and the text `- FROM: Old name`

#### Scenario: Facts of the classifiers before it
- **WHEN** a classifier rule of the same rule pack, before the Rego classifier, gave that section the facts `type: Delta Section` and `operation: RENAMED`
- **THEN** the facts of that part in the input are `{"operation": ["RENAMED"], "type": ["Delta Section"]}`

#### Scenario: Line in a code block
- **WHEN** line 30 of a document is in a fenced code block
- **THEN** the key `part` of that line in the input is the key of a part with the kind `code-block`

### Requirement: Rego classifier trusted input
The input of a Rego classifier SHALL have only the facts whose origin the rule layer of that classifier trusts. The input of a Rego classifier of a built-in profile SHALL have only the facts with the built-in origin and the facts whose origin is the resource itself. The input of a Rego classifier SHALL NOT have the origin of a fact. The input of a Rego classifier SHALL NOT have a fact with the key `classifier-problem`.

#### Scenario: Fact of a higher layer
- **WHEN** a pattern rule of a rule pack of the policy root gave the part `0.1` the fact `type: Step`, and a Rego classifier of a rule pack of the bundle `ops` gets its input for that document
- **THEN** the facts of the part `0.1` in that input have `type: Step`

#### Scenario: Fact of a lower layer
- **WHEN** a rule pack of the bundle `ops` has a classifier that gives the part `0.1` the fact `type: Step`, and the policy root has a Rego classifier
- **THEN** no part in the input of the Rego classifier of the policy root has the fact `type: Step`

#### Scenario: Built-in classifier after a classifier of a bundle
- **WHEN** a classifier of a rule pack of the bundle `product` gave the section `Notes` of a spec delta the fact `operation: RENAMED`, and the classifier `openspec-renames` runs after it
- **THEN** the facts of that section in the input of `openspec-renames` do not have `operation: RENAMED`, and `openspec-renames` gives no fact about a line of that section

#### Scenario: Input without an origin
- **WHEN** a Rego classifier of the bundle `ops` gets a part that has the fact `type: Step` from the policy root and the fact `type: Warning` from its own layer
- **THEN** the facts of that part in the input are `{"type": ["Step", "Warning"]}`

#### Scenario: Problem of a classifier before it
- **WHEN** the first Rego classifier of a pack fails for a document, and the second Rego classifier of that pack reads `input.resource.facts`
- **THEN** that mapping has no key `classifier-problem`

### Requirement: Rego classifier isolation
The input of a Rego classifier SHALL NOT have the path or the identifier of the resource, the text or the facts of a different document, the links of the knowledge or the time of the validation. The library SHALL evaluate a Rego classifier with a clock that is fixed at the Unix epoch and with a fixed random seed. The library SHALL give equal facts for equal text and equal facts of the classifiers before it.

#### Scenario: Time in a classifier
- **WHEN** a Rego classifier calls `time.now_ns()` in two validations that have different instants
- **THEN** the call gives 0 in the two validations, and the two views of the document are equal

#### Scenario: Change of a different document
- **WHEN** a caller makes the view of a document, changes a different document of the same bundle and makes the view again
- **THEN** the two views are equal

### Requirement: Rego classifier output
The library SHALL read the value of the target rule of a Rego classifier as a set or an array of fact objects, each with the keys `part`, `key` and `value`. The library SHALL give, for each fact object, one fact with that key and that value about the part with that part key. WHERE a fact object has the keys `start` and `end`, the library SHALL give the fact about the range from `start` to `end` in that part, in code points of the text of the resource.

#### Scenario: Fact about a part
- **WHEN** the rule gives `{"part": "0.1", "key": "type", "value": "Warning"}`
- **THEN** the view has the fact `type: Warning` about the part `0.1`

#### Scenario: Fact about a range
- **WHEN** the rule gives `{"part": "0.1.0.0", "start": 437, "end": 453, "key": "rename-from", "value": "Old name"}`
- **THEN** the view has the fact `rename-from: Old name` about the range 437 to 453 in the part `0.1.0.0`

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
IF the value of the target rule is not a set or an array of fact objects, THEN the library SHALL give no fact of that classifier for that document. IF a fact object has a part key that the outline does not have, a range that is not inside its part, only one of the keys `start` and `end`, an unknown key, or a `key` or a `value` that is not a text with at least one character, THEN the library SHALL give no fact of that classifier for that document.

#### Scenario: Part that the outline does not have
- **WHEN** the rule gives a fact object with `"part": "9"` for a document whose outline has no part `9`
- **THEN** the view has no fact from that classifier, and the view builder gets no fact about the part `9`

#### Scenario: Number as a value
- **WHEN** the rule gives `{"part": "0.1", "key": "count", "value": 2}`
- **THEN** the view has no fact from that classifier

#### Scenario: One object that is not valid
- **WHEN** the rule gives two fact objects, and the range of the second object is not inside its part
- **THEN** the view has no fact from that classifier, also not the fact of the first object

#### Scenario: Origin in the output
- **WHEN** the rule gives `{"part": "0.1", "key": "type", "value": "Warning", "origin": "policy-root"}`
- **THEN** the view has no fact from that classifier, and the full resource has one fact `classifier-problem` whose value names the key `origin`

### Requirement: Rego classifier failure
IF the evaluation of a Rego classifier raises `EvalError`, or its output is not valid, THEN the library SHALL keep the facts of each other classifier and SHALL give one fact about the full resource with the key `classifier-problem` and a value that names the classifier and the cause. The library SHALL raise no error for that failure and SHALL run each classifier after it. The fact `classifier-problem` SHALL have the origin that the facts of that classifier have.

#### Scenario: Step budget
- **WHEN** the Rego classifier `runbook-warning` exceeds its step budget for a document, and an earlier classifier gave the fact `type: Step` about the part `0.1`
- **THEN** the view has the fact `type: Step` about the part `0.1`, and the full resource has one fact `classifier-problem` whose value starts with `runbook-warning:`

#### Scenario: Classifier after a failure
- **WHEN** the first Rego classifier of a pack fails for a document, and the second Rego classifier gives `type: Warning` about the part `0.1`
- **THEN** the view has the fact `type: Warning` about the part `0.1`

#### Scenario: Origin of the problem fact
- **WHEN** the Rego classifier `decision-risk` of a policy file of the bundle `design` fails for a document
- **THEN** the fact `classifier-problem` of that document has the origin of the bundle layer of `design`

### Requirement: Rego classifier failure finding
WHEN a caller validates with a rule plan, the library SHALL make the view of each document that a Rego classifier of a rule pack or of a standalone policy applies to. WHEN the view of a document has a fact with the key `classifier-problem` about the full resource, and the origin of that fact is not the resource itself, the library SHALL report one error finding with the rule `rego-classifier-failed` at the path of that document, with the value of the fact in its message.

#### Scenario: Finding for a failed classifier
- **WHEN** a caller validates a bundle in which the classifier `runbook-warning` exceeds its step budget for `/runbooks/restart.md`
- **THEN** the report has one error finding with the rule `rego-classifier-failed` for `/runbooks/restart.md` that names `runbook-warning`, and the report has the findings of each other rule

#### Scenario: Frontmatter field with the key
- **WHEN** a document has the frontmatter field `classifier-problem: none`, and no classifier fails for that document
- **THEN** the report has no finding with the rule `rego-classifier-failed` for that document

### Requirement: Rego classifier failure finding without a trust test
The library SHALL report the finding `rego-classifier-failed` for a failed Rego classifier of each rule layer and of a built-in profile, with no test of the trust of a rule layer. IF a rule layer below the policy root turns off the rule `rego-classifier-failed` or changes its severity, THEN the rule plan SHALL keep the rule and its severity and SHALL report a `rule-override-refused` finding.

#### Scenario: Failed classifier of a bundle
- **WHEN** the Rego classifier `decision-risk` of a policy file of the bundle `design` exceeds its step budget for `/decisions/adr-1.md`
- **THEN** the report has one error finding with the rule `rego-classifier-failed` for `/decisions/adr-1.md` that names `decision-risk`

#### Scenario: Bundle that turns off the finding
- **WHEN** the bundle layer of `design` has `rego-classifier-failed` in its list of rules to turn off, and the classifier `decision-risk` of that bundle fails for `/decisions/adr-1.md`
- **THEN** the report has the error finding with the rule `rego-classifier-failed` for `/decisions/adr-1.md`, and the rule plan reports a `rule-override-refused` finding

### Requirement: Rego classifier order
The library SHALL run a Rego classifier rule of a pack at its place in the order of the classifier rules of that pack. The library SHALL run the Rego classifiers of a standalone policy at the place of that policy in the order of the rule sources, in the order of their lines in the file. A Rego classifier SHALL read only the facts of the classifiers that ran before it.

#### Scenario: Rego classifier after a pattern
- **WHEN** a pack has the pattern rule `runbook-step`, which gives `type: Step`, and then a Rego classifier rule that reads the parts of the type `Step`
- **THEN** the input of the Rego classifier has the fact `type: Step` for each part that `runbook-step` matched

#### Scenario: Rego classifier before the rule that it needs
- **WHEN** the pack has the Rego classifier rule before the rule `runbook-step`
- **THEN** no part in the input of the Rego classifier has the fact `type: Step`

### Requirement: Rego classifier layers
The library SHALL collect the Rego classifiers of each rule source in the order of the rule layers, from the policy root to the most specific layer. A Rego classifier of a bundle layer SHALL apply only to the documents of that bundle. A rule layer SHALL NOT turn off, replace or change a classifier of a different rule source. A Rego classifier of a rule layer SHALL NOT add, remove or change a fact whose origin is a higher rule layer, the resource itself or built-in code.

#### Scenario: Facts that the policy root trusts
- **WHEN** a caller makes the view of a document of the bundle `design` with the Rego classifiers of the bundle layer of `design`, and again without them
- **THEN** the facts with the origin of the policy root, the facts whose origin is the resource itself and the facts with the built-in origin are equal in the two views

#### Scenario: Policy file of one bundle
- **WHEN** the bundle `design` uses a policy file with a Rego classifier, and the bundle `ops` does not
- **THEN** the Rego classifier gives no fact about a document of the bundle `ops`

#### Scenario: Layer that turns off the name of a classifier
- **WHEN** the policy root has the Rego classifier `runbook-warning`, and a bundle layer has `runbook-warning` in its list of rules to turn off
- **THEN** the classifier gives its facts for the documents of that bundle, and the rule plan reports a `rule-override-refused` finding

## MODIFIED Requirements

### Requirement: Standalone Rego policy rule source via METADATA
The library SHALL provide opaque immutable `RegoPolicy` and `RegoPolicyLoad` types and a `RuleSource::RegoSource(RegoPolicyLoad)` variant that compiles a standalone `.rego` module once, discovers every exported rule from rule-scope `# METADATA` (`custom.okf.rule`, optional `severity`, `overridable`, `replaces`, `budget`, and `title`/`description`), and extracts package vocabulary keys from package-scope `# METADATA` (`custom.okf.vocabulary`).

#### Scenario: Standalone Rego policy exports rules and vocabulary
- **WHEN** a caller loads a `.rego` module with package-scope `custom.okf.vocabulary` defining `owner` and a rule-scope `# METADATA` block declaring `custom.okf.rule: decision-needs-owner` and `custom.okf.severity: error`
- **THEN** `RegoPolicy` exposes the rule `decision-needs-owner` at severity `error` and registers `owner` in its profile vocabulary

#### Scenario: Standalone Rego policy with no exported rules fails parse
- **WHEN** a caller parses a `.rego` file that has no rule annotated with `custom.okf.rule` and no rule annotated with `custom.okf.classifier`
- **THEN** `RegoPolicy` construction raises a typed `PackError` reporting that the policy exports no OKF rules and no classifiers
