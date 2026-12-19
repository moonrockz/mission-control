# Mission Control docs site

`moonrockz/mission-control-site` is a private native consumer of the published
`moonrockz/telescope@0.6.0` package. Telescope supplies the shell, Smithy palette,
Markdown planner, API pages, search, browser controls, checks, serving and version
assembly. Published Mission Control libraries have no site dependency.

## Consumer packages

| Package | Responsibility | Targets |
| --- | --- | --- |
| `policy` | Typed paths, ports, tree prefixes and CLI commands | all four |
| `providers` | Mermaid SVG and layers fence adapters | native |
| `runtime` | Git source policy, API index links and calls to the shared native host | native |
| `driver` | Build, check and serve executable | native |
| `assemble` | GitHub release selection, downloads and the shared assembly call | native |

`scripts/highlight.ts` adds dual-theme Shiki highlighting and renders unselected
external packages in API signatures as plain text. The source preflight rejects
untested MoonBit examples under `docs/` and drafts in `--main` builds.

The pinned Telescope release omits `/api/` from content-link route resolution.
The landing source uses the `mission-control-route://api-index` compatibility
marker, which `runtime` rewrites to the active tree's `/api/` path and verifies
against the generated `api/index.html`.

`pkgs/knowledge` is published as a package guide (`/docs/packages/knowledge/`), and is
temporarily omitted from `api` in `site/site.json`: Telescope's
`host/paths.mbt` skips any output directory whose basename is `openspec`, which
hides `api/moonrockz/mission-control-knowledge/openspec/` from `@host.check`. Re-add `"pkgs/knowledge"` to
`api` once Telescope scopes its `openspec` exclusion to source roots.

## Build and preview

Run from the repository root:

```shell
mise run build:site
mise run check:site
mise run test:site
mise run dev:site
```

The build writes `_site/`. Preview serves
`http://127.0.0.1:4173/mission-control/` and rebuilds when a site source changes.
Use `mise run dev:site -- --no-watch --port 4175` for a fixed preview on another
port, or `mise run test:site -- --port 4178` if port 4174 is busy.

## Version trees

```shell
mise run build:site -- --main --tree next
mise run check:site -- --tree next
mise run test:site -- --tree next
mise run build:site -- --main --tree 0.3
```

A minor-line build must match the root `moon.mod`. Main lives below `/next/`,
release lines below `/v/<minor>/`, and assembly writes root and `/latest/`
copies. Release discovery skips drafts, prereleases, `tools-v*` tags and lines
below `versions.since`.

### What visitors see at the root

The Site workflow publishes the homepage from main on each deployment. The
assembler puts its styles, scripts, pictures and fonts under `/homepage/`.
The root guides, API, search index and installation links use the latest stable
release. The complete release site, including its original homepage, stays at
`/latest/` and `/v/<minor>/`. With no eligible release, the site shows main
with a pre-release banner.

Use these commands after you build and check the next tree. Assembly reads the
published archives with the GitHub CLI. It only writes local files.

```shell
mise run assemble:site
mise run check:site
mise run test:site
```

The final test opens the root in Chromium. Check that a preview links to its
development guide and that the version selector still opens each version.

## Releases page

The main menu links to `/releases/`. The build renders
`site/pages/releases.html` in the Telescope shell. Assembly publishes that page
and its assets from main alongside the homepage, even when the stable docs
predate the page.

When a reader opens the page, `site/assets/releases.js` reads the public GitHub
releases list. Stable uses published `vX.Y.Z` releases. Insiders and Dev use
numbered builds (`insiders-N` and `dev-N`). The rolling channel indexes and Tools
CLI tags stay out of the history. Publishing under these conventions needs no
page edit or site rebuild.

The summaries show up to two releases per channel, newest first. The
timeline below them shows the same data in reverse publication order. Filtering
the timeline leaves the summaries in place and makes no additional requests.
The history includes failed builds. The installer can select an earlier build.
A build without a check report has unknown status. If JavaScript is disabled or
GitHub limits requests, the page still links to the GitHub releases list.
