# Spec Delta

## MODIFIED Requirements

### Requirement: Dot-path exclusion
WHEN a caller loads a bundle or discovers bundles under a directory, the library SHALL exclude files and directories whose names start with a dot, unless a profile explicitly opts a path in as an asset. The library SHALL apply this rule only to the names below the root of the bundle or below the directory of the discovery, and SHALL NOT exclude a file because a name of that root or directory, or of a directory above it, starts with a dot.

#### Scenario: Hidden directory in a bundle
- **WHEN** a bundle tree contains `.git/config` and `.github/notes.md` alongside `tables/orders.md`
- **THEN** the loaded bundle contains only `tables/orders.md`, and neither hidden file is a document, an asset or a stray

#### Scenario: Profile opts in a dot-file
- **WHEN** a bundle tree contains `changes/fix/.openspec.yaml` and a profile treats that path as an asset
- **THEN** the loaded bundle includes `changes/fix/.openspec.yaml` in its assets

#### Scenario: Discovery under a dot directory
- **WHEN** a caller discovers bundles under `home/ana/.t3/worktrees/repo`, and `home/ana/.t3/worktrees/repo/docs/index.md` declares `okf_version`
- **THEN** discovery returns the bundle `docs`
