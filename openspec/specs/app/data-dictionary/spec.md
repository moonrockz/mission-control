# app/data-dictionary Specification

## Purpose
Load live RDF/SKOS Data Dictionary named graphs from workspace-local and mounted dictionary sources, persist new local concepts as Turtle, and run Prose Term Audit over live workspace intent.

## Requirements

### Requirement: Live multi-graph RDF dictionary loading
WHEN a client invokes `list_workspace_dictionary` for a workspace, the server SHALL load the RDF files at all folder depths of `.mission-control/dictionary/`, of available mounted dictionary sources and of available bundle sources into distinct named graphs with their effective access modes. The server SHALL read the files with the extensions `.ttl`, `.trig`, `.nt`, `.nq`, `.jsonld`, `.rdf` and `.owl`, and SHALL select the format from the extension.

#### Scenario: Local and mounted Turtle glossaries loaded together
- **WHEN** a workspace has `.mission-control/dictionary/local.ttl` and an available mounted dictionary folder containing `org.ttl`
- **THEN** `list_workspace_dictionary` returns both named graphs, marks the mounted graph `read-only` and the local graph `read-write`, and includes parsed SKOS concepts with Turtle and JSON-LD renderings

#### Scenario: Dictionary files in subfolders and other formats
- **WHEN** a mounted dictionary folder contains `org.ttl` and `terms/products.rdf`
- **THEN** `list_workspace_dictionary` returns the terms of both files in the graph of that mount

### Requirement: Persistent local SKOS concept authoring
WHEN a client invokes `add_dictionary_concept` with a non-empty preferred label and definition, the server SHALL merge the new SKOS concept into `.mission-control/dictionary/local.ttl` inside the workspace root and SHALL return the updated `WorkspaceDictionary`.

#### Scenario: Empty label refused
- **WHEN** a client invokes `add_dictionary_concept` with a blank preferred label or definition
- **THEN** the server refuses the call without modifying files on disk

#### Scenario: Concept persists across reads
- **WHEN** a client adds a local concept via `add_dictionary_concept` and subsequently calls `list_workspace_dictionary`
- **THEN** the new concept is present in the local named graph with valid Turtle and JSON-LD serializations

### Requirement: Live Prose Term Audit
WHEN the server builds a `WorkspaceDictionary` for a workspace that has live intent documents, the server SHALL scan the intent document lines for deprecated concepts and non-preferred synonyms from non-`Intrinsic` graphs and SHALL return typed audit findings naming the document path and suggested term. The server SHALL NOT generate Prose Term Audit findings from `Intrinsic` concepts.

#### Scenario: Deprecated synonym detected in OpenSpec prose
- **WHEN** a dictionary defines a deprecated concept or alternate label `CC#` and an OpenSpec document contains `CC#`
- **THEN** `list_workspace_dictionary` returns a Prose Term Audit finding referencing that document path

#### Scenario: Intrinsic vocabulary excluded from Prose Term Audit
- **WHEN** an OpenSpec document contains words matching labels of `Intrinsic` concepts and no workspace dictionary defines them
- **THEN** `list_workspace_dictionary` returns zero Prose Term Audit findings for those intrinsic concepts

### Requirement: Live Data Dictionary workbench in web UI
WHEN a workspace returns live dictionary graphs or concepts from `list_workspace_dictionary`, the UI SHALL display the live named graphs, concepts, Turtle and JSON-LD views, and Prose Term Audit findings in Knowledge → Data Dictionary, and SHALL submit new local concepts via `add_dictionary_concept`.

#### Scenario: Authoring a concept in the web UI persists to disk
- **WHEN** a user submits a new local concept in Knowledge → Data Dictionary for a live dictionary workspace and reloads the page
- **THEN** the newly created concept remains visible from `.mission-control/dictionary/local.ttl`

### Requirement: Knowledge bundle dictionary discovery
WHEN a client invokes `list_workspace_dictionary`, the server SHALL load the RDF files of each available bundle source, of each kind, into one named graph for that bundle. The server SHALL mark each bundle graph `read-only`, also when the bundle is in the workspace tree.

#### Scenario: FIBO in an OKF bundle at depth
- **WHEN** the workspace has the OKF bundle `kb/finance/` with the files `fibo/FND/Accounting/CurrencyAmount.rdf` and `glossary.ttl`
- **THEN** `list_workspace_dictionary` returns one `read-only` graph for `kb/finance` with the terms of both files

#### Scenario: Declared folder bundle with a dictionary
- **WHEN** the repository `mission-control.toml` declares the folder bundle `glossary` and `glossary/terms.ttl` defines SKOS concepts
- **THEN** `list_workspace_dictionary` returns a `read-only` graph for `glossary` with those concepts

