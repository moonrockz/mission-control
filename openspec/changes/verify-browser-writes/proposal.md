# Proposal

## Why

The browser store of `moonrockz/okf` decides that it can write with `createWritable()` when the browser has the method. The method can be there and not work. In the WebKit build that Playwright installs on Windows, `createWritable()` gives a stream, the stream closes with no error, and the file is empty. The store then reports a successful write, and the content is lost. The store contract says that a read after a write gives the written content.

Example: a page in that WebKit build makes a store on the origin private file system with the default write method and writes `# A` to `kb/a.md`. Today the write succeeds and a later read gives an empty text. After this change, the store finds that the file did not keep the content, writes the file again through the worker, and the read gives `# A`.

The browser checks found this on a Windows machine. The CI jobs run them only on Linux, where the same engine keeps the content.

## What Changes

- After each write with `createWritable()`, the browser store compares the size of the file with the size of the content.
- With automatic selection, a store on the origin private file system that finds a lost write writes the file again through the worker. It uses the worker for each later write.
- A store that cannot write through the worker reports a store error that names the file. This is a store with the `createWritable()` write method, or a store with automatic selection over a directory that the user selected.
- The browser checks name each skip of the `createWritable()` check with its reason. Only WebKit can skip it. Chromium and Firefox must pass it.
- Out of scope: a comparison of the bytes of the file with the content; a change to the worker write method or to the IndexedDB store; a public function that reports what `createWritable()` does; a CI job that runs the browser checks on Windows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `okf/providers`: automatic selection uses `createWritable()` only while the file keeps the content. A new requirement makes the store verify each `createWritable()` write. The conformance requirement gets a scenario for an engine whose `createWritable()` loses the content.

## Tracking

The local Beads database is not available on this machine, so this proposal links no Beads issue. Create Beads issues from `tasks.md` when the database is available.

## Impact

- Published modules:
  - `moonrockz/okf`: the package `moonrockz/okf/fs/browser` verifies each `createWritable()` write and can move a store with automatic selection to the worker. The public interface does not change.
- Code: `pkgs/okf/fs/browser/browser.mbt` and its stand-in handle in `pkgs/okf/fs/browser/standin_wbtest.mbt`.
- Tests: `pkgs/okf/fs/browser/browser_wbtest.mbt`, the page `tests/okf-browser/main.mbt` and `tests/okf-browser/opfs.spec.cjs`.
- Documents: `pkgs/okf/README.md`.
- Cost: one more call of `getFile()` for each `createWritable()` write. The call reads no content.
