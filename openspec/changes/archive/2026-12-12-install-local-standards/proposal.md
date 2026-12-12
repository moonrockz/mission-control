# Proposal

## Why

A Scala team and a MoonBit team need the same definitions for review. Each team can copy the terms into its project today. Copies can change independently. Neither team can prove which version it used. The existing factory installer distributes files inside the tools binary. A standards publisher needs an independent release.

## What Changes

- Select standards from local directories. Check exact versions, permitted sources and content before installation. Lock all dependencies. Verify the installation offline.
- Keep local terms writable. Show the origin of each shared term in the CLI and the server. Supply a governance vocabulary and add the intrinsic classes for source code and product capability.
- Keep the existing factory installation and lock unchanged. Remote packages, analysis, policy execution and product navigation belong to later waves.

## Capabilities

### New Capabilities

- `tools/standards-bundles` covers selection, resolution, installation, update and offline checks.

### Modified Capabilities

- `app/data-dictionary` adds read-only standards graphs and diagnoses incompatible definitions.

## Tracking

[Campaign #184](https://github.com/moonrockz/mission-control/issues/184), wave 2, tasks 1.1 to 1.4. Beads `moonbase-ad5`.

## Impact

The published modules are `moonrockz/mission-control-contracts` for the shared format, `moonrockz/openspec-ext` for host file operations, `moonrockz/mission-control-server` for the dictionary and `moonrockz/mission-control-cli` for dictionary commands through the server. The separately released `moonrockz/mission-control-tools` command installs the files. A consumer needs no MoonBit tools to use a released binary.
