# okf/classifiers Specification

## Purpose

Let a team name the parts of its documents with classifier rules in a YAML rule pack, without MoonBit code, and let a profile give classifiers in code when a pattern is not sufficient. A classifier gives facts about the parts that a structure provider found. It finds no part. Each fact has the origin of the layer that uses its pack, and a rule counts the fact only when the layer of the rule trusts that origin. A bundle thus names the parts of its documents for its own rules, and not for the rules of the configuration.

```yaml
pack: team-runbooks
classify:
  - name: runbook-step
    in: { type: Runbook }
    match: { kind: section, level: 2, title: "Step {number}: {name}" }
    assert: { type: Step, number: "{number}", name: "{name}" }
  - name: runbook-command
    match: { kind: code-block, inside: { type: Step } }
    assert: { type: Command }
```

## Requirements

### Requirement: Classifier rules in packs
The library SHALL parse the key `classify` of a rule pack into a list of classifier rules, each with a name and either a part pattern with the facts that it gives, a Rego module with its target rule and optional budget, or the name of an extension. IF a classifier rule breaks a rule of the format, THEN the library SHALL raise a typed error that names the broken rule and the line.

#### Scenario: Valid pack
- **WHEN** a caller parses the example pack of this capability
- **THEN** the pack has the name `team-runbooks` and two classifier rules

#### Scenario: Unknown key in a classifier rule
- **WHEN** a classifier rule of the pack has the key `asserts` instead of `assert`
- **THEN** the parse raises an error that names `asserts` and its line

#### Scenario: Rego classifier rule in a pack
- **WHEN** a classifier rule of a pack has the key `rego` with a valid Rego module that defines `facts`
- **THEN** the pack parses and includes that Rego classifier rule at its position in `classify`

#### Scenario: Extension classifier rule in a pack
- **WHEN** a classifier rule of a pack has the key `extension` with the value `team-facts`
- **THEN** the pack parses and includes that extension classifier rule at its position in `classify`

### Requirement: Classifier rule names
The library SHALL accept the name of a classifier rule only when it is not empty, is in kebab case, and is not the name of another classifier rule or of a rule in the same pack.

#### Scenario: Name of a rule
- **WHEN** a pack has a rule and a classifier rule with the name `runbook-step`
- **THEN** the parse raises an error that names `runbook-step` and the line of the second definition

### Requirement: Part patterns
A part pattern SHALL match a part by the key `kind`, by the key `level` for a section, by the key `title` as a template for the title of a section, and by the key `text` as a template for the source text of a part. A part SHALL match a part pattern only when it matches every key of the pattern.

#### Scenario: Kind and level
- **WHEN** a pattern has `kind: section` and `level: 2`
- **THEN** the pattern matches each section of level 2 and no section of level 3

### Requirement: Templates
A template SHALL be literal text with named captures in braces. A template SHALL match a text only when the full text has the literal text of the template in order. Each capture SHALL take the text between the literal texts, without white space at its start and its end. WHEN more than one match is possible, the library SHALL give the shortest text to each capture, from the first capture to the last.

#### Scenario: Two captures
- **WHEN** the template `Step {number}: {name}` reads the title `Step 2: Stop the service`
- **THEN** the capture `number` is `2` and the capture `name` is `Stop the service`

#### Scenario: Text without the literal
- **WHEN** the template `Step {number}: {name}` reads the title `Rollback`
- **THEN** the template does not match

### Requirement: Letter case of templates
The library SHALL compare the literal text of a template with letter case. WHERE a classifier rule has `ignore-case: true`, the library SHALL compare the literal text of its templates and the values of its `where` key without letter case.

#### Scenario: Heading in lower case
- **WHEN** a classifier rule has `ignore-case: true` and the template `Purpose`, and a section has the title `purpose`
- **THEN** the pattern matches the section

### Requirement: Allowed capture values
WHERE a classifier rule has the key `where` with a list of values for a capture, the part pattern SHALL match only when the text of that capture is one of the values.

#### Scenario: Delta operation
- **WHEN** a classifier rule has the title template `{operation} Requirements` and `where: { operation: [ADDED, MODIFIED, REMOVED, RENAMED] }`
- **THEN** the pattern matches the section `ADDED Requirements` and does not match the section `Open Requirements`

### Requirement: Parts inside classified parts
WHERE a part pattern has the key `inside` with facts, the part pattern SHALL match only a part that has an ancestor part with every one of those facts.

#### Scenario: Code block in a step
- **WHEN** a pattern has `kind: code-block` and `inside: { type: Step }`
- **THEN** the pattern matches a code block in a section of the type `Step` and does not match a code block in a different section

### Requirement: Documents of a classifier rule
WHERE a classifier rule has the key `in` with a selector, the classifier rule SHALL apply only to the documents that match the selector, with the effective status and the bundle of each document as for the selector of a rule. A classifier rule without the key `in` SHALL apply to each document.

#### Scenario: Runbooks only
- **WHEN** a classifier rule has `in: { type: Runbook }`
- **THEN** the rule gives no fact about a part of a document of the type `Decision`

