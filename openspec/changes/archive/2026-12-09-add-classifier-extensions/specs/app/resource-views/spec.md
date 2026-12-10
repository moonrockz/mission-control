# Spec Delta

## MODIFIED Requirements

### Requirement: Pure view function of the server
The server SHALL make each resource view with one pure function that takes the text of a document and a prepared context: the subject, the provider registry, the classifiers with their origins, the project lexicon and the facts of the caller. The pure function SHALL read no file. The server SHALL call that function for `read_resource_view`, and for each other operation of the server that needs the view of a text that the operation already has.

#### Scenario: Function without a workspace folder
- **WHEN** a test gives the function the text of a spec delta and a context without a project lexicon, and no workspace folder exists
- **THEN** the function gives the view of that text, with the fingerprint of that text

#### Scenario: Same text and same context
- **WHEN** a caller gives the function the same text and the same context two times, each provider of the context gives equal outlines for equal texts, and each classifier of the context gives equal facts for equal inputs
- **THEN** the two views are equal

#### Scenario: Context with the provider of an extension
- **WHEN** a test gives the function the text `Fixes\nNo crash on start.`, the subject `releases/1.4.tnote` and a context whose provider registry has a provider for `tnote` that a test double answers, and no workspace folder exists
- **THEN** the function gives a view with a section `Fixes` and a paragraph inside it

### Requirement: Call port of a view request
The server SHALL use a new call port of an extension for each request for a view, and SHALL NOT use that call port for a different request.

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-notes` adds the number of its earlier calls to the title of each section, and a client invokes `read_resource_view` for `releases/1.4.tnote` two times with no change of the file
- **THEN** the two replies have equal parts and equal titles

#### Scenario: Classifier guest that counts its calls
- **WHEN** the guest of `team-facts` gives in each reply one fact whose value is the number of its earlier requests, and a client invokes `read_resource_view` for `releases/1.4.md` two times with no change of the file
- **THEN** that fact has the value `0` in each of the two replies
