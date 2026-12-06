# app/bundle-discovery Specification

## Purpose

Find the knowledge bundles of a workspace, in its tree and in its knowledge base mounts, with a set of discovery strategies, and report each bundle with its kind and the strategies that found it.

```text
Workspace /code/payments
  +-- glossary/            folder bundle   found by: declared
  +-- notes/index.md       folder bundle   found by: legacy        (no okf_version)
  +-- kb/finance/index.md  OKF 0.3 bundle  found by: okf-scan
  +-- mount org-kb (/org/kb, knowledge base)
        +-- (root)         folder bundle   found by: declared      (the mount declares it)
        +-- bundles/fx/    OKF 0.3 bundle  found by: okf-scan
```

## Requirements

### Requirement: Pluggable discovery strategies
The server SHALL find knowledge bundles by running each enabled discovery strategy of an ordered strategy list in each discovery scope. The server SHALL use the workspace root and the root of each available mount with the knowledge base role as the discovery scopes. IF the strategy list has two strategies with the same identifier, THEN the server SHALL refuse the list.

#### Scenario: Built-in strategies in order
- **WHEN** the server starts with the default strategy list
- **THEN** the list has the strategies `declared`, `okf-scan` and `legacy`, in this order

#### Scenario: Duplicate strategy identifier refused
- **WHEN** a caller builds a strategy list with two strategies whose identifier is `okf-scan`
- **THEN** the construction raises an error that names `okf-scan`

### Requirement: Declared bundle roots
WHEN a Project or Local configuration file declares `[workspace.bundles.<name>]` with a `path`, the `declared` strategy SHALL report that workspace folder as a bundle, also when the folder has no `index.md`. IF the entry is in a System or User configuration file, or IF the path is not a valid relative tree path, THEN the server SHALL refuse the entry and SHALL add a problem that names the entry, the origin file and the reason.

#### Scenario: Declared folder without index
- **WHEN** the repository `mission-control.toml` declares `[workspace.bundles.glossary]` with `path = "glossary"` and `glossary/` has no `index.md`
- **THEN** the workspace source list has a folder bundle at `glossary` found by `declared`

#### Scenario: Absolute declared path refused
- **WHEN** a configuration file declares `[workspace.bundles.org]` with `path = "/org/kb"`
- **THEN** the workspace source list has no bundle for `org` and has a problem that names `org`, the origin file and the reason

#### Scenario: Declared root in user configuration refused
- **WHEN** the user `mission-control.toml` declares `[workspace.bundles.notes]` with `path = "notes"`
- **THEN** the workspace source list has no bundle for that entry and has a problem that names `notes`, the user configuration file and the reason

#### Scenario: Declared folder that is missing
- **WHEN** the repository `mission-control.toml` declares `[workspace.bundles.old]` with `path = "old-kb"` and `old-kb/` does not exist
- **THEN** the workspace source list has the bundle `old-kb` with the status `Unavailable` and a reason that says the folder is missing

### Requirement: Mount roots are declared bundles
WHEN an available mount has the knowledge base role, the `declared` strategy SHALL report the root of that mount as a bundle in the scope of that mount.

#### Scenario: Mount without index
- **WHEN** the user `mission-control.toml` mounts `/org/kb` as `org-kb` with the knowledge base role and `/org/kb` has no `index.md`
- **THEN** the workspace source list has a folder bundle at the root of the `org-kb` mount found by `declared`

### Requirement: OKF scan
WHILE the OKF scan is enabled, the `okf-scan` strategy SHALL report each folder in the scope, at each depth, whose `index.md` frontmatter has the key `okf_version`. The strategy SHALL NOT report a folder inside a folder that it reports, and SHALL skip hidden entries, `node_modules`, `_build` and `target`.

#### Scenario: Nested OKF bundles found at depth
- **WHEN** the workspace has `kb/bundles/morphir/morphir-cli/index.md` and `kb/bundles/morphir/morphir-ir/index.md`, each with `okf_version: "0.3"`
- **THEN** the workspace source list has two OKF bundles at those folders found by `okf-scan`

#### Scenario: OKF bundle inside an OKF bundle
- **WHEN** `kb/finance/index.md` and `kb/finance/fx/index.md` both declare `okf_version`
- **THEN** the `okf-scan` strategy reports `kb/finance` and does not report `kb/finance/fx`

