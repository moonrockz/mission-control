# Tasks

## 1. Private Telescope consumer (`apps/site`)

- [x] 1.1 Create `apps/site` (`moonrockz/mission-control-site`, `private = true`) on `moonrockz/telescope@0.6.0` and `bobzhang/beautiful_mermaid@0.2.0`, add `./apps/site` to `moon.work`, and implement portable typed CLI argument parsing in `apps/site/policy/`.
- [x] 1.2 Implement native `mermaid` and `layers` fence providers (`apps/site/providers/`), git-aware source policy and API-index adapter (`apps/site/runtime/`), and executable entrypoint (`apps/site/driver/`).
- [x] 1.3 Implement versioned release discovery and assembly (`apps/site/assemble/`) with bounded `ReleaseVersion` and `MinorLine` domain types and unit tests covering overflow, leading zeros, `tools-v*` tags, missing assets, and multi-version assembly.
- [x] 1.4 Add Shiki highlighting (`apps/site/scripts/highlight.ts`), gzip islands budget check (`gzip-size.ts`), Playwright Chromium smoke tests (`browser-test.ts`), and lock dependencies in `apps/site/bun.lock`.

## 2. Site configuration, brand assets, and documentation

- [x] 2.1 Create Moonrockz Mission Control brand originals in `docs/assets/brand/` and deployment icons/mascot in `site/assets/brand/`.
- [x] 2.2 Author `site/site.json`, landing page (`site/pages/index.html`, `site/assets/landing.css`), and initial documentation (`docs/guides/getting-started.md`, `docs/guides/okf-and-openspec.md`, `docs/design/overview.md`, `docs/WRITING_FOR_THE_SITE.md`).

## 3. Task scripts, mise tasks, and GitHub Actions workflows

- [x] 3.1 Add `scripts/site.mbtx`, `scripts/serve-site.mbtx`, `scripts/versions.mbtx minor`, extra asset support in `scripts/release.mbtx`, `_site/` cleanup in `scripts/clean.mbtx`, `.gitignore`, `.yamllint.yml`, and mise tasks in `.config/mise/config.toml`.
- [x] 3.2 Add `.github/workflows/site.yml`, `site-build.yml`, and `site-asset.yml`, wire `site` into `ci.yml` (`ci-ok`), and wire `site-asset.yml` and post-release site dispatch into `release.yml`.

## 4. Verification

- [x] 4.1 Verify `mise run build:site -- --main --tree next`, `mise run check:site -- --tree next`, `mise run test:site -- --tree next`, `mise run assemble:site`, `mise run check:site`, `mise run check`, `mise run test:scripts`, and `openspec validate --all --strict`.