#### Scenario: Bundle in a knowledge base mount
- **WHEN** an available knowledge base mount has a bundle at its root that contains `vocab/org.jsonld`
- **THEN** `list_workspace_dictionary` returns a graph for that bundle with the terms of `vocab/org.jsonld`, with the access mode of the mount

### Requirement: One owner for each dictionary file
WHEN the server walks the folders of a dictionary source or a bundle source, the server SHALL skip hidden entries, `node_modules`, `_build` and `target`, and SHALL skip each folder that is the root of another bundle, dictionary or OpenSpec source. The server SHALL load each file into the graph of the innermost source that contains it, and into one graph only.

#### Scenario: Nested bundle files load once
- **WHEN** the workspace root is a folder bundle and `kb/finance/` is an OKF bundle with `glossary.ttl`
- **THEN** `list_workspace_dictionary` returns the terms of `glossary.ttl` only in the graph of `kb/finance`

### Requirement: Containment of dictionary files
IF a dictionary file or folder resolves to a location outside the real path of its source root, THEN the server SHALL skip it and SHALL add a problem that names its path. The source root SHALL be the workspace root for in-tree sources and the mount root for mounted sources.

#### Scenario: Symbolic link out of the workspace
- **WHEN** `kb/finance/external.ttl` is a symbolic link to a file outside the workspace root
- **THEN** `list_workspace_dictionary` loads no terms from it and returns a problem that names `kb/finance/external.ttl`

#### Scenario: Symbolic link out of a mount
- **WHEN** a bundle in the mount `org-kb` has `terms/shared.ttl` as a symbolic link to a file outside the mount root
- **THEN** `list_workspace_dictionary` loads no terms from it and returns a problem that names `terms/shared.ttl` in `org-kb`

### Requirement: Stable base IRI for dictionary files
WHEN the server parses a dictionary file, the server SHALL give the parser the base IRI `https://mission-control.local/files/<container>/<path>`. The server SHALL use `standards/<publisher>/<name>` and the export path for a locked vocabulary, `workspace` and the workspace-relative path for other in-tree files, and `mount/<mount-name>` and the mount-relative path for mounted files. The server SHALL NOT use a host file path in a base IRI.

#### Scenario: Relative IRI in RDF/XML
- **WHEN** the bundle `kb/finance` has `terms.rdf` with `<owl:Class rdf:about="#Loan">` and no `xml:base`
- **THEN** `list_workspace_dictionary` returns an entry with the IRI `https://mission-control.local/files/workspace/kb/finance/terms.rdf#Loan` on each machine

#### Scenario: Update only the guide
- **WHEN** a new release changes a guide and retains a vocabulary with a relative term identifier
- **THEN** the original local mapping still resolves to that term

### Requirement: Dictionary file limits and problem reports
The server SHALL read dictionary files of up to 16 MiB and up to 4,096 RDF files for each source. IF a file is larger than the limit, cannot be read or has a syntax error, or IF a source has more RDF files than the limit, THEN the server SHALL add a problem that names the source and the file path and the reason, and SHALL continue with the other files.

#### Scenario: Syntax error in one file
- **WHEN** a knowledge bundle has `good.ttl` and `bad.rdf` with an element that is not closed
- **THEN** `list_workspace_dictionary` returns the terms of `good.ttl` and a problem that names `bad.rdf`, the RDF/XML parse error and its line number

#### Scenario: Remote JSON-LD context
- **WHEN** a knowledge bundle has `org.jsonld` that refers to the remote context `https://schema.org/`
- **THEN** `list_workspace_dictionary` returns a problem that names `org.jsonld` and the context URL, and the server does not download the context

### Requirement: Term kind and source graph on dictionary entries
WHEN the server returns a dictionary entry, the server SHALL give the kind of the entry (`concept`, `class` or `property`). IF the term comes from a named graph in a TriG, N-Quads or JSON-LD file, THEN the server SHALL also give the name of that named graph: its IRI, or its blank node label in the form `_:<label>`.

#### Scenario: OWL class entry
- **WHEN** a knowledge bundle file defines `ex:Loan a owl:Class ; rdfs:label "loan"@en`
- **THEN** `list_workspace_dictionary` returns an entry for `ex:Loan` with the kind `class` and the label `loan`

#### Scenario: Named graph in a TriG file
- **WHEN** a knowledge bundle file `terms.trig` defines `ex:Loan a skos:Concept` in the graph block `<https://example.org/lending>`
- **THEN** the entry for `ex:Loan` has the graph of the bundle and the source graph `https://example.org/lending`

### Requirement: Dictionary entry kind in the web UI
WHILE Knowledge → Data Dictionary shows live dictionary entries, the UI SHALL show the kind of each entry in the concept list and in the inspector, and SHALL show the source graph IRI in the inspector when the entry has one.

