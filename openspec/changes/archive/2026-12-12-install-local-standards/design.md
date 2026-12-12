# Design

## Context

See the [proposal](proposal.md). The tools command selects embedded factory files. Its lock describes that installation. The CLI already calls the same workspace dictionary loader as the server. That loader gives each local folder, mount or knowledge bundle a graph. Keep these paths working when no standards exist.

## Goals / Non-Goals

**Goals**

- A MoonBit team and a Scala 3 team can install and compare the same vocabulary. A disconnected reviewer can verify it.
- Keep acquisition separate from the graph and the dictionary. A future package provider can supply the same files.

**Non-goals**

- Resolve version ranges, run providers or apply a rule. A declaration is data.
- Change product relationships, the review workflow or the seven navigation items.

## Decisions

### BND-1. Select an exact graph

A team selects its engineering standards. The DRY and architecture bundles both depend on governance. The [dependency graph](#dependency-graph) keeps both paths to one governance release. See the [installation requirements](specs/tools/standards-bundles/spec.md).

#### Dependency graph

```mermaid
flowchart TD
  Team[Engineering standards] --> DRY
  Team --> Architecture
  DRY --> Governance
  Architecture --> Governance
```

Use `mission-control-tools standards inspect` on a live directory. It can show changes during authoring. A consumer reviews a JSON selection with exact roots and a source for each release. Each source specifies a directory relative to the selection, the release and a SHA-256 pin obtained from a trusted copy. Only an explicit selection can authorize acquisition. A publisher cannot redirect a dependency to an arbitrary folder. Pass a selection to `standards install` on first use and to `standards update` for a change. An existing lock takes precedence on repeat installs. Use `standards check` for a read-only offline check.

A provider supplies a bounded set of files and its origin. The shared contract parses `standards.json` at its root. Version 1 gives the publisher, name, exact three-part version, required features, dependencies and typed exports. Use portable lower-case identifiers. Each export declares one relative path and one kind. Support vocabulary, rules, rubrics, workflow packs, Rego, provider declarations, skills and documentation. Reject unknown requirements. A directory revision is its content digest. Keep space in the model for a transport checksum when a provider has a package.

Sort the manifest and exported paths together by ASCII byte order. For each path and its raw contents, prefix each byte sequence with its four-byte unsigned length in big-endian order. Hash the concatenation with SHA-256. Thus a changed manifest requires a new pin. Exclude the enclosing directory. Only allow regular files with portable relative names. Reject links, traversal, device names, case collisions, unlisted files and file and directory conflicts. Bound path depth, file count, file size, total bytes and the number of releases before accepting the graph.

Visit exact roots and dependencies in stable order. Keep a visiting path for cycles and the first path for a version conflict. Store direct edges and roots so a diamond needs one installed copy. A release must match its approved identity and digest. Do not accept changed content for the same release on update. Exact pins require deliberate upgrades but make conflicts reproducible.

### BND-2. Publish a complete snapshot

Keep the selection and publisher directories outside the installed files. Use a separate `.mission-control/standards.lock.json` with roots, nodes, dependency edges, approved origins and pinned content. Derive snapshot paths from verified digests under `.mission-control/standards/`. Include a digest for each declared file. Verify the graph and file list on read. Treat the workspace lock as consumer-controlled input reviewed in version control. A hash alone cannot authenticate a publisher.

Stage immutable copies before replacing the lock with a same-directory rename. Keep the previous snapshots. The lock is the single activation point. A failed write can leave unused files that no reader selects. A retry verifies a complete existing copy before reuse. Never replace edited content. Validate the workspace parent folders and create the local dictionary folder on explicit installation. A repeat install can restore an absent dictionary folder from a checkout with the committed lock and snapshots. Neither a check nor a repeat install follows source locations. Do not touch the embedded factory lock.

Write a managed `.gitattributes` in the standards folder with `* -text` before publishing a snapshot. Refuse conflicting attributes. Do not permit hidden names in payloads. The rule keeps both LF and CRLF bytes when Git checks out the files with line ending conversion. The lock is a single JSON line without a final newline.

### VOC-1. Preserve each definition and origin

In both projects, `mission-control dictionary show` and the server use the [same vocabulary](specs/app/data-dictionary/spec.md). Feed only verified vocabulary exports to the existing folder and RDF reader. Verify the actual text used for parsing. An invalid snapshot yields a diagnostic. Give each bundle a stable graph identifier and show its release and source in the read-only bundle graph. Keep authoring and formatting local. Preserve explicit mappings in project files. Diagnose incompatible definitions of the same IRI with both origins. Keep both IRIs visible for an ambiguous label.

Add intrinsic `mc:SourceCode` and `mc:Capability` classes. The second describes a product outcome. An OpenSpec capability still groups requirements. Publish the seven trial concepts under stable governance IRIs. The repository's existing Reviewer role describes an independent review role. The shared Reviewer concept describes a person or agent assigned to a specific artifact at a workflow stage or step. The assignment alone gives no approval authority. Keep the role IRI intact. No trial local file exists on the starting revision. Leave the catalog mappings to wave 5.

Resolve relative RDF references against `https://mission-control.local/files/standards/<publisher>/<name>/<export-path>`. Keep the release, snapshot digest and host path out of the base. An edit to a guide can change the release digest without renaming the terms.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Copies use disk space. | Keep old snapshots for rollback. Bound each import and leave cleanup to the owner. |
| A live directory can change. | Hash and install the same bytes. Inspect does not activate them. |
| Two operators update together. | Admit one writer at a time. Readers use the lock they opened. |
| A package contains unrelated RDF. | Pass only declared vocabulary paths to the reader. |

## Migration Plan

Try the governance selection in fresh MoonBit and Scala 3 projects. Commit the active lock and its snapshots for offline checkout. Restore the prior lock to roll back. Remove the lock to opt out. Leave local dictionary files and legacy factory files in place.
