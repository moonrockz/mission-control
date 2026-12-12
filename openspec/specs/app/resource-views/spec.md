# app/resource-views Specification

## Purpose

Give the web UI the resource view of a document of a workspace, so that the Structured mode of Review and of the Knowledge Base reader shows the parts of each document with tags and highlights from facts, and the UI does not parse a document again to find them.

## Requirements

### Requirement: Read command for a resource view
WHEN a client invokes `read_resource_view` with a workspace and the path of a document in the workspace tree, the server SHALL reply with the resource view of the text of that document. The server SHALL write no file for this command.

#### Scenario: View of a spec delta
- **WHEN** a client invokes `read_resource_view` for `openspec/changes/add-thing/specs/app/gates/spec.md`
- **THEN** the reply has the parts of the document and the facts about them, and no file of the workspace changes

### Requirement: Limits of the resource view command
The server SHALL apply to `read_resource_view` the rules of `read_document_text` for the containment of the path in the workspace, for the spelling of the path and for the size of the file. IF the document breaks one of these rules, THEN the server SHALL refuse the command and SHALL give the reason.

#### Scenario: File over the limit
- **WHEN** a client invokes `read_resource_view` for a file of 3 MiB
- **THEN** the server refuses the command and names the limit of 2 MiB

### Requirement: Fingerprint of the resource view
The server SHALL give, as the fingerprint of the view, the fingerprint that `read_document_text` gives for the same content of the file.

#### Scenario: Text and view of one file
- **WHEN** a client invokes `read_document_text` and `read_resource_view` for one file that does not change between the two commands
- **THEN** the two replies have equal fingerprints

### Requirement: Subject from the binding log
WHEN the binding resolution of the workspace gives one or more resources for the document, the server SHALL reply with a bound subject that has the smallest of their identifiers. WHEN the binding resolution gives no resource for the document, the server SHALL reply with an unbound subject. The server SHALL append no binding event for this command. IF the server cannot read the binding log, THEN the server SHALL reply with an unbound subject and with a problem that names the log.

#### Scenario: Document without a comment
- **WHEN** a client invokes `read_resource_view` for a document that has no comment
- **THEN** the subject of the reply is unbound, and `.mission-control/resources.jsonl` does not change

#### Scenario: Document with a comment
- **WHEN** a client invokes `read_resource_view` for a document that has a comment
- **THEN** the subject of the reply is bound with the resource identifier of the document

#### Scenario: Document that moved
- **WHEN** a document with a comment moves from `openspec/changes/add-thing/proposal.md` to `openspec/changes/archive/2026-12-06-add-thing/proposal.md`, and a client invokes `read_resource_view` for the new path
- **THEN** the subject of the reply is bound with the resource identifier that the document had, and no file of the workspace changes

#### Scenario: Binding log that is a link
- **WHEN** `.mission-control/resources.jsonl` is a symbolic link, and a client invokes `read_resource_view` for a document
- **THEN** the reply has an unbound subject, the parts and the facts of the document, and a problem that names `.mission-control/resources.jsonl`

### Requirement: Classifiers of the server
The server SHALL make the view with the structure provider, metadata facts, built-in classifiers, and each classifier of the rule plan of the document. The server SHALL give type `Purpose` to each level-2 Markdown section titled `Purpose`, without letter case. WHEN the document is in `openspec/`, the server SHALL also use the OpenSpec profile classifiers with the project lexicon.

#### Scenario: Requirement of a main specification
- **WHEN** a client invokes `read_resource_view` for `openspec/specs/app/gates/spec.md`, which has the requirement `Score floor`
- **THEN** the reply has a part with the facts `type: Requirement` and `name: Score floor`

#### Scenario: Markdown file outside the OpenSpec tree
- **WHEN** a client invokes `read_resource_view` for `docs/runbook.md`
- **THEN** the reply has the sections and the blocks of the document as parts, and no part has a fact from the OpenSpec profile

#### Scenario: Purpose section of a guide
- **WHEN** a client invokes `read_resource_view` for `docs/guide.md`, which has the heading `## purpose`
- **THEN** the part of that section has the fact `type: Purpose`

#### Scenario: Team classifier of the rule plan
- **WHEN** the committed project configuration names a rule pack with a classifier rule that gives the fact `type: Step` to each list item, and a client invokes `read_resource_view` for `docs/runbook.md`
- **THEN** the reply has the fact `type: Step` on each list item part with the origin of the policy root

