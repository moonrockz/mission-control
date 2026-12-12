# tooling/domain-language Specification

## Purpose

Give the people and the agents of this repository one vocabulary. The project data dictionary is the RDF files under `.mission-control/dictionary/` of this repository. It is the single source of the domain terms: the delivery model, the artifact kinds, the terms of the software factory and the terms of the frameworks that Mission Control maps. The skill `domain-language` keeps the dictionary correct during the work, and the draft check `term-audit` measures how much of the guidance uses the preferred terms.

The words of this capability:

- A preferred label is the `skos:prefLabel` of a concept, or the `rdfs:label` of a class or a property.
- A non-preferred label is a `skos:altLabel` of a term. The audit of `cli/dictionary` reports a non-preferred label and names the preferred label.
- The canonical form is the Turtle text that `mission-control dictionary` writes, as `cli/dictionary` defines it.
- An artifact term of a framework is the name that the framework gives to a kind of artifact, such as `Delta spec` of OpenSpec.

## Requirements

### Requirement: Single source of the domain vocabulary
The repository SHALL keep its domain terms in the project data dictionary, and SHALL have no file `CONTEXT.md` at its root. The file `AGENTS.md` SHALL state that the repository has no `CONTEXT.md` and that a domain term goes to the project data dictionary. The row `Domain language` of the table of parts in `SOFTWARE_FACTORY.md` SHALL point to `.mission-control/dictionary/`.

#### Scenario: Agent that looks for the terms
- **WHEN** an agent reads the row `Domain language` of `SOFTWARE_FACTORY.md`
- **THEN** the row sends the agent to `.mission-control/dictionary/`, and the repository has no `CONTEXT.md`

#### Scenario: Agent with a habit from a different repository
- **WHEN** an agent wants to record a term in a `CONTEXT.md` file
- **THEN** `AGENTS.md` tells the agent that this repository has no such file and that the term goes to the project data dictionary

### Requirement: Files of the project data dictionary
The project data dictionary SHALL have the files `delivery-model.ttl`, `artifact-kinds.ttl` and `software-factory.ttl`, and one file `frameworks/<id>.ttl` for each of the frameworks `openspec`, `bmad`, `lid` and `spec-kit`. Each file SHALL be a Turtle file in the canonical form, with LF line ends on each system. Each definition and each label of the files SHALL have the language `en`.

#### Scenario: Dictionary of this repository
- **WHEN** a user runs `mission-control dictionary show` at the root of this repository
- **THEN** the command shows the terms of the seven files, reports no problem and exits with 0

#### Scenario: Checkout on Windows
- **WHEN** a user clones the repository on Windows with the default settings of Git
- **THEN** each file of the project data dictionary has LF line ends and the same bytes as on Linux

### Requirement: Classes of the delivery model
The file `delivery-model.ttl` SHALL define, in the namespace `https://mission-control.local/ns/delivery#`, one `rdfs:Class` for each of these terms: Workflow, Stage, Transition, Gate, Contract, Artifact, Artifact kind, Producer, Work item and Layer. Each class SHALL have its preferred label as `rdfs:label` and its definition as `rdfs:comment`.

#### Scenario: Stage
- **WHEN** a user runs `mission-control dictionary show Stage`
- **THEN** the command shows the class `https://mission-control.local/ns/delivery#Stage`, and its definition says that a stage is a place where a work item is and that it maps to a state of an OKF register

#### Scenario: Work item without a change folder
- **WHEN** a reader looks for the meaning of `Work item`
- **THEN** the definition says that a work item is one thing that moves through a workflow, such as a change or a wave of a campaign, and that it does not need a change folder

#### Scenario: Run is not a work item
- **WHEN** a reader looks for the meaning of `Work item`
- **THEN** the definition says that a run is the record of the work on a work item, and that a run is not a work item

#### Scenario: Artifact
- **WHEN** a reader looks for the meaning of `Artifact`
- **THEN** the definition says that an artifact has an identity, a producer and a status that a check can read, with the examples of a file, a pull request, a check result, a review verdict and an approval

