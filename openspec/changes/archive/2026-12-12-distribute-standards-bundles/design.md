# Design

## Context

A Scala team gets `moonrockz/governance@1.0.0` from a JAR. The same publisher serves a MoonBit team with a directory. Today the directory provider reads a path from `selection.json`. The resolver checks every reachable snapshot. The lock records the manifest and file hashes. See the [proposal](proposal.md) and [source requirements](specs/tools/standards-bundles/spec.md).

## Goals / Non-Goals

**Goals**. Give both teams the same standards bundle and explain where each copy came from. Preserve the existing dictionary reader and the offline installation path.

**Non-goals**. Exclude dependency ranges, credential storage, package builds and automatic execution of providers. Use public HTTPS assets or local copies of exact packages. A consumer reviews the selection before use.

## Decisions

### SRC-1. Keep the consumer in control

Keep format 1 for directory-only selections and locks. In format 2, keep `directory` as a portable relative path and `sha256` as the digest of the bundle. Use an explicit source per node. For example, the Scala team selects a directory inside a local JAR. The two digest values below stand for reviewed SHA-256 values.

```json
{
  "format": 2,
  "roots": ["moonrockz/governance@1.0.0"],
  "sources": [{
    "id": "moonrockz/governance@1.0.0",
    "directory": "META-INF/standards/governance",
    "sha256": "<bundle digest>",
    "source": {"Maven": {"location": "governance-1.0.0.jar", "sha256": "<archive digest>"}}
  }]
}
```

Use the same source data for the lock. The revision is the full commit for Git, the archive SHA-256 for a package and the content digest for a directory. The report uses those same values. Do not persist a second copy. Parse wire values into typed pins before I/O. Include the source and selected directory in reports. Preserve the existing directory output. The digest still covers only the declared snapshot. A package checksum alone would let an update change the same release.

### SRC-2. Retrieve data through the provider

The existing open provider supplies a snapshot when the resolver requests a pin. Give built-in sources adapters and inject the transfer operation for isolated tests. A manifest can name dependencies. Only the selection supplies their origins. The [data flow](#data-flow) keeps source transport out of the policy engine.

#### Data flow

```mermaid
flowchart LR
    S[Reviewed selection] --> R[Resolver]
    R --> P[Provider for the requested pin]
    P --> V[Verify revision or package digest]
    V --> B[Check selected files and bundle digest]
    B --> G[Complete graph]
    G --> L[Stage snapshots and replace lock]
    L --> O[Offline readers]
```

Use `"Directory"` for local folders. For `Git`, require a relative repository path or HTTPS address, a full commit and an optional tag. Fetch the commit or exact tag into a private bare repository. Resolve the fetched object with `FETCH_HEAD^{commit}` so annotated and lightweight tags identify the commit. Compare it with the approved commit before reading the selected tree. Use regular blobs from Git to preserve bytes without checkout filters. Refuse links and submodules in the selected tree. Ignore local settings, hooks and interactive prompts. Remove temporary files on exit.

For `Zip`, `TarGz`, `Npm` and `Maven`, accept an exact local path or public HTTPS artifact address and a package checksum. For `GitHub`, require the release download URL with owner, repository, tag and asset. Support ZIP and tar.gz release assets. Read npm tarballs and Maven JARs directly. This avoids a dependency on npm, Java, registry searches or lifecycle scripts.

Resolve Git and curl from absolute search directories. Disable machine configuration, limit transfer time and size, restrict transfers and redirects to HTTPS and reject credentials in selections. Check relative files under the selection folder with the existing link guards. Refuse missing tools only when needed.

### SRC-3. Validate before selecting files

Check the SHA-256 of the package first. Bound package input to 16 MiB, expanded data to 32 MiB and entries to 1,024. Use the pinned core ZIP and gzip readers with explicit limits behind a private adapter. Parse regular tar files and directories with header checksum, size, padding and end checks. Reject unsupported records. Check every entry before dropping unrelated metadata. Reject nonportable paths, duplicate names, case aliases, file and directory conflicts, links and special files. Match the selected directory by segment. Never extract an archive onto disk. Reuse the existing snapshot limits and manifest checks. A filesystem extractor can write a path before the installer sees it.

### SRC-4. Keep replay independent of the source

Use the existing graph check and writer lock. Replace the active lock only after every snapshot passes verification. If a tag moves or the archive changes, report the source and keep the previous lock. A repeat install and a check read only installed data. The server reads the same typed lock without a network provider.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The pinned archive API is experimental | Keep it private and test malformed inputs on native and Wasm. |
| Large Git repositories require transfer space | Fetch one shallow revision, limit the process time and bound all selected data. Recommend a packaged release for large projects. |
| An uncommon package contains an unsupported entry | Fail before activation and document the supported package layout. |

## Migration Plan

Deploy compatible readers with the tools. Keep existing selections unchanged. To adopt a new source, review the pins and run an explicit update. Commit the lock and snapshots together. Restore that pair before returning to an older reader.
