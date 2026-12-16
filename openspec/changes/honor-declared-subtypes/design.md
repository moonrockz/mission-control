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

The built-in names go first. A workspace thus cannot change what `type: Product` means, also by accident in a mounted bundle. Two declared classes of one rank with the same label are ambiguous, and the index reports them.

The reserved names are the names that `type` and the effort kinds accept today, and the labels of these built-in classes. A problem with a name or a parent is reported only when it is about a class with a built-in ancestor, so an ontology that has nothing to do with Mission Control gives no new warnings. A circle is always reported, because it is a fault in each vocabulary.

### TYP-3. One most specific built-in ancestor, or a problem

The index collects all built-in ancestors of a class and removes each one that is an ancestor of another. For `Enterprise Suite` the ancestors are Product Suite, Product and Resource, so Product Suite stays.

When two stay, such as Product and Component, the index reports the class. The alternative was the shortest path. It gives an answer that changes when a person adds a class in the middle, so it is not predictable.

Classes that are ancestors of each other are one group (a strongly connected component). The index makes one report for each group. A count of each separate circle can grow without a limit in a dense group. A statement that makes a class a subclass of itself is correct RDF and has no effect.

### TYP-6. The built-in vocabulary is the authority

A mounted bundle can have the statement `mc:ProductSuite rdfs:subClassOf mc:Component`. Without a rule, that file changes the type of `office.md`. The index thus takes the parents of a built-in class only from the intrinsic vocabulary, and reports the statement.

A mount can also declare `acme:EnterpriseSuite` again, with a different parent. Each file has a rank: the local dictionary, then the bundles of the workspace, then the mounts and the installed standards. The highest rank that gives a parent to a class decides its parents. The highest rank that uses a label decides its class. Files of one rank add to each other, because a team can divide a vocabulary into files.

The alternative was to join all statements. Then a mount can make a local class ambiguous and turn off the rules for its documents.

### TYP-7. The index has limits and needs no recursion

A workspace can read 4,096 files of 16 MiB for each source. The index visits each statement a fixed number of times:

- It finds the groups with an explicit stack, so a long chain does not use the call stack.
- It keeps for each class only its most specific built-in ancestors. That set is small, because the built-in vocabulary is small.
- It reads no more than 100,000 statements, in the order of the ranks. A rank that goes over the limit is ignored with the ranks below it, so a mount cannot remove the local declarations.
- It reports no more than 100 problems, and the number of the others.

### TYP-4. A pure type index in the knowledge module

A new package in `pkgs/knowledge` builds an immutable index from RDF datasets and resolves a type text. It reads no files, so the server, the worker and the CLI can all use it.

`doc_type` and `ProductProfile` get an optional index, and the default holds only the built-in types. Callers outside this repository do not change. The result stays `ProductDocType`, so each `match` in the catalog keeps its checks.

The alternative was an open `ProductDocType` with a custom case. Each caller would then need a rule for a case that it cannot handle, and one that forgets it would fail as today.

### TYP-5. The same files as the dictionary, and a fingerprint

The worker already reads the RDF files for the dictionary. It builds the index from the same files and adds a fingerprint of the index to the keys of the cached catalog, rule plans and rule results. When Acme edits the declaration, the next read is correct with no restart.

The dictionary joins the files of a bundle into one dataset, which loses the name of the file. The loader thus gives the index the class statements of each file before it joins them. The checks of the real path, the size and the standards lock stay in the loader, so a file that the dictionary skips declares nothing.

`kb validate` reads the same files for a workspace. A bundle outside a workspace has only its own RDF files. When an RDF file does not parse, its types are unknown. The dictionary reports the file as today, `kb validate` reports it as a warning, and a refused kind of effort names it as the reason. Without that warning, one error in the file would turn off the product rules with no message.

### PRD-1. The reply has the built-in kind and an optional declared type

`kind` stays the closed `Suite`. A new optional `declared_type` has the IRI and the label `Enterprise Suite`. An old client ignores the field and still shows a suite.

| Resource | Active entry | Archived entry | JSONL of `product list` |
| --- | --- | --- | --- |
| Product, Product Suite | `DeclaredProduct` | `ArchivedProductResource` | Product record |
| Component | `DeclaredComponent`, also below its product | `ArchivedProductResource` | Component record |
| Capability | `DeclaredCapability` | `ArchivedCapability` | Capability record |
| Requirements | `ProductRequirementDoc`, below its owner | `ProductRequirementDoc` of the archived owner | In the record of its owner |
| Charter | No field. The reply names the document of the charter and gives no type | No field | No field |

The `kind` of a component, such as `service`, is a different fact and does not change.

### PRD-2. An edit never writes the type

Products Studio edits the fields of `office.md` and leaves the `type` line as it is. Only the creation of a document writes a type. The manifest of the bin stores the built-in kind, and the recovered file keeps its bytes.

### LED-1. The ledger records the kind that it saw

When Acme registers an effort with the declared kind `Discovery Track`, the event stores the IRI, the label and the nearest built-in ancestor. History must not change when a glossary changes, so a later read does not resolve the kind again.

