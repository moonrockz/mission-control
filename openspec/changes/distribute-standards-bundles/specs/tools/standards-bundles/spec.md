# Spec Delta

## ADDED Requirements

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
