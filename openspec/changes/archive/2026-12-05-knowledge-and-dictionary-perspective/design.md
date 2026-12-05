# Design

## Context

See [proposal.md](proposal.md) for why this change exists.

Today `apps/web` exposes three top-bar activity perspectives (`Plan`, `Build`, `Review`) over live `@app.Project` entries and isolated `MockupWorkspace` state (`apps/web/mockup.mbt`). Data dictionary concepts exist only as three static records (`Pan`, `AuditEvent`, `DeprecatedCc`) surfaced passively inside Review's **Concept Peek** panel.

This design restores the full **Data Dictionary** and **Knowledge Base** workbench as the 4th top-bar perspective (`Knowledge`, shortcut `4`), keeping all preview fixtures behind `apps/web/mockup.mbt` and preserving responsive `@container` layout and WCAG AA (`>= 4.5:1`) contrast across all color schemes.

## Goals / Non-Goals

**Goals:**
- Promote `Knowledge` (`4`) as a 4th first-class activity perspective in `Perspective`, `NavTarget`/`NavHistory`, `Shortcut`, `Action`, and the WAI-ARIA tablist.
- Provide a pure, strongly typed Data Dictionary domain model supporting Named Graphs (read-only mounted vs. local writable), SKOS concept hierarchies (`broader`/`narrower`/`related`), SHACL constraints, cross-document backlinks, `Structured | Turtle | JSON-LD` rendering, live Prose Term Audit (`Normalize` + `Accept link`), and validated local concept authoring.
- Provide a Knowledge Base browser inside `Knowledge` supporting `All | Local OKF | Mounted RO` filtering, live search, `Preview | Source` document reading with inline clickable dictionary mentions, and a Link Neighborhood companion.
- Connect Review's Concept Peek to `Knowledge → Data Dictionary` (`Open in Dictionary`) and connect Dictionary backlinks back to `Review`.

**Non-Goals:**
- Server-side RDF/OKF persistence or new RPC contracts (deferred to `workspace-sources` and `kb-and-dictionary`).
- Arbitrary Turtle/RDF file upload or SPARQL query execution in this preview slice.

## Decisions

```mermaid
flowchart LR
  TopBar["Top Bar Tabs: Plan 1 | Build 2 | Review 3 | Knowledge 4"] --> Knowledge["Knowledge Perspective"]
  Knowledge --> Switch["View Switch: Data Dictionary | Knowledge Base"]
  Switch --> Dict["Data Dictionary (Named Graphs + SKOS + SHACL + TTL/JSON-LD + Local Authoring)"]
  Switch --> KB["Knowledge Base (Local/Mounted OKF Docs + Search + Link Neighborhood)"]
  Dict <-->|"Open in Dictionary / Backlink -> Review"| Review["Review Perspective (Concept Peek + Reading Packet)"]
  Dict -->|"Normalize CC# / Accept Link"| LiveState["Shared MockupWorkspace (Plan / Build / Sidebar Warnings)"]
```

### KD-1. Extend `Perspective` with `Knowledge` and track `KnowledgeView` in `NavHistory`

**Choice:**
- Extend `pub(all) enum Perspective` to `Plan | Build | Review | Knowledge`, updating `label()`, `move_tab()`, `tab_id()` (`mc-tab-knowledge`), `Shortcut::of_key` (`"4"` -> `SwitchPerspective(Knowledge)`), and `Action::SetPerspective(Knowledge)` (palette entry `Switch to Knowledge`).
- Add `pub(all) enum KnowledgeView { Dictionary; KnowledgeBase }` (default `Dictionary`) to `Model` and `NavTarget` so Back/Forward traverses `Data Dictionary <-> Knowledge Base` seamlessly alongside `Plan`/`Build`/`Review`.

**Alternative considered:** Putting Data Dictionary as a sub-view inside `Review`. Rejected because Data Dictionaries and Knowledge Bases are project-wide reference and authoring surfaces rather than change-review packets, and separating `Knowledge (4)` keeps both `Review` and `Knowledge` focused and immediately reachable.

### KD-2. Strongly typed RDF Data Dictionary and Prose Term Audit model

