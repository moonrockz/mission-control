# Design

## Context

See [proposal.md](proposal.md) for why this change exists.

In `apps/web`, `workspace_row` currently renders `workspace.name` on Line 2 of each sidebar workspace card, which displays noisy hash directory names for automated Git worktrees (`t3-6e30a9f7-a11b64b40a8019fb`). Meanwhile, `sidebar_header` and the mobile top bar display plain `"Mission Control"` text without the Moonrockz Flight Director icon or any brand customization, and appearance toggling requires opening Settings and navigating to the Appearance tab.

`pkgs/server/pages.mbt` already embeds the Flight Director icon as a `data:image/png;base64,...` `<link rel="icon">` element and serves a strict Content Security Policy that allows `img-src data:`.

## Goals / Non-Goals

**Goals:**
- Replace raw worktree folder names on Line 2 of present sidebar workspace cards with active preview context and compact telemetry counts derived from `MockupWorkspace` (updating live when findings are resolved in Review or items advance in Plan/Build).
- Model configurable brand identity (`BrandConfig`, `BrandMark`, `BrandTitle`, `BrandMonogram`, `BrandEmoji`, `BrandImageUrl`) as strict immutable domain types with smart constructors, safe `data:image/` validation, and lossless `localStorage` round-tripping.
- Surface the brand mark and display title in the sidebar header and mobile top bar with click-through to `Settings -> Appearance & Branding`, plus a compact top-bar appearance cycle button (`System -> Light -> Dark`).
- Maintain WCAG AA (`>= 4.5:1`) contrast across all three color schemes and both light/dark appearances.

**Non-Goals:**
- Server-side persistence of branding or real `WorkspaceSummary` RPC telemetry (deferred to `workspace-sources` and `intent`).
- Changing the server CSP policy or adding external image URL fetching (custom uploads stay strictly local `data:image/` URIs).

## Decisions

```mermaid
flowchart LR
  Storage["localStorage (brand + scheme + appearance)"] --> Parse["BrandConfig::of_stored (strict parse, safe fallback)"]
  Parse --> Model["Model.brand & Model.appearance"]
  Model --> Header["Sidebar Header & Mobile Top Bar (Brand Emblem + Title)"]
  Header -->|click| Settings["Settings: Appearance & Branding"]
  Model --> TopBar["Top Bar Quick Appearance Toggle"]
  Mockup["MockupWorkspace::summary()"] --> Card["Sidebar Workspace Card Line 2 (Active Context + Counts)"]
```

### SB-1. Preview `WorkspaceSummary` projection on sidebar workspace cards

**Choice:** Add a pure `WorkspaceSummary` value struct returned by `MockupWorkspace::summary()` containing:
- `active_item_title : String` (selected workflow item title, e.g. `mask-card-numbers-in-logs`)
- `in_flight : Int32` (non-archived workflow item count)
- `open_warnings : Int32` (total open review findings across items)
- `mounted_sources : Int32` (preview mounted knowledge/dictionary source count)

In `workspace_row`:
- When `workspace.folder` is `Present`, Line 2 renders `active_item_title` (truncated with ellipsis) on the left and compact glyph+count telemetry pills on the right (in-flight stack icon, amber warning icon when `open_warnings > 0`, and mount link icon when `mounted_sources > 0`).
- When `workspace.folder` is `Missing`, Line 2 displays `Folder not found` in `--mc-bad-fg`.
- The button `title` tooltip preserves `\{workspace.name} — \{workspace.path}` so users can inspect the exact worktree directory on hover.

**Alternative considered:** Leaving workspace cards as single-line rows until server `WorkspaceSummary` lands. Rejected because showing active change context and live warning counts matches the locked Minimal Card Tree prototype and gives immediate feedback when normalizing terms or resolving gates.

### SB-2. Strict domain model for configurable brand identity