### Requirement: Pure view function of the server
The server SHALL make each resource view with one pure function that takes the text of a document and a prepared context: the subject, the provider registry, the classifiers with their origins, the project lexicon and the facts of the caller. The pure function SHALL read no file. The server SHALL call that function for `read_resource_view`, and for each other operation of the server that needs the view of a text that the operation already has.

#### Scenario: Function without a workspace folder
- **WHEN** a test gives the function the text of a requirements specification and a context without a project lexicon, and no workspace folder exists
- **THEN** the function gives the view of that text, with the fingerprint of that text

#### Scenario: Same text and same context
- **WHEN** a caller gives the function the same text and the same context two times, each provider of the context gives equal outlines for equal texts, and each classifier of the context gives equal facts for equal inputs
- **THEN** the two views are equal

#### Scenario: Context with the provider of an extension
- **WHEN** a test gives the function the text `Fixes\nNo crash on start.`, the subject `releases/1.4.tnote` and a context whose provider registry has a provider for `tnote` that a test double answers, and no workspace folder exists
- **THEN** the function gives a view with a section `Fixes` and a paragraph inside it

### Requirement: Bounded reads for a resource view
The server SHALL read each file that it needs for a resource view, which is the document, the project lexicon `openspec/ears.yaml`, the binding log and the file of the extension that is the structure provider of the document, with a read that checks that the real path of the file is in the workspace and that the file is not larger than the limit of that read, before it reads the content.

#### Scenario: Lexicon that is a link out of the workspace
- **WHEN** `openspec/ears.yaml` is a symbolic link to a file outside the workspace, and a client invokes `read_resource_view` for a specification
- **THEN** the server reads no content of that file, and the reply has a problem that names `openspec/ears.yaml`

#### Scenario: Module that is a link out of the workspace
- **WHEN** `extensions/team-notes.wasm` is a symbolic link to a file outside the workspace, the permit is `allow`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of that file, and the reply has no part and one problem of the kind no outline that names `team-notes` and the path

### Requirement: Project lexicon of a resource view
IF the lexicon file `openspec/ears.yaml` is absent, THEN the server SHALL make the view without a project lexicon and with no problem. IF the server cannot read the lexicon file, refuses it because its real path is outside the workspace or because it is larger than 2 MiB, or finds that it is not a valid lexicon, THEN the server SHALL make the view without a project lexicon, with the full outline, and SHALL reply with a problem that names the file.

#### Scenario: Valid lexicon
- **WHEN** `openspec/ears.yaml` has the system noun `Mission Control`, and a requirement of a specification has the sentence `Mission Control SHALL publish one version.`
- **THEN** the range of that sentence has the fact `ears-pattern: ubiquitous`, and the reply has no problem

#### Scenario: Absent lexicon
- **WHEN** the workspace has no file `openspec/ears.yaml`, and a requirement of a specification has the sentence `Mission Control SHALL publish one version.`
- **THEN** the range of that sentence has a fact with the key `ears-problem`, and the reply has no problem

#### Scenario: Lexicon that is not valid
- **WHEN** `openspec/ears.yaml` is not valid YAML, and a requirement of a specification has the sentences `WHEN a score is below the floor, the gate SHALL fail.` and `Mission Control SHALL publish one version.`
- **THEN** the reply has each part of the document, the facts from its metadata, each fact of the OpenSpec classifiers that is not an EARS fact, the fact `ears-pattern: event-driven` and the role facts of the first sentence, the fact `ears-problem: expected-system` and no role fact for the second sentence, and one problem that names `openspec/ears.yaml`

#### Scenario: Lexicon over the limit
- **WHEN** `openspec/ears.yaml` is a file of 3 MiB
- **THEN** the reply has the parts and the facts of the document without a project lexicon, and a problem that names `openspec/ears.yaml` and the limit of 2 MiB

### Requirement: Fact origin in the resource view reply
The server SHALL give each fact of the reply one time, with each origin that the resource view has for the fact. The server SHALL add no origin to a fact and SHALL remove no origin from a fact.

#### Scenario: Origins of a guide
- **WHEN** a client invokes `read_resource_view` for `docs/guide.md`, which has the frontmatter `type: Guide` and the heading `## Purpose`
- **THEN** the fact `type: Guide` has the origin of the resource itself, and the fact `type: Purpose` has the built-in origin

