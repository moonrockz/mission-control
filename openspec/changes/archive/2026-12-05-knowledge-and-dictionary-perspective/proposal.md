# Proposal: Knowledge and Data Dictionary Perspective

## Why

Consolidating the workspace shell into `Plan`, `Build`, and `Review` narrowed RDF Data Dictionaries down to a passive **Concept Peek** card inside **Review** and left no dedicated surface for browsing, searching, auditing, or authoring dictionary concepts and OKF knowledge base documents. Teams need a first-class way to inspect Named Graphs, SKOS concept hierarchies, SHACL constraints, Prose Term Audits, RDF serializations (`Turtle`, `JSON-LD`), and local plus mounted OKF documents directly inside the unified shell.

## What Changes

- **4th top-bar perspective (`Plan 1 | Build 2 | Review 3 | Knowledge 4`):** Extend `Perspective` with `Knowledge`, wired into the top-bar WAI-ARIA tablist (`ArrowLeft`/`ArrowRight`/`Home`/`End`), plain-key shortcut `4`, Back/Forward `NavHistory`, and the `Find…` command palette.
- **Knowledge view switch (`Data Dictionary | Knowledge Base`):** Add `KnowledgeView` in the project strip (matching `Plan`'s `Board | State Machine | BPMN 2.0` switch) with accessible `aria-pressed` semantics and history tracking.
- **Data Dictionary workbench (`apps/web/view_knowledge.mbt`, `apps/web/mockup.mbt`):**
  - Named Graph filter (`All Graphs`, mounted read-only `<urn:acme:pci:v2>`, local writable `<urn:mc:local:payments>`), live search filter, SKOS concept tree/list with `Active`/`Deprecated` status badges, and an inline `+ Add local concept` form validated by pure smart constructors.
  - Concept inspector with `Structured | Turtle | JSON-LD` format switch, IRI, graph provenance, SKOS `prefLabel`/`altLabel`/`definition`, clickable `broader`/`narrower`/`related` concept navigation, SHACL constraints, and cross-document backlinks that jump directly to the referenced item/document in **Review**.
  - Live **Prose Term Audit** companion showing deprecated synonym warnings (`CC# -> Credit Card Number`, synced live with Plan, Build, Review, and sidebar card counts) and unlinked prose term detections with one-click **Accept link**.
- **Knowledge Base browser:** Source filter (`All Sources`, `Local OKF`, `Mounted RO`), search filter, document reader (`Preview | Source`) with clickable inline dictionary term mentions jumping straight to that concept in **Data Dictionary**, and a **Link Neighborhood** companion showing outgoing links and backlinks.
- **Review integration:** Add an `"Open in Dictionary"` action inside Review's **Concept Peek** card that switches to `Knowledge → Data Dictionary` focused on the active concept.

## Capabilities

### New Capabilities

_(none — extends existing `app/workspace-shell` capability)_

### Modified Capabilities

- `app/workspace-shell`: Extend `Activity perspectives` to include `Knowledge` (`4`), extend `Review perspective reader` with jump-to-dictionary from Concept Peek, and add `Knowledge perspective workbench` covering Data Dictionary and Knowledge Base views.

## Impact

- **Code:** `apps/web/` (`shell_types.mbt`, `shortcuts.mbt`, `palette.mbt`, `mockup.mbt`, `model.mbt`, `view_shell.mbt`, new `view_knowledge.mbt`, `view.mbt`, `pkg.generated.mbti`, whitebox tests), regenerated `pkgs/server/ui/bundle.mbt`.
- **Tests:** Unit tests in `apps/web/*_wbtest.mbt` and Playwright browser tests in `tests/launch-browser/launch.spec.cjs`.
- **Published modules / wire contracts:** None (local preview data behind `apps/web/mockup.mbt`, clearly marked by the existing `Mockup` status bar chip).
