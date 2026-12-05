# Tasks

## 1. Perspective, navigation, and Data Dictionary / Knowledge Base domain model (`KD-1`, `KD-2`, `KD-3`)

- [ ] 1.1 Extend `Perspective` with `Knowledge` (shortcut `4`, palette entry `Switch to Knowledge`, tablist arrow wrap) and add `KnowledgeView`, `DictFormat`, `NamedGraphFilter`, `KbSourceFilter`, `KbReadMode`, `ConceptLabel`, `ConceptDefinition`, and expanded `ConceptId` in `apps/web/shell_types.mbt`, `apps/web/shortcuts.mbt`, and `apps/web/palette.mbt`; update and add unit tests in `apps/web/shell_types_wbtest.mbt`, `apps/web/palette_wbtest.mbt`, and `apps/web/view_wbtest.mbt`.
- [ ] 1.2 Implement the seeded RDF Data Dictionary (Named Graphs, SKOS hierarchy, SHACL constraints, cross-document backlinks, `Turtle` and `JSON-LD` serializers, local concept creation, and Prose Term Audit normalize/accept actions) and Knowledge Base documents (local + mounted OKF docs, search, link neighborhood) in `apps/web/mockup.mbt`, wire all messages and `NavTarget.knowledge_view` in `apps/web/model.mbt`, add unit tests in `apps/web/mockup_wbtest.mbt` and `apps/web/model_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.

## 2. Knowledge perspective UI (`Data Dictionary` & `Knowledge Base`) and Review jump (`KD-4`)

- [ ] 2.1 Create `apps/web/view_knowledge.mbt` rendering the 3-pane `Data Dictionary` workbench (Named Graph selector, search, SKOS concept tree, `+ Add local concept` form, `Structured | Turtle | JSON-LD` inspector, backlinks to Review, and live Prose Term Audit companion) and `Knowledge Base` browser (source filter, search, `Preview | Source` reader with clickable inline terms, and Link Neighborhood), wire `Knowledge` tab, `knowledge_view_switch`, and Review Concept Peek's `Open in Dictionary` button in `apps/web/view_shell.mbt`, add render tests in `apps/web/view_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.

## 3. Bundle, browser tests, review, and archive

- [ ] 3.1 Run `mise run format`, `mise exec -- moon info apps/web --target js`, and `mise run web:bundle` to update `apps/web/pkg.generated.mbti` and `pkgs/server/ui/bundle.mbt`, and verify `mise run lint` and `mise run validate` pass.
- [ ] 3.2 Expand `tests/launch-browser/launch.spec.cjs` to cover switching to `Knowledge` (`4`), filtering and inspecting Data Dictionary concepts (`Turtle`/`JSON-LD`), adding a local concept, jumping from Review Concept Peek to Dictionary, resolving Prose Term Audit items, and browsing Knowledge Base documents, and verify `mise run test -- js` and `mise run test:browser` pass.