#### Scenario: Same fact from two built-in classifiers
- **WHEN** a client invokes `read_resource_view` for a specification with the heading `## Purpose`, and the base rule of the server and the OpenSpec profile each give the fact `type: Purpose` about that section
- **THEN** the reply has that fact one time, with one origin, the built-in origin

### Requirement: Problems of a resource view
IF the structure provider returns an error for the document, THEN the server SHALL reply with a view without parts and with a problem of the kind no outline that names the error. The server SHALL give each other problem of a reply the kind of an input that the server did not use, with the path of that input. A reply that has only problems of that kind SHALL have the outline and the facts that the server made without the input.

#### Scenario: Frontmatter that is not valid
- **WHEN** a client invokes `read_resource_view` for a document whose frontmatter is not valid YAML
- **THEN** the reply has no part and one problem that names the frontmatter

#### Scenario: Kinds of two problems
- **WHEN** a client invokes `read_resource_view` for a document whose frontmatter is not valid YAML, and for a specification in a workspace whose `openspec/ears.yaml` is not valid YAML
- **THEN** the problem of the first reply has the kind no outline, and the problem of the second reply has the kind of an input that the server did not use, with the path `openspec/ears.yaml`

### Requirement: Structured mode from the resource view
WHILE a user views a workspace document in the Structured mode of Review or of the Knowledge Base reader, the UI SHALL make its section cards from the parts of its view: one card for each section of level 2 that has a line with text below its heading, and one card with the title `Overview` for each run of consecutive rendered blocks in no card of a part, other than the frontmatter and a title heading. The UI SHALL draw each card from the lines of the text that `read_document_text` returned.

#### Scenario: Design document in Review
- **WHEN** a user opens `design.md` of a change in the Structured mode of Review
- **THEN** the UI shows one card for each section of level 2 of the outline, with the text of that section

#### Scenario: Guide with frontmatter in the Knowledge Base reader
- **WHEN** a user opens `docs/guide.md`, which has frontmatter, a paragraph below its title and two `##` sections, in the Structured mode of the Knowledge Base reader
- **THEN** the reader shows the card `Overview` with the paragraph and one card for each of the two sections, and no card shows the frontmatter

#### Scenario: Section without text
- **WHEN** a document ends with the heading `## Open items` and has no line with text below that heading
- **THEN** the UI shows no card for the section `Open items`

#### Scenario: Two paragraphs without a heading
- **WHEN** a user opens, in Structured mode, a document with the paragraph `First.`, an empty line and the paragraph `Second.`
- **THEN** the UI shows one card `Overview` with the two paragraphs, and its add-comment control opens one composer

#### Scenario: Thematic break only
- **WHEN** a user opens, in Structured mode, a document whose only line is `***`
- **THEN** the UI shows one card `Overview` with the thematic break and the add-comment control

### Requirement: Section cards beside requirement cards
WHILE the UI shows requirement cards for a document, the UI SHALL draw the lines of each requirement card in no section card. The UI SHALL show a section card for a section of level 2 that has requirement cards only when the section has a line with text, below its heading, that is in no requirement card. The UI SHALL show that section card before the requirement cards of the section.

#### Scenario: Section with only requirements
- **WHEN** the section `ADDED Requirements` of a proposed requirements specification has two requirements and no other text, and a user opens the document in the Structured mode of Review
- **THEN** the UI shows two requirement cards and no section card for `ADDED Requirements`

#### Scenario: Text before the first requirement
- **WHEN** the section `ADDED Requirements` has the paragraph `These requirements replace the gate rules.` and then the requirement `Score floor`
- **THEN** the UI shows the section card `ADDED Requirements` with that paragraph and the tag `Delta Section`, and then the requirement card `Score floor`

### Requirement: Tags from facts
The UI SHALL show, on each section card that it makes from a part, one tag for each type fact of that part, with the type name as the text of the tag. The UI SHALL show the same tag for a fact of each origin.

#### Scenario: Purpose section in the Knowledge Base reader
- **WHEN** the view of `docs/guide.md` has the fact `type: Purpose` about a section, and a user opens the document in the Structured mode of the Knowledge Base reader
- **THEN** the card of that section has the tag `Purpose`

