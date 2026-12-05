# Proposal: Sidebar Workspace Summary and Configurable Branding

## Why

Two high-value pieces from the earlier workspace shell prototypes are still missing or noisy in the live UI:

1. **Sidebar workspace card Line 2 shows raw folder names:** For T3 and automated Git worktrees, the folder basename (`t3-6e30a9f7-a11b64b40a8019fb`) is opaque hash noise rather than useful workspace context. The original Minimal Card Tree prototype showed each workspace's active change context and compact telemetry counts (`in flight`, `warnings`, `mounts`) on Line 2.
2. **No configurable brand emblem or title, and theme controls sit two clicks deep:** The sidebar header currently displays plain `"Mission Control"` text with no Flight Director emblem and no way for teams to personalize their instance with a custom monogram, emoji, uploaded image, or display title. Users also have to navigate into **Settings → Appearance & Theme** to toggle light/dark mode.

## What Changes

- **Sidebar workspace card Line 2 (`apps/web/view.mbt`, `apps/web/mockup.mbt`):** Replace the worktree folder basename on Line 2 of present sidebar workspace cards with the active preview context (selected workflow item title) and compact inline telemetry counters (in-flight items, open warnings, mounted sources), while keeping `Folder not found` for missing workspaces and preserving `name — path` in the tooltip and header strip.
- **Configurable Brand Identity (`apps/web/shell_types.mbt`, `apps/web/model.mbt`, `apps/web/view.mbt`, `apps/web/view_settings.mbt`):** Add typed `BrandMark` (`Moonrockz | Monogram(BrandMonogram) | Emoji(BrandEmoji) | CustomImage(BrandImageUrl)`) and `BrandTitle` smart constructors persisted in `localStorage`. Render the brand emblem and title in the sidebar header and mobile top bar, clicking through to **Settings → Appearance & Branding** where users can choose Moonrockz, Monogram, Emoji, or Custom Image upload and edit the display title (with a one-click Reset to default).
- **Quick Appearance toggle (`apps/web/view_shell.mbt`):** Add a compact appearance cycle control (`System` / `Light` / `Dark`) in the top bar next to Settings so users can switch light and dark appearance in one click without losing the full Appearance & Branding controls in Settings.

## Capabilities

### New Capabilities

_(none — extends existing `app/workspace-shell` and `app/ui` capabilities)_

### Modified Capabilities

- `app/workspace-shell`: Update `Live workspace switching` so sidebar workspace cards show active preview context and compact telemetry counts on Line 2 instead of raw worktree folder names.
- `app/ui`: Extend `Light and dark` with a quick top-bar appearance toggle and add `Configurable brand identity` for the sidebar/mobile brand emblem and display title persisted in browser storage.

## Impact

- **Code:** `apps/web/` (`shell_types.mbt`, `mockup.mbt`, `model.mbt`, `view.mbt`, `view_shell.mbt`, `view_settings.mbt`, `pkg.generated.mbti`, and whitebox tests), regenerated `pkgs/server/ui/bundle.mbt`.
- **Tests:** Unit tests in `apps/web/*_wbtest.mbt` and Playwright browser tests in `tests/launch-browser/launch.spec.cjs`.
- **Published modules / wire contracts:** None. Uses the existing page icon `data:image/png` link and existing `img-src data:` CSP policy in `pkgs/server/pages.mbt`.
