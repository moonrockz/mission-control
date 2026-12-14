# tools/managed-bundles Specification

## Purpose

Give each set of files that `mission-control-tools` installs in a consumer repository the same install and check rules, so that a consumer can install a bundle, see drift from the released version, and update it without a loss of a local edit.

A bundle is a named, closed set of repository-relative files with fixed bytes, in the binary. A lock in the repository records the tool, the version, the bundle and the SHA-256 of each file that the install wrote. Example: the `moonrockz-design` bundle has seven files under `openspec/schemas/moonrockz-design/`, and its lock is `openspec/extensions.lock.json`.

The order of the bundle is the order in which the tools CLI writes the files to the lock and reports their problems. For each bundle except `html-design`, it is the files sorted by path. For `html-design`, it is the order of `mission-control-tools` 0.2.0, so that its lock and its messages do not change.

## Requirements

### Requirement: Lock record
WHEN an install of a bundle completes, the tools CLI SHALL write a lock that records the tool module, the tool version, the bundle name and the lowercase SHA-256 of each managed file of the install, with the files in the order of the bundle.

#### Scenario: Lock after a fresh install
- **WHEN** a user installs a bundle with tools version 0.3.0 into a repository without the bundle
- **THEN** the lock names `moonrockz/mission-control-tools`, version `0.3.0`, the bundle name and one digest for each file that the install wrote

#### Scenario: Same inputs give the same lock
- **WHEN** two installs of the same bundle and the same selection run with the same tool version
- **THEN** the two lock files have the same bytes

#### Scenario: Order of a new bundle
- **WHEN** a user installs `moonrockz-design`
- **THEN** the lock records the seven files sorted by path, from `openspec/schemas/moonrockz-design/LICENSE` to `openspec/schemas/moonrockz-design/templates/tasks.md`

### Requirement: Report order
WHEN a check of a bundle finds more than one problem, the tools CLI SHALL report the problems of the lock first, then the problems of each managed file in the order of the bundle, then the problems of the config.

#### Scenario: Two edited html-design files
- **WHEN** a user edits `openspec/schemas/html-design/schema.yaml` and `openspec/schemas/html-design/LICENSE` and runs `mission-control-tools openspec check`
- **THEN** the drift line of `schema.yaml` comes before the drift line of `LICENSE`, as with tools version 0.2.0

