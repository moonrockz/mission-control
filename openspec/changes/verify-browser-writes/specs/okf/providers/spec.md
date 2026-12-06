# Spec Delta

## MODIFIED Requirements

### Requirement: Browser write method
The browser store SHALL write files with the write method that the caller selects: `createWritable()`, a dedicated worker that uses `createSyncAccessHandle()`, or automatic selection. Automatic selection SHALL be the default; it SHALL use `createWritable()` when the browser has it and the file keeps the written content, and the worker otherwise.

#### Scenario: Automatic selection with createWritable
- **WHEN** a caller creates a browser store with the default write method in a browser that has `createWritable()`
- **THEN** the store writes with `createWritable()`

#### Scenario: Worker selected explicitly
- **WHEN** a caller creates an origin private file system store with the worker write method in a browser that has `createWritable()`
- **THEN** the store writes through the worker

#### Scenario: Automatic selection when createWritable loses the content
- **WHEN** a caller writes `# A` to an origin private file system store with the default write method in a browser whose `createWritable()` closes with no error and leaves the file empty
- **THEN** the store writes the file again through the worker, a later read gives `# A`, and the store writes each later file through the worker

### Requirement: Provider conformance tests
The library SHALL give a reusable set of conformance tests for each provider trait, so that a new provider, such as a SQLite index provider, can prove that it meets the contract. Every shipped provider SHALL pass them.

#### Scenario: Shipped stores pass
- **WHEN** the store conformance tests run against the in-memory, native, Node.js, browser and IndexedDB stores
- **THEN** all tests pass for each store

#### Scenario: Browser stores in three engines
- **WHEN** the browser checks run in Chromium, WebKit and Firefox
- **THEN** the browser store passes with each available write method, and the IndexedDB store passes, in each engine

#### Scenario: Engine whose createWritable loses the content
- **WHEN** the browser checks run in a WebKit build whose `createWritable()` leaves the file empty
- **THEN** the check of the `createWritable()` write method reports a skip that names this reason, and the check of automatic selection passes

## ADDED Requirements

### Requirement: Verified createWritable writes
WHEN a write with `createWritable()` closes with no error, the browser store SHALL compare the size of the file with the size of the written content. IF the sizes are different and the store cannot write the file through the worker, THEN the browser store SHALL report a store error that names the file.

#### Scenario: createWritable method in a browser that loses the content
- **WHEN** a caller writes `# A` to a store with the `createWritable()` write method in a browser whose `createWritable()` leaves the file empty
- **THEN** the store reports a store error for that file

#### Scenario: Picked directory in a browser that loses the content
- **WHEN** a caller writes `# A` with the default write method to a store over a handle from `showDirectoryPicker()` in a browser whose `createWritable()` leaves the file empty
- **THEN** the store reports a store error for that file

#### Scenario: Empty content
- **WHEN** a caller writes an empty text with `createWritable()`
- **THEN** the write succeeds, and the store does not change its write method
