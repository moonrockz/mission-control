# Proposal

## Why

Other Moonrockz MoonBit repositories (`diagrams.mbt` and `moon-lander`) publish static documentation sites to GitHub Pages using `moonrockz/telescope`. Mission Control has no documentation site yet, so users and contributors have to navigate raw repository files to find guides, architecture notes, package documentation, and generated API references. Setting up a Telescope-based GitHub Pages site brings Mission Control in line with the rest of the ecosystem and establishes versioned documentation releases alongside `vX.Y.Z` tags.

## What Changes

- **Private Telescope consumer (`apps/site`)**: Add `moonrockz/mission-control-site` (`private = true`) as a workspace member consuming `moonrockz/telescope@0.6.0` and `bobzhang/beautiful_mermaid@0.2.0`, split into portable CLI parsing (`policy`), native Mermaid/layers fence adapters (`providers`), git source policy and host runner (`runtime`), CLI executable (`driver`), and versioned release site assembly (`assemble`).
- **Dual-theme highlighting and browser smoke tests (`apps/site/scripts/`)**: Add Shiki highlighting (`highlight.ts`), gzip islands budget checking (`gzip-size.ts`), and Playwright Chromium smoke tests (`browser-test.ts`) pinned via `apps/site/package.json` and `apps/site/bun.lock`.
- **Site configuration, landing page, brand assets, and initial docs (`site/`, `docs/`)**: Add `site/site.json`, the scoped landing page (`site/pages/index.html`, `site/assets/landing.css`), Moonrockz Mission Control brand assets (`docs/assets/brand/` originals and `site/assets/brand/` deployment copies), and initial documentation (`docs/guides/getting-started.md`, `docs/guides/okf-and-openspec.md`, `docs/design/overview.md`, `docs/WRITING_FOR_THE_SITE.md`).
- **Task scripts and mise tasks (`scripts/`, `.config/mise/config.toml`)**: Add `scripts/site.mbtx`, `scripts/serve-site.mbtx`, `scripts/versions.mbtx minor`, extra release asset support in `scripts/release.mbtx`, `_site/` cleanup in `scripts/clean.mbtx`, and `build:site`, `check:site`, `test:site`, `assemble:site`, and `dev:site` tasks.
- **CI, release, and GitHub Pages workflows (`.github/workflows/`)**: Add `site.yml`, `site-build.yml`, and `site-asset.yml`; add `site` to `ci.yml` (`ci-ok`); attach `site-<minor>.tar.gz` and trigger `site.yml` from `release.yml`.

### Out of Scope

- Upgrading the workspace MoonBit toolchain from `0.10.22+124d61d05` to `1.0.0-rc1+` or adopting `moonrockz/telescope@0.7.0`.
- Changes to any published MoonBit library API or runtime behavior (`contracts`, `mdc`, `ears`, `okf`, `openspec-ext`, `cli`, `web`, `desktop`, or `tools`).
- Publishing `apps/site` to mooncakes.io.
- Generating `pkgs/okf` API reference pages until upstream `moonrockz/telescope` stops excluding output directories named `openspec` inside `host/paths.mbt`.

## Capabilities

### New Capabilities

- `docs-site`: Build, check, test, assemble, and deploy the Mission Control documentation site to GitHub Pages using Telescope, with typed CLI and release-version policies, source hygiene checks, and multi-version release archives.

### Modified Capabilities

(None.)

## Tracking

Implemented directly for the documentation site setup; no external Beads issue is required.

## Impact

- **Affected published modules**: None. All published modules (`moonrockz/mission-control-contracts`, `moonrockz/mdc`, `moonrockz/ears`, `moonrockz/okf`, `moonrockz/openspec-ext`, `moonrockz/mission-control-cli`, `moonrockz/mission-control-web`, `moonrockz/mission-control-desktop`) and the separately released `moonrockz/mission-control-tools` are unchanged.
- **Unpublished workspace modules**: Adds `apps/site` (`moonrockz/mission-control-site`, `private = true`) to `moon.work`. `policy` builds and tests on `wasm`, `wasm-gc`, `js`, and `native`; native host packages declare `supported_targets = "native"`.
- **Workflows and tooling**: Adds `.github/workflows/site.yml`, `site-build.yml`, and `site-asset.yml`; updates `ci.yml`, `release.yml`, `.config/mise/config.toml`, `.gitignore`, `.yamllint.yml`, and `scripts/`.
