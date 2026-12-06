# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
