# Tasks

## 1. Domain types for workspace card summary and configurable branding (`SB-1`, `SB-2`)

- [x] 1.1 Add `WorkspaceSummary` and `MockupWorkspace::summary()` in `apps/web/mockup.mbt` exposing the active workflow item title, in-flight count, open warning count, and mounted source count, add unit tests in `apps/web/mockup_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.
- [ ] 1.2 Add `BrandTitle`, `BrandMonogram`, `BrandEmoji`, `BrandImageUrl`, `BrandMark`, `BrandConfig` (with strict `data:image/` raster parsing, size cap, and `localStorage` encode/decode) plus `Appearance::next()` in `apps/web/shell_types.mbt`, wire `Model.brand`, `OpenSettingsTab`, `BrandTitleChanged`, `BrandMarkChosen`, `BrandImageSelected`, and `BrandReset` in `apps/web/model.mbt` and `apps/web/main.mbt`, add unit tests in `apps/web/shell_types_wbtest.mbt` and `apps/web/model_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.

## 2. UI rendering for Line 2 telemetry, brand mark, quick appearance toggle, and Settings (`SB-1`, `SB-3`)

- [ ] 2.1 Update `workspace_row` in `apps/web/view.mbt` to display `WorkspaceSummary` active context and compact inline telemetry glyphs on Line 2 for present workspaces (hiding raw worktree hash folder names while keeping `name — path` in the tooltip), render the configurable brand emblem and title button in the sidebar header and mobile top bar, add the top-bar quick appearance cycle button in `apps/web/view_shell.mbt`, add `Appearance & Branding` controls (Moonrockz, Monogram, Emoji, Custom Image upload, Display Title, Reset) in `apps/web/view_settings.mbt`, add unit tests in `apps/web/view_wbtest.mbt`, and verify with `mise exec -- moon test apps/web --target js`.

## 3. Bundle, browser tests, code review, and archive

- [ ] 3.1 Run `mise run format`, `mise exec -- moon info apps/web --target js`, and `mise run web:bundle` to update `apps/web/pkg.generated.mbti` and `pkgs/server/ui/bundle.mbt`, and verify `mise run lint` and `mise run validate` pass.
- [ ] 3.2 Update and expand `tests/launch-browser/launch.spec.cjs` to cover sidebar card Line 2 summary telemetry, quick top-bar appearance cycling, and brand mark + title customization persisted across reload, and verify `mise run test -- js` and `mise run test:browser` pass.
