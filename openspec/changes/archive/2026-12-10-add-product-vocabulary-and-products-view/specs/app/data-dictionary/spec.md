# Spec Delta

## ADDED Requirements

### Requirement: Intrinsic Mission Control vocabulary graph
WHEN a client invokes `list_workspace_dictionary`, the server SHALL include a read-only built-in named graph `urn:mc:dict:intrinsic` with graph origin `Intrinsic`, parsed from Mission Control's embedded `mc:` (`<urn:mc:vocab#>`) Turtle vocabulary aligned with `dcterms:`. The intrinsic graph SHALL define `mc:Resource`, `mc:KnowledgeBundle`, `mc:Product`, `mc:ProductSuite`, `mc:Component`, `mc:Charter`, `mc:RequirementsDocument`, and `mc:Connection` and their standard properties and relations.

#### Scenario: Intrinsic graph is present in every workspace
- **WHEN** a client calls `list_workspace_dictionary` for a workspace with no local or mounted RDF files
- **THEN** the reply contains the read-only `urn:mc:dict:intrinsic` graph with origin `Intrinsic` and terms for `Product`, `ProductSuite`, `Component`, `Charter`, `RequirementsDocument`, `Connection`, `Resource`, and `KnowledgeBundle` with Turtle and JSON-LD renderings

#### Scenario: Intrinsic graph does not overwrite user extensions
- **WHEN** a workspace defines a custom subclass of `mc:ProductSuite` in `.mission-control/dictionary/local.ttl`
- **THEN** `list_workspace_dictionary` returns both the `Intrinsic` graph and the `Local` graph with the user's subclass referencing `urn:mc:vocab#ProductSuite`

### Requirement: Typed dictionary graph origin
Each `WireDictionaryGraph` and `WireDictionaryConcept` in `WorkspaceDictionary` SHALL carry a typed `origin` (`Local`, `Mount`, `Bundle`, or `Intrinsic`) so clients can distinguish built-in definitions from workspace-authored terms without matching graph ID strings.

#### Scenario: Origins match graph sources
- **WHEN** a workspace has a local dictionary, a mounted dictionary, a knowledge bundle with RDF, and the intrinsic graph
- **THEN** `list_workspace_dictionary` tags each graph and its concepts with `Local`, `Mount`, `Bundle`, and `Intrinsic` respectively

### Requirement: Intrinsic concepts display setting
The server and the web UI SHALL support a layered boolean setting `[ui.dictionary] show_intrinsic` (default `false`) with dedicated provenance through `get_ui_config` and section-independent `save_ui_config` across `LocalProject`, `User`, and `Global` scopes. WHILE `show_intrinsic` is `false`, the UI SHALL hide `Intrinsic` graphs and concepts in Knowledge → Data Dictionary and SHALL show a quick toggle that saves to `LocalProject` when writable or `User` otherwise.

#### Scenario: Intrinsic concepts hidden by default
- **WHEN** a user opens Knowledge → Data Dictionary with default configuration
- **THEN** the concept list hides `Intrinsic` concepts and displays a toggle showing that intrinsic concepts are hidden

#### Scenario: Toggle intrinsic concepts saves without writing layout keys
- **WHEN** a user turns on `Show intrinsic` in Knowledge → Data Dictionary for an open workspace with an empty `mission-control.local.toml`
- **THEN** `Intrinsic` terms become visible and the saved TOML file contains only `[ui.dictionary]` with `show_intrinsic = true` and no `ui.nav_panel` key

#### Scenario: Configure intrinsic display in Settings with provenance
- **WHEN** a user opens Settings → Data Dictionary and enables `Show intrinsic concepts` for the `User` scope
- **THEN** the server saves `[ui.dictionary] show_intrinsic = true` to the user config file, reports `User` provenance for the dictionary setting, and Knowledge → Data Dictionary displays intrinsic concepts after reload

## MODIFIED Requirements

### Requirement: Live Prose Term Audit
WHEN the server builds a `WorkspaceDictionary` for a workspace that has live intent documents, the server SHALL scan the intent document lines for deprecated concepts and non-preferred synonyms from non-`Intrinsic` graphs and SHALL return typed audit findings naming the document path and suggested term. The server SHALL NOT generate Prose Term Audit findings from `Intrinsic` concepts.

#### Scenario: Deprecated synonym detected in OpenSpec prose
- **WHEN** a dictionary defines a deprecated concept or alternate label `CC#` and an OpenSpec document contains `CC#`
- **THEN** `list_workspace_dictionary` returns a Prose Term Audit finding referencing that document path

#### Scenario: Intrinsic vocabulary excluded from Prose Term Audit
- **WHEN** an OpenSpec document contains words matching labels of `Intrinsic` concepts and no workspace dictionary defines them
- **THEN** `list_workspace_dictionary` returns zero Prose Term Audit findings for those intrinsic concepts
