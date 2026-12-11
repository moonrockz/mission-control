# Spec Delta

## MODIFIED Requirements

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

### Requirement: Section cards beside requirement cards
WHILE the UI shows requirement cards for a document, the UI SHALL draw the lines of each requirement card in no section card. The UI SHALL show a section card for a section of level 2 that has requirement cards only when the section has a line with text, below its heading, that is in no requirement card. The UI SHALL show that section card before the requirement cards of the section.

#### Scenario: Section with only requirements
- **WHEN** the section `ADDED Requirements` of a proposed requirements specification has two requirements and no other text, and a user opens the document in the Structured mode of Review
- **THEN** the UI shows two requirement cards and no section card for `ADDED Requirements`

#### Scenario: Text before the first requirement
- **WHEN** the section `ADDED Requirements` has the paragraph `These requirements replace the gate rules.` and then the requirement `Score floor`
- **THEN** the UI shows the section card `ADDED Requirements` with that paragraph and the tag `Delta Section`, and then the requirement card `Score floor`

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