**Choice:** Define immutable, parsed domain types in `apps/web/shell_types.mbt`:
- `BrandTitle`: trimmed non-empty display title (1..=40 characters, no control chars); invalid or empty input falls back to `"Mission Control"`.
- `BrandMonogram`: 1..=3 uppercase ASCII alphanumeric characters (e.g. `"MC"`, `"AC"`).
- `BrandEmoji`: 1..=8 trimmed non-control characters for a concise symbol/emoji mark (e.g. `"🚀"`).
- `BrandImageUrl`: accepts only safe raster/SVG data URIs (`data:image/png;base64,`, `data:image/jpeg;base64,`, `data:image/webp;base64,`, `data:image/gif;base64,`) up to 131,072 characters (rejecting `http:`, `javascript:`, `data:image/svg+xml` script vectors, and oversized payloads).
- `BrandMark`: closed enum `Moonrockz | Monogram(BrandMonogram) | Emoji(BrandEmoji) | CustomImage(BrandImageUrl)`.
- `BrandConfig`: `{ mark : BrandMark, title : BrandTitle }` serialized via JSON (`ToJson` / `FromJson` or tagged string format) under `localStorage` key `mission-control-brand` with total fallback to `BrandConfig::default()`.

For `BrandMark::Moonrockz`, the browser reads the server-embedded PNG data URI from `<link rel="icon">` (falling back to a crisp inline Flight Director SVG if absent). Custom image upload reads a local file via `FileReader.readAsDataURL` in a thin JS FFI helper and validates through `BrandImageUrl::parse` in pure MoonBit.

**Alternative considered:** Storing arbitrary CSS/image URLs or raw SVG strings. Rejected because `pkgs/server/pages.mbt` enforces `img-src data:` and restricting uploads to raster `data:image/` URIs eliminates XSS and CSP violations completely.

### SB-3. Brand mark click-through and top-bar appearance toggle

**Choice:**
- Render the brand emblem + title in `sidebar_header` (and the mobile `.mc-top` bar) as a clean button (`aria-label="Customize appearance and branding"`) that dispatches `Msg::OpenSettingsTab(Appearance)`. When a custom `BrandConfig` is active, both the desktop sidebar header and mobile top bar reflect it immediately.
- Add a compact icon button in `.mc-shell-bar-right` (next to `Settings`) that cycles `Appearance` (`System -> Light -> Dark -> System`) via `Appearance::next()`, exposing an explicit `aria-label` and `title` (`Appearance: System / Light / Dark`) and persisting through `StoreAppearance`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Existing Playwright selector in `tests/launch-browser/launch.spec.cjs` matches `payments-billing` on the sidebar card text. | Update the worktree card locator to match branch label `feat/billing` plus assert the new Line 2 active context and warning/in-flight telemetry, and verify full `mise run test:browser`. |
| Large uploaded image files could exceed `localStorage` quota. | Enforce a 128 KB cap in `BrandImageUrl::parse` (and reject oversized files before saving) with clear inline feedback in Settings. |
| Custom monogram badge contrast could fail WCAG AA on some schemes. | Style `.mc-brand-monogram` with `background: var(--rui-primary); color: var(--rui-primary-foreground)`, which is already mathematically verified `>= 4.5:1` across all 6 scheme × appearance pairs. |

## Migration Plan

1. Add `BrandConfig` / `BrandMark` / `BrandTitle` / `BrandMonogram` / `BrandEmoji` / `BrandImageUrl` and `WorkspaceSummary` in `apps/web/shell_types.mbt` and `apps/web/mockup.mbt` with unit tests.
2. Wire `Model` state, `localStorage` persistence, `OpenSettingsTab(Appearance)`, and `BrandUpdated` messages in `apps/web/model.mbt` and `apps/web/main.mbt`.
3. Update `apps/web/view.mbt`, `apps/web/view_shell.mbt`, and `apps/web/view_settings.mbt` for Line 2 card telemetry, the brand emblem/title button, quick appearance toggle, and `Appearance & Branding` settings controls.
4. Regenerate `apps/web/pkg.generated.mbti` and `pkgs/server/ui/bundle.mbt`, expand `tests/launch-browser/launch.spec.cjs`, run `lint`, `validate`, `test -- js`, `test:browser`, and `code-review`, then archive in place.
