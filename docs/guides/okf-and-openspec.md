---
title: OKF and OpenSpec
summary: Validate knowledge bundles with OKF v0.3, check EARS requirements and share OpenSpec schemas across repositories.
order: 4
---
# OKF and OpenSpec

Mission Control combines structured Markdown (`moonrockz/mdc`), EARS requirement
parsing (`moonrockz/ears`), Open Knowledge Format bundles (`moonrockz/okf`) and
portable OpenSpec extensions (`moonrockz/openspec-ext`).

## Knowledge and specification stack

The pure core layers stack cleanly without hidden I/O:

```mermaid
flowchart LR
  MDC[moonrockz/mdc] --> EARS[moonrockz/ears]
  MDC --> OKF[moonrockz/okf]
  EARS --> OKF
  OKF --> OpenSpecProfile[okf/openspec profile]
```

- **MDC** parses YAML frontmatter alongside a cmark document and exposes
  immutable cursors, visitors, folds and bottom-up reduction.
- **EARS** parses requirement sentences such as
  `WHEN <trigger>, the <system> SHALL <response>` and reports typed diagnostics
  such as [`LexiconError`](api:moonrockz/ears#LexiconError).
- **OKF** models OKF v0.3 bundles (with v0.2 compatibility), graph links,
  queries, validation rules and edits, keeping storage behind async provider
  traits.
- **OpenSpec profile** (`moonrockz/okf/openspec`) adapts an `openspec/` tree
  into an OKF bundle and checks requirement sentences against EARS rules.
  `openspec-requirement-no-shall` (default weight `12`) and
  `openspec-requirement-no-scenario` (default weight `8`) score each
  requirement part in main specifications and in `ADDED` and `MODIFIED`
  sections of spec deltas.
- **OpenSpec quality rule set** (`openspec-quality`, opt-in via `kb.use` or
  `--use openspec-quality`, and included by default in server scoring) checks
  structural completeness on non-archived OpenSpec documents:
  - `openspec-document-too-short` (`warning`, weight `15`): fewer than three
    lines of text.
  - `openspec-document-no-summary` (`warning`, weight `8`): no paragraph of
    prose.
  - `openspec-spec-no-requirements` (`error`, weight `25`): spec delta with no
    requirement, no rename, and no incomplete rename.
  - `openspec-tasks-no-items` (`warning`, weight `20`): tasks document with no
    checklist item.
  `openspec-quality` is separate from `openspec_checks`, so `kb validate` with
  `openspec` alone reports only the archive-time and EARS checks.

## Shared OpenSpec `html-design` extension

`apps/openspec-ext` owns the portable `html-design` schema and templates, and
`apps/tools` ships the standalone `mission-control-tools` binary for consumer
repositories.

Mission Control writes its own designs in Markdown with the
`mission-control` schema in `openspec/schemas/`. It keeps an installed copy of
the bundle as a test fixture in `tests/openspec-ext-fixtures/`. Run the tasks
through `mise`:

```shell
mise run openspec:check    # verify the fixture and its ownership lock
mise run openspec:install  # refresh the managed files of the fixture
mise run openspec:setup    # check the mission-control schema and regenerate agent skills
```

> [!TIP]
> Consumer repositories pin `mission-control-tools` through `mise` from
> `tools-vX.Y.Z` GitHub releases. See [apps/tools/README.md](../../apps/tools/README.md)
> for the full consumer installation and migration guide.
