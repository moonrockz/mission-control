# Tasks

## 1. Type index

Tracker: moonbase-775.1

- [x] 1.1 Add a pure type index to `pkgs/knowledge` that resolves a type text to its exact class and its most specific built-in ancestor, and verify it with unit tests on all four targets for labels, IRIs, case, a subtype of a subtype and an unknown type.
- [x] 1.2 Report duplicate labels, circles and unrelated ancestors with their classes and files, and verify each one with a test that also reads a good class from the same data. Verify that a lower rank cannot change a built-in class, a class of a higher rank or its label (finding 1).
- [x] 1.3 Add laws in `tests/okf-laws/`: the order of the RDF files does not change a result, each walk ends, and a built-in name always gives its built-in type. Verify that they pass on native and wasm.
- [x] 1.4 Apply the limits of TYP-7, and verify on all four targets a chain of 10,000 classes, 10,000 classes with ten parents each, one group of 2,000 classes with many circles, and a rank over the limit. Each test ends in 5 seconds and also resolves a good class (finding 3).

## 2. Products and validation

Tracker: moonbase-775.2

- [x] 2.1 Give `doc_type`, the resolution helpers and `ProductProfile` an optional index, and verify that each existing product test passes with no change and that the scenarios of `okf/product` pass.
- [x] 2.2 Build the index in the server from the class statements of each dictionary file, add the fingerprint to the cache keys, and verify that a new declaration changes the next `list_products` reply and the next rule results with no restart. Verify that a circle in two files of one mount names both files one time, and that a link to a file outside the mount declares nothing (finding 2).
- [x] 2.3 Use the same declarations in `mission-control kb validate`, and verify in `tests/cli-acceptance/` that the command and the server give the same findings for one workspace with the product profile off, on, and on with a changed severity (finding 8).
- [x] 2.4 Update `docs/guides/products.md` with the Enterprise Suite example, and verify the example with the CLI.

## 3. Exact type in the catalog

Tracker: moonbase-775.3

- [x] 3.1 Add the optional declared type to each reply and record of the table in PRD-1, and verify each one with a declared type. Verify that old JSON decodes and that a reply without declared types has the same bytes as before (finding 9).
- [x] 3.2 Show the exact type in Products, in the inspector and in `mission-control product list`, and verify it with a browser test and a CLI test.
- [x] 3.3 Keep the `type` value in each edit, archive, restore and bin operation, and verify it with a test that compares the bytes of the file.

## 4. Kinds of effort

Tracker: moonbase-775.4

- [x] 4.1 Add `mc:Effort` and its five kinds to the intrinsic vocabulary, and verify the dictionary reply in a test.
- [ ] 4.2 Record and read declared kinds and keep unknown kinds with the encoding of LED-1. Verify it with fixed JSON for each row of the table in private events, references, the shared journal and replies, with records that v0.18.0 wrote, including `FeaturePush`, and with damaged and too large values (finding 7).
- [ ] 4.3 Accept a declared kind in the server and the CLI, refuse an unknown one with the list of kinds, divide an effort reference at the last colon, and verify the scenarios of `app/workflow-ledger` with the real command (finding 6).
- [ ] 4.4 Use the registered kind in each new link and observation, and refuse a different kind. Verify the progress after a changed label, a changed ancestor, a removed declaration, a repeated command and a replay (finding 4).
- [ ] 4.5 Check each text of a kind for a private path before publication. Verify it for efforts, links and observations with a `file:` IRI, a Windows path, a UNC path and a public IRI, in the preview and in the exported bytes (finding 5).
- [ ] 4.6 Document declared kinds and the limit for v0.18.0 in the ledger guide, and verify the commands in the guide.

## 5. Integration

Tracker: moonbase-775.5

- [ ] 5.1 Add one acceptance workspace with a declared suite, a declared component and a declared kind of effort, and verify that the catalog, the Problems panel, `kb validate`, `product list` and the ledger report agree.
- [ ] 5.2 Compare the generated interfaces of the published modules with `main`, write the steps for callers in the release notes, and verify that the version of the next release follows the release rules (finding 10).
- [ ] 5.3 Update the section `Today` of decision 0026, and verify that `mission-control kb validate kb/mission-control` has no errors and no warnings.

## Workflow follow-up

- Follow AGENTS.md for review, archive and release approval.
