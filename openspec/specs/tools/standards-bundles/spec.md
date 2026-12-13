# tools/standards-bundles Specification

## Purpose

Install a publisher's standards with exact dependencies and reproduce the same installation in projects that use different languages.

## Requirements

### Requirement: Portable bundle identity
WHEN a consumer inspects a directory, the installer SHALL report its publisher, name, exact version, selected root, required features, dependencies, exports and a content digest that is independent of the enclosing directory.

#### Scenario: Compare a copy
- **WHEN** a team moves the same manifest and declared files to a new folder and changes the order of directory entries
- **THEN** the digest stays the same
- **AND** a change to a declared path, a byte or the manifest changes the digest

### Requirement: Consumer approval
WHEN a consumer installs or updates selected standards, the installer SHALL require a consumer-approved origin and content digest for every reachable release before it activates the graph.

#### Scenario: A publisher cannot grant a permit
- **WHEN** an approved directory exports a vocabulary and a provider declaration
- **THEN** the vocabulary is available without granting execution or changing policy authority

#### Scenario: Live authoring
- **WHEN** an author inspects a live directory after an edit
- **THEN** the report reflects the edit and the installed copy stays unchanged

### Requirement: Repeatable dependency resolution
WHEN a consumer selects one or more roots, the installer SHALL resolve exact transitive dependencies once per publisher and name and lock their versions, origins, revisions, digests and dependency edges in a stable order.

#### Scenario: Common dependency
- **WHEN** DRY and architecture both require the same governance release
- **THEN** the lock contains one governance release and explains both dependency paths

#### Scenario: Incompatible dependency
- **WHEN** two paths request different versions of one bundle or form a cycle
- **THEN** the error identifies both paths or the complete cycle

### Requirement: Offline verification
WHEN a consumer repeats an install or checks an installed graph offline, the installer SHALL verify the lock and installed content without reading the original sources or selecting a new version.

#### Scenario: Publisher unavailable
- **WHEN** the publisher folders are absent and the local dictionary folder is missing
- **THEN** a repeat install restores the dictionary folder and retains the locked versions
- **AND** the check detects a modified or missing managed file without repairing it

#### Scenario: Offline checkout with line ending conversion
- **WHEN** a consumer clones committed snapshots with Git line ending conversion enabled
- **THEN** LF and CRLF exports retain their original bytes and offline verification succeeds

### Requirement: Failed installation preserves the previous version
IF graph resolution, source verification, staging or activation fails, THEN the installer SHALL report the affected source and cause and preserve the previous complete installation, lock and local files.

#### Scenario: Reject a bad update
- **WHEN** an update includes an unexpected digest, unsupported contract, unsafe path, link, case collision, unlisted file or excessive payload
- **THEN** the old dictionary and lock stay usable with their original bytes

#### Scenario: Interrupted publication
- **WHEN** an update stops after writing the new files but before replacing the active lock
- **THEN** readers continue to see the previous graph and a retry can complete

### Requirement: Existing factory installations
WHERE a consumer selects no standards, the factory SHALL retain its existing installation and check behavior.

#### Scenario: Existing embedded profile
- **WHEN** a consumer repeats a factory installation without standards
- **THEN** the legacy lock has the same bytes and no standards lock is created

### Requirement: Pinned source selection
WHEN a consumer selects a Git revision, GitHub release asset, ZIP, tar.gz, npm tarball or Maven JAR, the installer SHALL verify the approved commit or archive SHA-256 and the bundle digest and report the source, revision, selected directory and digest in the lock and the command output.

#### Scenario: Git tag and subdirectory
- **WHEN** a consumer approves a tag, its commit and the directory `standards/dry`
- **THEN** the installer reads the committed files under that path and ignores changes in the working tree
- **AND** an explicit update with the same approval fails if the tag moves to another commit with the same bundle

#### Scenario: Release asset changes
- **WHEN** a GitHub release asset at the approved address changes but the enclosed bundle stays the same
- **THEN** the package checksum fails and the previous lock and installed files stay usable

#### Scenario: Mixed sources offline
- **WHEN** a Git bundle depends on a vocabulary from a JAR and both sources become unavailable
- **THEN** check and repeat install verify both snapshots offline
- **AND** an explicit update reports the unavailable source and leaves the previous installation intact

#### Scenario: Original directory format
- **WHEN** a consumer repeats a directory-only installation with a format 1 lock
- **THEN** the installer preserves the lock bytes and reports the original directory

### Requirement: Common bundle identity across packages
WHEN sources contain the same declared bundle under different selected directories, the installer SHALL compute the same content digest from the relative paths and bytes and keep each source approval separate from that digest.

#### Scenario: One release in multiple packages
- **WHEN** a consumer switches from an npm tarball to a Maven JAR with the same bundle and different package metadata
- **THEN** the approved checksums differ and the content digest stays the same
- **AND** a change of a declared byte for that release fails even with an approved new package checksum

### Requirement: Bounded data import
WHEN a consumer selects a package, the installer SHALL apply input, entry and expansion limits, reject unsafe names, collisions, links and special entries throughout the archive, and read the selected directory without executing package code.

#### Scenario: Unselected entries
- **WHEN** a package has a valid bundle and a path outside the selected directory with traversal, an alias or a link
- **THEN** the installer refuses it before activation and writes no extracted files to the workspace

#### Scenario: Expansion limit
- **WHEN** a compressed file expands beyond a limit or the transfer ends early
- **THEN** the installer reports the failed source and retains the previous lock and local edits

#### Scenario: Script in package metadata
- **WHEN** a valid package has an installation script or an executable entry point outside the selected directory
- **THEN** the installer uses only the selected bundle and runs no script or entry point
