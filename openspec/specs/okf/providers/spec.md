# okf/providers Specification

## Purpose
Keep storage, indexing, search, link resolution and time out of the OKF core. Callers plug these in as providers, so that later work can add providers such as SQLite or RocksDB without changes to the core.

## Requirements

### Requirement: Pure synchronous core
The library SHALL do all parsing, modeling, linking, querying, validation and editing as pure, synchronous operations over documents that are already in memory. These operations SHALL work on the wasm, wasm-gc, js and native targets.

#### Scenario: wasm-gc without providers
- **WHEN** a caller on wasm-gc builds an in-memory document set and loads it
- **THEN** the caller can query, validate and edit the bundle with no async call

### Requirement: Async document store
The library SHALL read and write documents through an async document store provider. A store SHALL list the entries under a path, each marked as a file, a directory or an entry that the store cannot read, in a stable order; read the text or bytes of a file; write text or bytes and create missing parent directories; delete a file; and report the modification time of a file.

#### Scenario: Stable listing
- **WHEN** a caller loads the same store two times
- **THEN** both loads see the files in the same order

#### Scenario: Read failure
- **WHEN** a store cannot read a file
- **THEN** loading reports a store error that names the file

#### Scenario: Delete a missing file
- **WHEN** a caller deletes a file that does not exist
- **THEN** the store reports no error

#### Scenario: Load that comes to an unreadable entry
- **WHEN** a listing under the loaded directory has an entry that the store cannot read
- **THEN** loading reports a store error that names the entry and gives the reason of the store

### Requirement: Loading and applying through a store
WHEN a caller loads from a store, the library SHALL read the documents into memory first and then run the pure core. WHEN a caller applies an edit plan, the library SHALL write each changed document and SHALL write no unchanged document.

#### Scenario: Apply a plan
- **WHEN** a caller applies a plan that changes two documents and leaves a third unchanged
- **THEN** the store receives two writes

