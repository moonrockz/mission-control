# Tasks

## 1. Install a local bundle in a clean consumer

[Campaign #184](https://github.com/moonrockz/mission-control/issues/184), wave 2. Beads `moonbase-ad5`.

- [x] 1.1 Implement BND-1 manifest, export and selection values and the BND-2 graph lock. Prove stable ordering and digest sensitivity in `tests/tools-bundle-laws/`.
- [x] 1.2 Acquire local directories and resolve exact transitive pins. Test diamonds, cycle and conflict paths, rejected sources, interrupted writes, a failed update and offline recovery in `tests/tools-bundle-acceptance/`.
- [x] 1.3 Expose inspect, install, update and check in the tools CLI. Run the commands from `apps/tools/README.md` in fresh MoonBit and Scala 3 projects. Compare legacy factory lock bytes with no selection. Verify LF and CRLF exports in a real offline clone with Git line ending conversion enabled.
- [x] 1.4 Initialize the local dictionary and supply the governance bundle and intrinsic classes from VOC-1. Check the domain terms guide in both projects. Verify CLI and server origins, collisions, mappings, read-only terms and local edits in `tests/cli-acceptance/` and `tests/products-acceptance/`. Prove that a local mapping to a relative IRI survives a documentation update.

## Workflow follow-up

- Record consumer results in #184. Archive the change after Strict verification. Close the tracker when the wave lands.
