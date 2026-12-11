# Proposal

## Why

A user of a delivery workflow cannot see what a stage needs and what it makes. The server knows four preset names (`valid_workflow_presets` in `pkgs/server/core/scorecards.mbt`) and one fixed chain of stages for all of them (`next_stage_for`). The `State Contract` panel of the `Plan` view shows `Required Inputs` and `Expected Outputs` from fixed demonstration text (`apps/web/state/mockup.mbt`), not from the work of the project.

A workflow must be data that a team can read, change and check, and it must not be bound to OpenSpec. This change makes a workflow an OKF pack with a contract for each stage, and shows the contract of a stage with the status of each artifact. Example: for the live change `add-status` in the stage `propose`, the panel shows that `Proposal` is present and that `Task list` is missing.

This is the first change of the campaign `delivery-visibility`.

## What Changes

- Add the pure package `moonrockz/okf/workflows` for workflow packs:
  - A workflow pack is a YAML file with the key `workflow`. It has stages, transitions, a score floor and tests. Each stage has a contract: the artifact kinds that it requires and the artifact kinds that it produces, each with an optional producer.
  - An artifact kind is an IRI. A pack names a kind by its local name in `https://mission-control.local/ns/artifact-kind#` or by a full IRI.
  - The library merges three layers: the preset, the policy root and the workspace. The workspace layer can only make a workflow stricter, unless the base or the policy root marks an item as overridable. Each item of the result keeps the steps that set it, so a user can see why a kind is required.
  - A pack of the workspace cannot take the name of a built-in pack, of a pack of the policy root, or of the workflow that the policy root selects. The library drops such a pack and reports a problem.
  - The library gives a status to each kind of a contract from artifact facts: `present`, `missing`, `stale` or `not tracked`. When an entry has a producer, only a fact of that producer satisfies it.
  - The library gives the effective workflow as an OKF register and as an RDF dataset with the terms of the delivery model of the project data dictionary.
- Ship the presets `openspec-sdlc-v1`, `regulated-bpmn-v1` and `lightweight-rfc-v1` as built-in packs with the stages that the server uses now, and add the built-in pack `lid-v1` for Linked-Intent Development. The packs use only the artifact kinds of the project data dictionary.
- Add two workflow packs for the delivery flows of this repository, the standard flow and the CI-optimized campaign flow, in `.mission-control/workflows/`. `mise run test` runs their tests.
- Replace `valid_workflow_presets` and `next_stage_for` in the server with pack data. `.mission-control/workflow.toml` stays, and its three settings become changes of the workspace layer. The name `custom-file` stays valid.
- Read workflow packs of the workspace from `.mission-control/workflows/*.yaml`, and read the policy of the policy root from the section `workflow` of the committed project configuration.
- **BREAKING** (wire): the reply of `evaluate_workspace_sdlc` and of `save_workspace_workflow` gets the effective workflow, and each item evaluation gets the contract of its stage with a status for each kind. A client of the earlier release cannot decode the new reply.
- Change the `State Contract` panel of the `Plan` view so that it shows the contract and the statuses of the reply for a live workspace. The demonstration data of `lightweight-rfc-v1` gets the stage `verify`, which the server already has for that preset.

Out of scope, each for a later change of the campaign:

- `add-delivery-artifact-views`: the views across work items for pending work, for work that a user waits on, and the overview of artifacts with their producers.
- `add-delivery-fact-adapters`: adapters that state artifact facts from GitHub, from CI and from the situation ledger, and the placement of a work item in a stage from facts.
- `add-workflow-viewers-and-editor`: the source, structured, visual and effective views of a workflow, and an editor that edits by intent, shows a contract as a sentence, previews a change against real work items, shows the limits of each layer and reports a problem in the terms of the domain.
- `add-workflow-diagram-import`: the import of Mermaid and BPMN diagrams as views, with the function `convert to definition`.
- `add-workflow-shacl-export`: the export of the contracts as SHACL shapes.
- Gates that a pack selects for one transition. The gate policy `mc.gates` stays the gate of each transition.
- A match of an artifact kind with a broader or a narrower kind of the SKOS scheme. A kind matches only the same IRI.

## Capabilities

### New Capabilities

- `okf/workflow-packs`: the workflow pack format, the stage contracts, the merge of the layers with its steps, the status of a contract from artifact facts, and the register and RDF forms of an effective workflow.

### Modified Capabilities

- `app/scorecards-and-sdlc`: the server makes the effective workflow from packs and layers, evaluates the contract of the stage of each live intent item, and the `Plan` view shows the contract with its statuses. The saved workflow settings become the workspace layer.
- `contracts/commands`: the `WorkspaceSdlc` reply has the effective workflow and the contract of each item.
- `tooling/software-factory`: the repository has one workflow pack for each of its two delivery flows, and `mise run test` runs their tests.

## Tracking

GitHub issue [#141](https://github.com/moonrockz/mission-control/issues/141) tracks the campaign `delivery-visibility`. Beads tracks the implementation tasks. Make the issue of the change with `bd` when the work starts, and link it here.

## Impact

- Published modules: `moonrockz/okf` (new package `moonrockz/okf/workflows`, new import of `moonrockz/rdf`), `moonrockz/mission-control-contracts` (wire types), `moonrockz/mission-control-server` (evaluation, reads, cache key), `moonrockz/mission-control-web` (`Plan` view). No new module, and no change to `moon.work`.
- Wire: `WorkspaceSdlc` and `WireItemEvaluation` get new required fields. The server and the UI are in one release, and the UI shows the notice of the requirement `Reply that the UI cannot decode` for a reply of a different release.
- Files of a workspace: new optional folder `.mission-control/workflows/`, and new optional section `workflow` in the committed project configuration. `.mission-control/workflow.toml` keeps its form.
- This repository: new files `.mission-control/workflows/standard-flow.yaml`, `.mission-control/workflows/ci-optimized-campaign-flow.yaml` and `.mission-control/workflow.toml`.
- Generated files: `pkgs/server/ui/bundle.mbt`, from `mise run web:bundle`.
- Documentation: `docs/guides/web-ui.md`, a new guide for workflow packs, and the README of `pkgs/okf/workflows`.
- CI: the change has code, so its pull request gets a full run.