### Requirement: Path safety
The library SHALL refuse a path that escapes the root of a store. It SHALL treat `/` and `\` as the same separator when it checks a path.

#### Scenario: Escape with backslash
- **WHEN** a caller writes to `..\outside.md`
- **THEN** the library refuses the write

### Requirement: Async index provider
The library SHALL define an async index provider that builds a derived index from loaded bundles, reports whether the index is fresh, and answers queries about documents, frontmatter values, tags, links, backlinks, headings and sources.

#### Scenario: Stale index
- **WHEN** a document changes after the index was built
- **THEN** the index provider reports the index as stale

#### Scenario: Backlinks from the index
- **WHEN** a caller asks the index provider for the backlinks of a concept
- **THEN** the result equals the backlinks of the link graph for the same bundles

### Requirement: Index metadata
An index provider SHALL record the schema version, the build instant from the clock provider, and the document count, and SHALL report them on request.

#### Scenario: Metadata
- **WHEN** a caller builds an index with a clock fixed at `2026-10-23T00:00:00Z`
- **THEN** the index reports that build instant and the number of documents

### Requirement: Async search provider
The library SHALL define an async search provider that takes a search request and returns ranked results. The same request SHALL give the same results from the same index.

#### Scenario: Repeat search
- **WHEN** a caller sends the same request two times to the same provider
- **THEN** both results are equal

### Requirement: Synchronous providers
The link resolver and the clock SHALL be synchronous providers, so that the pure core can use them on every target. The library SHALL ship a default link resolver and a fixed clock for tests.

#### Scenario: Fixed clock
- **WHEN** a caller uses a fixed clock at `2026-10-23T00:00:00Z`
- **THEN** every staleness result uses that instant

### Requirement: In-memory providers
The library SHALL ship an in-memory document store, index provider and search provider. Their async interfaces SHALL work on the wasm, js and native targets, and their contents SHALL be available to the synchronous core on every target.

#### Scenario: In-memory round trip
- **WHEN** a caller writes a document to the in-memory store and loads the store
- **THEN** the loaded bundle contains that document

### Requirement: Native and wasm filesystem store
The library SHALL ship a filesystem document store for the native and wasm targets.

#### Scenario: Load a directory
- **WHEN** a caller on native loads a bundle directory through the filesystem store
- **THEN** the bundle contains the Markdown files of that directory

### Requirement: Node.js filesystem store
The library SHALL ship a filesystem document store for the js target that uses the Node.js file system API. It SHALL work in Node.js and in runtimes that give the same API.

#### Scenario: Load in Node.js
- **WHEN** a caller in Node.js loads a bundle directory through the Node.js store
- **THEN** the bundle contains the Markdown files of that directory

### Requirement: Browser filesystem store
The library SHALL ship a document store for the js target that uses the browser File System Access API. It SHALL take a directory handle from the caller, such as a handle that the user selected or the origin private file system root.

#### Scenario: Origin private file system
- **WHEN** a caller in a browser loads a bundle from the origin private file system root
- **THEN** the bundle contains the Markdown files under that root

#### Scenario: No write permission
- **WHEN** the directory handle does not allow writes and a caller applies a plan
- **THEN** the store reports a permission error and writes nothing

#### Scenario: Browser without createWritable
- **WHEN** a caller applies a plan to an origin private file system store in a browser that has no `createWritable()`, such as Safari 18
- **THEN** the store writes each changed document through a dedicated worker, and a later load reads the new content

### Requirement: Provider conformance tests
The library SHALL give a reusable set of conformance tests for each provider trait, so that a new provider, such as a SQLite index provider, can prove that it meets the contract. Every shipped provider SHALL pass them.

#### Scenario: Shipped stores pass
- **WHEN** the store conformance tests run against the in-memory, native, Node.js, browser and IndexedDB stores
- **THEN** all tests pass for each store

#### Scenario: Browser stores in three engines
- **WHEN** the browser checks run in Chromium, WebKit and Firefox
- **THEN** the browser store passes with each available write method, and the IndexedDB store passes, in each engine

#### Scenario: Engine that cannot do a write method
- **WHEN** the browser checks run in an engine whose `createWritable()` leaves the file empty or whose `createSyncAccessHandle()` is not supported
- **THEN** the check of each write method that the engine cannot do reports a skip that names the reason, and only after the store reported a write as a store error

### Requirement: Typed store inputs
The stores SHALL take their root as a checked store root that is not empty, directories as store directories, and SHALL give entry names that are one non-empty segment. Index metadata SHALL hold a schema version of at least 1 and a document count of at least 0.

#### Scenario: Empty root
- **WHEN** a caller builds a store root from an empty text
- **THEN** the constructor raises a root error

### Requirement: Store error locations
A store error SHALL name its location relative to the store root, as a file or a directory, so that the same failure gives the same error from every store and no store reveals a host path.

#### Scenario: Missing file in two stores
- **WHEN** a caller reads `missing.md` from the in-memory store and from the file system store
- **THEN** both raise a not-found error for the file `missing.md`

### Requirement: Browser write method
The browser store SHALL write files with the write method that the caller selects: `createWritable()`, a dedicated worker that uses `createSyncAccessHandle()`, or automatic selection. Automatic selection SHALL be the default; it SHALL use `createWritable()` when the browser has it, and the worker otherwise.

#### Scenario: Automatic selection with createWritable
- **WHEN** a caller creates a browser store with the default write method in a browser that has `createWritable()`
- **THEN** the store writes with `createWritable()`

#### Scenario: Worker selected explicitly
- **WHEN** a caller creates an origin private file system store with the worker write method in a browser that has `createWritable()`
- **THEN** the store writes through the worker

### Requirement: Worker scope
The worker write method SHALL apply only to stores on the origin private file system, because a worker can open that root by itself. WHEN a caller selects the worker method for a handle that the user picked, the library SHALL refuse it with an error that names the reason.

#### Scenario: Worker with a picked directory
- **WHEN** a caller selects the worker write method for a store over a handle from `showDirectoryPicker()`
- **THEN** the store refuses the option and names the origin private file system as the requirement

### Requirement: Worker writes keep files whole
The worker SHALL replace the whole content of a file in one sync access handle session: open, truncate, write, flush and close. WHEN a write fails, the worker SHALL close the handle and report the failure to the store as a store error.

#### Scenario: Write replaces content
- **WHEN** the worker writes `# New` to a file that holds a longer text
- **THEN** a later read gives exactly `# New`

#### Scenario: Write failure
- **WHEN** the worker cannot open a sync access handle for a file
- **THEN** the store reports a store error that names the file, and no partial content remains

### Requirement: Packaged worker
The library SHALL build the worker code into the browser store package and start the worker from that code, so that a caller ships and serves no extra file. The store SHALL start at most one worker and SHALL reuse it for later writes.

#### Scenario: No extra file
- **WHEN** a page uses the worker write method
- **THEN** the page loads no worker file from the server

### Requirement: IndexedDB store
The library SHALL ship a document store for the js target that keeps files in IndexedDB. It SHALL keep each file under its store path in one object store of a database that the caller names, and it SHALL work in pages and in workers in every browser that has IndexedDB.

#### Scenario: Load after a write
- **WHEN** a caller writes `kb/index.md` and `kb/a.md` to an IndexedDB store and then loads the bundle at `kb`
- **THEN** the bundle contains both documents

#### Scenario: Separate databases
- **WHEN** two IndexedDB stores use different database names
- **THEN** a write to one store does not appear in the other

### Requirement: IndexedDB directories
The IndexedDB store SHALL derive directories from the paths of the files that it holds. A directory SHALL exist while at least one file is under it, and listing a directory that holds no file SHALL report `NotFound`.

#### Scenario: Directory disappears with its last file
- **WHEN** a caller deletes the only file under `kb/old/`
- **THEN** listing `kb` no longer shows `old`