### Requirement: Properties of the delivery model
The file `delivery-model.ttl` SHALL define one `rdf:Property` for each of these links: `hasStage`, `hasTransition`, `fromStage`, `toStage`, `hasGate`, `hasContract`, `requires`, `produces`, `ofKind`, `producedBy`, `inStage`, `followsWorkflow` and `definedIn`. Each property SHALL have an `rdfs:label`, an `rdfs:comment`, and an `rdfs:domain` and an `rdfs:range` that are classes of the file.

#### Scenario: Producer of an artifact
- **WHEN** a reader looks at the property `producedBy`
- **THEN** its domain is the class `Artifact` and its range is the class `Producer`

#### Scenario: Contract of a stage
- **WHEN** a reader looks at the properties `requires` and `produces`
- **THEN** each has the domain `Contract` and the range `Artifact kind`

### Requirement: Scheme of the artifact kinds
The file `artifact-kinds.ttl` SHALL define one `skos:ConceptScheme` in the namespace `https://mission-control.local/ns/artifact-kind#`, with one concept for each of these kinds: Requirements specification, Proposal, Design, Task list, Wave plan, Code, Test, Documentation, Pull request, Check result, Review verdict, Approval, Owner approval, Security sign-off, Issue and Release. Each concept SHALL have a preferred label and a `skos:definition`, and SHALL be in the scheme.

#### Scenario: Requirements specification
- **WHEN** a user runs `mission-control dictionary show "Requirements specification"`
- **THEN** the command shows the concept `https://mission-control.local/ns/artifact-kind#requirements-specification`, and the concept has no label `Spec Delta`

#### Scenario: Baseline of a requirements specification
- **WHEN** a reader looks at the notes of the concept `Requirements specification`
- **THEN** one note names the baselines `proposed` and `current` and the changes `added`, `modified` and `removed` of a requirement, which are the words of the product for a specification of a change and for an accepted specification

#### Scenario: Kinds of approval
- **WHEN** a reader looks at the concepts `Owner approval` and `Security sign-off`
- **THEN** each has the statement `skos:broader` with the concept `Approval`

### Requirement: Type of an artifact kind
Each concept of `artifact-kinds.ttl` SHALL have an `rdf:type` statement with `skos:Concept` and an `rdf:type` statement with the class `Artifact kind` of the delivery model, so that a reader needs no inference to find that the concept is in the range of `requires`, `produces` and `ofKind`.

#### Scenario: Design
- **WHEN** a reader looks at the statements of the concept `Design` in `artifact-kinds.ttl`
- **THEN** the concept has the types `skos:Concept` and `https://mission-control.local/ns/delivery#ArtifactKind`

#### Scenario: Concept that a command adds
- **WHEN** a contributor adds a kind with `mission-control dictionary add --file artifact-kinds.ttl` and does not add the type `Artifact kind`
- **THEN** the test of the dictionary fails and names the concept

### Requirement: Mapping schemes of the frameworks
Each file `frameworks/<id>.ttl` SHALL define one `skos:ConceptScheme` in the namespace `https://mission-control.local/ns/framework/<id>#`, and the scheme SHALL give the address of the documentation of the framework with `dcterms:source`. Each concept of the scheme SHALL have the label that the framework uses, a definition, and exactly one mapping to an artifact kind, with `skos:exactMatch`, `skos:closeMatch` or `skos:broadMatch`.

#### Scenario: Delta spec of OpenSpec
- **WHEN** a reader looks at the concept `Delta spec` of `frameworks/openspec.ttl`
- **THEN** the concept has `skos:closeMatch` with the artifact kind `Requirements specification`, and a note that names the baseline `proposed`

#### Scenario: Spec of OpenSpec
- **WHEN** a reader looks at the concept `Spec` of `frameworks/openspec.ttl`
- **THEN** the concept has `skos:closeMatch` with the artifact kind `Requirements specification` and a note that names the baseline `current`, because the artifact kind also has the specifications with the baseline `proposed`

