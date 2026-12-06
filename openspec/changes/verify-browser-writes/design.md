# Design

## Context

See [proposal.md](proposal.md) for the motivation.

`moonrockz/okf/fs/browser` (`BrowserStore`) calls the File System Access API through JavaScript FFI. Each call gives a settled `{ok, code, message, value}` object, and `settle` maps a failed call to a `StoreError`. With `Auto`, the store writes with `createWritable()` when `FileSystemFileHandle.prototype.createWritable` is a function, and through the worker otherwise.

Observed on Windows 11 (ARM64) with the WebKit build of Playwright (`Version/27.2`), from a page that does not use the store:

| Operation | Result |
| --- | --- |
| `createWritable()`, `write`, `close` | Each call resolves. `getFile()` then gives a file of size 0, for a text, for bytes and for a blob. |
| `createSyncAccessHandle()` in a dedicated worker | `NotSupportedError: Backend does not support this operation`, for a new file and for a file that exists. |

Chromium and Firefox on the same machine do both operations correctly. So this WebKit build cannot write to the origin private file system. Reads, listings and IndexedDB work.

Constraints:

- The check must not read the content of the file again. A bundle can have large files.
- The public interface of the package must not change.
- Code must not compare the text of an error message.

## Goals / Non-Goals

**Goals:**

- A write that the file did not keep is never a successful write.
- The browser checks pass on each system of a developer.
- Each skip has a name, a reason, and an engine and a system that can give it. A skip cannot hide a fault of the store.

**Non-Goals:**

- A list of browser versions in the library. The store looks at what a write did, not at the name of the browser.
- A second try through the worker after a lost write. No known browser loses a `createWritable()` write and has a worker that works, so the code would have no browser to run in.
- A repair of a file that a lost write emptied.

## Decisions

The worked example is a page in the WebKit build above. It makes a store with `BrowserStore::origin_private(path=@okf.StoreDir("kb"))` and writes `# A` to `a.md`.

### BRW-1. The store compares the size of the file with the size of the content

After `close()` resolves, the JavaScript side calls `getFile()` on the same file handle and compares `size` with the number of bytes that it wrote. For a text, it encodes the text to UTF-8 once and writes the bytes, so the expected size is known and the text is not encoded twice.

When the sizes are different, the call settles as a failure with the message `createWritable() kept <n> of <m> bytes of the content`. The current mapping makes `Failed` for the file from it. No code on the MoonBit side changes.

In the example, the write of `# A` gives size 0 and 3 expected bytes, so the caller gets `Failed(FileAt("a.md"), "createWritable() kept 0 of 3 bytes of the content")`.

A write of an empty content has 0 expected bytes. It passes in each browser, which is correct: the file is empty as the caller wants.

A lost write truncates the file. The file stays empty, and the caller has the error.

Alternatives:

- Read the content again and compare the bytes. It finds more faults, but it doubles the cost of each write, and no known browser keeps the size and changes the bytes.
- Write a test file once for each store and trust `createWritable()` after that. It adds a file that the caller did not ask for, and a later fault of the browser stays hidden.
- Move a store with `Auto` to the worker after a lost write. An earlier version of this design had it. The probe above shows that the one known browser with this fault has no worker that works, so the move would only change the text of the error.

### BRW-2. The store changes one file at a time

Without an order, two `createWritable()` writes to one file at the same time give a false error: write A closes, write B closes, and A reads the size of the content of B. A test with three such writes on the stand-in handle showed two false `Failed` errors.

Each store has a queue of its changes by path, a JavaScript `Map` from a path to the promise of the last change. A `createWritable()` write and a delete start after the earlier changes of the same path settled. A change of another path, and each read, does not wait. The calls of the File System Access API do not reject in the store, so a failed change does not stop the next one. The queue removes the entry of a path when its last change settled.

The last write that the caller started stays in the file, because the changes run in the order of their start.

Alternatives:

- Lock with `navigator.locks`. It also orders the writes of two stores and two pages, but WebKit on Windows and the stand-in handle of the package tests do not have it, and a lock for each write costs more than a promise.
- Accept a size that is not equal when another write of the file ran. The store cannot know if the other write or the browser changed the size, so it would hide a lost write.

