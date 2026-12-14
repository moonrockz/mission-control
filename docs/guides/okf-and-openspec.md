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

The knowledge module combines the format and requirement parsers.

```mermaid
flowchart LR
  MDC[moonrockz/mdc] --> EARS[moonrockz/ears]
  MDC --> OKF[moonrockz/okf]
  EARS --> Knowledge[moonrockz/mission-control-knowledge]
  OKF --> Knowledge
  Knowledge --> OpenSpecProfile[OpenSpec profile]
```

- **MDC** parses YAML frontmatter alongside a cmark document and exposes
  immutable cursors, visitors, folds and bottom-up reduction.
- **EARS** parses requirement sentences such as
  `WHEN <trigger>, the <system> SHALL <response>` and reports typed diagnostics
  such as [`LexiconError`](api:moonrockz/ears#LexiconError).
- **OKF** models OKF v0.3 bundles (with v0.2 compatibility), graph links,
  queries and edits.
- **Knowledge** supplies profiles, validation, scoring and storage. See the
  [migration guide](../../pkgs/knowledge/README.md) for import changes.
- **OpenSpec profile** (`moonrockz/mission-control-knowledge/openspec`) adapts an `openspec/` tree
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

## One reader for OpenSpec files

Mission Control reads every OpenSpec specification, spec delta, task list, and
native OpenSpec concept through one pipeline:

```mermaid
flowchart LR
  MD[Markdown provider] --> CLS[Built-in OpenSpec classifiers]
  CLS --> VIEW[ResourceView]
  VIEW --> PROJ["SpecModel::of_view / task_groups_of_view"]
  PROJ --> CLI[kb validate]
  PROJ --> SRV[Server intent & scorecards]
  VIEW --> UI[Review cards]
```

The built-in OpenSpec classifier pack attaches facts to the outline parts and
text ranges with the built-in origin, including two built-in Rego classifiers:

- `openspec-renames`
  (`in: { type: Requirements Specification, baseline: proposed }`): pairs
  `- FROM:` and `- TO:` lines inside `## RENAMED Requirements` sections
  (ignoring letter case) and marks them with `rename-from` and `rename-to` range
  facts, skipping fenced and indented code blocks.
- `openspec-tasks` (`in: { type: Tasks }`): marks `- [ ]` and `* [ ]` checklist
  lines with `task-done` and `task-text` range facts (counting each Unicode code
  point as one character and skipping code blocks). `task_groups_of_view` parses
  the optional leading `TaskNumber` up to the first space or tab and groups
  tasks under the preceding level-2 section.

Projections (`SpecModel::of_view`, `task_groups_of_view`,
`native_requirement_of_view`, `native_scenario_of_view`) read only facts trusted
by `BuiltIn`, so classifiers in workspace or bundle rule packs cannot alter
OpenSpec structured content.

## Requirements specifications, baselines and changes

OpenSpec has two specification files: the main specification of a capability
and the spec delta of a change. Mission Control gives the two files one type,
`Requirements Specification`, and states the difference with facts:

| Fact | About | Values | Meaning |
| --- | --- | --- | --- |
| `type` | The document | `Requirements Specification` | A main specification or a spec delta |
| `baseline` | The document | `current`, `proposed` | `current` for a main specification, `proposed` for a spec delta |
| `requirement-change` | A requirement part | `added`, `modified`, `removed` | The delta section that holds the requirement |

- The profile derives `type` and `baseline` from the path of the file, so an
  `openspec/` tree needs no edit.
- A spec delta of an archived change keeps `baseline: proposed` and has
  `state: archived`.
- The built-in classifier `openspec-requirement-change` gives
  `requirement-change` with the built-in origin, and only in a spec delta. A
  requirement of a main specification has no such fact, also below a heading
  such as `## MODIFIED Requirements`. A requirement outside each delta section
  has no such fact.
- The fact has no value for a rename. A rename is a pair of `FROM:` and `TO:`
  lines, and the `rename-from` and `rename-to` facts mark it.

Select the documents of one baseline with the `baseline` key, in a rule and in
a classifier:

```yaml
pack: team-requirements
classify:
  - name: proposed-title
    in: { type: Requirements Specification, baseline: proposed }
    match: { kind: section, level: 1, title: "{name}" }
    assert: { type: Proposed Title }
rules:
  - name: proposed-requirement-needs-scenario
    select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }
    parts: { of: { type: Scenario }, min: 1 }
  - name: current-requirement-needs-scenario
    select: { type: Requirements Specification, baseline: current, part: { type: Requirement } }
    parts: { of: { type: Scenario }, min: 1 }
  - name: requirement-needs-scenario
    select: { type: Requirements Specification, part: { type: Requirement } }
    parts: { of: { type: Scenario }, min: 1 }
```

A selector with no `baseline` selects the two baselines.

### Migrate from `Spec Delta` and `Specification`

> [!WARNING]
> Earlier releases gave the types `Spec Delta` and `Specification`. A selector
> with an old type selects nothing after the upgrade, and reports no error.

| File | Old text | New text |
| --- | --- | --- |
| Rule pack selector for spec deltas | `type: Spec Delta` | `type: Requirements Specification` and `baseline: proposed` |
| Rule pack selector for main specifications | `type: Specification` | `type: Requirements Specification` and `baseline: current` |
| Rego rule | `"Spec Delta" in input.resource.facts.type` | `"Requirements Specification" in input.resource.facts.type` and `"proposed" in input.resource.facts.baseline` |
| Frontmatter of a native OKF bundle | `type: Spec Delta` or `type: Specification` | `type: Requirements Specification` with `baseline: proposed` or `baseline: current` |

A selector that replaces only the type now selects the main specifications
also. Add the `baseline` key to keep the old selection. A native concept that
keeps an old type gets an `openspec-invalid-name` finding that names the new
type and the baseline. The export of a native bundle to an `openspec/` tree
stops with an error for such a concept, and for a
`Requirements Specification` concept with no valid `baseline`. The error
names the file, the key and its value.

### Intended differences from the removed line parsers

| Text | Direct call of the old parser | Old public profile (`kb validate`) | View projection |
| --- | --- | --- | --- |
| A rename line in a fenced code block of a `RENAMED` section | A rename line | Not a rename line | Not a rename line |
| A rename line in an indented code block of a `RENAMED` section | A rename line | A rename line | Not a rename line |
| A task line in a fenced code block | A task | No task | No task |
| A task line in an indented code block | A task | A task | No task |
| `# Appendix` after `## ADDED Requirements` and before `### Requirement: Save` | `Save` in `ADDED` | `Save` in `ADDED` | `Appendix` ends the delta section; `Save` is in no delta section |
| `FROM:` and `TO:` on two sides of a level-1 heading | One rename | One rename | One incomplete rename for `FROM:`, nothing for `TO:` |
| `- [😀] ab`, an emoji in the check box | No task | No task | A task that is not done |
| `- [ ]😀`, one emoji after the check box | A task with text `😀` | A task with text `😀` | No task |
| `- [ ] 1.1`, a tab and `Task` | No number; text keeps `1.1` and tab | Same | Number `1.1` and text `Task` |
| `### Notes` after requirement text, then `Keep this.` and a scenario | Requirement keeps `### Notes` and the scenario | Same | `Notes` ends the requirement; the scenario belongs to `Notes` |
| `### Scenario: x` in an indented code block | Not read | Finding of `openspec-scenario-heading` | No finding |

### Results that change for Plan, Build, and Review

The server OpenSpec adapter projects intent items from the same `ResourceView`
projections that `kb validate` and Review cards use, so counts and cards agree:

| Text | Before | After |
| --- | --- | --- |
| `## added requirements` in a different letter case | Not read | Read |
| `### Requirement:` below another level-2 heading or before the first one | Not read | Read, with no change |
| `### Requirement:` with no name | Card titled `Requirement` | No card and not counted; validation reports it |
| A requirement heading or task line in a fenced code block | Read | Not read |
| `- WHEN ...` with no `**` marks | Read | Not read |
| `- **when** ...` in lower case, and `- **GIVEN** ...` | Not read | Read as a WHEN clause |
| Two `- **WHEN**` items in one scenario | Joined with a space | Joined with ` AND ` |
| `* [x] 2.1 ...` and `- [~] 2.2 ...` | Not a task | Read as tasks (the second is not done) |
| `- [ ] 1. Write the docs` | Code `1.` | Empty code; label keeps `1.` |
| A spec delta with only renames | `EmptySpec` diagnostic | No `EmptySpec` diagnostic |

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
