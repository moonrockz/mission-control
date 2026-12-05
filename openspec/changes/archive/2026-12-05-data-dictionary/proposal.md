# Change Proposal: Live RDF Data Dictionary & Prose Term Audit (`data-dictionary`)

## Why

Mission Control now ships the 4-target RDF/SKOS engine (`pkgs/rdf`), live workspace source mounts (`workspace-sources`), and the live OpenSpec intent adapter (`openspec-adapter`), yet the Knowledge → Data Dictionary workbench still relies solely on preview fixtures instead of reading real `.ttl` / `.jsonld` files from in-tree `.mission-control/dictionary/` and read-only mounted org glossaries, persisting new local SKOS concepts to disk, and auditing live OpenSpec prose.

## What Changes

1. **Shared App Contract (`pkgs/contracts/app`)**:
   - Add `dictionary.mbt` defining JSON wire DTOs (`WorkspaceDictionary`, `WireDictionaryGraph`, `WireDictionaryConcept`, `WireTermAuditFinding`, `AddDictionaryConcept`).
   - Add typed server commands `list_workspace_dictionary : Command[WorkspaceRef, WorkspaceDictionary]` and `add_dictionary_concept : Command[AddDictionaryConcept, WorkspaceDictionary]`.
2. **Pure RDF Dictionary Engine (`pkgs/server/core`)**:
   - Add `moonrockz/rdf@0.6.0` to `pkgs/server` and `apps/desktop-host/moon.work`.
   - Implement `inspect_workspace_dictionary` reading `.ttl` and `.jsonld` files from `.mission-control/dictionary/` (`ReadWrite` local graph) and available mounted dictionary sources (`ReadOnly` org graphs), extracting `@rdf.SkosConcept`s, rendering canonical Turtle and JSON-LD per concept, and running live Prose Term Audit across workspace intent documents.
   - Implement pure `merge_local_concept_turtle` validating and merging a new local SKOS concept into canonical Turtle.
3. **Server RPCs (`pkgs/server`)**:
   - Register `list_workspace_dictionary` and `add_dictionary_concept` in `pkgs/server/operations.mbt`, enforcing workspace-confined writes strictly to `.mission-control/dictionary/local.ttl`.
4. **Web UI Live Data Dictionary (`apps/web`)**:
   - Load `list_workspace_dictionary` per active workspace and project live named graphs, concepts, live Turtle/JSON-LD, live Prose Term Audit findings, and real persistent local concept authoring (`add_dictionary_concept`) into Knowledge → Data Dictionary.

## Capabilities

### New Capabilities
- `app/data-dictionary`: Live RDF/SKOS named graph loading across local and mounted sources, persistent local concept creation, and Prose Term Audit against live intent documents.

### Modified Capabilities
- `contracts/commands`: Add `list_workspace_dictionary` and `add_dictionary_concept` to shared app commands.

## Impact

- `pkgs/contracts/app/`: New `dictionary.mbt`, updated `commands.mbt`, `app_test.mbt`.
- `pkgs/server/`: Updated `moon.mod`, `core/moon.pkg`, new `core/dictionary.mbt` + `core/dictionary_test.mbt`, updated `operations.mbt` + `operations_wbtest.mbt`.
- `apps/desktop-host/moon.work`: Add `../../pkgs/rdf`.
- `apps/web/`: Updated `model.mbt`, `view_knowledge.mbt`, `model_wbtest.mbt`, rebuilt `pkgs/server/ui/bundle.mbt`.
- `tests/launch-browser/launch.spec.cjs`: New live Data Dictionary & persistent concept authoring browser test.
