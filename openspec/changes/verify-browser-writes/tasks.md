# Tasks

## 1. Verified writes in the browser store (BRW-1, BRW-2, BRW-3, TST-1)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 1.1 Give the files of the stand-in handle in `pkgs/okf/fs/browser/standin_wbtest.mbt` a `size`, and add a kind of stream that closes with no error and leaves the file empty. Add tests to `pkgs/okf/fs/browser/browser_wbtest.mbt` for each new scenario of the spec delta: automatic selection moves to the worker and a read gives the content, each later write uses the worker, the `createWritable()` method raises `Failed` for the file, a picked directory raises `Failed` for the file, and an empty write succeeds and keeps the writer. Verify that the new tests fail with `moon test pkgs/okf/fs/browser --target js` before task 1.2.
- [ ] 1.2 Compare the size of the file with the size of the content after each `createWritable()` write in `pkgs/okf/fs/browser/browser.mbt`, read a lost write as `WritableOutcome`, and apply the rules of BRW-3. Verify that `moon test pkgs/okf/fs/browser --target js` passes, and that `moon info` gives no change to `pkgs/okf/fs/browser/pkg.generated.mbti`.
- [ ] 1.3 Describe the check and the move to the worker in the browser store part of `pkgs/okf/README.md`. Verify that `mise run validate` passes.

## 2. Browser checks in each engine (TST-2)

<!-- Beads: create an issue for this group when the database is available. -->

- [ ] 2.1 Add the probe of `createWritable()` to `tests/okf-browser/main.mbt` and report the skip of the lost content only after the store raised `Failed` for a write. Add the table of the skips of each engine to `tests/okf-browser/opfs.spec.cjs`, with none for Chromium and Firefox. Verify that `mise run test:browser` passes on Windows, where WebKit gives the skip of the lost content and the check of automatic selection passes in the three engines.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