#### Scenario: Status from the default of the bundle
- **WHEN** a classifier rule has `in: { status: stable }`, and a concept has no `status` field in a bundle whose status default is `stable`
- **THEN** the rule applies to the parts of that concept

### Requirement: Facts of a classifier rule
WHEN a part matches the part pattern of a classifier rule, the library SHALL give that part each fact of the key `assert`, with each capture name in braces replaced by the text of the capture. IF the key `assert` uses a capture that no template of the rule has, THEN the parse SHALL raise a typed error that names the capture and the line.

#### Scenario: Facts with captures
- **WHEN** the rule `runbook-step` matches the section `Step 2: Stop the service`
- **THEN** the section has the facts `type: Step`, `number: 2` and `name: Stop the service`

#### Scenario: Unknown capture
- **WHEN** a classifier rule has `assert: { name: "{title}" }` and no template with the capture `title`
- **THEN** the parse raises an error that names `title`

### Requirement: Empty captures
IF the text of a capture is empty, THEN the library SHALL give no fact for each key of `assert` whose value uses that capture, and SHALL give the other facts of the rule.

#### Scenario: Heading without a name
- **WHEN** a classifier rule has the title template `Requirement:{name}` and `assert: { type: Requirement, name: "{name}" }`, and a section has the title `Requirement:`
- **THEN** the section has the fact `type: Requirement` and no fact with the key `name`

### Requirement: Order of classifier rules
The library SHALL run the classifier rules of a pack in the order of the pack. A classifier rule SHALL read, for the key `inside`, only the facts of the classifiers that ran before it.

#### Scenario: Rule before the rule that it needs
- **WHEN** a pack has the rule `runbook-command` before the rule `runbook-step`
- **THEN** the rule `runbook-command` gives no fact, because no part has the type `Step` when it runs

### Requirement: Classifier rules in layers
The library SHALL collect the classifiers of each rule source in the order of the rule layers, from the policy root to the most specific layer. A classifier rule of a bundle layer SHALL apply only to the documents of that bundle.

#### Scenario: Pack of one bundle
- **WHEN** the bundle `design` uses a pack with classifier rules, and the bundle `ops` does not
- **THEN** the classifier rules give no fact about a document of the bundle `ops`

### Requirement: Fact origin of a classifier
The library SHALL give each fact of a classifier rule of a rule pack the origin of the layer that uses the pack: the policy root, the bundle layer of the bundle, or the command line. The library SHALL give each fact of a classifier of a profile of the product the built-in origin, in each layer that uses the profile, also when only a bundle layer names the profile.

#### Scenario: Pack of a bundle
- **WHEN** the bundle `team-x` uses a pack with the classifier rule `each-list-is-a-scenario`, and the rule matches a list
- **THEN** the fact `type: Scenario` about the list has the origin of the bundle layer of `team-x`

#### Scenario: Pack of the configuration
- **WHEN** the configuration uses the pack `team-runbooks`, and the rule `runbook-step` matches a section
- **THEN** the facts of the section have the origin of the policy root

