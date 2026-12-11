# `moonrockz/intent`

Pure, four-target (`wasm`, `wasm-gc`, `js`, `native`) canonical intent and reading packet domain model for Mission Control.

Unifies specification-driven changes, workflow artifacts, requirements with their changes, task checklists, and diagnostics across adapters (`openspec`, `bmad`, or custom SDD adapters) through the open `IntentAdapter` trait and deterministic `compose_projections` combiner.

## Requirements specifications

The model uses the terms of no one framework. A document that states requirements has the role `RequirementsSpecification`, with a `SpecificationBaseline`:

| Baseline | Meaning | OpenSpec file |
| --- | --- | --- |
| `Proposed` | A change proposes the specification | `openspec/changes/<change>/specs/<capability>/spec.md` |
| `Current` | The specification is accepted | `openspec/specs/<capability>/spec.md` |

A `Requirement` has a title, a text, scenarios and an optional `RequirementChange`: `Added`, `Modified`, `Removed` or `Renamed(from~)`. The change is absent when the document states none, as for each requirement of a current specification.

```moonbit nocheck
let role = ArtifactRole::RequirementsSpecification(Proposed)
let renamed = Requirement(
  change=Renamed(from=IntentTitle("Minimum score")),
  title=IntentTitle("Score floor"),
  text="",
)
```
