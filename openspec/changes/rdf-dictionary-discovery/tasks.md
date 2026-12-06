# Tasks

## 1. RDF format type and the Turtle family (RDF-1, RDF-2)

<!-- Beads: create an issue for this group when the database is available. -->

- [x] 1.1 Add `RdfFormat`, `RdfFormat::of_extension`, `RdfFormat::of_path`, `RdfParseError` and `parse_rdf` (with the optional `base`) to `pkgs/rdf`. Verify with tests for each extension in the spec, for upper-case extensions and for unknown extensions on the four targets.
- [x] 1.2 Add `GraphName::BlankGraph(BlankNodeId)` and update each match on `GraphName` in the repository (RDF-6). Verify that `moon check --deny-warn` passes at the root and that the existing `pkgs/rdf`, `tests/rdf-laws` and `pkgs/server` tests pass.
- [x] 1.3 Replace the Turtle reader with the shared Turtle-family lexer and parser with the four modes (Turtle, TriG, N-Triples, N-Quads), including `[ ]`, `( )`, `@base`/`BASE`, RFC 3986 relative IRI resolution against the document base or the caller base, the error for a relative reference with no base, blank node graph names in TriG and N-Quads, single-quoted strings, and decimal and double literals. Keep `parse_turtle` as a wrapper. Verify that the existing `pkgs/rdf` tests pass and that new tests cover each `rdf/core` scenario for Turtle, TriG, N-Triples and N-Quads, including the base IRI and blank graph scenarios and the line number of errors.
- [x] 1.4 Write `scripts/rdf-tests-sync.mbtx` and the `rdf:tests:sync` mise task, vendor the `rdf/rdf11` folders of `w3c/rdf-tests` and the `toRdf` tests and contexts of `w3c/json-ld-api` at pinned commits into `tests/rdf-conformance/w3c/` with `LOCK.toml` and the license files, record the license terms of `w3c/rdf-tests` from its `LICENSE.md`, and add a `mise run validate` check that the files match the lock. Verify that the sync task gives no diff when run again with the same pins, and that a changed vendored file fails `mise run validate`.
- [x] 1.5 Create `tests/rdf-conformance/` with the files embedded through `moonbit-community/embed`, the manifest reader for the Turtle manifests, the dataset isomorphism helper with blank graph names and its laws in `tests/rdf-laws/`, the exclusion table (manifest, test, feature, reason) that fails when an excluded test passes, the per-manifest counts, and the Turtle writer round trip. Run the N-Triples, N-Quads, Turtle and TriG manifests. Add the package to the `tests` module. Verify with `mise exec -- moon test tests/rdf-conformance` on the four targets (or native only, with the reason in the table header, as RDF-5 permits), with each test of the four manifests passed or excluded with a reason.
- [ ] 1.6 Add laws to `tests/rdf-laws/`: Turtle round trip for each Turtle-family mode, N-Triples subset equality between modes, and stable projection under quad order. Add the Gherkin scenarios of `rdf/core` for format selection and the Turtle family to a new `tests/rdf-acceptance/`. Verify with `mise run test`.
- [x] 1.7 Update `pkgs/rdf/README.md` for the new formats and its specification and conformance table, then run `moon info` for `pkgs/rdf`. Verify that `pkg.generated.mbti` shows the new API and `mise run lint` passes.

## 2. RDF/XML reader (RDF-4)

<!-- Beads: create an issue for this group when the database is available. -->

- [x] 2.1 Add `Milky2018/xml` 0.6.1 to `pkgs/rdf/moon.mod` and the package imports, add the private XML event interface and its adapter file, and verify that `moon check --deny-warn` passes for `pkgs/rdf` on the four targets.
- [x] 2.2 Implement the RDF/XML state machine (node and property elements, property attributes, `rdf:ID`, `rdf:nodeID`, `rdf:resource`, `rdf:datatype`, `rdf:li`, `xml:base`, `xml:lang`, and `parseType` `Resource`, `Collection` and `Literal`) with `RdfXmlParseError` and line numbers. Verify with tests for the `rdf/core` RDF/XML scenarios.
- [x] 2.3 Run the W3C RDF 1.1 RDF/XML manifest in `tests/rdf-conformance/`, with exclusions only for tests that need Exclusive XML Canonicalization, and add the RDF/XML scenarios to `tests/rdf-acceptance/`. Verify with `mise run test`, with each RDF/XML test passed or excluded with a reason.