#### Scenario: Type that the UI does not know
- **WHEN** the view of a document has the fact `type: Step` about a section of level 2
- **THEN** the card of that section has the tag `Step`, with no change to the UI

#### Scenario: Fact of a bundle layer
- **WHEN** the view of a document has the fact `type: Step` about a section of level 2, with only the origin of the bundle layer of `team-x`
- **THEN** the card of that section has the tag `Step`

#### Scenario: Fact with two origins
- **WHEN** the view of a document has the fact `type: Step` about a section of level 2, with the built-in origin and the origin of the policy root
- **THEN** the card of that section has one tag `Step`

### Requirement: Requirement cards from the structured content
WHILE a user views a document in the Structured mode of Review, the UI SHALL show one requirement card for each part that has the type `Requirement` and a name among the facts that the built-in origin trusts, with its name and its `requirement-change` fact. The UI SHALL show in that card one scenario card for each of its parts with the type `Scenario` among those facts, and one row in a scenario card for each part of the type `Clause`, with the keyword and the text that the facts give.

#### Scenario: Modified requirement
- **WHEN** the view of a proposed requirements specification has the fact `requirement-change: modified` with the built-in origin about the part of the requirement `Score floor`, which has two scenarios
- **THEN** the UI shows one card with the name `Score floor`, the badge `Modified` and two scenario cards

#### Scenario: Requirement without a change
- **WHEN** the view of a current requirements specification has the requirement `Score floor` and no fact `requirement-change` about its part
- **THEN** the UI shows one card with the name `Score floor` and no change badge

#### Scenario: Change from a pack of a bundle
- **WHEN** the view of a document has the fact `requirement-change: removed` about the part of the requirement `Score floor`, with only the origin of the bundle layer of `team-x`
- **THEN** the card `Score floor` has no change badge

#### Scenario: Clause of a scenario
- **WHEN** a scenario has the item `- **WHEN** a score is 80 and the floor is 95`, and the view has the fact `keyword: WHEN` about the item and the fact `clause-role: text` about the range of `a score is 80 and the floor is 95`
- **THEN** the scenario card has one row with the keyword `WHEN` and the text `a score is 80 and the floor is 95`

#### Scenario: Requirement heading without a name
- **WHEN** the section `ADDED Requirements` has the heading `### Requirement:` with no name and a paragraph below it, and then the requirement `Score floor`
- **THEN** the UI shows one requirement card, for `Score floor`, and the paragraph is in the section card `ADDED Requirements`

#### Scenario: Requirement type from a pack of a bundle
- **WHEN** the view of a document has the fact `type: Requirement` about the section `Notes` of level 2, with only the origin of the bundle layer of `team-x`
- **THEN** the UI shows no requirement card for `Notes`, and the section card `Notes` has the tag `Requirement`

#### Scenario: Spec delta in the Knowledge Base reader
- **WHEN** a user opens a proposed requirements specification of an OpenSpec change in the Structured mode of the Knowledge Base reader
- **THEN** the reader shows section cards and no requirement card, and the card `ADDED Requirements` has the tag `Delta Section`

### Requirement: EARS highlights from facts
WHILE the UI shows a requirement card in the Structured mode of Review, the UI SHALL show the EARS pattern badge of the requirement from its `ears-pattern` facts, SHALL highlight each range that has an `ears-role` fact, and SHALL mark each sentence that has an `ears-problem` fact. The UI SHALL NOT parse the text of a requirement with the EARS grammar.

#### Scenario: Sentence that is not EARS
- **WHEN** a requirement has the sentence `Score floors are good.`, and the view has the fact `ears-problem: expected-system` about its range
- **THEN** the UI marks the sentence as not EARS and shows no pattern badge for it

### Requirement: Comment controls and marks on cards from parts
The UI SHALL show, on each card that it makes from a part, the add-comment control, the inline composer, the thread marks and the pins that `app/comments` requires for a card of Structured mode. The UI SHALL identify such a card by the key of its part. The UI SHALL put a thread on a range in the block, or on the card title, whose lines in the text hold the start of the range.

#### Scenario: Comment from a card of a part
- **WHEN** a user reads `docs/guide.md` in the Structured mode of the Knowledge Base reader, activates the add-comment control of the card `Definition`, and submits a comment
- **THEN** the composer opens in the card `Definition`, and the UI calls `add_comment` with the `Document` target of `docs/guide.md`

