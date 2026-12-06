# Proposal

## Why

The browser store of `moonrockz/okf` decides that it can write with `createWritable()` when the browser has the method. The method can be there and not work. In the WebKit build that Playwright installs on Windows, `createWritable()` gives a stream, the stream closes with no error, and the file is empty. The store then reports a successful write, and the content is lost. The store contract says that a read after a write gives the written content.

Example: a page in that WebKit build makes a store on the origin private file system with the default write method and writes `# A` to `kb/a.md`. Today the write succeeds and a later read gives an empty text. After this change, the write raises a store error for `kb/a.md` that says that the file kept 0 of 3 bytes.

That WebKit build cannot write to the origin private file system in another way: `createSyncAccessHandle()` raises `NotSupportedError` there. So the correct result of a write is an error, not a second try with the worker.

The browser checks found this on a Windows machine. The CI jobs run them only on Linux, where the same engine keeps the content. The first failed expectation of the test also hid the results of the other checks.

## What Changes

- After each write with `createWritable()`, the browser store compares the size of the file with the size of the content. When they are different, the write raises a store error that names the file.
- The browser checks find what each write method of the browser does, with a write of their own. The check of a method that the browser cannot do is a skip with its reason, and only after the store reported a write as a store error.
- The test of the browser checks says which engine on which system can give each skip. Chromium and Firefox can give none. It reports each failed check, not only the first one.
- Out of scope: a comparison of the bytes of the file with the content; a move of a store with automatic selection to the worker after a lost write, because no known browser loses a `createWritable()` write and has a worker that works; a check of worker writes; a change to the IndexedDB store; a CI job that runs the browser checks on Windows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `okf/providers`: a new requirement makes the browser store verify each `createWritable()` write. The conformance requirement gets a scenario for an engine that cannot do a write method.

## Tracking

The local Beads database is not available on this machine, so this proposal links no Beads issue. Create Beads issues from `tasks.md` when the database is available.

## Impact

- Published modules:
  - `moonrockz/okf`: the package `moonrockz/okf/fs/browser` verifies each `createWritable()` write. The public interface does not change. A write that lost its content with no error before now raises `Failed`.
- Code: `pkgs/okf/fs/browser/browser.mbt` and its stand-in handle in `pkgs/okf/fs/browser/standin_wbtest.mbt`.
- Tests: `pkgs/okf/fs/browser/browser_wbtest.mbt`, the page `tests/okf-browser/main.mbt` and `tests/okf-browser/opfs.spec.cjs`.
- Documents: `pkgs/okf/README.md`.
- Cost: one more call of `getFile()` for each `createWritable()` write. The call reads no content.