### Requirement: IndexedDB errors
The IndexedDB store SHALL report a storage quota error, a blocked or failed database open, and a failed transaction as store errors that name the path, and it SHALL write nothing for an operation that fails.

#### Scenario: Quota exceeded
- **WHEN** a write exceeds the storage quota of the browser
- **THEN** the store reports a store error for that path, and the earlier content of the file stays

### Requirement: Verified createWritable writes
WHEN a write with `createWritable()` closes with no error, the browser store SHALL compare the size of the file with the size of the written content. IF the sizes are different, THEN the browser store SHALL report a store error that names the file. WHEN a caller starts a write or a delete of a file while a `createWritable()` write of the same file runs, the browser store SHALL start it after that write and its size check.

#### Scenario: Writes to one file at the same time
- **WHEN** a caller starts three `createWritable()` writes of contents with different sizes to one file at the same time, in a browser that keeps the content
- **THEN** each write succeeds, and the file has the content of the write that the caller started last

#### Scenario: Browser that loses the content
- **WHEN** a caller writes `# A` to a browser store in a browser whose `createWritable()` closes with no error and leaves the file empty
- **THEN** the store reports a store error for that file, with the default write method and with the `createWritable()` write method

#### Scenario: Empty content
- **WHEN** a caller writes an empty text with `createWritable()`
- **THEN** the write succeeds

#### Scenario: Text with characters outside ASCII
- **WHEN** a caller writes a text whose UTF-8 size is different from its number of characters with `createWritable()` in a browser that keeps the content
- **THEN** the write succeeds, and a later read gives the same text

### Requirement: Entry that a file system store cannot read
IF the file system store of the native or wasm target cannot read the kind of an entry of a listed directory, THEN the store SHALL list that entry as an entry that it cannot read, with the reason of the system, SHALL NOT read or follow it, and SHALL list the other entries of the directory.

#### Scenario: Access denied for one entry
- **WHEN** a caller lists a directory with `a.md`, `b.md` and an entry `locked` whose kind the system refuses with "Access is denied"
- **THEN** the listing has `a.md` and `b.md` as files and `locked` as an entry that the store cannot read with the reason "Access is denied"

### Requirement: Hidden entries of a file system store
The native and wasm file system stores SHALL leave out of a listing each entry whose name starts with `.`, on each system. WHERE the system is Windows, they SHALL also leave out each entry that has the attribute "hidden".

#### Scenario: Dot folder on Windows
- **WHEN** a caller lists a directory on Windows that has `.claude` without the attribute "hidden", and `docs`
- **THEN** the listing has only `docs`

#### Scenario: Same listing on each system
- **WHEN** a caller lists a directory with `docs`, `notes.md`, `.claude` and `.env`, none with the attribute "hidden", on Linux, on macOS and on Windows
- **THEN** each of the three listings has only `docs` and `notes.md`

#### Scenario: Hidden attribute on Windows
- **WHEN** a caller lists a directory on Windows that has `docs` and `desktop.ini` with the attribute "hidden"
- **THEN** the listing has only `docs`

### Requirement: Machine store
The library SHALL ship a file system store of the whole machine for the native and wasm targets, with a layout that the caller gives. WHERE the layout is a root `/`, the machine store SHALL read a store path as the names below `/`. WHERE the layout is Windows drives, the machine store SHALL read the first name of a store path as the drive, such as `C:`, and the other names as the names below the root of that drive.

#### Scenario: Read on Windows
- **WHEN** a caller reads the store path `C:/Users/ana/kb/index.md` from a machine store with the layout of Windows drives
- **THEN** the store reads `C:\Users\ana\kb\index.md`

#### Scenario: Read on Linux
- **WHEN** a caller reads the store path `home/ana/kb/index.md` from a machine store with the layout of a root `/`
- **THEN** the store reads `/home/ana/kb/index.md`

#### Scenario: Path without a drive on Windows
- **WHEN** a caller reads the store path `index.md` from a machine store with the layout of Windows drives
- **THEN** the store reports a not-found error for `index.md`

### Requirement: Links in the machine store
The machine store SHALL follow a link to each place of the machine, also to another drive. The file system store of a directory SHALL keep its rule that a path must resolve inside its root.

#### Scenario: Junction to another drive
- **WHEN** `C:\code\kb` is a junction to `D:\kb`, and a caller lists `C:/code/kb` in a machine store with the layout of Windows drives
- **THEN** the listing has the entries of `D:\kb`

### Requirement: Errors of the machine store
An error of the machine store SHALL name its location as the full store path, with the drive on Windows, and its message SHALL be the text that the system gave for the error, without the location and without a form of the library.

#### Scenario: Error that names the drive
- **WHEN** a caller reads `C:/Users/ana/kb/a.md` from a machine store with the layout of Windows drives, and the system refuses the read
- **THEN** the error names the file `C:/Users/ana/kb/a.md`, and its message is the text of the system, such as `Access is denied.`