#### Scenario: Design of LID
- **WHEN** a reader looks at the concept `HLD` of `frameworks/lid.ttl`
- **THEN** the concept has `skos:broadMatch` with the artifact kind `Design`, because the kind is more general than the term

#### Scenario: Framework term in the guidance
- **WHEN** a guide has the text `delta spec` and a user audits the guide
- **THEN** the audit gives no finding for that text, because `Delta spec` is the preferred label of a term of the framework

### Requirement: Evidence of a framework mapping
Each concept of a framework file that has `skos:exactMatch` or `skos:closeMatch` SHALL give, with `dcterms:source`, the address of a public page of the framework that supports the mapping. IF no public page of the framework supports an exact or a close mapping of a term, THEN the file of the framework SHALL use `skos:broadMatch` for that term.

#### Scenario: Close mapping with its page
- **WHEN** a reader looks at a concept of `frameworks/spec-kit.ttl` that has `skos:closeMatch`
- **THEN** the concept has a `dcterms:source` statement with the address of a page of the Spec Kit documentation

#### Scenario: Close mapping without a page
- **WHEN** a contributor adds a concept with `skos:closeMatch` and no `dcterms:source` to a framework file
- **THEN** the test of the dictionary fails and names the concept

### Requirement: Work item terms of the frameworks
WHERE a framework has a term for a kind of work item, the file of the framework SHALL define that term as an `rdfs:Class` with `rdfs:subClassOf` to the class `Work item` of the delivery model. Each class of a framework file SHALL have its label as `rdfs:label` and its definition as `rdfs:comment`.

#### Scenario: Change of OpenSpec
- **WHEN** a reader looks at the term `Change` of `frameworks/openspec.ttl`
- **THEN** the term is a class that has the statement `rdfs:subClassOf` with the class `Work item`

### Requirement: Terms of the software factory
The file `software-factory.ttl` SHALL define one `skos:ConceptScheme` in the namespace `https://mission-control.local/ns/factory#`, with one concept for each of these terms: Delivery flow, Standard flow, Campaign, Campaign flow with landing waves, CI-optimized campaign flow, Spike flow, Squash wave, Landing wave, Integration branch, Working branch, Orchestrator, Worker, Final pull request and Delivery checkpoint. Each concept SHALL have a preferred label and a `skos:definition`.

#### Scenario: Squash wave and landing wave
- **WHEN** a reader looks at the concepts `Squash wave` and `Landing wave`
- **THEN** a squash wave is one squash merge into the integration branch of a CI-optimized campaign, and a landing wave is a group of changes that land in one integration pull request of the campaign flow with landing waves

### Requirement: Wave with its kind
The project data dictionary SHALL NOT have a term with the label `Wave` alone, because `SOFTWARE_FACTORY.md` uses "a wave" without the word "squash" only for a landing wave of the campaign flow with landing waves.

#### Scenario: Labels of the software factory
- **WHEN** a reader looks at the preferred labels and the non-preferred labels of `software-factory.ttl`
- **THEN** no label is `Wave`, and the two terms for a wave are `Squash wave` and `Landing wave`

#### Scenario: Four delivery flows
- **WHEN** a reader looks at the concepts `Standard flow`, `Campaign flow with landing waves`, `CI-optimized campaign flow` and `Spike flow`
- **THEN** each of the four concepts has the statement `skos:broader` with the concept `Delivery flow`, and the file has no `skos:narrower` statement

### Requirement: Preferred label for a place in a workflow
The project data dictionary SHALL give the preferred label `Stage` to the place where a work item is, and SHALL give that term the non-preferred labels `workflow state` and `workflow node`. The project data dictionary SHALL give the term `Work item` the non-preferred label `workflow item`.

#### Scenario: Guide with a non-preferred label
- **WHEN** a guide has the line `Each workflow node has a contract.` and a user audits the guide
- **THEN** the audit reports `workflow node` and names the preferred term `Stage`

