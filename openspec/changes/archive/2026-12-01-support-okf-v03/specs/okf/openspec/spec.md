# Delta for okf/openspec

## ADDED Requirements

### Requirement: Preserve OpenSpec dot-files
WHEN a caller loads, imports or exports an OpenSpec tree under OKF v0.3 dot-path exclusion, the OpenSpec profile SHALL opt `.openspec.yaml` files into bundle assets so that change metadata survives round trips.

#### Scenario: Change metadata survives dot-path exclusion
- **WHEN** an OpenSpec tree contains `changes/fix-ids/.openspec.yaml` and a caller runs import and export with default v0.3 options
- **THEN** the imported bundle and exported tree both retain `changes/fix-ids/.openspec.yaml`

## MODIFIED Requirements

### Requirement: Import from OpenSpec
The library SHALL import an `openspec/` tree into an edit plan that creates a native OKF bundle with one concept for each specification, change, proposal, design and task list, with a root `index.md` declaring `okf_version: "0.3"` and a `log.md`.

#### Scenario: Import plan
- **WHEN** a caller imports a tree with two specifications and one change
- **THEN** the plan creates concepts for both specifications and the change, a root `index.md` with `okf_version: "0.3"`, and a `log.md`
