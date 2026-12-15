# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts are from `main` at commit `60c086a9`.

- `doc_type` in `pkgs/knowledge/product/profile.mbt` is the one function that gives a document its product type. It compares the text with fixed names. The catalog, the rules and the authoring code call it.
- The intrinsic vocabulary in `pkgs/server/core/intrinsic_vocabulary.mbt` has the product classes with `rdfs:subClassOf`. It has no class for an effort.
- `moonrockz/mission-control-knowledge` depends on `moonrockz/rdf`. It does not depend on the server.
- The field `broader` of a dictionary term in `pkgs/rdf` joins `skos:broader` and `rdfs:subClassOf`. It does not say which one a file used, so the index cannot use it.
- The server validates a workspace with the dictionary files at hand. `mission-control kb validate` uses the same `ProductProfile` and does not read the dictionary for it.
- `EffortKind` and `WireEffortKind` are closed enums. `parse_effort_kind_label` raises an error for a label that it does not know. The kind of an effort is a label and turns on no gate.

## Goals / Non-Goals

**Goals:**

- One function finds the built-in ancestor, and each caller uses it.
- The built-in types stay enums, so the compiler still checks each case.
- A workspace with no declared types gets the same results and does no more work than one read of an empty index.

**Non-Goals:**

- General RDF reasoning. The change reads `rdfs:subClassOf` statements and nothing else.
- Behavior that a workspace defines itself. A declared type gets the behavior of its ancestor.

## Decisions

The worked example is the workspace of Acme. It declares `Enterprise Suite` as a subclass of `Product Suite`, and has `office.md` with `type: Enterprise Suite`.

#### From a declaration to the catalog

```mermaid
flowchart LR
  F[RDF files of the workspace] --> I[Type index]
  V[Intrinsic vocabulary] --> I
  D["office.md, type: Enterprise Suite"] --> R[Resolve the type]
  I --> R
  R --> B["Built-in: Product Suite"]
  R --> E["Exact: Enterprise Suite"]
  B --> C[Catalog, links, rules, edits]
  E --> S[Labels and replies]
```

### TYP-1. Only `rdfs:subClassOf` makes a subtype

Acme writes one `rdfs:subClassOf` statement. The statement says that each Enterprise Suite is a Product Suite, which is exactly the promise that the behavior needs.

`skos:broader` was the alternative. It orders terms in a glossary, and a narrower term is often not a kind of the broader one. An example is a part under its whole. A glossary edit would then change the behavior of documents.

Our own dictionary uses `skos:broader` from Workstream to Effort. That stays correct as a glossary relation. The change that builds Workstream adds its class.

### TYP-2. The text of `type` finds a class by its label or its IRI

`office.md` keeps the readable `type: Enterprise Suite`. The index maps each label to its class without regard to case. It compares an IRI character for character, because two IRIs that differ only in case are two classes in RDF.

The built-in names go first. A workspace thus cannot change what `type: Product` means, also by accident in a mounted bundle. Two declared classes with the same label are ambiguous, and the index reports them.

### TYP-3. One most specific built-in ancestor, or a problem

The index collects all built-in ancestors of a class and removes each one that is an ancestor of another. For `Enterprise Suite` the ancestors are Product Suite, Product and Resource, so Product Suite stays.

When two stay, such as Product and Component, the index reports the class. The alternative was the shortest path. It gives an answer that changes when a person adds a class in the middle, so it is not predictable.

The walk keeps the classes that it visited, so a circle ends. The index reports each circle one time.

### TYP-4. A pure type index in the knowledge module

A new package in `pkgs/knowledge` builds an immutable index from RDF datasets and resolves a type text. It reads no files, so the server, the worker and the CLI can all use it.

`doc_type` and `ProductProfile` get an optional index, and the default holds only the built-in types. Callers outside this repository do not change. The result stays `ProductDocType`, so each `match` in the catalog keeps its checks.

The alternative was an open `ProductDocType` with a custom case. Each caller would then need a rule for a case that it cannot handle, and one that forgets it would fail as today.

### TYP-5. The same files as the dictionary, and a fingerprint

The worker already reads the RDF files for the dictionary. It builds the index from the same datasets and adds their fingerprint to the keys of the cached catalog and rule results. When Acme edits the declaration, the next read is correct with no restart.

`kb validate` reads the same files for a workspace. A bundle outside a workspace has only its own RDF files. When an RDF file does not parse, the dictionary reports it as today, and its types are unknown.

### PRD-1. The reply has the built-in kind and an optional declared type

`kind` stays the closed `Suite`. A new optional `declared_type` has the IRI and the label `Enterprise Suite`. An old client ignores the field and still shows a suite.

### PRD-2. An edit never writes the type

Products Studio edits the fields of `office.md` and leaves the `type` line as it is. Only the creation of a document writes a type. The manifest of the bin stores the built-in kind, and the recovered file keeps its bytes.

### LED-1. The ledger records the kind that it saw

When Acme registers an effort with the declared kind `Discovery Track`, the event stores the IRI, the label and the nearest built-in ancestor. History must not change when a glossary changes, so a later read does not resolve the kind again.

`EffortKind` gets one case for a declared kind. A reference to an effort carries the same value, so links and reports need no lookup.

The alternative was to store only the IRI and to resolve it at each read. A removed declaration would then make old reports unreadable.

### LED-2. Writes are strict and reads are tolerant

A registration with `Epik` is refused, because it is probably a mistake. The message names the accepted kinds.

A read keeps an unknown kind as text. One record of a newer version must not hide the other records of a project.

### LED-3. The folder of the project gives the declarations

The ledger belongs to a project, and the dictionary belongs to a workspace. The server resolves the kind with the dictionary of the main folder of the project, through the analysis executor. A worktree with an unmerged declaration thus cannot add a kind for the whole project.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A mounted bundle declares a type that changes the catalog | Built-in names always win, an ancestor is needed, and the entry shows the source file of the class |
| A declared type gives a document errors that it did not have | That is the purpose. The release notes say it, and the findings name the rule and the ancestor |
| A caller uses the default index by mistake, so one view does not know the subtype | The server has one function that needs the index, and an acceptance test compares the catalog, the Problems panel and the CLI |
| A large set of RDF files makes the index slow | The index is built one time for each fingerprint, and a test has a limit for 10,000 classes |
| `WireEffortKind` gets a case | The release notes name it. The wire value of the five built-in kinds does not change |

## Migration Plan

1. The change needs no migration of files. Documents and ledger records of earlier versions stay as they are.
2. v0.18.0 refuses a record with a kind that it does not know. After the first effort with a declared kind, do not open that ledger with v0.18.0 or earlier. The release notes say it.
3. To go back, remove the declarations. The documents then have no built-in behavior, as before. A ledger without declared kinds works with v0.18.0.