### Requirement: Legacy discovery
WHILE the legacy rule is enabled, the `legacy` strategy SHALL report the scope root when it has an `index.md`, and each non-hidden top-level folder of the scope, up to 64 folders, that has an `index.md`. WHILE the scope is the workspace root, the `legacy` strategy SHALL skip the `openspec` folder.

#### Scenario: Older bundle without okf_version
- **WHEN** the workspace has `notes/index.md` without `okf_version`
- **THEN** the workspace source list has a folder bundle at `notes` found by `legacy`

### Requirement: Discovery configuration
WHEN a configuration file sets `okf-scan = false` or `legacy = false` in `[workspace.discovery]`, the server SHALL NOT run that strategy. WHEN no configuration file sets a key, the server SHALL run that strategy. The `declared` strategy SHALL always run.

#### Scenario: Legacy rule turned off
- **WHEN** the repository `mission-control.toml` sets `legacy = false` in `[workspace.discovery]` and the workspace has `notes/index.md` without `okf_version`
- **THEN** the workspace source list has no bundle at `notes`

### Requirement: Bundle kind from folder content
WHEN the server reports a bundle, the server SHALL set its kind from the `index.md` of the bundle folder. IF the `index.md` frontmatter has `okf_version`, THEN the kind SHALL be an OKF bundle with that version. Otherwise, the kind SHALL be a folder bundle. The strategy that found the bundle SHALL NOT change its kind.

#### Scenario: Declared folder with an OKF index
- **WHEN** the repository `mission-control.toml` declares `[workspace.bundles.finance]` with `path = "kb/finance"` and `kb/finance/index.md` declares `okf_version: "0.3"`
- **THEN** the bundle at `kb/finance` has the kind OKF with the version `0.3`

### Requirement: Merged results with strategy provenance
WHEN more than one strategy reports the same folder in the same scope, the server SHALL report one bundle for that folder and SHALL list each strategy that reported it, in strategy list order.

#### Scenario: Folder found by two strategies
- **WHEN** `kb/index.md` declares `okf_version` and both `okf-scan` and `legacy` report `kb`
- **THEN** the workspace source list has one bundle at `kb` with the strategies `okf-scan` and `legacy`

### Requirement: One bundle for each real folder
IF two contained bundles in different scopes have the same real path, THEN the server SHALL report one bundle for that folder, in the scope of the mount, with the strategies of both bundles.

#### Scenario: Project mount over a workspace folder
- **WHEN** the repository `mission-control.toml` mounts `shared/kb` with the knowledge base role and `shared/kb/finance/index.md` declares `okf_version`
- **THEN** the workspace source list has one bundle for `shared/kb/finance`, whose container is the mount, and no bundle for that folder in the workspace container

### Requirement: Discovery problems
IF a strategy reaches a scan limit or cannot read a scope, THEN the server SHALL add a problem that names the strategy, the container and the limit or the reason, and SHALL keep the bundles that the strategy found before the problem.

#### Scenario: Folder limit reached
- **WHEN** the `okf-scan` strategy reaches its folder limit in the workspace scope after it found `kb/finance`
- **THEN** the workspace source list has the bundle `kb/finance` and a problem that names `okf-scan`, the workspace and the limit

### Requirement: Bundle identity and containment
The server SHALL give each bundle a deterministic source identifier from the workspace identifier, the container and the location of the bundle in the container. IF the real path of a bundle folder is outside the real path of its scope root, THEN the server SHALL report the bundle with the status `EscapesContainer` and its lexical location only. The server SHALL NOT read files in a folder whose real path is outside the real path of its scope root.

#### Scenario: Stable bundle identifier
- **WHEN** a client requests the workspace sources two times for a workspace with the bundle `kb/finance`
- **THEN** the two replies give the same source identifier for `kb/finance`

#### Scenario: Symbolic link out of the workspace
- **WHEN** the repository `mission-control.toml` declares `[workspace.bundles.linked]` with `path = "kb/linked"` and `kb/linked` is a symbolic link to `/etc`
- **THEN** the workspace source list reports `kb/linked` with the status `EscapesContainer` and no resolved path, and the server reads no file in `/etc`

#### Scenario: OKF scan does not follow a link out of the workspace
- **WHEN** `kb/linked` is a symbolic link to a folder outside the workspace whose `index.md` declares `okf_version`
- **THEN** the `okf-scan` strategy reads no file in that folder and reports no bundle at `kb/linked`
