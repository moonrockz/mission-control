# Tasks

## 1. Type index

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 1.1 Add a pure type index to `pkgs/knowledge` that resolves a type text to its exact class and its most specific built-in ancestor, and verify it with unit tests on all four targets for labels, IRIs, case, a subtype of a subtype and an unknown type.
- [ ] 1.2 Report duplicate labels, circles and unrelated ancestors with their classes, and verify each one with a test that also reads a good class from the same data.
- [ ] 1.3 Add laws in `tests/okf-laws/`: the order of the RDF files does not change a result, each walk ends, and a built-in name always gives its built-in type. Verify that they pass on native and wasm.
- [ ] 1.4 Add a test with 10,000 classes and a time limit, and verify that it passes in `mise run test`.

## 2. Products and validation

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 2.1 Give `doc_type`, the resolution helpers and `ProductProfile` an optional index, and verify that each existing product test passes with no change and that the scenarios of `okf/product` pass.
- [ ] 2.2 Build the index in the server from the dictionary datasets, add the fingerprint to the cache keys, and verify that a new declaration changes the next `list_products` reply with no restart.
- [ ] 2.3 Use the same declarations in `mission-control kb validate`, and verify in `tests/cli-acceptance/` that the command and the server give the same findings for one workspace.
- [ ] 2.4 Update `docs/guides/products.md` with the Enterprise Suite example, and verify the example with the CLI.

## 3. Exact type in the catalog

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 3.1 Add the optional declared type to the contracts, and verify that old JSON decodes and that a reply without declared types has the same bytes as before.
- [ ] 3.2 Show the exact type in Products, in the inspector and in `mission-control product list`, and verify it with a browser test and a CLI test.
- [ ] 3.3 Keep the `type` value in each edit, archive, restore and bin operation, and verify it with a test that compares the bytes of the file.

## 4. Kinds of effort

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 4.1 Add `mc:Effort` and its five kinds to the intrinsic vocabulary, and verify the dictionary reply in a test.
- [ ] 4.2 Record and read declared kinds, keep unknown kinds, and verify it with records that v0.18.0 wrote, including `FeaturePush`.
- [ ] 4.3 Accept a declared kind in the server and the CLI, refuse an unknown one with the list of kinds, and verify both scenarios of `app/workflow-ledger` with the real command.
- [ ] 4.4 Document declared kinds and the limit for v0.18.0 in the ledger guide, and verify the commands in the guide.

## 5. Integration

<!-- Add the beads issue ID here once tracker items are created. -->

- [ ] 5.1 Add one acceptance workspace with a declared suite, a declared component and a declared kind of effort, and verify that the catalog, the Problems panel, `kb validate`, `product list` and the ledger report agree.
- [ ] 5.2 Update the section `Today` of decision 0026, and verify that `mission-control kb validate kb/mission-control` has no errors and no warnings.

## Workflow follow-up

- Create beads (`bd`) tracker items for the approved groups and add each issue ID to its group above.
- Follow AGENTS.md for review, archive and release approval.