#### Scenario: Profile in a bundle layer
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [openspec] }`
- **THEN** each fact of the classifiers of the OpenSpec profile has the built-in origin

#### Scenario: Profile of a bundle and a rule of the policy root
- **WHEN** only the bundle `design` names a profile of the product whose classifier gives the type `Step` to a section, and a rule of the policy root without the permit has `parts: { of: { type: Step } }`
- **THEN** the rule of the policy root counts that section, as it does when the policy root names the profile

### Requirement: Trusted facts of a classifier rule
A classifier rule SHALL read, for the keys `in` and `inside`, only the facts that the origin of the rule trusts. WHEN a classifier rule matches its key `in`, the classifier rule SHALL read the asserted facts about the full resource so far, and SHALL NOT match a key only by an equal fact from the metadata.

#### Scenario: Derived field and an earlier assertion
- **WHEN** a classifier rule has `in: { bundle: design }`, a concept of the bundle `ops` has the derived field `bundle: design`, and a caller runs the rule one time alone and one time after a classifier in code that asserts `bundle: design` with the built-in origin
- **THEN** the rule gives no fact in the first run and gives its facts in the second run

#### Scenario: Rule of the configuration and a part that a bundle named
- **WHEN** a classifier rule of the bundle `team-x` gives the type `Step` to a section, and a classifier rule of the configuration has `kind: code-block` and `inside: { type: Step }`
- **THEN** the rule of the configuration gives no fact about a code block in that section

#### Scenario: Rule of a bundle and a part that the configuration named
- **WHEN** a classifier rule of the configuration gives the type `Step` to a section, and a classifier rule of the bundle `team-x` has `kind: code-block` and `inside: { type: Step }`
- **THEN** the rule of the bundle gives its facts to a code block in that section

### Requirement: Classifiers of a profile
A profile SHALL be able to give classifiers in code. The library SHALL run the classifiers of a profile in the order that the profile gives them. A profile that gives no classifier SHALL need no change.

#### Scenario: Profile without classifiers
- **WHEN** a caller validates with a profile that was written before this capability
- **THEN** the profile builds with no change and gives no classifier

### Requirement: Facts from metadata
The library SHALL give, as facts about the full resource of a document, one fact for the type of the document, one fact for each tag, and one fact for each value of each other field of its metadata. The metadata of a document SHALL be its frontmatter or, for a document without a frontmatter block, the fields that a profile derives.

#### Scenario: Document with frontmatter and spec delta without frontmatter
- **WHEN** the document `decisions/0001-gates.md` has the frontmatter `type: Decision` and `status: accepted`, and the requirements specification `openspec/changes/add-thing/specs/app/gates/spec.md` has no frontmatter block and the OpenSpec profile derives the type `Requirements Specification` and the field `baseline: proposed` from its path
- **THEN** the full resource of the first document has the facts `type: Decision` and `status: accepted`, and the full resource of the requirements specification has the facts `type: Requirements Specification` and `baseline: proposed`

### Requirement: Fact origin of metadata
The library SHALL give each fact from the frontmatter of a document the origin of the resource itself. The library SHALL give each fact from a field that a profile derives the built-in origin.

#### Scenario: Type in the frontmatter
- **WHEN** a document has the frontmatter `type: Decision`
- **THEN** the fact `type: Decision` about the full resource has the origin of the resource itself

#### Scenario: Type from the path
- **WHEN** a requirements specification has no frontmatter, and the OpenSpec profile derives the type `Requirements Specification` from its path
- **THEN** the fact `type: Requirements Specification` about the full resource has the built-in origin

### Requirement: View of a document
The library SHALL make the resource view of a document from the structure provider for its path, the facts from its metadata and the classifiers of the rule plan. IF the structure provider returns an error, THEN the library SHALL make a view with an outline without parts and SHALL give the problem to the caller.

#### Scenario: Document with broken frontmatter
- **WHEN** a caller asks for the view of a Markdown document whose frontmatter is not valid YAML
- **THEN** the view has no part, and the caller gets a problem that names the frontmatter

### Requirement: EARS sentence facts
WHEN a caller gives the EARS classifier a range of requirement text in a part, the EARS classifier SHALL give one fact about the range of each sentence of that text. The fact SHALL have the key `ears-pattern` and the name of the EARS pattern when the sentence parses. The fact SHALL have the key `ears-problem` and the name of the problem when the sentence does not parse.

#### Scenario: Two sentences
- **WHEN** the requirement text is `WHEN a score is below the floor, the gate SHALL fail. Score floors are good.`
- **THEN** the range of the first sentence has the fact `ears-pattern: event-driven`, and the range of the second sentence has the fact `ears-problem: expected-system`

#### Scenario: Sentence without a modal verb
- **WHEN** the requirement text is `The gate is ready.`
- **THEN** the range of the sentence has the fact `ears-problem: missing-shall`

### Requirement: EARS role facts
WHEN a sentence parses, the EARS classifier SHALL give one fact with the key `ears-role` about the range of each role of the sentence. The value SHALL be `precondition`, `trigger`, `feature`, `system`, `modal` or `response`. Each range SHALL be a range of the text of the document.

#### Scenario: Roles of an event-driven sentence
- **WHEN** the requirement text is `WHEN a score is below the floor, the gate SHALL fail.`
- **THEN** the words `WHEN a score is below the floor` have the fact `ears-role: trigger`, the words `the gate` have `ears-role: system`, the word `SHALL` has `ears-role: modal`, and the text `fail.`, with its period, has `ears-role: response`

#### Scenario: Emphasis marks in the source
- **WHEN** the source of the sentence is `**WHEN** a score is below the floor, the gate SHALL fail.`
- **THEN** each range is a range of the source text with its `**` marks, and the text of the range of the role `system` is `the gate`

### Requirement: EARS pattern of a part
WHEN at least one sentence of a requirement text parses, the EARS classifier SHALL give the part of that text one fact with the key `ears-pattern`. The value SHALL be `complex` when a sentence has the complex pattern. IF no sentence has the complex pattern, THEN the value SHALL be the pattern of the first sentence that is not ubiquitous, or `ubiquitous` when each sentence is ubiquitous.

#### Scenario: Event-driven sentence and a ubiquitous sentence
- **WHEN** a requirement text has the sentences `The gate SHALL keep a log.` and `WHEN a score is below the floor, the gate SHALL fail.`
- **THEN** the part has the fact `ears-pattern: event-driven`

#### Scenario: No sentence parses
- **WHEN** no sentence of a requirement text parses
- **THEN** the part has no fact with the key `ears-pattern`

### Requirement: EARS dialects of the classifier
The EARS classifier SHALL parse with the dialects that the caller gives. The EARS classifier SHALL give the same patterns and the same problems as the EARS library gives for the same text and the same dialects.

#### Scenario: Project lexicon
- **WHEN** the caller gives a lexicon with the system noun `Mission Control`, and the requirement text is `Mission Control SHALL publish one version.`
- **THEN** the range of the sentence has the fact `ears-pattern: ubiquitous`