#### Scenario: State of a register
- **WHEN** a guide has the line `A register has states and transitions.`
- **THEN** the audit gives no finding, because the word `state` alone is not a label of the dictionary

### Requirement: Rules for the labels of the dictionary
Each non-preferred label and each label of a deprecated term of the project data dictionary SHALL have two or more words. A non-preferred label SHALL NOT be, without regard to letter case, a preferred label or a non-preferred label of a different term, and SHALL NOT contain the preferred label of its term.

#### Scenario: Common word as a label
- **WHEN** a contributor adds `state` as a non-preferred label of `Stage` by hand
- **THEN** the test of the dictionary fails and names the label, because the label has one word

#### Scenario: Label that the audit cannot report
- **WHEN** a contributor adds `workflow stage` as a non-preferred label of `Stage`
- **THEN** the test of the dictionary fails, because each line with that label also has the preferred label

### Requirement: Test of the project data dictionary
IF a file of the project data dictionary has a load problem, is not in the canonical form, or breaks a rule for the labels, for the types of the artifact kinds or for the evidence of a framework mapping, THEN the task `mise run test` SHALL fail and SHALL name the file and the rule.

#### Scenario: Edit by hand with a comment
- **WHEN** a contributor adds a comment line to `artifact-kinds.ttl` by hand
- **THEN** `mise run test` fails and says that `artifact-kinds.ttl` is not in the canonical form

#### Scenario: Dictionary after a command
- **WHEN** a contributor adds a term with `mission-control dictionary add` and the labels obey the rules
- **THEN** `mise run test` passes for the dictionary

### Requirement: Skill for the domain language
The repository SHALL have the skill `domain-language` at `.agents/skills/domain-language/SKILL.md` as the single source of the method for domain terms. The repository SHALL have one wrapper skill for each of Claude Code, Cursor, Gemini CLI, GitHub Copilot, Grok Build and OpenCode, and each wrapper SHALL only point to that file. The file `AGENTS.md` SHALL have a row for the skill in the table `Read on demand` and a table with one row for each agent.

#### Scenario: Wrapper of Claude Code
- **WHEN** an agent reads `.claude/skills/domain-language/SKILL.md`
- **THEN** the file tells the agent to read `.agents/skills/domain-language/SKILL.md` and has no rule of its own

#### Scenario: Routes of the agents
- **WHEN** a user runs `mise run validate:factory`
- **THEN** the baseline check `agent-routing` finds a file for each row of the table of the skill in `AGENTS.md` and passes

### Requirement: Method of the skill
The skill `domain-language` SHALL tell an agent to compare each domain term of a conversation, a proposal or a diff with the project data dictionary and to name each conflict. The skill SHALL tell the agent to make a vague word precise, to test a term with scenarios at the limits of its meaning, and to compare a term with the code and the requirements that use it.

#### Scenario: Word that conflicts with the dictionary
- **WHEN** a user says `state` for the place where a work item is, and the dictionary has the term `Stage`
- **THEN** the agent names the conflict and asks which meaning the user intends, before it writes the word in a document

#### Scenario: Term that the code does not obey
- **WHEN** a user defines a work item as a thing with a change folder, and the code has a work item without a change folder
- **THEN** the agent shows the place in the code and asks the user to change the definition or the code

### Requirement: Records of the skill
WHEN a term is settled, the skill `domain-language` SHALL tell the agent to record it at once with `mission-control dictionary add`, `alias` or `deprecate`, and not to wait for the end of the conversation. The skill SHALL tell the agent to record a decision about the domain in the `design.md` of an OpenSpec change, and not in an ADR or a `CONTEXT.md` file.

#### Scenario: Settled term
- **WHEN** a user and an agent agree that `Landing wave` is the term and `integration wave` is not preferred
- **THEN** the agent runs `mission-control dictionary add "Landing wave"` with the definition and the non-preferred label, in the same turn

#### Scenario: Decision about a term
- **WHEN** a user decides between two meanings of a term during the work of a change
- **THEN** the agent records the decision and its reason in the `design.md` of that change, and makes no ADR file