#### Scenario: Mark in a document with frontmatter
- **WHEN** `docs/guide.md` has a frontmatter block of four lines, and a range thread quotes a word of a paragraph in its section `Definition`
- **THEN** the paragraph in the card `Definition` highlights the word, and no other card has a mark for the thread

#### Scenario: Pin on the title of a card
- **WHEN** a range thread quotes a word of the heading `## Definition` of `docs/guide.md`
- **THEN** the title of the card `Definition` has a pin that counts 1 thread

#### Scenario: Requirement card has no mark
- **WHEN** a range thread starts in the text of the requirement `Score floor`, and a user opens the requirements specification in the Structured mode of Review
- **THEN** the requirement card `Score floor` has the add-comment control, no mark and no pin

### Requirement: Text and view of one fingerprint
The UI SHALL draw the cards, the tags and the highlights of a resource view only with the text of `read_document_text` whose fingerprint is equal to the fingerprint of the view. IF the replies to the two commands have different fingerprints, THEN the UI SHALL show nothing from that view and SHALL load the text and the view again. WHILE the UI loads a new text and a new view of the open document, the UI SHALL keep the cards of the last text and view with equal fingerprints.

#### Scenario: File changes between two commands
- **WHEN** the UI has the text of a document, and the file changes before the reply to `read_resource_view`
- **THEN** the UI shows no tag and no highlight from the reply and loads the text and the view again

#### Scenario: New load of the workspace
- **WHEN** a user types in the composer of the card `Definition`, and the UI loads the workspace again with no change to the file
- **THEN** the cards stay on the screen during the load, and the composer stays open in the card `Definition` with the typed text

### Requirement: Document without a resource view
IF the server refuses `read_document_text` or `read_resource_view` for a document, the reply to `read_resource_view` has no outline or breaks a rule of the view, or the UI cannot decode that reply, THEN the UI SHALL show the section cards of Structured mode from the lines that came with the document, without tags and highlights, and a notice that the classification is not available. The notice for a reply that the UI cannot decode SHALL say to load the page again.

#### Scenario: Removed file
- **WHEN** a user views a document in Structured mode and the file is removed from the workspace
- **THEN** the UI shows the cards from the lines that it has, with no tag, and the notice

#### Scenario: Reply without an outline
- **WHEN** a user views a document whose frontmatter is not valid YAML in Structured mode, and the reply to `read_resource_view` has a problem of the kind no outline
- **THEN** the UI shows the cards from the lines that came with the document, with no tag, and the notice with the problem

#### Scenario: Reply that the UI cannot decode
- **WHEN** the reply to `read_resource_view` has a part with the key `0..1`
- **THEN** the UI shows the cards from the lines that came with the document, with no tag, and a notice that says to load the page again

#### Scenario: Range after the end of the text
- **WHEN** the text of a document is `x`, and the reply to `read_resource_view` has the fingerprint of that text and one part with the range 0 to 2
- **THEN** the UI makes no view, and it shows the cards from the lines that came with the document, with no tag, and the notice

### Requirement: Resource view with a problem
IF the reply to `read_resource_view` has an outline and one or more problems, THEN the UI SHALL keep the resource view of the reply, SHALL draw the cards, the tags and the highlights from that view, and SHALL show a notice that names each problem of the reply.

#### Scenario: Lexicon that is not valid
- **WHEN** `openspec/ears.yaml` is not valid YAML, and a user opens, in the Structured mode of Review, a specification whose requirement `Publish` has the sentence `Mission Control SHALL publish one version.`
- **THEN** the UI shows the section cards with their tags and the requirement card `Publish`, marks that sentence as not EARS, and shows a notice that names `openspec/ears.yaml`

#### Scenario: Binding log that the server cannot read
- **WHEN** `.mission-control/resources.jsonl` is a symbolic link, and a user opens `docs/guide.md`, which has the heading `## Purpose`, in the Structured mode of the Knowledge Base reader
- **THEN** the card `Purpose` has the tag `Purpose`, and the UI shows a notice that names `.mission-control/resources.jsonl`

### Requirement: Document from a mount
WHILE the Knowledge Base reader shows a document from a mount outside the workspace tree, the UI SHALL send no `read_resource_view` command for that document and SHALL show its section cards from the lines that came with the document, without tags.

