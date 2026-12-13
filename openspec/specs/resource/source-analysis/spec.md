# resource/source-analysis Specification

## Purpose

Let authorized analysis providers report relationships among source resources, symbols and their uses across files, packages and repositories.

## Requirements

### Requirement: Source resource and range
WHEN a workspace analyzes source, the system SHALL identify each file as a resource and bind each observation to its repository, revision, content fingerprint, language, location and source range.

#### Scenario: Move of a helper
- **WHEN** an existing resource binding resolves to a renamed file
- **THEN** its identity is retained and the observation links to the path and range for the analyzed revision

### Requirement: Analysis scope
WHEN a provider analyzes a change, the host SHALL supply only permitted base and candidate resources and approved comparison sources and record their identities, exclusions, targets and coverage.

#### Scenario: Another repository
- **WHEN** a product spans three repositories and permission covers two
- **THEN** only the two permitted snapshots enter the comparison and the report indicates the scope limit without exposing private source

### Requirement: Interchangeable providers
WHEN a consumer selects an authorized WebAssembly or native executable provider, the host SHALL verify its contract version, enforce its configured limits and record its identity, version, inputs, evidence references and diagnostics in the same result format.

#### Scenario: Two languages
- **WHEN** MoonBit and Scala providers identify a local symbol, its callers and a public candidate
- **THEN** the same consumer can read the relationships, source ranges and target restrictions from both results

#### Scenario: Untrusted executable
- **WHEN** a bundle declares a native executable without a matching host permit
- **THEN** the host records an unavailable provider and starts no process

### Requirement: Incomplete evidence
IF a provider fails, times out, returns invalid output or lacks a requested capability, THEN the host SHALL mark the affected evidence incomplete, retain valid independent observations and report the reason and affected scope.

#### Scenario: Cross-package reference lookup fails
- **WHEN** a provider resolves definitions but fails to enumerate references
- **THEN** the result contains the definitions, identifies incomplete reference coverage and makes no claim of zero callers

#### Scenario: Invalid provider reference
- **WHEN** a provider cites an unknown symbol or a range beyond the source
- **THEN** the host discards that reply and preserves the evidence from other providers

#### Scenario: Excluded content
- **WHEN** the user marks generated files and test fixtures as excluded
- **THEN** providers receive no text of those files and the report states the exclusions
