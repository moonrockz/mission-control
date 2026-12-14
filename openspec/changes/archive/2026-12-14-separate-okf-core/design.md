# Design

## Context

A pure document can have no frontmatter. Today the public profile trait
also exposes resource classifiers, and validation rules expose scoring
types. Even optional profile arguments make these dependencies mandatory.

## Goals / Non-Goals

Keep one representation of documents and bundles and preserve analysis
results. Accept a breaking source migration. Keep the existing file formats,
OKF versions, dictionary meanings and package repository. No compatibility
facade in the format module may pull the integrations back in.

## Decisions

### OKF-1. Keep format operations independent (Owner)

A reader loads two Markdown files from a DocumentSet, resolves their link
and edits a title. These operations need only format types, Markdown,
YAML and the standard library. Keep the edit package in OKF. Keep the
existing meaning of a register as a typed view over records. Use explicit
format inputs for derived metadata, asset selection, extra relations and
reference fields. With no inputs the reader gets the ordinary OKF behavior.

### KB-1. Apply profiles in the knowledge module (Owner)

When one file is an OpenSpec proposal, the knowledge module selects the
profiles and supplies those inputs to the same loader and graph builder.
It owns validation, scoring and resource views. An incremental update must
use the same conventions as initial loading. A failed profile definition
still produces a diagnostic. Move stores and their conformance fixtures with
the integration callers so even target-specific I/O stays outside OKF.

### PKG-1. Publish the dependency first (Call)

Use one workspace version. Check the format import list in package validation,
and compile consumers on all supported targets. A standalone consumer and
existing laws test the import graph and actual behavior. A proof of a
function cannot establish module resolution, so no new proof is planned.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A downstream consumer imports the old classifiers | Document replacements and migrate the server, CLI and test callers together. |
| An adapter changes metadata or links | Exercise incremental loading, registers, references and graph tests alongside existing profile suites. |
| A workspace hides a missing module | Check the publication lists, the desktop workspace and a separate format consumer. |

## Migration Plan

Ship both modules in a coordinated breaking release. Switch imports as a unit.
To roll back, restore the previous module set and consumer imports together.
The documents and persisted stores need no rewrite.
