# app/repo-factory-setup Specification

## Purpose

Let users inspect, preview, and install Mission Control's factory skills, agent wrappers, language profile, optional OpenSpec schema, and `.gitattributes` LF rules into a registered repository from both the Web UI setup checklist and `mission-control setup`, using one shared offline bundle engine and a workspace-bound, digest-verified review-before-write contract.

## ADDED Requirements

### Requirement: Repository skills and factory inspection

WHEN a client opens or refreshes guided setup for a selected repository workspace, the server SHALL inspect the workspace's `.config/factory.lock.json`, `openspec/extensions.lock.json`, `.gitattributes`, and managed file health without writing any file, and SHALL report the current agents, profile, optional OpenSpec schema, and detected setup problems.

#### Scenario: Uninitialized repository inspection

- **WHEN** a user selects a registered repository that has no `.config/factory.lock.json` and no `openspec/extensions.lock.json`
- **THEN** setup reports no installed factory lock, reports no OpenSpec extension lock, and writes no files to the checkout

#### Scenario: Existing factory setup inspection

- **WHEN** a user opens setup on a repository installed with `--agents claude,codex --profile moonbit` and one missing managed file
- **THEN** setup reports the locked selection (`claude`, `codex`, `moonbit`) and surfaces the missing file problem before any write

### Requirement: Preview before writing repository factory files

WHEN a user selects agent tools, a language profile (`moonbit`, `scala3-sbt-kyo`, or `custom`), an optional OpenSpec schema (`moonrockz-design` or `html-design`), and `.gitattributes` LF rule updates in setup, the server SHALL compute and return a workspace-bound, digest-identified review preview listing every file to create, update, or delete, plus any refusal or warning, without modifying the checkout.

#### Scenario: Clean repository preview

- **WHEN** a user previews installing agents `claude,codex`, profile `moonbit`, and OpenSpec schema `moonrockz-design` in a clean repository
- **THEN** the preview carries the workspace target and a deterministic preview digest, lists the canonical skill files, Claude wrappers, `.agents/factory/profile.md`, `.agents/factory/SOFTWARE_FACTORY.template.md`, `.config/factory.lock.json`, the OpenSpec schema files, `openspec/extensions.lock.json`, `openspec/config.yaml`, and `.gitattributes` LF entries, and leaves the checkout unchanged

#### Scenario: Preview refuses local edits without writing

- **WHEN** a user previews installing over a repository containing a locally edited managed skill file
- **THEN** the preview reports the local-edit refusal naming the file path and writes no file

### Requirement: Apply reviewed repository factory setup

WHEN a user confirms a reviewed repository factory setup in either the Web UI or `mission-control setup`, the server SHALL verify the explicit workspace target and recomputed preview digest across factory, OpenSpec, and `.gitattributes` before any write, SHALL install files with LF line endings and atomic lock commits, SHALL optionally run `openspec init` for only the selected agents with captured output and a bounded timeout, and SHALL clear the `factory` skip entry.

#### Scenario: Confirm and apply from CLI and Web UI

- **WHEN** a user confirms a reviewed preview for agents `claude,codex`, profile `moonbit`, and OpenSpec schema `moonrockz-design`
- **THEN** the server verifies the workspace target and preview digest, writes all managed files with LF line endings, commits `.config/factory.lock.json` and `openspec/extensions.lock.json` last, appends missing LF rules to `.gitattributes`, and reports healthy setup

#### Scenario: Checkout changes between preview and apply are refused

- **WHEN** a managed file or `.gitattributes` changes on disk after preview and before apply
- **THEN** the server refuses apply because the preview digest changed and writes no files to the checkout

#### Scenario: Preflight refusal across bundles prevents partial writes

- **WHEN** a user applies both factory bundle and OpenSpec schema and OpenSpec or `.gitattributes` hits a refusal (such as a local edit or symlink)
- **THEN** the server refuses before writing any factory, OpenSpec, or `.gitattributes` file

#### Scenario: Optional openspec init degrades cleanly when CLI is absent or fails

- **WHEN** a user requests OpenSpec core skill generation and `openspec` is absent, unsupported, times out, or exits non-zero
- **THEN** the managed factory bundle, OpenSpec schema, lock files, and `.gitattributes` rules remain installed, and the report includes a clear non-fatal notice explaining how to run `openspec init` later

### Requirement: Accessible Web UI and CLI parity for Skills and factory step

WHILE guided setup is open in Home or running in `mission-control setup`, the system SHALL include a skippable `Skills & factory` step, SHALL allow selecting agents, language profile, and optional OpenSpec schema, SHALL require preview review before writing checkout files, and SHALL support keyboard navigation and visible focus in the Web UI.

#### Scenario: Skip Skills and factory step

- **WHEN** a user skips the `Skills & factory` step in the Web UI or CLI
- **THEN** setup records `factory` as skipped for that project, writes no checkout files, and allows resuming the step later from either client

#### Scenario: Repository required before factory setup

- **WHEN** a user opens the `Skills & factory` step before selecting a repository checkout
- **THEN** setup directs the user to choose a repository first and disables apply actions
