# Proposal

## Why

An OKF reader currently needs the dependencies of Mission Control classifiers,
rule packs and scoring even when it only reads a document and follows a link.
A format consumer must be able to install a small independent library.

## What Changes

**BREAKING** Keep the format and editing API in `moonrockz/okf`. Move profile
assembly, validation rules, resource views, classifiers, scoring, packs,
OpenSpec, workflows, product authoring, reviews and store adapters to
`moonrockz/mission-control-knowledge`. Update all in-tree consumers together.
Check the module boundary and release order in automation.

## Capabilities

### New Capabilities

- `okf/module-boundary` defines the independent format and integration imports.

### Modified Capabilities

- `okf/openspec` names the integration package for OpenSpec projection.
- `okf/product` names the integration package for product authoring.
- `tooling/ci` follows the moved filesystem store in the Windows smoke tests.

## Tracking

Use the implementation groups in tasks.md.

## Impact

Published modules affected are `moonrockz/okf`, `moonrockz/mission-control-knowledge`,
`moonrockz/mission-control-server` and `moonrockz/mission-control-cli`. Migrate
tests, workspaces, release tooling and guides. No repository move, RDF
extraction, data conversion, policy changes or publication belong to this work.