The kinds have one encoding in private events, references, the shared journal and replies:

| Kind | JSON |
| --- | --- |
| Built-in | `"Epic"`, the same bytes as today |
| Declared | `{"Declared": {"iri": "https://acme.example/terms#DiscoveryTrack", "label": "Discovery Track", "ancestor": "Effort"}}` |
| Unknown text | `"Roadmap"`, kept as it is |
| Unknown constructor | `{"Planned": {"quarter": 4}}`, kept as canonical JSON |

`ancestor` is `Effort` or one of the five built-in kinds. An IRI has no more than 2,048 characters, a label 200 and an unknown kind 4,096. A label has no line break and no control character. A `Declared` value that breaks a rule is a corrupt record and not an unknown kind. The name of the event stays `v1`, because v0.18.0 already refuses the new value.

The alternative was to store only the IRI and to resolve it at each read. A removed declaration would then make old reports unreadable.

### LED-2. Writes are strict and reads are tolerant

A registration with `Epik` is refused, because it is probably a mistake. The message names the accepted kinds.

A read keeps an unknown kind as text. One record of a newer version must not hide the other records of a project.

### LED-4. The registration gives the kind of an effort

Acme changes the label `Discovery Track` to `Research Track`. A new link to `E1` then has a different text, and today the ledger compares the whole reference, so the progress of `E1` does not count the link.

The identity of a declared kind is its IRI, and the label and the ancestor are only a record. For an effort that the project registered, the ledger also compares the given kind with the registration. It accepts the IRI, the recorded label or a name that the dictionary resolves to the same IRI, and it stores the registered kind in the link. It refuses each other kind. This also holds for the built-in kinds: today a link to `effort:sprint:E1` for an Epic is accepted and never counted.

The decision is in the pure decider, in the lock of the stream, so two writers see the same registration. A reference to an effort that the project did not register needs a built-in or declared kind.

### LED-5. A kind can have a private path

A built-in kind is one of five safe words. The IRI and the label of a declared kind are free text of a workspace, such as `file:///home/alice/private/track`. The export uses the check of private paths that exists for titles also for each text of a kind, in the effort and in each reference of a link or an observation. The reason names the effort or the link and not the text.

### LED-6. The last colon divides a reference

In `effort:urn:acme:track:E1` the kind has colons, and an effort identifier never has one. The CLI thus divides at the last colon. The CLI does not read the dictionary: it sends a name that it does not know as text, and the server resolves it.

### LED-3. The folder of the project gives the declarations

The ledger belongs to a project, and the dictionary belongs to a workspace. The server resolves the kind with the dictionary of the main folder of the project, through the analysis executor. A worktree with an unmerged declaration thus cannot add a kind for the whole project.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A mounted bundle declares a type that changes the catalog | Built-in names always win, an ancestor is needed, and the entry shows the source file of the class |
| A declared type gives a document errors that it did not have | That is the purpose. The release notes say it, and the findings name the rule and the ancestor |
| A caller uses the default index by mistake, so one view does not know the subtype | The server has one function that needs the index, and an acceptance test compares the catalog, the Problems panel and the CLI |
| A large or hostile set of RDF files makes the index slow | The limits of TYP-7, one build for each fingerprint, and tests with a deep chain, a dense hierarchy and a large group |
| A link with a wrong built-in kind was accepted before and is now refused | The message names the registered kind, and the release notes say it. Stored links do not change |
| `WireEffortKind` gets a case | The release notes name it. The wire value of the five built-in kinds does not change |

## Migration Plan

1. The change needs no migration of files. Documents and ledger records of earlier versions stay as they are.
2. v0.18.0 refuses a record with a kind that it does not know. After the first effort with a declared kind, do not open that ledger, or a clone with the shared journal that has that effort, with v0.18.0 or earlier. The release notes say it.
3. To go back, remove the declarations. The documents then have no built-in behavior, as before. A ledger without declared kinds works with v0.18.0.

## Adversarial review

One independent review on 2026-12-15 checked the proposal at commit `616598f1` and said that it does not hold. This design has the corrections. A finding closes when the tests of its task pass.

| Finding | Correction | Task |
| --- | --- | --- |
| 1. A mounted file can change the built-in hierarchy | TYP-6 | 1.2 |
| 2. The joined dataset loses the file of a statement | TYP-5 | 2.2 |
| 3. The walk of the hierarchy has no limit | TYP-3, TYP-7 | 1.4 |
| 4. A changed label separates links from their effort | LED-4 | 4.4 |
| 5. A kind can bring a private path into the shared journal | LED-5 | 4.5 |
| 6. The CLI cannot read an IRI in an effort reference | LED-6 | 4.3 |
| 7. The stored and published encoding is not defined | LED-1 | 4.2 |
| 8. The validation scenarios ignore the activation of the profile | The specs of `kb-validate` and `declared-types` | 2.3 |
| 9. Some replies lose the exact type | PRD-1 | 3.1 |
| 10. The proposal calls each change additive | The table in the proposal | 5.2 |
