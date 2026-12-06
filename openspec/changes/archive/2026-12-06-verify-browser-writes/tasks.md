# Tasks

## 1. Verified writes in the browser store (BRW-1, TST-1)

<!-- Beads: create an issue for this group when the database is available. -->

- [x] 1.1 Give the files of the stand-in handle in `pkgs/okf/fs/browser/standin_wbtest.mbt` a `size`, and add a kind of stream that closes with no error and leaves the file empty. Add tests to `pkgs/okf/fs/browser/browser_wbtest.mbt` for each scenario of the new requirement: a lost write raises `Failed` for the file with `Auto` and with `Writable`, for a text and for bytes, and for a picked directory; an empty write succeeds; a text with characters outside ASCII is kept. Verify that the tests of a lost write fail with `moon test pkgs/okf/fs/browser --target js` before task 1.2.
- [x] 1.2 Compare the size of the file with the size of the content after each `createWritable()` write in `pkgs/okf/fs/browser/browser.mbt`. Verify that `moon test pkgs/okf/fs/browser --target js` passes, and that `moon info` gives no change to `pkgs/okf/fs/browser/pkg.generated.mbti`.
- [x] 1.3 Describe the check in the browser store part of `pkgs/okf/README.md`. Verify that `mise run validate` passes.
- [x] 1.4 (BRW-2) Add tests to `pkgs/okf/fs/browser/browser_wbtest.mbt`: three `createWritable()` writes to one file at the same time all succeed and the last one stays, a delete after a write that runs at the same time leaves no file, and writes to two files run at the same time. Verify that the first test fails before the change. Give the store a queue of its writes and deletes by path in `pkgs/okf/fs/browser/browser.mbt`. Verify that `moon test pkgs/okf/fs/browser --target js` passes, and that `moon info` gives no change to `pkgs/okf/fs/browser/pkg.generated.mbti`.

## 2. Browser checks in each engine (TST-2, TST-3)

<!-- Beads: create an issue for this group when the database is available. -->

- [x] 2.1 Add the two probes, `MethodProbe` and `Expectation` to `tests/okf-browser/main.mbt`, and give a skip only after the store raised `Failed` for a write. Add the skips of each engine and system, a soft expectation for each check and the count of two workers to `tests/okf-browser/opfs.spec.cjs`. Verify that `mise run test:browser` passes on Windows: Chromium and Firefox give `ok` for each check, and WebKit gives the five skips of its write methods. Verify with the size check turned off that the WebKit test fails with `the store did not report a write that the browser cannot do`.

## Workflow follow-up

- Run the browser checks on Linux in CI before a merge, because the size check is new for WebKit on Linux.
- Follow AGENTS.md for review, archive, tracker closure and release approval.
