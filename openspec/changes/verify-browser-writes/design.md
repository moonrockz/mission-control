# Design

## Context

See [proposal.md](proposal.md) for the motivation.

`moonrockz/okf/fs/browser` (`BrowserStore`) calls the File System Access API through JavaScript FFI. Each call gives a settled `{ok, code, message, value}` object, and `settle` maps error names to `StoreError` values. A store chooses its writer at its first write and keeps it: `UseWritable` or `UseWorker`. With `Auto`, the store chooses `UseWritable` when `FileSystemFileHandle.prototype.createWritable` is a function.

Observed on Windows 11 (ARM64) with the WebKit build of Playwright: `createWritable()` exists, `write` and `close` resolve, and `getFile()` then gives a file of size 0. The result is the same for a text, for bytes and for a blob. Chromium and Firefox on the same machine keep the content. The worker method with `createSyncAccessHandle()` keeps the content in the same WebKit build.

Constraints:

- The check must not read the content of the file again. A bundle can have large files.
- The public interface of the package must not change.
- A worker can open only the origin private file system. A store over a directory that the user selected has no worker.

## Goals / Non-Goals

**Goals:**

- A write that the file did not keep is never a successful write.
- A store with automatic selection keeps working in a browser whose `createWritable()` loses the content, when the worker can open its directory.
- The browser checks pass on each system of a developer, and each skip has a name and an engine that can give it.

**Non-Goals:**

- A list of browser versions in the library. The store looks at what a write did, not at the name of the browser.
- A repair of a file that a lost write emptied when no worker is available.

## Decisions

The worked example is a page in the WebKit build above. It makes a store with `BrowserStore::origin_private(path=@okf.StoreDir("kb"))` and writes `# A` to `a.md`, then `# B` to `b.md`.

### BRW-1. The store compares the size of the file with the size of the content

After `close()` resolves, the JavaScript side calls `getFile()` on the same file handle and compares `size` with the number of bytes that it wrote. For a text, it encodes the text to UTF-8 once and writes the bytes, so the expected size is known and the text is not encoded twice.

In the example, the write of `# A` gives size 0 and 3 expected bytes, so the write is "not kept".

A write of an empty content has 0 expected bytes. It passes in each browser, which is correct: the file is empty as the caller wants. The store learns nothing from it and keeps its writer.

Alternatives:

- Read the content again and compare the bytes. It finds more faults, but it doubles the cost of each write, and no known browser keeps the size and changes the bytes.
- Write a test file once for each store and trust `createWritable()` after that. It adds a file that the caller did not ask for, and it needs a name that cannot collide with a file of the caller.
- Verify only the first write of a store. An empty first write tells nothing, so the store would need a third state for "not yet verified". The check of each write needs no extra state and costs one call that reads no content.

### BRW-2. A lost write is a value of its own across the FFI

The settled object of a lost write is `{ok: false, notKept: true, message}`. The MoonBit side reads it as a case of a private enum, `WritableOutcome { Kept; NotKept(String) }`, before `settle` makes a `StoreError`. The store then decides what to do with a lost write by a `match`, and the decision does not compare error texts.

Alternative: a new error name such as `OkfContentNotKept` in `code`, which `store_error` maps. The decision "write again through the worker" is not an error, so it does not belong in the error mapping.

### BRW-3. What the store does after a lost write

The writer of a store has the states of [Writer of a store](#writer-of-a-store).

- `Auto` and the worker can open the directory of the store: the store writes the same file through the worker, and it keeps `UseWorker` for each later write. In the example, `a.md` gets `# A` through the worker, and `b.md` goes directly to the worker.
- `Auto` and no worker (a directory that the user selected): the store raises `Failed` for the file. The message says what `createWritable()` kept. It does not raise `InvalidPath` from the worker lookup, because the caller did not select the worker.
- `Writable`: the store raises `Failed` for the file. The caller selected this method, so the store does not use another one.

A lost write truncates the file. With the worker, the second write repairs it. Without the worker, the file stays empty and the caller gets the error.

Two writes at the same time can both find a lost write. Each of them writes its file through the worker, and both set the same writer.

#### Writer of a store

```mermaid
stateDiagram-v2
    [*] --> NotChosen
    NotChosen --> UseWritable: Writable, or Auto and the method exists
    NotChosen --> UseWorker: SyncAccessWorker, or Auto and no method
    UseWritable --> UseWritable: the file kept the write
    UseWritable --> UseWorker: Auto, a lost write, the worker can open the directory
    UseWritable --> UseWritable: a lost write and no worker (store error)
    UseWorker --> UseWorker: each later write
```

### TST-1. The stand-in handle can lose the content

The stand-in `FileSystemDirectoryHandle` of the package tests gets a `size` on its files and a second kind of stream: one that closes with no error and leaves the file empty. The tests then run each scenario of the spec delta on Node.js, on each machine, with no browser.

### TST-2. The page names each skip, and the test says which engine can give it

The page of `tests/okf-browser` does its own write with `createWritable()`, without the store, and reads the size of the file. The result is one of three cases: no method, the content is lost, the content is kept.

| Probe | Check of the `createWritable()` method | Check of automatic selection |
| --- | --- | --- |
| No method | `skipped: this browser has no createWritable()` | must pass |
| Content is lost | The store must raise `Failed` for a write. Then `skipped: createWritable() of this browser does not keep the content of a file` | must pass (through the worker) |
| Content is kept | must pass | must pass |

`opfs.spec.cjs` has a table of the skips that each engine can give. Chromium and Firefox have none, so a regression there is a failure and not a skip. WebKit can give the two skips above.

Alternative: skip the check from the name of the system (`process.platform`). The fault belongs to a browser build, not to a system, and the same test would then hide a fault of another engine on Windows.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A browser gives an old size from `getFile()` directly after `close()`, and a good write looks lost. | No browser in the checks does this. With `Auto` the store would write again through the worker, which is correct but slower. With `Writable` the caller gets an error and can select `Auto`. |
| A page with a Content Security Policy without `worker-src blob:` cannot start the worker after a lost write. | The worker write fails with the store error that names `worker-src blob:`, as today. |
| The size is correct and the bytes are wrong. | Out of scope. See BRW-1. |

## Migration Plan

No caller changes code. A store in a browser whose `createWritable()` works writes as before, with one more `getFile()` call for each write. Rollback is a revert of the commits of this change.