**Choice:** Model the dictionary workbench with closed enums and validated value types in `apps/web/shell_types.mbt` and `apps/web/mockup.mbt`:
- `pub(all) enum NamedGraphFilter { AllGraphs; MountedPciGraph; LocalPaymentsGraph }` and `pub(all) enum GraphAccess { ReadOnly; LocalWritable }`.
- `pub(all) enum DictFormat { DictStructured; DictTurtle; DictJsonLd }`.
- `pub(all) enum ConceptStatus { ActiveConcept; DeprecatedConcept(replaced_by~ : ConceptId) }`.
- `pub(all) enum AuditStatus { OpenAudit; ResolvedAudit }` and `pub(all) enum AuditKind { DeprecatedSynonym; UnlinkedMention }`.
- Extend `ConceptId` with additional realistic seeded concepts (`PaymentMethod`, `MaskedPan`, `IdempotencyKey`) plus `LocalConcept(Int32)` for user-authored local concepts added in preview state!
- Validate new local concepts via pure smart constructors (`ConceptLabel::parse` 1..=60 trimmed non-control chars; `ConceptDefinition::parse` 1..=240 chars) and generate a clean RFC-safe local IRI (`https://org.example/local/payments#<slug>`) automatically so invalid or empty concepts can never enter state.
- Derive `Turtle` and `JSON-LD` views purely from the `ConceptCard` record so `Structured`, `Turtle`, and `JSON-LD` always agree.

### KD-3. Strongly typed Knowledge Base browser inside `Knowledge`

**Choice:** Add `KbSourceFilter` (`AllKbSources | LocalOkf | MountedRo`), `KbDocId` (`KbPciRunbook | KbAdrMasking | KbLedgerSpec | KbSddPolicy`), `KbDocKind` (`KbSpec | KbAdr | KbRunbook | KbPolicy`), and `KbReadMode` (`KbPreview | KbSource`).
- Each `KbDocument` stores structured `ReadOnlyArray[ReadOnlyArray[ProseSpan]]` paragraphs (reusing `render_prose_spans`), source lines, trust tier, tags, outgoing `links : ReadOnlyArray[KbDocId]`, and referenced `concepts : ReadOnlyArray[ConceptId]`.
- Clicking any inline dictionary term in a KB document dispatches `OpenConceptInDictionary(concept_id)`, switching directly to `KnowledgeView::Dictionary` with that concept selected!

### KD-4. Shared responsive 3-pane workbench layout and WCAG AA tokens

**Choice:** Reuse `.mc-review-grid` (`@container (max-width: 60rem)` stacking), `.mc-surface-card`, `.mc-seg`, `.mc-code-block`, and accessible `--mc-good-fg` / `--mc-wait-fg` / `--mc-brand-fg` tokens in a dedicated `apps/web/view_knowledge.mbt` module so `view_shell.mbt` stays maintainable and all narrow-screen and contrast guarantees hold automatically.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Adding a 4th tab widens `.mc-persp-switch` in the top bar. | `.mc-shell-bar` already wraps onto two rows via `@container (max-width: 44rem)` on `<main>`; verify 1000 px and narrow widths in Playwright (`tests/launch-browser/launch.spec.cjs`). |
| Existing unit tests in `palette_wbtest.mbt` and `view_wbtest.mbt` assert exact palette action order and tab wrap-around. | Update `palette_wbtest.mbt` and `view_wbtest.mbt` to include `PerspectiveId(Knowledge)` and `Review -> Knowledge -> Plan` wrap-around cleanly. |

## Migration Plan

1. Extend `Perspective`, `KnowledgeView`, `DictFormat`, `NamedGraphFilter`, `KbSourceFilter`, `KbReadMode`, and concept smart constructors in `apps/web/shell_types.mbt`, `apps/web/shortcuts.mbt`, and `apps/web/palette.mbt`.
2. Add the seeded SKOS concepts, Prose Term Audit items, local concept authoring, RDF serializers (`Turtle`/`JSON-LD`), and seeded OKF KB documents in `apps/web/mockup.mbt`.
3. Wire `Model` state, `NavTarget.knowledge_view`, and Knowledge/Dictionary messages in `apps/web/model.mbt`.
4. Implement `apps/web/view_knowledge.mbt` and wire the 4th tab, view switch, and Review `Open in Dictionary` link in `apps/web/view_shell.mbt`.
5. Regenerate `apps/web/pkg.generated.mbti` and `pkgs/server/ui/bundle.mbt`, expand `tests/launch-browser/launch.spec.cjs`, verify `lint`, `validate`, `test -- js`, `test:browser`, review, and archive in place.