### Requirement: New domain term in a code review
The checklist of `.agents/skills/code-review/SKILL.md` SHALL have an item that says that a diff that introduces a domain term adds the term to the project data dictionary.

#### Scenario: Diff with a new term
- **WHEN** a diff adds a type `ReleaseTrain` with a new meaning, and the project data dictionary has no term for it
- **THEN** the review reports a finding that names the term and the missing entry

### Requirement: Draft check of the terms
The repository SHALL have the draft factory check `term-audit` in `checks/drafts/term-audit/`, with a README, fixtures and tests. WHEN the check runs, the check SHALL run `mission-control dictionary audit` from the source of this repository, in the `jsonl` format, and SHALL print each finding and the number of findings for each term.

#### Scenario: Trial run
- **WHEN** a user runs `mise run checks -- draft term-audit`
- **THEN** the check prints each finding with its file, its line, its label and the preferred term, and a total for each term

#### Scenario: Not a gate
- **WHEN** a user runs `mise run validate`
- **THEN** the check `term-audit` does not run, because it is a draft

### Requirement: Root and paths of the draft check
WHEN the check runs the audit, the check SHALL give the command `--root` with the folder of `--root FOLDER` of the check, or with the working directory. The check SHALL give the command each of the default paths that exists in that folder: `SOFTWARE_FACTORY.md`, `AGENTS.md`, `.agents/skills`, `docs/guides` and `openspec/specs`. IF none of the default paths exists in the folder, THEN the check SHALL print the folder and SHALL exit with 1.

#### Scenario: Folder without a guide folder
- **WHEN** the folder of `--root` has `SOFTWARE_FACTORY.md` and `docs/guides`, and has no `AGENTS.md`, no `.agents/skills` and no `openspec/specs`
- **THEN** the check gives the command the two paths `SOFTWARE_FACTORY.md` and `docs/guides`, and the command does not stop with a usage error

#### Scenario: Dictionary of the folder
- **WHEN** a caller gives `--root checks/drafts/term-audit/fixtures/with-finding`
- **THEN** the audit uses the dictionary and the files of that folder, and does not read the dictionary or the files of the repository root

#### Scenario: Folder with no default path
- **WHEN** the folder of `--root` has none of the default paths
- **THEN** the check prints the folder, runs no audit, and exits with 1

### Requirement: Fixtures of the draft check
The check SHALL have the two fixture folders `with-finding` and `clean` below `checks/drafts/term-audit/fixtures/`. Each fixture folder SHALL be a workspace root with its own `.mission-control/dictionary/terms.ttl`, in the canonical form, a `SOFTWARE_FACTORY.md` and a `docs/guides/flow.md`, and SHALL have no `AGENTS.md`. The file `docs/guides/flow.md` of `with-finding` SHALL have one line with a non-preferred label of the dictionary of the fixture.

#### Scenario: Fixture with a defect
- **WHEN** the check runs with `--root checks/drafts/term-audit/fixtures/with-finding`
- **THEN** the check names `docs/guides/flow.md`, the line and the preferred term, gives the total 1 for that term, and exits with 1

#### Scenario: Valid fixture
- **WHEN** the check runs with `--root checks/drafts/term-audit/fixtures/clean`
- **THEN** the check reports 0 findings in 2 files and exits with 0

### Requirement: Result of the draft check
WHEN the audit of the check has no finding and no failure, the check SHALL exit with 0. IF the audit has a finding, or the command of the audit fails or writes an `error` record, THEN the check SHALL print the reason and SHALL exit with 1. IF an argument of the check is not known, or `--root` has no folder, THEN the check SHALL print the usage and SHALL exit with 2.

#### Scenario: Command that fails
- **WHEN** the command of the audit exits with 2, or writes text that is not a record
- **THEN** the check prints the standard error of the command and exits with 1, and does not report 0 findings

#### Scenario: Unknown argument
- **WHEN** a caller gives `--nope`
- **THEN** the check prints the usage and exits with 2