#### Scenario: Class badge in the concept list
- **WHEN** a user opens Knowledge → Data Dictionary for a workspace whose knowledge bundle defines an OWL class
- **THEN** the concept list shows that entry with a `Class` badge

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

### Requirement: Suggested term of a deprecated concept
WHEN the Prose Term Audit reports a label of a deprecated concept, the server SHALL give as the suggested term the concept that the deprecated concept names with `dcterms:isReplacedBy`. WHEN the deprecated concept has no `dcterms:isReplacedBy` statement, the server SHALL give the first concept that it names with `skos:related`. WHEN the deprecated concept has neither statement, the server SHALL give the deprecated concept itself.

#### Scenario: Replacement wins over a related concept
- **WHEN** the deprecated concept `Spec Delta` has `dcterms:isReplacedBy` with the concept `Requirements specification` and `skos:related` with the concept `Proposal`, and an OpenSpec document has the text `Spec Delta`
- **THEN** the finding for that document has the suggested term `Requirements specification`

#### Scenario: Dictionary from before this rule
- **WHEN** the deprecated concept `CC#` has only `skos:related` with the concept `C#`
- **THEN** the finding has the suggested term `C#`

#### Scenario: Deprecated concept without a replacement
- **WHEN** the deprecated concept `Sprint` has no `dcterms:isReplacedBy` and no `skos:related` statement
- **THEN** the finding has the suggested term `Sprint`

### Requirement: Replacement in more than one statement
IF a deprecated concept has more than one `dcterms:isReplacedBy` statement with an IRI, THEN the server SHALL give the replacement with the first IRI in the order of the dataset. The server SHALL ignore a `dcterms:isReplacedBy` statement whose object is not the IRI of a term of the dictionary.

#### Scenario: Replacement that is not a term
- **WHEN** a deprecated concept has `dcterms:isReplacedBy` with an IRI that no graph of the dictionary defines, and `skos:related` with the concept `C#`
- **THEN** the finding has the suggested term `C#`

### Requirement: One Prose Term Audit for the server and the command
WHEN the server audits the lines of an intent document, the server SHALL use the rules of the audit of `cli/dictionary` for the labels that it reports, and SHALL return one finding for each label of each document. The results of `list_workspace_dictionary` for a dictionary without `dcterms:isReplacedBy` statements SHALL be the same as before this requirement.

#### Scenario: Label on three lines
- **WHEN** an OpenSpec document has the non-preferred label `workflow state` on three lines
- **THEN** `list_workspace_dictionary` returns one finding for that label and that document, and `mission-control dictionary audit` of the same file returns three findings

#### Scenario: Scores do not change
- **WHEN** a workspace has a dictionary without `dcterms:isReplacedBy` statements, and a user opens it before and after the upgrade
- **THEN** the Prose Term Audit findings and the issues of the dictionary profile are the same

### Requirement: Shared engineering vocabulary
WHEN a workspace loads its dictionary, the server and the dictionary CLI SHALL expose source code and product capability as intrinsic resource classes and each locked vocabulary as a distinct read-only graph with its publisher, version and origin.

#### Scenario: Common terms across languages
- **WHEN** MoonBit and Scala 3 projects install the governance vocabulary
- **THEN** both clients resolve the same identifiers for Capability, Reviewer, RACI assignment, participation rule, separation of duties, risk classification and independence assurance level offline

#### Scenario: Files outside the vocabulary
- **WHEN** a bundle declares a vocabulary and a Turtle file as documentation
- **THEN** only the vocabulary supplies terms

#### Scenario: Invalid snapshot
- **WHEN** a locked vocabulary changes on disk
- **THEN** both clients report a problem and exclude the changed terms

### Requirement: Consumer extensions and conflicts
WHEN a workspace extends a shared term, the dictionary SHALL retain the original definition and the origin of the extension. IF definitions for the same identifier disagree, THEN the dictionary SHALL report both origins and prevent silent replacement.

#### Scenario: Local term with the same label
- **WHEN** a local role and a governance concept share the label Reviewer with different identifiers
- **THEN** a user can distinguish the two by identifier and origin and edit only the local term

#### Scenario: Local mapping
- **WHEN** a project links a local concept to a shared term and updates the bundle
- **THEN** the local concept and mapping retain their bytes

#### Scenario: Conflicting definition
- **WHEN** a local file gives an installed term identifier a different definition
- **THEN** the conflict names both sources and a lookup cannot silently choose one

### Requirement: Reviewed mapping of trial dictionary identifiers
WHEN a local dictionary graph and an installed standards graph define concepts with the same case-folded preferred label and different IRIs, the server and dictionary CLI SHALL recognize `skos:exactMatch` (equivalent) and `owl:differentFrom` (explicitly distinct) statements without deleting local concepts, SHALL preserve mapping predicates during `add_dictionary_concept` upserts, and SHALL report unmapped pairs via a non-fatal `ambiguities` list so `show`, `add`, and `format` exit 0.

