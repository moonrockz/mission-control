# Design

## Context

See [proposal.md](proposal.md) for the reasons for this change. The requirements are in [specs/rdf/core/spec.md](specs/rdf/core/spec.md) and [specs/app/data-dictionary/spec.md](specs/app/data-dictionary/spec.md).

Observed current state:

- `pkgs/rdf` (`moonrockz/rdf` 0.7.0) is pure and builds on the four targets. `parse_turtle` reads a subset of Turtle: prefixes, IRIs, prefixed names, `a`, blank node labels, double-quoted strings, language tags, datatypes, booleans, integers, and `;` `,` `.` lists. It does not read `[ ]` blank node property lists, `( )` collections, `@base` or relative IRIs, single-quoted strings, decimals or doubles. `parse_jsonld` reads the compact form that `serialize_jsonld` writes, not general JSON-LD 1.1. Thus most published OWL files fail to parse today, also in Turtle.
- `extract_skos_concepts` projects only subjects with the type `skos:Concept` or with a `skos:prefLabel`.
- `inspect_workspace_dictionary` (`pkgs/server/core/dictionary.mbt`) makes one graph spec for the in-tree `.mission-control/dictionary` source and one for each mounted source with `role = dictionary`. It lists only the top level of each folder, keeps `.ttl` and `.jsonld` names, and reads at most 64 files. Each read goes through the `ReadFile` inquiry step, which the machine caps at 1 MiB.
- The change `bundle-discovery` lands first on the same branch. It adds bundle sources (`WorkspaceSource::Bundle`) to the workspace source list, with kind, container (workspace or mount), location, access and status. This design reads those bundle sources. The dictionary loader ignores knowledge bundles today.
- `GraphName` is `DefaultGraph | NamedGraph(Iri)`. It has no case for a graph with a blank node name.

Constraints: pure core with the I/O in the machine; the four targets for `pkgs/rdf`, `pkgs/contracts` and `pkgs/server`; immutable public values; smart constructors and typed errors; all artifacts in ASD-STE100.

## Goals / Non-Goals

**Goals:**

- Read the RDF files that publishers ship, as they ship them, in the six formats.
- Make each knowledge bundle a dictionary graph with no configuration.
- Keep `extract_skos_concepts`, `merge_local_concept_turtle` and local concept authoring as they are.

**Non-Goals:**