### TST-1. The stand-in handle can lose the content

The stand-in `FileSystemDirectoryHandle` of the package tests gets a `size` on its files and a second kind of stream: one that closes with no error and leaves the file empty. The tests then run each scenario of the spec delta on Node.js, on each machine, with no browser.

### TST-2. The page probes the browser, and the probe sets what each check must give

The page of `tests/okf-browser` does two writes of its own, without the store: one with `createWritable()` on the page and one with `createSyncAccessHandle()` in a worker. Each probe gives one case of `MethodProbe`: `Missing`, `LosesContent`, `Works` or `Unknown`. The flow is in [Result of a check](#result-of-a-check).

The probe sets an `Expectation` for each check before the check runs:

| Probe of the method | Expectation | Result of the check |
| --- | --- | --- |
| `Works` | `MustPass` | `ok`, or `failed: <error>` |
| `Missing` or `LosesContent` | `MustReport(skip)` | The store must raise `Failed` for the file of a write with content. Then the result is the skip. A write that succeeds, an error for another location, and a store that the page cannot make are `failed`. |
| `Unknown` | `NoAnswer` | `failed`, with the answer of the probe |

The check of automatic selection takes the expectation of `createWritable()` when the browser has the method, and the expectation of the worker otherwise, as the store does. The two functions of this table are pure, and `tests/okf-browser/expectation_wbtest.mbt` tests each row on each machine, with no browser.

The store cannot tell the page why a worker write failed, because `StoreError` has no case for an operation that the browser does not support, and the page must not compare message texts. The probe gives this fact from the browser directly.

#### Result of a check

```mermaid
flowchart TD
    probe[Probe: a write of the page, without the store] --> works{The file has the content?}
    works -- yes --> pass[MustPass: run the conformance check]
    works -- no --> report[MustReport: write with the store]
    report --> raised{The store raised Failed?}
    raised -- yes --> skip[skipped: the reason]
    raised -- no --> failed[failed: the store did not report the write]
    pass --> result[ok or failed]
```

### TST-3. The test says which engine on which system can give a skip

`opfs.spec.cjs` has a function that gives the skips that each check can give for an engine and a system:

| Engine and system | Skips that the test accepts |
| --- | --- |
| Chromium, Firefox | None. |
| WebKit, each system | The `createWritable()` check: the browser has no `createWritable()`. |
| WebKit, Windows | Also: `createWritable()` does not keep the content (the `createWritable()` check and automatic selection), and `createSyncAccessHandle()` is not supported (each worker check). |

Each other result must be `ok`. The test uses a soft expectation for each check, so one failed check does not hide the other ones. This is how the worker fault stayed hidden: the first expectation failed, and the test did not look at the other results.

The test also expects two workers: one of the probe and one of the store.

Alternatives:

- Skip the checks from the system only (`process.platform`). The same rule would then hide a fault of Chromium or Firefox on Windows.
- Skip the checks from the probe only, on each engine and system. A fault of WebKit on Linux, where CI runs, would then become a skip that nobody reads.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A browser gives an old size from `getFile()` directly after `close()`, and a good write raises an error. | Chromium, Firefox and WebKit on Windows do not do this. The CI run on Linux shows the same for its three engines before a merge. |
| The size is correct and the bytes are wrong. | Out of scope. See BRW-1. |
| Two stores on one directory write to one file at the same time. Each store has its own queue (BRW-2), so a size check can read the content of the other store. | A caller that writes one file from two stores at the same time has no rule for the content of the file either. The worker does its writes one at a time for each page, so worker writes do not have this fault. |
| The WebKit build for Windows gets a write method that works. | The probe then gives `Works`, and the check must pass. The test needs no change. |

## Migration Plan

No caller changes code. A store in a browser whose `createWritable()` works writes as before, with one more `getFile()` call for each write. A caller in a browser that lost writes now gets `Failed`. Rollback is a revert of the commits of this change.
