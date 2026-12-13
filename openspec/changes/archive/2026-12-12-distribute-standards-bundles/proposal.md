# Proposal

## Why

A team can install shared standards only from a directory. A Scala project that gets the same vocabulary in a JAR must unpack it by hand and loses the package identity.

## What Changes

- Select a Git commit or tag, a GitHub release asset, a ZIP, a tar.gz file, an npm tarball or a Maven JAR. Select the bundle directory inside each source.
- Check the approved revision or package checksum and the existing bundle digest. Show both in the installation report and retain them in the lock.
- Read only data. Reject unsafe or oversized inputs before activation. Reuse the existing offline check, update and recovery process.
- Keep directory selections and locks compatible. Exclude private registry credentials, version searches, publication to registries, package installation and execution of package scripts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tools/standards-bundles` gains pinned distribution sources with independent checks for delivery and content.

## Tracking

[Campaign #184, wave 4](https://github.com/moonrockz/mission-control/issues/184) and Beads `moonbase-0ex`.

## Impact

`moonrockz/mission-control-contracts` reads and writes source pins. `moonrockz/openspec-ext` acquires the data. `moonrockz/mission-control-tools` and `moonrockz/mission-control-server` report the origin. The native tools use Git for repositories and curl for HTTPS assets. Directory and offline use need neither command.