#### Scenario: Mounted guide with a Purpose section
- **WHEN** a user opens a document from a mount, which has the heading `## Purpose`, in the Structured mode of the Knowledge Base reader
- **THEN** the reader shows the card `Purpose` with no tag and no add-comment control, and the UI calls no `read_resource_view` command

### Requirement: Structure providers of a workspace
The server SHALL make the view of a document with the provider registry of its workspace: the Markdown provider and the structure provider of each extension that the committed project configuration files of the workspace declare with a structure declaration. A request for the view of a document whose provider in that registry is the provider of an extension SHALL be a use of that extension, and the server SHALL read the file of an extension for a view only for such a request.

#### Scenario: View of a release note
- **WHEN** the committed project configuration of a workspace declares `team-notes` as the structure provider for `tnote`, the user file has `extensions.project = "allow"`, the server is the server of the native release form of the command, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the reply has the section `Fixes` and its paragraph as parts, and no problem

#### Scenario: Classifier of the rule plan on a part of the extension
- **WHEN** the same workspace names a rule pack with a classifier rule that gives the fact `type: Fix` to each paragraph, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the paragraph part of the reply has the fact `type: Fix` with the origin of the policy root

#### Scenario: Markdown document of the same workspace
- **WHEN** a client invokes `read_resource_view` for `docs/guide.md` in that workspace
- **THEN** the server reads no content of the file of `team-notes`, and the reply has the outline of the Markdown provider

#### Scenario: Markdown document and a declaration that names the extension of Markdown
- **WHEN** the structure declaration of `team-notes` names the file extensions `tnote` and `md`, the permit is `allow`, and a client invokes `read_resource_view` for `docs/guide.md`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has the outline of the Markdown provider and no problem

#### Scenario: Structure declaration in a local override file
- **WHEN** only the file `mission-control.local.toml` of a workspace has the structure declaration of `team-notes` for `tnote`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has no part and no problem

### Requirement: Call port of a view request
The server SHALL use a new call port of an extension for each request for a view, and SHALL NOT use that call port for a different request.

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-notes` adds the number of its earlier calls to the title of each section, and a client invokes `read_resource_view` for `releases/1.4.tnote` two times with no change of the file
- **THEN** the two replies have equal parts and equal titles

#### Scenario: Classifier guest that counts its calls
- **WHEN** the guest of `team-facts` gives in each reply one fact whose value is the number of its earlier requests, and a client invokes `read_resource_view` for `releases/1.4.md` two times with no change of the file
- **THEN** that fact has the value `0` in each of the two replies

### Requirement: Document whose extension gives no outline
IF the structure provider of an extension returns an error for a document, THEN the server SHALL reply with a view without parts and with a problem of the kind no outline, which names the extension and the cause, and SHALL NOT refuse the command.

#### Scenario: Workspace without the permit
- **WHEN** the program that starts the server gives the permit `deny`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has no part and one problem of the kind no outline that names `team-notes` and the permit `extensions.project`

#### Scenario: Server without a host
- **WHEN** the server is the server of the wasm form of the command, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the reply has no part and one problem of the kind no outline that names `team-notes` and says that the program has no host

#### Scenario: Text that the extension refuses
- **WHEN** the guest of `team-notes` reports the error `line 3: no heading` for `releases/1.5.tnote`
- **THEN** the reply has no part and one problem of the kind no outline that names `team-notes` and `line 3: no heading`, and a later request for `releases/1.4.tnote` has its parts

### Requirement: Document of a refused structure declaration
IF no provider of the registry of a workspace has the file extension of a document, and a structure declaration that the registry refused names that file extension, THEN the server SHALL reply with a view without parts and with a problem of the kind no outline, which names the extension of that declaration and the reason of the refusal.

#### Scenario: Declaration that also names the extension of Markdown
- **WHEN** the structure declaration of `team-notes` names the file extensions `tnote` and `md`, and a client invokes `read_resource_view` for `releases/1.4.tnote`
- **THEN** the server reads no content of the file of `team-notes`, and the reply has no part and one problem of the kind no outline that names `team-notes`, `md` and the Markdown provider

#### Scenario: File of a format that no declaration names
- **WHEN** no structure declaration of the workspace names `csv`, and a client invokes `read_resource_view` for `data/table.csv`
- **THEN** the reply has no part and no problem