### Requirement: Managed path
Each path of a file of a bundle in the binary SHALL be a repository-relative path with `/` between its segments, with no empty segment, no segment `.` or `..`, no `/` at the start or at the end, and no `\`, `:`, NUL, carriage return or line feed character.

#### Scenario: Paths of the bundles
- **WHEN** the tests of the binary read the paths of each bundle
- **THEN** each path is a managed path

### Requirement: Paths in a lock
WHEN a lock records a key in `files` that is not a managed path, the tools CLI SHALL treat the lock as unsupported, SHALL report the unsupported-lock problem in a check and refuse an install with exit code 1, and SHALL NOT read, write or delete a file at that key.

#### Scenario: Path outside the repository
- **WHEN** the lock records the key `../secret.txt`
- **THEN** the check reports the unsupported-lock problem, exits with 1 and reads no file outside the repository

#### Scenario: Drive-relative path
- **WHEN** the lock records the key `C:secret.txt` or `a\b`
- **THEN** the install refuses the lock as unsupported, exits with 1 and writes no file

#### Scenario: Line feed in a key
- **WHEN** the lock records a key that has a line feed character
- **THEN** the check reports only the unsupported-lock problem and prints no line that starts with the text after the line feed

### Requirement: Refuse a local edit before a write
WHEN a destination file of an install exists, its bytes are different from the new content and from the digest that the previous lock records, and the difference is not only line endings, the tools CLI SHALL stop with `Local or unmanaged file: <path>. Review and move it aside before installing.` and exit with 1, before it writes or deletes any file.

#### Scenario: Edited managed file
- **WHEN** a user edits a managed file and then runs the install
- **THEN** the install prints the local-file message for that path, exits with 1, and each file and the lock keep their bytes

#### Scenario: File that no lock records
- **WHEN** a destination path has a file whose bytes are not the new content and the repository has no lock
- **THEN** the install prints the local-file message for that path and writes no file

#### Scenario: Unchanged file of an older version
- **WHEN** a managed file has the digest that the previous lock records and the new bundle has different bytes
- **THEN** the install replaces the file and records the new digest

### Requirement: Refuse a symbolic link on a managed path
WHEN an install or a check reads, writes or deletes a managed path, a lock path or a config path, and that path or a directory on it is a symbolic link, the tools CLI SHALL stop with exit code 1 before it reads, writes or deletes a file through the link: an install with `Refusing symlink destination: <path>` before its first write, and a check with `Refusing symlink path: <path>`.

#### Scenario: Linked skill folder
- **WHEN** a directory of a destination path is a symbolic link to a different folder
- **THEN** the install prints the symlink message and writes no file through the link

#### Scenario: Check of a linked file
- **WHEN** the lock records a managed file that is a symbolic link to a file outside the repository
- **THEN** the check prints `Refusing symlink path: <path>`, exits with 1 and does not read the file outside the repository

#### Scenario: Linked folder of a file that no lock records
- **WHEN** the folder of a retired path is a symbolic link and the previous lock does not record that path
- **THEN** the install does not inspect that path and completes

### Requirement: Fail closed on an unreadable path
WHEN the tools CLI cannot get the kind of a directory or a file on a path that it guards, for a reason other than that the path does not exist, the tools CLI SHALL stop with `Cannot inspect <path>: <reason>` and exit with 1, before it reads, writes or deletes a file through that path.

#### Scenario: Folder without permission
- **WHEN** a directory on a managed path cannot be read because of its permissions
- **THEN** the install prints the cannot-inspect message, exits with 1 and writes no file

### Requirement: Lock written last
The tools CLI SHALL write the lock of an install after each managed file is written and each retired file is deleted, through a temporary file that it renames to the lock path.

#### Scenario: Interrupted install
- **WHEN** an install stops after it writes some managed files and before it writes the lock
- **THEN** the previous lock is unchanged, and a second run of the same install completes and writes the new lock

### Requirement: Retire a file that leaves the bundle
WHEN the previous lock records a file that the new install does not manage, the file exists, and the binary knows that path as a file of an earlier release or of a different selection of the same bundle, the tools CLI SHALL delete the file if it has the recorded digest, and SHALL refuse the install with `Edited retired file: <path>. Review it and remove it before installing.` before any write if it does not.

#### Scenario: Unchanged retired file
- **WHEN** the previous lock records a file of the bundle that the new install does not manage, and the file has its recorded digest
- **THEN** the install deletes the file and the new lock does not record it

#### Scenario: Edited retired file
- **WHEN** that file differs from its recorded digest
- **THEN** the install prints the edited-retired message for that path, exits with 1, and writes no file

#### Scenario: Retired file already removed
- **WHEN** the previous lock records a retired file and the file does not exist
- **THEN** the install completes, deletes nothing for that path and the new lock does not record it

### Requirement: Unknown path in a lock
WHEN the previous lock records a managed path that the binary does not know as a file of the bundle, the tools CLI SHALL refuse the install with `Lock records <path>, which <tool> <version> does not manage. Restore the lock from version control or use the tool version that the lock records.` and exit with 1, and SHALL NOT delete or write that path.

#### Scenario: Lock of a newer tool version
- **WHEN** a lock written by a later tool version records a file that this binary does not know
- **THEN** the install prints the unknown-path message and the file stays

### Requirement: Byte comparison
The tools CLI SHALL compare a managed file with its recorded digest and with the bundle as bytes, with no change of line endings, encoding or final newline.

#### Scenario: Missing final newline
- **WHEN** a user removes the final newline of a managed file
- **THEN** the check reports drift for that file

### Requirement: LF content
Each managed file of each bundle in the binary SHALL contain no carriage return character, and the tools CLI SHALL write each managed file with these bytes on each operating system.

#### Scenario: Install on Windows
- **WHEN** a user installs a bundle on Windows
- **THEN** each managed file has LF line endings and the same digest as on Linux

### Requirement: Line-ending difference
WHEN a check finds a managed file whose bytes differ from the digest that the lock records and whose bytes with each CRLF replaced by LF have that digest, the tools CLI SHALL report the problem code `line-endings` with `Line endings: <path> has CRLF in place of LF. Add "<path> text eol=lf" to .gitattributes and check the file out again.` in place of a drift problem.

#### Scenario: Checkout with automatic CRLF
- **WHEN** Git checks out a managed file with CRLF line endings on Windows
- **THEN** the check reports the `line-endings` problem for that path and exits with 1

### Requirement: Line-ending difference in an install
WHEN an install finds a destination file whose bytes with each CRLF replaced by LF are the new content of the bundle or have the digest that the previous lock records, and whose own bytes are neither, the tools CLI SHALL stop with the line-endings text in place of the local-file message and exit with 1 before it writes or deletes any file.

#### Scenario: Install over a CRLF copy
- **WHEN** a user runs the install and a managed file differs from its recorded digest only by CRLF line endings
- **THEN** the install prints the line-endings message for that path, exits with 1 and writes no file

#### Scenario: CRLF hand copy without a lock
- **WHEN** the repository has no lock and a destination file is the new content of the bundle with CRLF line endings
- **THEN** the install prints the line-endings message for that path, not the local-file message, exits with 1 and writes no file

### Requirement: Check without writes
WHEN a user runs a check of a bundle, the tools CLI SHALL read the lock and the managed files and SHALL NOT write, delete or rename a file.

#### Scenario: Check of a repository with drift
- **WHEN** a user checks a repository with an edited managed file
- **THEN** the files and the lock have the same bytes and times after the check

### Requirement: Install and repair policies

The managed-bundles engine SHALL support three explicit install policies: `Strict` (refusing line-ending drift, local edits, and edited retired files before any write), `SafeRepair` (restoring missing files, normalizing CRLF-only managed files to LF, updating unchanged files, and deleting unchanged or CRLF-only retired files while still refusing local edits and edited retired files), and `ForceRepair` (also overwriting local edits and deleting edited retired files).

#### Scenario: Safe repair normalizes CRLF without overwriting local edits

- **WHEN** `plan_install` runs with `SafeRepair` on a repository where file A has CRLF-only line-ending drift, retired file R has CRLF-only line-ending drift, and file B matches its recorded digest
- **THEN** the plan schedules writing canonical LF bytes for file A and deleting file R and succeeds

#### Scenario: Safe repair refuses local edit

- **WHEN** `plan_install` runs with `SafeRepair` on a repository where file A has non-CRLF local edits
- **THEN** the engine raises `LocalEdit` for file A and plans no writes or deletes

#### Scenario: Force repair overwrites local edit

- **WHEN** `plan_install` runs with `ForceRepair` on a repository where file A has local edits and retired file R has local edits
- **THEN** the plan schedules writing canonical LF bytes for file A and deleting file R

### Requirement: Shared bundle writer compatibility

WHEN Mission Control writes `.config/factory.lock.json` or `openspec/extensions.lock.json`, the managed-bundles engine SHALL record `"tool": "moonrockz/mission-control"` and its version in the existing lock format. The managed-bundles engine SHALL accept locks written by either `moonrockz/mission-control` or `moonrockz/mission-control-tools` during snapshot checks.

#### Scenario: Tools CLI snapshot check accepts lock written by mission-control

- **WHEN** `mission-control` installs the factory bundle and writes `.config/factory.lock.json` with `"tool": "moonrockz/mission-control"`
- **THEN** `mission-control-tools factory check` verifies the recorded digests and exits with 0
