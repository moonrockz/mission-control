# Spec Delta

## MODIFIED Requirements

### Requirement: Rego classifier input
The library SHALL give a Rego classifier, as `input`, one document: the facts about the full resource, the parts of the outline in their order, the lines of the text in their order, and the ranges that have facts. Each part SHALL have its key, its kind and its facts. Each section SHALL also have its level and its title. Each line SHALL have its number, its range and its text.

#### Scenario: Parts and lines of a spec delta
- **WHEN** a proposed requirements specification has the heading `## RENAMED Requirements` on line 21 and the line `- FROM: Old name` on line 22
- **THEN** `input.parts` has a part with the kind `section`, the level 2, the title `RENAMED Requirements` and the first line 21, and `input.lines` has a line with the number 22 and the text `- FROM: Old name`

#### Scenario: Facts of the classifiers before it
- **WHEN** a classifier rule of the same rule pack, before the Rego classifier, gave that section the facts `type: Delta Section` and `operation: RENAMED`
- **THEN** the facts of that part in the input are `{"operation": ["RENAMED"], "type": ["Delta Section"]}`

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

### Requirement: Rego classifier problem value
The value of a fact `classifier-problem` SHALL start with the name of the classifier, the word `in` and its rule source, which is the path of its rule pack or standalone policy as the rule plan names it, or the word `profile` and the name of its built-in profile. The value SHALL then have a colon, a space and the cause.

#### Scenario: Two classifiers with one name in two sources
- **WHEN** the policy files `rules/a.rego` and `rules/b.rego` of the bundle `design` each have the Rego classifier `decision-risk`, and the two classifiers exceed their step budgets for `/decisions/adr-1.md`
- **THEN** the view has two facts `classifier-problem`, one with a value that starts with `decision-risk in rules/a.rego:` and one with a value that starts with `decision-risk in rules/b.rego:`

#### Scenario: Classifier of a built-in profile
- **WHEN** the classifier `openspec-renames` exceeds its step budget for a proposed requirements specification
- **THEN** the value of the fact `classifier-problem` starts with `openspec-renames in profile openspec:`

### Requirement: Rego classifier step total and built-in classifiers
The library SHALL NOT take the budget of a Rego classifier of a built-in profile from the total steps for one view. WHEN the total steps for one view have no rest, the library SHALL run each pattern classifier, each classifier in code and each Rego classifier of a built-in profile that comes after.

#### Scenario: Bundle classifiers that use the total
- **WHEN** the Rego classifiers of a rule pack of the bundle `product` use the total steps for the view of a proposed requirements specification, and the classifier `openspec-renames` runs after them
- **THEN** `openspec-renames` gives its facts, and the view has no fact `classifier-problem` that names `openspec-renames`

#### Scenario: Pattern rule after the total is used
- **WHEN** the total steps for one view have no rest, and a pattern classifier rule comes after the last Rego classifier
- **THEN** the pattern rule gives its facts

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