## 3. JSON-LD 1.1 reader (RDF-3)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 3.1 Implement JSON-LD 1.1 context processing, expansion, node map generation and RDF deserialization, with the optional `ContextDocuments` map for remote contexts, `JsonLdParseError::RemoteContext(url~)` when the map does not have a URL, and line numbers for JSON that is not valid. Keep `parse_jsonld` as a wrapper and `serialize_jsonld` unchanged. Verify that the existing JSON-LD round trip tests pass and that new tests cover the `rdf/core` JSON-LD scenarios.
- [ ] 3.2 Run the W3C JSON-LD 1.1 `toRdf` manifest in `tests/rdf-conformance/` with the vendored context documents, with exclusions only for tests outside JSON-LD 1.1 `toRdf` processing, add the JSON-LD writer round trip, and add the JSON-LD scenarios to `tests/rdf-acceptance/`. Verify with `mise run test`, with each `toRdf` test passed or excluded with a reason.
- [ ] 3.3 Add the `test:rdf-conformance` mise task with the `--earl <file>` option, which runs the suite on native and writes an EARL 1.0 Turtle report. Verify that the report parses with the Turtle reader and has one `earl:Assertion` for each test of each manifest.

## 4. Vocabulary term projection (VOC-1)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 4.1 Add `TermKind`, `VocabularyTerm`, `VocabularyTerm::to_quads` and `extract_vocabulary_terms` to `pkgs/rdf` with the kind order, field mapping, local-name fallback and language preference of the spec. Keep `extract_skos_concepts` unchanged. Verify with tests for each projection scenario of `rdf/core`, plus a law that a SKOS-only dataset gives the same labels, definitions and links from both projections.
- [ ] 4.2 Add a small FIBO-like RDF/XML fixture (two classes, one property, one restriction) to `tests/rdf-acceptance/` and verify that the projection gives the expected kinds and fields. Update `pkgs/rdf/README.md` and run `moon info`.

## 5. Server discovery and wire contract (SRV-1 to SRV-4, CON-1)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 5.1 Add `DictionaryTermKind` and the `kind` and optional `source_graph` fields to `WireDictionaryConcept` in `pkgs/contracts/app/dictionary.mbt`. Verify with JSON round trip tests, including an entry without `source_graph`.
- [ ] 5.2 Add `ReadLimit` and the `ReadFileUpTo` inquiry step, pass the limit to `Machine::read_file`, and update each test interpreter. Verify with a `pkgs/server/machine_wbtest.mbt` test that reads a file over 1 MiB with a 16 MiB limit and refuses it with a 1 MiB limit.
- [ ] 5.3 Add graph specs for bundle sources (SRV-1), the folder walk with exclusions, innermost-source file ownership, real path containment against the workspace root or the mount root, stable base IRIs and the 4,096 file limit (SRV-2), the 16 MiB reads (SRV-3), and the per-spec merge, projection with `extract_vocabulary_terms` and `source_graph` mapping with blank graph names (SRV-4) in `pkgs/server/core/dictionary.mbt`. Verify with `pkgs/server/core/dictionary_test.mbt` tests for each `app/data-dictionary` scenario, including the symbolic link out of a mount and the relative IRI scenario.
- [ ] 5.4 Extend `pkgs/server/operations_wbtest.mbt` with a workspace that has an OKF bundle at depth (Turtle, TriG and RDF/XML files and a `node_modules` folder), a declared folder bundle that contains an OKF bundle, and a knowledge base mount with a bundle, and add the `app/data-dictionary` scenarios to `tests/workspace-acceptance/`. Verify with `mise run test`.
- [ ] 5.5 Add a server test with a generated bundle of 3,000 terms that records the reply size and the load time in its output, and update `pkgs/server/README.md`. Verify that the test passes and that the numbers are in the pull request description.

## 6. Web UI (UI-1)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 6.1 Decode `kind` and `source_graph` in `apps/web`, show the kind badge in the concept list and the inspector, and show the source graph row in the inspector. Verify with `apps/web/knowledge` tests and `mise exec -- moon test apps/web --target js`.
- [ ] 6.2 Run `mise run web:bundle`, commit `pkgs/server/ui/bundle.mbt`, and add a check to `tests/launch-browser/launch.spec.cjs` that a workspace with an OWL class in a knowledge bundle shows the `Class` badge. Verify with `mise run test:browser`.

## 7. Integration checks

- [ ] 7.1 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test` and `mise run test:browser`, and verify that all pass.
- [ ] 7.2 Copy the FIBO production release into a local test workspace bundle, open Knowledge → Data Dictionary, and verify that the FIBO classes show with no parse problems except the ones that the exclusion table explains. Record the result in the pull request description.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
- Start group 5 only after `bundle-discovery` group 3 is complete, because group 5 reads bundle sources. Groups 1 to 4 do not depend on `bundle-discovery`.
- Push a tick in `tasks.md` only after the checks of the code pass.
- At archive, update the Purpose of `openspec/specs/rdf/core/spec.md` to name the six readers and the vocabulary term projection.
