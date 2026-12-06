# Spec Delta

## MODIFIED Requirements

### Requirement: Live multi-graph RDF dictionary loading
WHEN a client invokes `list_workspace_dictionary` for a workspace, the server SHALL load the RDF files at all folder depths of `.mission-control/dictionary/`, of available mounted dictionary sources and of available bundle sources into distinct named graphs with their effective access modes. The server SHALL read the files with the extensions `.ttl`, `.trig`, `.nt`, `.nq`, `.jsonld`, `.rdf` and `.owl`, and SHALL select the format from the extension.

#### Scenario: Local and mounted Turtle glossaries loaded together
- **WHEN** a workspace has `.mission-control/dictionary/local.ttl` and an available mounted dictionary folder containing `org.ttl`
- **THEN** `list_workspace_dictionary` returns both named graphs, marks the mounted graph `read-only` and the local graph `read-write`, and includes parsed SKOS concepts with Turtle and JSON-LD renderings

#### Scenario: Dictionary files in subfolders and other formats
- **WHEN** a mounted dictionary folder contains `org.ttl` and `terms/products.rdf`
- **THEN** `list_workspace_dictionary` returns the terms of both files in the graph of that mount

## ADDED Requirements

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
WHEN the server parses a dictionary file, the server SHALL give the parser the base IRI `https://mission-control.local/files/<container>/<path>`. The server SHALL use `workspace` as `<container>` for an in-tree file and `mount/<mount-name>` for a mounted file, and SHALL use the path of the file relative to the workspace root or the mount root as `<path>`. The server SHALL NOT use a host file path in a base IRI.

#### Scenario: Relative IRI in RDF/XML
- **WHEN** the bundle `kb/finance` has `terms.rdf` with `<owl:Class rdf:about="#Loan">` and no `xml:base`
- **THEN** `list_workspace_dictionary` returns an entry with the IRI `https://mission-control.local/files/workspace/kb/finance/terms.rdf#Loan` on each machine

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
