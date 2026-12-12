# SDD framework fixtures

Small projects of five spec-driven development (SDD) frameworks. Each one describes the same bookmarks feature in the same state, so that a test can compare what Mission Control finds in each. The acceptance suite `tests/sdd-acceptance/` reads them. The requirements are in the capability `intent/sdd-frameworks`.

## Layout

```text
tests/sdd-fixtures/
  <framework>/
    workspace/                 the root of the fixture project
    expected-projection.md     the target of a future adapter (not for OpenSpec)
```

A test reads only `workspace/`. Each file about a fixture is outside `workspace/`.

## The feature

| Behavior | State | OpenSpec | Superpowers | BMAD v6 | LID | Spec Kit |
| --- | --- | --- | --- | --- | --- | --- |
| save | done | main spec | plan task 1 (done) | `FR1`, Story 1.1 | `BKMK-SAVE-001` | `001` `FR-001` |
| duplicate | done | main spec | plan task 2 (done) | `FR2`, Story 1.1 | `BKMK-SAVE-002` | `001` `FR-002` |
| list | done | main spec | plan task 3 (done) | `FR3`, Story 1.2 | `BKMK-LIST-001` | `001` `FR-003` |
| remove | open | change `add-bookmark-removal` | spec + plan task 4 (open) | `FR4`, Story 1.3 | `BKMK-DEL-001` | `002` `FR-001` |

## Sources and versions

| Fixture | Version | Sources of the layout | License of the framework |
| --- | --- | --- | --- |
| `openspec/` | OpenSpec 2.3.0, the CLI that `.config/mise/config.toml` pins | [Fission-AI/OpenSpec README](https://github.com/Fission-AI/OpenSpec) | MIT |
| `superpowers/` | obra/superpowers brainstorming and writing-plans layout (verified 2026-12) | [`obra/superpowers`](https://github.com/obra/superpowers) brainstorming (`docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md`) and writing-plans (`docs/superpowers/plans/YYYY-MM-DD-<feature-name>.md`) skills | MIT |
| `bmad-v6/` | BMAD Method v6.2.2, layout still read by v6.12 | [`src/core-skills/module.yaml`](https://github.com/bmad-code-org/BMAD-METHOD/blob/V6.12/src/core-skills/module.yaml) and [`src/bmm-skills/module.yaml`](https://github.com/bmad-code-org/BMAD-METHOD/blob/V6.12/src/bmm-skills/module.yaml) at `V6.12`; the workflows `bmad-create-prd`, `bmad-create-architecture`, `bmad-create-epics-and-stories`, `bmad-sprint-planning` and `bmad-create-story` and `tools/cli/installers/lib/core/manifest-generator.js` at [`v6.2.2`](https://github.com/bmad-code-org/BMAD-METHOD/tree/v6.2.2) | MIT |
| `lid/` | Linked-Intent Development, commit `64b2b6f0` of 2026-11-27 | [README](https://github.com/jszmajda/lid), `docs/decisions/spec-file-placement.md`, `docs/intent/extensions/extensions-specs.md`, `plugins/arrow-maintenance/skills/arrow-maintenance/references/index-schema.md` and `plugins/linked-intent-dev/skills/linked-intent-dev/references/lld-templates.md` | MIT |
| `spec-kit/` | GitHub Spec Kit 1.5.0 of 2026-12-09 | [`templates/spec-template.md`, `plan-template.md`, `tasks-template.md`](https://github.com/github/spec-kit/tree/v1.5.0/templates), `templates/commands/constitution.md`, `scripts/bash/create-new-feature.sh`, `docs/how-to/persisting-specs.md` | MIT |

The design of the change `add-sdd-fixtures` lists the fact that each source gives.

## Rules for a change

- The content is original. A fixture uses the folder layout, the file names, the headings and the keys of its framework, and no sentence from its templates or documentation.
- A fixture holds the files that carry intent. It leaves out the tool files of a framework, such as agent definitions, prompts, scripts and templates.
- No fixture has an `AGENTS.md`, a `CLAUDE.md` or a different agent instruction file. A coding agent in this repository reads such a file as an instruction.
- All four fixtures describe the same feature in the same state. A change of the feature changes all four, and the feature files of `tests/sdd-acceptance/` in the same commit.
- A new layout of a framework is a new folder, such as `bmad-v7/`. The old folder stays while projects use its layout.
