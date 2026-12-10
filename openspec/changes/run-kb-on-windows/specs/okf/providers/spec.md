# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