- A general RDF store or a query engine. The dataset model stays an immutable, sorted quad list.
- RDF writers for TriG, N-Triples, N-Quads or RDF/XML.
- RDF 1.2 (triple terms, reifiers, directional language-tagged strings). See RDF-5.
- A cache of parsed dictionaries between calls. See [Risks / Trade-offs](#risks--trade-offs).
- A change to how bundles are found. `bundle-discovery` owns that.

## Decisions

The decisions follow one worked example from the files on disk to the UI.

**Worked example.** The workspace `payments` has these files:

```text
payments/
  .mission-control/dictionary/local.ttl     (local graph, read-write)
  kb/finance/index.md                       (okf_version: "0.3", an OKF bundle that the okf-scan strategy finds)
  kb/finance/glossary.ttl                   (SKOS, full Turtle with [ ] and ( ))
  kb/finance/lending.trig                   (graph block <https://example.org/lending>)
  kb/finance/fibo/FND/Accounting/CurrencyAmount.rdf   (OWL in RDF/XML)
  kb/finance/fibo/BE/LegalEntities/LegalPersons.rdf   (OWL in RDF/XML)
  kb/finance/node_modules/...               (skipped)
```

#### Data flow

```mermaid
flowchart LR
  SRC["Workspace sources\n(dictionary sources,\nbundle sources)"] --> SPEC["Graph specs\n(SRV-1)"]
  SPEC --> WALK["Folder walk\n(SRV-2)"]
  WALK --> READ["ReadFileUpTo\n16 MiB (SRV-3)"]
  READ --> PARSE["parse_rdf by extension\n(RDF-1 to RDF-4)"]
  PARSE --> DS["Dataset for each source\n(bundle graph + named graphs)"]
  DS --> PROJ["extract_vocabulary_terms\n(VOC-1)"]
  PROJ --> WIRE["WireDictionaryConcept\nkind + source_graph (CON-1, SRV-4)"]
  WIRE --> AUDIT["audit_intent_prose\n(unchanged)"]
  WIRE --> UI["Knowledge → Data Dictionary\n(UI-1)"]
```

The [data flow](#data-flow) diagram shows the stages. The server makes graph specs from the workspace sources, walks each folder, reads each RDF file, parses it by its extension, projects vocabulary terms, and returns them on the wire. Prose Term Audit and the UI use the result.

### RDF-1. One format type and one entry point

`pkgs/rdf` gets a closed enum `RdfFormat` with the cases `Turtle`, `TriG`, `NTriples`, `NQuads`, `JsonLd` and `RdfXml`. `RdfFormat::of_extension(String) -> RdfFormat?` selects a case without regard to letter case, and `RdfFormat::of_path` takes the extension of the last path segment. A new function `parse_rdf(text, format, graph?, base?) -> Dataset raise RdfParseError` sends the text to the reader for the format. See RDF-6 for `base`. `RdfParseError` is a suberror with one case for each format, and each case holds the typed error of its reader. Thus callers keep the line number and the detail of each reader.

The existing functions `parse_turtle` and `parse_jsonld` stay public with the same signatures. They become wrappers of the full readers.

Each reader limits nesting to 128 levels (Turtle blank node property lists and collections, open XML elements, and JSON arrays and objects), so a deep document gives a typed parse error with its line and not a stack overflow. Term definitions are not nested: a JSON-LD term that uses a later term of the same context waits on a list until that term is defined, so a chain of terms has no length limit. The JSON-LD reader also has a work budget of 1,000,000 units for context processing and term definitions. When the budget runs out, the reader raises `Processing(code="processing budget exceeded", line~)`. A vocabulary with one top-level context uses about one unit for each term and each node.

In the example, `glossary.ttl` selects `Turtle`, `lending.trig` selects `TriG`, and the two `.rdf` files select `RdfXml`. `index.md` selects no format, and the walk ignores it.

Alternatives considered:

- Sniff the content to find the format. File names are reliable in bundles, and sniffing JSON-LD against JSON or RDF/XML against other XML gives wrong results. Rejected.
- One public function for each format, with no enum. The server would then have a match on extensions. Rejected: the extension table belongs in the library, next to the readers.

### RDF-2. One Turtle-family grammar for Turtle, TriG, N-Triples and N-Quads

The four formats share terms, strings, escapes and literals. One lexer and one recursive descent parser read them, with a mode value that turns grammar features on or off:

| Mode | Directives and prefixed names | `[ ]`, `( )`, `a`, `;`, `,` | Graph blocks | Graph label at end of statement |
| --- | --- | --- | --- | --- |
| Turtle | yes | yes | no | no |
| TriG | yes | yes | yes | no |
| N-Triples | no | no | no | no |
| N-Quads | no | no | no | yes |

The strict modes refuse the features that they do not allow. This is necessary for the negative syntax tests of N-Triples and N-Quads. The parser resolves relative IRIs against the base with the RFC 3986 algorithm. It makes fresh blank node labels for `[ ]` and for the cells of `( )`, and it keeps the labels of the document unique in the scope of one call.

The current `turtle.mbt` reader is replaced, not extended. Its grammar has no place for nested blank nodes or collections.

Alternatives considered: four separate parsers. This repeats the term and string code four times, and a fix in one parser would not get to the others. Rejected.

### RDF-3. JSON-LD 1.1 expansion and RDF conversion with local contexts only

The reader applies the W3C JSON-LD 1.1 Processing Algorithms: context processing, expansion, node map generation, and "Deserialize JSON-LD to RDF". It does not need compaction or framing.

Remote contexts follow the `documentLoader` idea of the JSON-LD 1.1 API, without I/O. The reader takes an optional immutable `ContextDocuments` value: a map from absolute URL to JSON text. For a string context, the reader looks up the URL in that map. When the map does not have it, the reader raises `JsonLdParseError::RemoteContext(url~)`. The reader never downloads. The server gives an empty map, so the spec rule "the server does not download the context" holds. The conformance suite gives a map with the vendored context files of the test suite, so the `toRdf` tests that use remote contexts run too.

`serialize_jsonld` does not change. The JSON-LD test suite `toRdf` manifest is the gate (RDF-5).

In the example, no file is JSON-LD. A mounted source with `vocab/org.jsonld` that refers to `https://schema.org/` gives a problem, as the spec says.

Alternatives considered: extend the current compact-form reader one feature at a time. Published JSON-LD uses `@vocab`, nested nodes, `@list`, `@reverse` and type coercion together, and only the full algorithm gives the correct triples for all of these. Rejected.

### RDF-4. RDF/XML on `Milky2018/xml` behind a small internal interface

XML parsing is a large task by itself: namespaces, entities, character references, CDATA and the internal DTD subset. `Milky2018/xml` 0.6.1 is a pull parser. It is Apache-2.0, it builds on the four targets, it handles namespaces, and it passes the W3C XML conformance suite (1,821 tests). `moonrockz/rdf` takes it as a dependency.

The RDF/XML reader does not use the types of that package directly. A private package-level interface gives the reader a stream of XML events (start element with the expanded name, attributes and line; end element; text). One adapter file maps the events of `Milky2018/xml` to that stream. To replace the XML parser later, change only that file.

Ontologies such as FIBO use internal entities for namespaces (`<!ENTITY fibo-fnd "https://...">`) many thousands of times in one file. `Milky2018/xml` limits all entity expansion in one document to 262,144 characters, which is too small for those files. Before the XML parser runs, the reader replaces references to simple internal general entities (a replacement text with no `&` or `<`) in content and in attribute values only. The replacement can make the document at most 16 Mi characters longer. If the internal subset has a parameter entity, an external or unparsed entity, or a declaration that the reader does not know, the reader does not replace anything and the XML parser applies its own rules. The reader never reads an external entity.

The reader is a state machine over the RDF 1.1 XML Syntax grammar (node elements, property elements, the `parseType` values, `rdf:li` counters for each node, `xml:base` and `xml:lang` scopes, and `rdf:ID` reification). For `parseType="Literal"`, the reader writes the inner XML as an `rdf:XMLLiteral` with the text as written in the document. On each top-level element of the literal, the reader adds the namespace declarations from the outer document that the content uses and does not declare itself, so that the literal is self-contained XML (RDF 1.1 Concepts §5.1). It does not apply Exclusive XML Canonicalization. The conformance suite lists the tests that need canonical form as exclusions.

In the example, `CurrencyAmount.rdf` gives `owl:Class` triples with `rdfs:label` and `skos:definition` values, `rdfs:subClassOf` links to IRIs, and `owl:Restriction` blank nodes.

Alternatives considered:

- Write our own XML parser. The XML work is larger than all of the RDF readers together, and a conformant parser is already available. Rejected for now. The interface keeps this choice open.
- `justjavac/xml`. It is new, has no conformance suite, and has no js target. Rejected.

### RDF-5. Specifications and W3C conformance suites

Each reader follows the W3C Recommendation of its format, and the W3C test suite of that Recommendation is the gate. The table is the normative set for this change:

| Format or rule | Specification | Conformance suite |
| --- | --- | --- |
| Data model, literals, datasets, isomorphism | RDF 1.1 Concepts and Abstract Syntax | (used by each suite) |
| N-Triples | RDF 1.1 N-Triples | `w3c/rdf-tests` `rdf/rdf11/rdf-n-triples` |
| N-Quads | RDF 1.1 N-Quads | `w3c/rdf-tests` `rdf/rdf11/rdf-n-quads` |
| Turtle | RDF 1.1 Turtle | `w3c/rdf-tests` `rdf/rdf11/rdf-turtle` |
| TriG | RDF 1.1 TriG | `w3c/rdf-tests` `rdf/rdf11/rdf-trig` |
| RDF/XML | RDF 1.1 XML Syntax, with XML 1.0 and Namespaces in XML 1.0 | `w3c/rdf-tests` `rdf/rdf11/rdf-xml` (the XML layer: `Milky2018/xml` passes the W3C XML Conformance Test Suite) |
| JSON-LD | JSON-LD 1.1 and JSON-LD 1.1 Processing Algorithms and API | `w3c/json-ld-api` `tests/toRdf-manifest.jsonld` |
| IRIs and relative references | RFC 3987 (IRIs), RFC 3986 section 5 (resolution) | the IRI and base tests in the suites above |
| Language tags | BCP 47 | the language tag tests in the suites above |
| Implementation reports | Evaluation and Report Language (EARL) 1.0 Schema | (output of the suite) |

**RDF 1.2 is not the target of this change.** On 2026-12-05, RDF 1.2 Concepts is a Candidate Recommendation Draft, and RDF 1.2 Turtle, N-Quads and XML Syntax are Working Drafts. `w3c/rdf-tests` already has `rdf/rdf12` suites. RDF 1.2 adds triple terms, reifiers, directional language-tagged strings and version announcements, and these change the term model of `moonrockz/rdf`. A later change adds RDF 1.2 when its syntaxes are Recommendations. Until then, the readers refuse RDF 1.2 syntax (for example `<<( )>>`) with a typed parse error, as the RDF 1.1 negative tests require.

**Vendored, pinned files.** A task script `scripts/rdf-tests-sync.mbtx` (run with `mise run rdf:tests:sync`) downloads the listed folders at a given commit of each repository into `tests/rdf-conformance/w3c/`. It writes `tests/rdf-conformance/w3c/LOCK.toml` with the repository URL, the commit SHA and the date for each source, and copies the license file of each repository next to its files. The first pins are the commits that the builder finds at the start of the work (on 2026-12-05, `w3c/rdf-tests` main is `5d724d7` and `w3c/json-ld-api` main is `fd4f7eb`). To move a pin, run the task with a new commit and commit the result. `mise run validate` checks that the vendored files match the lock (file list and hashes), so nobody changes them by hand. The builder must read `LICENSE.md` of `w3c/rdf-tests`, because the GitHub API does not report an SPDX id for it, and record the license terms in the lock.

**The suite.** A new test package `tests/rdf-conformance/` reads each manifest. The RDF manifests are Turtle, so the suite reads them with the new Turtle reader. The JSON-LD manifest is JSON-LD. Thus the suite reads it with plain JSON, so that a JSON-LD defect cannot hide tests. For each test:

| Test type | Check |
| --- | --- |
| positive syntax (`rdft:TestNTriplesPositiveSyntax`, `TestTurtlePositiveSyntax`, ...) | the reader does not raise |
| negative syntax (`...NegativeSyntax`) | the reader raises its typed error |
| evaluation (`rdft:TestTurtleEval`, `TestTrigEval`, `TestXMLEval`) | the dataset is isomorphic to the expected N-Triples or N-Quads result, read with the N-Triples or N-Quads reader |
| negative evaluation (`rdft:TestTurtleNegativeEval`, `TestXMLNegativeSyntax`) | the reader raises |
| JSON-LD `jld:ToRDFTest` | the dataset is isomorphic to the expected N-Quads; tests with `expectErrorCode` raise; tests whose `option` asks for a feature outside JSON-LD 1.1 `toRdf` (for example `specVersion` `json-ld-1.0` only, or `produceGeneralizedRdf`) are excluded with that reason |

The suite gives each test its base IRI from the manifest (the URL of the action file), as the manifests require, and gives the JSON-LD tests the vendored context documents (RDF-3).

**Isomorphism.** A test helper implements dataset isomorphism as RDF 1.1 Concepts defines it: a bijection of blank nodes, including blank graph names (RDF-6), that maps one dataset onto the other. It uses blank node signatures (hashes of the non-blank neighbourhood) to partition the nodes, and a backtracking search inside the partitions. Its own laws in `tests/rdf-laws/` check that it is reflexive, symmetric, invariant under blank node renaming, and that it refuses datasets that differ by one triple.

**Exclusions.** One MoonBit table lists each excluded test: the manifest, the test name, the specification feature, and the reason. Expected exclusions: RDF/XML tests that need Exclusive XML Canonicalization for `parseType="Literal"`, and JSON-LD tests outside `toRdf` 1.1 processing. The suite fails when an excluded test passes, so the table stays current.

**Writer round trip.** For each evaluation test, the suite also writes the expected dataset with `serialize_turtle` (for each graph) and with `serialize_jsonld`, reads the output with the matching reader, and checks isomorphism. This uses the suite datasets as a large, hard set of writer inputs: escapes, Unicode, language tags, datatypes and blank nodes.

**Report.** The suite prints the number of passed, failed and excluded tests for each manifest. A task `mise run test:rdf-conformance -- --earl <file>` runs the suite on the native target and writes an EARL 1.0 Turtle report (`earl:Assertion` with `earl:test`, `earl:result` and `earl:outcome` for each test, and a `doap:Project` for `moonrockz/rdf` with its version). Maintainers can send this file to the W3C implementation reports.

**Targets.** The suite embeds the test files with `moonbit-community/embed`, as `apps/web` embeds its assets, so it runs on the four targets in `mise run test`. IF the embedded size makes a target build fail, THEN the builder can limit the suite to the native target and record the reason in the table header. The EARL task runs on native only, because it writes a file.

`tests/rdf-laws/` gets new laws: for each Turtle-family mode, `parse(serialize_turtle(ts))` equals `ts` for generated triples; `parse_rdf` with N-Triples gives the same dataset as with Turtle for a document in the N-Triples subset; and projection is stable under the order of quads.

### RDF-6. Base IRIs and blank node graph names

**Base IRI.** Each reader takes an optional `base : Iri`. A base that the document sets (`@base`, `BASE`, `xml:base`, `@base` in a JSON-LD context) wins inside its scope. A relative reference with no base raises the typed parse error of the format with the line. The W3C evaluation tests give the URL of each test file as the base, as the manifests require.

**Blank node graph names.** `GraphName` gets the case `BlankGraph(BlankNodeId)`. This is a breaking change of a published `pub(all)` enum, so each match on `GraphName` in the repository changes in the same task: `Dataset`, the serializers, `concept_to_quads`, `extract_skos_concepts`, `tests/rdf-laws/` and `pkgs/server/core/dictionary.mbt`. `serialize_turtle` writes triples of one graph and does not change. The isomorphism helper of RDF-5 maps blank graph names together with blank subjects and objects.

Alternatives considered: replace blank graph names with generated IRIs. The evaluation tests compare blank graph names by isomorphism, so this fails them, and it gives users names that are not in their files. Exclude the tests: this hides real data from users. Both rejected.

### VOC-1. Vocabulary terms beside SKOS concepts

`pkgs/rdf` gets a closed enum `TermKind` (`Concept`, `Class`, `Property`) and an immutable `VocabularyTerm` with the fields of `SkosConcept` plus `kind`. `extract_vocabulary_terms(Dataset) -> ReadOnlyArray[VocabularyTerm]` applies the mapping in the spec:

| Field | Source, in order of preference |
| --- | --- |
| kind | `skos:Concept` → `Concept`; `owl:Class`, `rdfs:Class` → `Class`; `rdf:Property`, `owl:ObjectProperty`, `owl:DatatypeProperty`, `owl:AnnotationProperty` → `Property` |
| label | `skos:prefLabel`, `rdfs:label`, local name of the IRI |
| definition | `skos:definition`, `rdfs:comment` |
| alt and hidden labels | `skos:altLabel`, `skos:hiddenLabel` |
| broader | `skos:broader`, IRI objects of `rdfs:subClassOf` and `rdfs:subPropertyOf` |
| narrower, related | `skos:narrower`, `skos:related` |
| deprecated | `owl:deprecated true` |
| constraints | the SHACL constraints that the library reads today |

The local name is the part of the IRI after the last `#`, or else after the last `/`. Blank node subjects give no term. The projection gives one term for each IRI in each graph. Language choice follows the spec: `en`, then no tag, then the first value in dataset order.

`extract_skos_concepts` and `SkosConcept` do not change. Local concept authoring and the `concept_to_quads` round trip continue to use them. `VocabularyTerm::to_quads` gives the quads of the term's own triples in its source dataset, so the server can render the Turtle and JSON-LD snippet of a class with its original predicates, not a SKOS copy.

In the example, `fibo:CurrencyAmount` becomes a `Class` term with its English `rdfs:label`, its `skos:definition` and a `broader` link to its parent class.

Alternatives considered: add OWL fields to `SkosConcept`. This changes the meaning of a published type and of its laws. Rejected.

### SRV-1. Graph specs for bundle sources

`inspect_workspace_dictionary` makes one more graph spec for each `Available` bundle source, of each kind:

| Source | Graph id | Access | Containment root |
| --- | --- | --- | --- |
| in-tree dictionary (today) | `urn:mc:dict:local` | read-write | workspace root |
| mounted dictionary (today) | `urn:mc:dict:mount:<name>` | access of the mount | mount root (new) |
| bundle in the workspace (new) | the bundle source id | read-only | workspace root |
| bundle in a mount (new) | the bundle source id | access of the mount | mount root |

The bundle source id is already unique and stable (see `bundle-discovery` DISC-5), so the graph id does not need a new naming rule. The graph display name is the bundle location, for example `kb/finance`, or `org-kb:bundles/fx` for a bundle in a mount.

A bundle in the workspace is read-only in the dictionary, because `add_dictionary_concept` writes only to `local.ttl`. The bundle source itself stays read-write for other features.

In the example, the specs are `urn:mc:dict:local` and the source id of `kb/finance`.

### SRV-2. Folder walk, exclusions and file ownership

The walk replaces the flat listing. For each spec, it lists the folder with `Names`, uses `Look` to find files and folders, and goes down to a fixed depth of 32. It skips:

- names that start with `.`;
- `node_modules`, `_build` and `target`;
- each folder that is the root path of another bundle, dictionary or OpenSpec source in the workspace source list.

Bundles can overlap (`bundle-discovery` DISC-3), for example a declared folder bundle `docs/` that contains the OKF bundle `docs/kb/`. Because the walk of `docs/` skips `docs/kb/`, each file goes to the innermost source that contains it, and to one graph only.

It keeps files whose `RdfFormat::of_path` gives a format. It sorts the names in each folder, so the order of files and of problems is the same on all machines. It stops at 4,096 RDF files for the source and adds one problem that gives the limit.

The walk checks the real path of each folder and file against the real path of the containment root of the spec (SRV-1): the workspace root for in-tree specs, the mount root for mounted specs. This closes a gap of the current code, which does not confine mounted dictionaries: a project-level mount over a folder in the repository could otherwise use a symbolic link to read files outside the mount, and parse errors could show their content in problems.

In the example, the walk of `kb/finance` finds `glossary.ttl`, `lending.trig` and the two `.rdf` files, and skips `node_modules`. When the workspace root is also a folder bundle, the walk of the root skips `kb/finance/`, `openspec/` and `.mission-control/`.

**Base IRI.** For each file, the server passes `https://mission-control.local/files/workspace/<path>` (in-tree) or `https://mission-control.local/files/mount/<mount-name>/<path>` (mounted) as the base (RDF-6). `<path>` is relative to the workspace root or the mount root and is percent-encoded per segment. The IRIs are the same on each machine and do not show host paths. Two files at the same path in two peer worktrees give the same IRIs, which is correct: they are the same file in the repository.

### SRV-3. A read step with a larger limit

The `ReadFile` step keeps its 1 MiB cap, because the other readers (configuration, OpenSpec documents, workflows) need it. A new inquiry step `ReadFileUpTo(FolderPath, ReadLimit, (FileText) -> Inquiry[T])` takes a limit. `ReadLimit` is a smart constructor that refuses zero, negative values and values over 64 MiB. The dictionary walk uses 16 MiB. `Machine::read_file` takes the limit as a parameter, and the existing step calls it with 1 MiB. Each test interpreter that matches on the inquiry steps gets the new case.

A `TooLarge` answer gives the problem `<source>/<path>: skipped (exceeds 16 MiB)`.

Alternatives considered: raise the cap of `ReadFile` for all callers. This also raises the limit for configuration files that untrusted mounts can supply. Rejected.

### SRV-4. Named graphs inside files

The server parses each file with the target graph set to the graph id of the spec. Triples in the default graph of a TriG, N-Quads or JSON-LD file go into that graph. Named graphs in the file keep their IRIs. The server merges all files of one spec into one dataset and projects terms from it. For each term, `graph_id` is the id of the spec. `source_graph` is the name of the term's graph when it is not the spec graph (the IRI, or `_:<label>` for a blank graph name), and absent otherwise. Blank graph labels are local to one file, so the reader makes them unique for each file before the merge.

Because the server merges the files of a spec before the projection, a class that one file declares and another file labels gets all of its fields.

In the example, a concept in the `<https://example.org/lending>` block of `lending.trig` has `graph_id` set to the bundle source id of `kb/finance` (SRV-1) and `source_graph = https://example.org/lending`.

### CON-1. Wire contract

`pkgs/contracts/app/dictionary.mbt` gets a closed enum `DictionaryTermKind` (`Concept`, `Class`, `Property`) that writes and reads the JSON strings `concept`, `class` and `property`. `WireDictionaryConcept` gets `kind : DictionaryTermKind` and `source_graph : String?`. JSON writes `source_graph` only when it has a value, and reads it as optional. `kind` is required, because the server and the web bundle ship together in one binary.

The server maps `@rdf.TermKind` to `DictionaryTermKind` in the shell, so the contracts package does not depend on `moonrockz/rdf`.

### UI-1. Kind badge and source graph

`apps/web/knowledge/dictionary.mbt` shows a badge with `Concept`, `Class` or `Property` next to each entry in the concept list and in the inspector header. The inspector shows a "Source graph" row when the entry has a source graph. The graph filter already lists the graphs from the reply, so the bundle graphs show with no other change. The `+ Add local concept` form does not change. Follow `apps/web/AGENTS.md` and `.agents/skills/ui-design/SKILL.md`, and use the existing `rui` badge style.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| FIBO has thousands of terms. Each entry carries a Turtle and a JSON-LD snippet, so the reply can be many megabytes. | Add a server test with a large generated bundle and record the reply size. IF the size is a problem, THEN a follow-up change removes the snippets from the list reply and gets them on demand. |
| The server parses all files again at each `list_workspace_dictionary` call. | Measure the time with the large bundle test. A cache is a separate change, because the machine has no file change times today. |
| A folder bundle at the workspace root makes the walk look at the full repository. | The walk skips hidden folders, build folders and the roots of other sources, keeps only RDF extensions, and stops at 4,096 files. |
| `Milky2018/xml` is a third-party package. A defect or a slow release can block us. | The private event interface (RDF-4) limits the change to one file. Pin the version in `moon.mod`. |
| `parseType="Literal"` text is not in canonical form. | Exclude the tests that need canonical form, with the reason. Dictionary terms seldom use XML literals. |
| The JSON-LD 1.1 algorithms are the largest task. | The `toRdf` manifest is the gate. Do this task after the Turtle family, so that the server work does not wait for it. |
| Prose Term Audit compares each intent line with each term. Thousands of terms make it slower. | Measure with the large bundle test. The audit flags only alternative labels and deprecated terms, so most OWL terms add little work. |

## Migration Plan

No data migration is necessary. Existing `.ttl` and `.jsonld` dictionaries load as before, and their entries get the kind `concept`.

The wire change needs a server and a web bundle from the same build. Mission Control ships both in one binary, so `mise run web:bundle` and the commit of `pkgs/server/ui/bundle.mbt` are sufficient. The release scripts set the new shared version of the published modules.

To roll back, revert the change. No files on disk change format.

## Open Questions

- A kind filter (`Concept`, `Class`, `Property`) in the concept list can help with large ontologies. Add it later if users ask for it.
