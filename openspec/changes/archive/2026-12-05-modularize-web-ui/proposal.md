# Proposal

## Why

`apps/web/` currently holds more than 28,700 lines of MoonBit code in one flat package, mixing pure domain state, theme tokens, inline SVG path strings, diagram engines, and JavaScript FFI across eleven files. That layout prevents package-level purity enforcement, duplicates vector paths across views (for example, raw `icon("M15 18l-6-6 6-6")` calls repeated across six files), and leaves coding agents without structured Rabbita and `rui` UI design guidance.

## What Changes

- **BREAKING** (for external MoonBit consumers that import symbols directly from the root `moonrockz/mission-control-web` package): Split `apps/web/` into cohesive sub-packages with a strict acyclic dependency graph:
  - Pure leaf and shared packages (`theme`, `assets`, `diagrams`, `ui`, `reconnect`, `state`) free of browser JavaScript FFI and network transport imports.
  - Pure feature and shell view packages (`plan`, `build`, `review`, `knowledge`, `settings`, `chrome`) emitting typed messages and callbacks.
  - Dedicated imperative boundary packages (`connection` for SignalR and Proton RPC, `browser` for DOM, storage, CodeMirror, keyboard shortcuts, and JS FFI) wired together by a thin root executable entrypoint (`apps/web`).
  - Preserve the single bundled browser script output (`_build/js/release/build/moonrockz/mission-control-web/mission-control-web.js` and `pkgs/server/ui/bundle.mbt`) for `mise run web:bundle`, the server, and the desktop shell.
- Formalize reusable SVG assets in `apps/web/assets`: replace all raw inline path strings with typed icon, size, and brand mark constructors, require explicit decorative or accessible-label semantics, and provide an embedded Moonrockz vector emblem fallback when no raster page icon is available.
- Add `apps/web/AGENTS.md` to document the sub-package layout, purity boundaries, reusable component and SVG asset conventions, verification commands, and progressive-disclosure links.
- Add a canonical progressive-disclosure UI design skill (`.agents/skills/ui-design/SKILL.md` with on-demand reference guides for Rabbita/`rui` patterns, focus and accessibility, and SVG/CSS styling) that routes visual craft to `.agents/skills/frontend-design/SKILL.md`, and register thin `ui-designer` agent and `ui-design` skill wrappers across all supported agent tools and root `AGENTS.md`.
- **Out of scope**: Visual redesign of existing screens, new server RPC endpoints or contract changes in `pkgs/contracts`, changes to `pkgs/server` runtime logic (other than regenerating `pkgs/server/ui/bundle.mbt`), removal of mockup preview data, or edits to the vendored `.agents/skills/frontend-design/SKILL.md` file.

## Capabilities

### New Capabilities

- `tooling/ui-design-agent`: Canonical progressive-disclosure UI design skill, Rabbita/`rui` reference guides, local web UI package guide (`apps/web/AGENTS.md`), and cross-tool `ui-designer` agent registration.

### Modified Capabilities

- `app/ui`: Require reusable vector icon assets with explicit accessibility semantics, a built-in Moonrockz vector emblem fallback, and strict separation between pure UI sub-packages and browser/network boundary sub-packages while keeping bundle parity.

## Tracking

Implementation tasks are tracked in `tasks.md`. Beads (`bd`) issue IDs will be linked to each task group once implementation starts.

## Impact

- **Published modules affected**: `moonrockz/mission-control-web` (`apps/web`). No other published module changes its public API; `pkgs/server/ui/bundle.mbt` is regenerated from `apps/web` by `mise run web:bundle` without changing `moonrockz/mission-control-server`'s public API.
- **Tests and validation**: `apps/web/*` unit tests, property-based laws for web domain/asset invariants, `tests/launch-browser` Playwright checks, `mise run validate:packages`, and `mise run validate:web-bundle`.
- **Documentation and agent tooling**: `apps/web/AGENTS.md`, `apps/web/README.md`, `docs/guides/product-layout.md`, root `AGENTS.md`, `.agents/skills/ui-design/`, and thin tool wrappers under `.claude/`, `.codex/`, `.cursor/`, `.gemini/`, `.github/`, `.grok/`, and `.opencode/`.
