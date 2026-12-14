# okf/module-boundary Specification

## Purpose

Let a library consumer load and edit OKF bundles without installing the application policy engine or host adapters.

## Requirements

### Requirement: Independent OKF format module

WHEN a consumer installs only the OKF module, the module SHALL expose portable document, bundle, link graph, query and editing APIs without knowledge, resource, scoring, policy, workflow or host dependencies.

#### Scenario: Standalone reader
- **WHEN** a consumer loads a bundle of two linked Markdown documents on any supported target
- **THEN** the consumer can follow the link and edit the bundle without a profile or a store

#### Scenario: Dependency regression
- **WHEN** a developer adds an integration dependency to the format module
- **THEN** package validation fails and identifies the dependency

### Requirement: Knowledge integrations

WHEN an application uses profiles, storage, views, scoring or workflow conventions, the knowledge module SHALL supply the integrations using the same OKF format values and preserve existing results.

#### Scenario: Profile-aware analysis
- **WHEN** a caller applies the OpenSpec profile to documents without frontmatter
- **THEN** the profile supplies metadata and relations and the application obtains the same findings and scores

#### Scenario: Updated document
- **WHEN** a store provides changed documents and a caller updates a bundle with a profile
- **THEN** the result agrees with loading the changed documents again with the same profile

### Requirement: Published module order

WHEN the release builds the publication list, the release tooling SHALL put the OKF format module before the knowledge module and both before their consumers.

#### Scenario: Release and local workspace
- **WHEN** the server and CLI import both modules
- **THEN** their manifests resolve the shared version and the desktop workspace resolves the server dependencies
