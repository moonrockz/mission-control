# app/data-dictionary Specification

## Purpose
Load live RDF/SKOS Data Dictionary named graphs from workspace-local and mounted dictionary sources, persist new local concepts as Turtle, and run Prose Term Audit over live workspace intent.

## ADDED Requirements

### Requirement: Live multi-graph RDF dictionary loading
WHEN a client invokes `list_workspace_dictionary` for a workspace, the server SHALL load `.ttl` and `.jsonld` files from `.mission-control/dictionary/` and from available mounted dictionary sources into distinct named graphs with their effective access modes.

#### Scenario: Local and mounted Turtle glossaries loaded together
- **WHEN** a workspace has `.mission-control/dictionary/local.ttl` and an available mounted dictionary folder containing `org.ttl`
- **THEN** `list_workspace_dictionary` returns both named graphs, marks the mounted graph `read-only` and the local graph `read-write`, and includes parsed SKOS concepts with Turtle and JSON-LD renderings

### Requirement: Persistent local SKOS concept authoring
WHEN a client invokes `add_dictionary_concept` with a non-empty preferred label and definition, the server SHALL merge the new SKOS concept into `.mission-control/dictionary/local.ttl` inside the workspace root and SHALL return the updated `WorkspaceDictionary`.

#### Scenario: Empty label refused
- **WHEN** a client invokes `add_dictionary_concept` with a blank preferred label or definition
- **THEN** the server refuses the call without modifying files on disk

#### Scenario: Concept persists across reads
- **WHEN** a client adds a local concept via `add_dictionary_concept` and subsequently calls `list_workspace_dictionary`
- **THEN** the new concept is present in the local named graph with valid Turtle and JSON-LD serializations

### Requirement: Live Prose Term Audit
WHEN the server builds a `WorkspaceDictionary` for a workspace that has live intent documents, the server SHALL scan the intent document lines for deprecated concepts and non-preferred synonyms and SHALL return typed audit findings naming the document path and suggested term.

#### Scenario: Deprecated synonym detected in OpenSpec prose
- **WHEN** a dictionary defines a deprecated concept or alternate label `CC#` and an OpenSpec document contains `CC#`
- **THEN** `list_workspace_dictionary` returns a Prose Term Audit finding referencing that document path

### Requirement: Live Data Dictionary workbench in web UI
WHEN a workspace returns live dictionary graphs or concepts from `list_workspace_dictionary`, the UI SHALL display the live named graphs, concepts, Turtle and JSON-LD views, and Prose Term Audit findings in Knowledge → Data Dictionary, and SHALL submit new local concepts via `add_dictionary_concept`.

#### Scenario: Authoring a concept in the web UI persists to disk
- **WHEN** a user submits a new local concept in Knowledge → Data Dictionary for a live dictionary workspace and reloads the page
- **THEN** the newly created concept remains visible from `.mission-control/dictionary/local.ttl`