#### Scenario: Mapped or distinct same-label terms clear ambiguity
- **WHEN** `.mission-control/dictionary/local.ttl` links `local:capability` via `skos:exactMatch governance:capability` and links `role:reviewer` via `owl:differentFrom governance:reviewer` alongside `moonrockz/governance`
- **THEN** both local and standards concepts remain loadable by their original identifiers, `dictionary show`, `add`, and `format` exit 0, and neither pair appears in `ambiguities`

#### Scenario: Unmapped duplicate label is reported without blocking CLI commands
- **WHEN** a local dictionary defines `role:reviewer` (`Reviewer`) and `moonrockz/governance` defines `governance:reviewer` (`Reviewer`) with neither `skos:exactMatch` nor `owl:differentFrom`
- **THEN** `list_workspace_dictionary` includes an entry in `ambiguities` naming both IRIs and origins, and `dictionary show`, `add`, and `format` still succeed with exit code 0

#### Scenario: Upserting a local concept preserves existing mapping triples
- **WHEN** `add_dictionary_concept` updates `Capability` in `.mission-control/dictionary/local.ttl` where `local:capability` already has `skos:exactMatch governance:capability`
- **THEN** the saved Turtle retains the `skos:exactMatch` statement alongside the updated definition

### Requirement: Effort classes in the intrinsic vocabulary
The intrinsic graph `urn:mc:dict:intrinsic` SHALL define `mc:Effort` as a subclass of `mc:Resource`, and SHALL define `mc:Epic`, `mc:Sprint`, `mc:Spree`, `mc:FeaturePush` and `mc:Campaign` as subclasses of `mc:Effort`, each with a label and a comment.

#### Scenario: Effort classes in each workspace
- **WHEN** a client calls `list_workspace_dictionary` for a workspace with no RDF files
- **THEN** the intrinsic graph has the term `Effort` and the five terms for its kinds

### Requirement: Built-in ancestor of a declared class
WHEN the server returns a dictionary entry for a declared class with a built-in ancestor, the server SHALL give the IRI of that ancestor. IF the declaration is ambiguous or circular, THEN the server SHALL give the problem in the reply.

#### Scenario: Ancestor of an enterprise suite
- **WHEN** a workspace declares `Enterprise Suite` as a subclass of `mc:ProductSuite`
- **THEN** its entry gives `urn:mc:vocab#ProductSuite` as the built-in ancestor

### Requirement: Planning classes in the intrinsic vocabulary
The intrinsic graph `urn:mc:dict:intrinsic` SHALL define `mc:Milestone` and `mc:Roadmap` as subclasses of `mc:Resource`, and `mc:Workstream` as a subclass of `mc:Effort`. Each class SHALL have a label and a description, and the graph SHALL define the property that says that an effort contributes to a milestone.

#### Scenario: Search for a planning term
- **WHEN** a user searches the data dictionary for `Milestone`
- **THEN** the result has the built-in class with its description and its relation to Effort

### Requirement: Workspace class with the name of a planning class
WHEN a document has the type text `Milestone`, `Roadmap` or `Workstream`, the system SHALL use the built-in type. IF a workspace declares a class with a built-in ancestor and one of these labels, THEN the system SHALL report that a built-in type has the label.

#### Scenario: Own class from before this version
- **WHEN** a workspace declares `acme:Workstream` with the label `Workstream` as a subclass of `mc:Effort` and has an effort of that kind in the ledger
- **THEN** validation reports `declared-type-invalid` for the label, and the recorded effort keeps its kind and its work

#### Scenario: Class of a different ontology
- **WHEN** a workspace declares a class with the label `Milestone` and with no built-in ancestor
- **THEN** validation reports nothing for the label, as for each other built-in name

#### Scenario: Class with an exact IRI
- **WHEN** a document gives the IRI of `acme:Workstream` as its type
- **THEN** the document has the declared type and not the built-in one

### Requirement: Documents of a declared type

WHERE a workspace declares a class below a built-in class, the Knowledge view SHALL show the declared label and the built-in type of each document that has the declared type, and SHALL find the document with a query or a type filter for either one.

#### Scenario: Find a declared type by its built-in type

- **WHEN** a workspace declares `Enterprise Suite` as a subclass of `mc:ProductSuite`, has a document of that type, and the user filters Knowledge by `Product Suite`
- **THEN** the list has the document with the labels `Enterprise Suite` and `Product Suite`

#### Scenario: A broader concept is not a built-in type

- **WHEN** a term names `mc:ProductSuite` only with `skos:broader`
- **THEN** a filter for `Product Suite` does not find a document with that term as its type
