# Proposal

## Why

Teams want to put data dictionaries into knowledge bundles. Some dictionaries come from other publishers, for example FIBO or a vendor SKOS export. Teams write other dictionaries next to their knowledge documents. Mission Control must find all of these dictionaries without configuration.

Today Mission Control finds dictionaries only in `.mission-control/dictionary/` and in mounted sources with `role = "dictionary"`. It reads only `.ttl` and `.jsonld` files at the top level of these folders. It does not look for RDF files in knowledge bundles. Its Turtle and JSON-LD readers accept only a subset of each format, and it shows only `skos:Concept` resources. Thus a published OWL ontology, such as FIBO in RDF/XML, gives no dictionary entries.

Example: a team copies `fibo/` (300 `.rdf` files) into the knowledge bundle `kb/finance/`. After this change, Knowledge → Data Dictionary shows a read-only graph for `kb/finance` with the FIBO classes and properties, and Prose Term Audit uses these terms.

## What Changes

- `moonrockz/rdf` reads six RDF formats: Turtle, TriG, N-Triples, N-Quads, JSON-LD and RDF/XML. The file extension selects the format. Each reader follows the W3C Recommendation of its format (RDF 1.1 and JSON-LD 1.1), not only the subset that Mission Control writes.
- Each reader passes the W3C conformance suite of its format: the RDF 1.1 suites of `w3c/rdf-tests` and the JSON-LD 1.1 `toRdf` suite of `w3c/json-ld-api`, vendored at pinned commits. The writers pass a round trip on the suite datasets. A task writes an EARL implementation report. RDF 1.2 waits until its syntaxes are W3C Recommendations.
- `moonrockz/rdf` projects vocabulary terms of three kinds: SKOS concepts, classes (`owl:Class`, `rdfs:Class`) and properties (`rdf:Property` and the OWL property types). RDFS and OWL labels, comments and parent links fill the same fields as SKOS labels, definitions and `broader` links.
- The server finds RDF files at all folder depths in each bundle source that `bundle-discovery` reports, of each kind (OKF and folder), in the workspace tree and in knowledge base mounts. Each bundle becomes one read-only Data Dictionary graph. A named graph in a TriG, N-Quads or JSON-LD file stays visible on each term of that graph.
- The readers resolve relative IRIs against a base IRI. The server gives each file a stable base IRI that does not contain a host path.
- **BREAKING**: `GraphName` in `moonrockz/rdf` gets a case for graphs with a blank node name, because TriG, N-Quads and JSON-LD allow them.
- The walk refuses files whose real path is outside the root of their source: the workspace root for in-tree sources, the mount root for mounted sources.
- The server reads larger dictionary files and more files for each bundle than the current limits permit. The server reports each file that it skips or cannot read in the dictionary problems list.
- The wire contract gives each dictionary entry its kind and its source named graph. The web UI shows the kind of each entry.
- Out of scope: inference and reasoning; SHACL beyond the constraints that the library reads today; changes to bundle dictionaries from the UI (new concepts still go to `.mission-control/dictionary/local.ttl`); download of remote vocabularies, remote JSON-LD contexts or `owl:imports` targets; RDF validation in `mission-control kb validate`; RDF writers for the new formats.

## Capabilities

### New Capabilities

_(none)_

### Modified Capabilities

- `rdf/core`: Add the TriG, N-Triples, N-Quads and RDF/XML readers, full Turtle and JSON-LD reading, format selection by file extension, and the projection of SKOS, RDFS and OWL vocabulary terms.
- `app/data-dictionary`: Load RDF files in all six formats from bundle sources as read-only graphs, with file ownership, containment, stable base IRIs and the new size limits; return the kind and source named graph of each entry; and show the kind in the web UI.

## Tracking

The local Beads database is not available on this machine, so this proposal links no Beads issue. Create Beads issues from `tasks.md` when the database is available.

## Impact

- Published modules:
  - `moonrockz/rdf`: new public API (`RdfFormat`, the new readers, `parse_rdf` with a base IRI, `VocabularyTerm`, `TermKind`, `extract_vocabulary_terms`), the new `GraphName::BlankGraph` case (**BREAKING**), and a new dependency on `Milky2018/xml` for RDF/XML.
  - `moonrockz/mission-control-contracts`: `WireDictionaryConcept` gets `kind` and `source_graph` fields.
  - `moonrockz/mission-control-server`: dictionary loading from knowledge bundle sources and a size limit for each file read.
- Code: `pkgs/rdf/`, `pkgs/contracts/app/dictionary.mbt`, `pkgs/server/core/dictionary.mbt`, `pkgs/server/core/inquiry.mbt`, `pkgs/server/machine.mbt`, `apps/web/knowledge/`, and the regenerated `pkgs/server/ui/bundle.mbt`.
- Tests: a W3C syntax conformance suite for each reader under `tests/`, new laws in `tests/rdf-laws/`, server tests in `pkgs/server/`, and browser checks in `tests/launch-browser/`.
- Dependencies: `Milky2018/xml` (Apache-2.0, four targets) in `moonrockz/rdf`.
- Order: this change depends on `bundle-discovery`, which lands first on the same branch.
