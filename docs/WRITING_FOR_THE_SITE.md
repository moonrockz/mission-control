---
title: Writing for the site
summary: Where site content goes, how to write a page, and how to preview and check it.
---
# Writing for the site

This guide tells you how to add content to the Mission Control docs site. Aim
for clear, direct prose (using ASD-STE100 Simplified Technical English as a
guardrail against filler and AI slop, without forcing it where it would sound
robotic or get in the way of great user documentation). Use short sections, and
mix prose with tables, code and diagrams. Do not write long walls of text.

> [!TIP]
> For document-type blueprints (tutorials, walkthroughs, guides, recipes,
> troubleshooting, manuals, FAQs, and suite indexes), readability budgets, and
> the 100-point scoring rubric, read `.agents/skills/user-docs/SKILL.md` (or
> use the `docs-writer` agent).

## Where content goes

| Content | Location | Route on the site |
| --- | --- | --- |
| User docs | a Markdown file below `docs/` | `/docs/<path>/` |
| Tutorial | a Markdown file below `docs/tutorials/`, with the markup of [Tutorials](#tutorials) | `/docs/tutorials/<name>/` |
| Package guide | the `README.md` or `README.mbt.md` of a package listed in `packages` of `site/site.json` | `/docs/packages/<name>/` |
| Article | a dated file in `site/articles/` | `/articles/<name>/` |
| Landing page | `site/pages/index.html` | `/` |
| Site settings and sidebar | `site/site.json` | none |
| Static deployment assets | `site/assets/` | `/assets/<path>` |

The build reads only these sources. A file below `docs/` is a page. A link from
a page to a file that is not a page goes to the file on GitHub.

The shared site engine is `moonrockz/telescope@0.6.0`. Mission Control supplies
its landing content, scoped landing styles, Mermaid/layers adapters and source
rules. The shared shell supplies the Smithy palette, navigation, search and
theme controls.

## Landing page and brand assets

Edit `site/pages/index.html` for landing content and `site/assets/landing.css`
for its layout. Scope styles below `.mc-home` and use Telescope's existing theme
tokens so the documentation and landing page keep the same light/dark colors.
Use logical routes such as `/docs/`; the build adds the active tree base.

The public homepage updates from main on each Site deployment. Its ordinary
links open the stable guides and API. When you show a feature that has not
shipped, label it as an unreleased preview and link to the guide on next.
Keep the stable instructions available.

The assembler fills the preview comments in the Home and Review pictures when
their files differ from the release. It also links to the new Delivery checks
screen when the release guide still calls it Decision and DRY. Keep these
comments with the pictures and the guide link. If you add an asset, check that
the assembler copies it into the homepage directory.

### Write the story

The page follows one example idea through the stages of the built-in workflow
`product-lifecycle-v1`. Each step has a name, a short heading, the text, the part "What
is checked here" and a record of what Mission Control then knows. Write about what a
person gets, and write out each abbreviation at its first use.

- **The names come from the workflow.** A step has the label of its stage. A gate has its
  own step between its two stages, such as "Ready gate". When the workflow changes, the
  browser test fails until the page agrees.
- **Say what is checked, and do not say more.** List the checks in `<ul class="mc-checks">`.
  When a stage has no check, write that it has "no gate" and what it gives or needs. A stage
  only *lists* its inputs. Do not write that the app shows a missing input: for a kind such
  as code or tests, the app shows `Not tracked`.
- **A step needs a guide.** Put a link with the class `mc-more` in the step, to the
  guide of its feature. When this version has no such guide, or the guide has
  `status: proposed`, use
  `<span class="mc-soon" data-guide="/docs/guides/name/">Not released yet</span>` beside the
  name of the step and no link. The mark names the guide that it waits for. `mise run test:site` checks this.
- **A new app, tool or library** gets a line in the section "Apps, tools and
  libraries". A library also needs its package in `packages` of `site/site.json`. Add
  the guide of a new app or tool to the list in `apps/site/scripts/browser-test.ts`.
- **Colors have a meaning.** Rose is product work, indigo is engineering work, and gold
  is a gate, where a person hands over. Always say it in words too.
- **An address in `srcset` or in a style sheet is relative** to its file, such as
  `assets/front-page/review-light.webp`. The build adds the active tree base only to
  `href` and `src`.

#### Pictures of the app on the landing page

`mise run site:pictures` takes the pictures in `site/assets/front-page/` again, in the
light and the dark theme. It starts the real command with the example projects in
`tests/site-pictures/`, so no picture shows your own work. Run it on Linux or macOS when
the app changes much, look at each picture, and commit them with the change. When the
size of a picture changes, change its `width` and `height` in the page.

### Screenshots in documentation pages

Pages that guide users through the web UI or desktop app should include
orientation screenshots so readers can orient themselves quickly on screen.

- Store shared screenshots under `site/assets/screenshots/` and embed them with
  `![Descriptive alt text](/assets/screenshots/example.png)`. Telescope adds the
  active site base path automatically and checks the file during `check:site`.
- Or place page-specific images beside the Markdown page (for example
  `docs/guides/images/example.png`, **never** under `docs/assets/`, which
  `site/site.json` excludes) and link them with a relative path so they render
  on both GitHub and the site.
- Use example projects, neutral paths, `2x` HiDPI captures (such as `960x560`
  rendered at `1920x1120`), and descriptive alt text. Refresh screenshots when
  the documented UI changes.

For the API index only, use `mission-control-route://api-index` until Telescope
accepts `/api/` in content-link resolution. The native compatibility pass turns
that marker into the active tree's `/api/` link and checks the generated target.
Ordinary API package and item links keep the `api:` syntax described below.

Keep full-size brand originals in `docs/assets/brand/`. Files below
`docs/assets/` are assets, not documentation pages. Deployment copies live in
`site/assets/brand/`, outside that excluded directory. Configure the header and
favicon with `header_logo` and `favicon` in `site/site.json`.

## Front matter

Start each page with front matter between two `---` lines.

```yaml
---
title: Architecture overview
summary: How Mission Control separates its pure core from its shells.
order: 1
---
```

| Key | Use |
| --- | --- |
| `title` | The page title in the sidebar, the tab and search results |
| `summary` | One sentence for search results and the feed |
| `order` | The position of the page in its sidebar group; a lower number comes first |
| `status` | Only `proposed`. The page shows a banner and the sidebar shows a badge. |
| `date`, `authors`, `draft` | For articles |

The build fails on an unknown key.

## The sidebar

The `nav` key of `site/site.json` sets the sidebar groups. Each group has a
label and a list of items. An item is a top-level file or directory below
`docs/`, for example `guides/`, `design/` or `WRITING_FOR_THE_SITE.md`.

```json
"nav": [
  { "group": "Tutorials", "items": ["tutorials/"] },
  { "group": "Guides", "items": ["guides/"] },
  { "group": "Design", "items": ["design/"] },
  { "group": "Packages", "items": ["packages/"] },
  { "group": "Contribute", "items": ["WRITING_FOR_THE_SITE.md"] }
]
```

The build fails when an item matches no page, or when a top-level page or
directory is not in `nav`. When you add a new top-level page, add it to `nav`
in the same pull request.

## Links

Write links as relative paths to the source file, so the same link works on
GitHub and on the site.

| You write | The site shows |
| --- | --- |
| `[Architecture overview](design/overview.md)` | a link to the page route |
| `[Design principles](design/overview.md#design-principles)` | a link to the heading anchor; the build checks that it exists |
| `[README](../README.md)` | a link to the file on GitHub, because it is not a page |
| `[MoonBit](https://docs.moonbitlang.com)` | the same external link |

Example: the [Architecture overview](design/overview.md) explains the layers.

A link to a path that does not exist, or that leaves the repository, fails the
build. Each internal link on the site starts with the site base path. The build
adds it, so do not write `/mission-control/` yourself.

## API links

To link to an API reference page, use a Markdown link with the target
`api:<package path>`. Add `#<item>` to go to an item, or `#<Type>.<method>` to
go to a method.

```text
[`Version`](api:moonrockz/mission-control-contracts#Version)
[`LexiconError`](api:moonrockz/ears#LexiconError)
[the MDC API](api:moonrockz/mdc)
```

This link goes to [`Version`](api:moonrockz/mission-control-contracts#Version).
The build fails when the package has no API page, or when the page has no item
or method with that name. The API pages show the packages of the modules in the
`api` key of `site/site.json`.

## Building blocks

Each building block is plain Markdown. The build turns it into HTML. A page
needs no JavaScript to show a block.

### Diagram

Write a `mermaid` block. The build draws it as an SVG image, so the page loads
no diagram script.

```mermaid
flowchart LR
  Source[Markdown source] --> Build[build:site]
  Build --> Site[Static site]
```

### Layer stack

Write a `layers` block with one `name | detail` line for each layer. The first
line is the top layer.

```layers
Site | Static HTML, SVG diagrams and search index
Telescope | Shared shell, navigation and API renderer
Sources | docs/, package READMEs and moon doc metadata
```

### Callout

Use the GitHub alert syntax (`NOTE`, `TIP`, `IMPORTANT`, `WARNING`, `CAUTION`).

> [!TIP]
> Run `mise run dev:site` to preview your changes locally before you push.

## Tutorials

A tutorial is a page below `docs/tutorials/` that takes a reader from an empty
folder to a working result, step by step. The tutorial suite runs the commands
of each tutorial with the real `mission-control` command on Linux, macOS and
Windows, and compares the output with the page. So a change that makes a
tutorial wrong fails CI. The page "Where to start" (`docs/tutorials/start-here.md`)
is the entry page of the group. It is not a tutorial, and the suite does not
read it.

Run the suite with `mise run test:tutorials`. The task installs the tools of
the tutorials, builds the command and runs each tutorial.

A tutorial follows the tutorial blueprint of the `user-docs` skill
(`.agents/skills/user-docs/references/document-types.md`): the section
`Before you start`, one section for each step with a heading such as
`## Step 1: Make a bundle`, the expected output after each `mission-control`
command, a section `What you learned`, and a section `Next steps`. A build
command of another tool, such as `bun` or `scala-cli`, has no expected output,
because its output changes with the version of the tool: say in the text what
the reader gets, such as the module file and its size.

### Words of a block

The words after the language of a fence tell the suite what to do. The
language stays the first word, so the site and GitHub show the block as
before.

| Words | Kind of block | What the suite does |
| --- | --- | --- |
| `shell` | run block | runs each line as one command |
| `shell norun` | shown only | nothing |
| `shell norun stand-in=<name>:<folder>` | shown only | the stand-in action, see below |
| `powershell norun` | shown only | checks that it agrees with the run block before it, when that block sets a variable |
| `shell exit=<n>` | run block | the last command must exit with `<n>` |
| `<language> file=<path>` | file block | writes the text of the block to the path |
| `<language> stdout` | expected output | compares the standard output of the command before it |
| `<language> stderr` | expected output | compares the standard error of the command before it |
| `<language>` with no word | shown only | nothing |

A block with `file=` is a file block also when its language is `shell`. A
`bash`, `sh`, `console` or `powershell` block needs `norun`. Any other word is
a markup error, and the suite runs no command of that tutorial.

### Before you start

The first section of each tutorial has the heading `Before you start`. It
states the result of the tutorial, names Linux, macOS and Windows, and names
in backticks each program other than `mission-control` that a run block
starts, for example `` `bun` ``. The suite checks this section.

A tutorial starts in an empty folder. A tutorial that continues another one
has this comment after its front matter, and its first section tells the
reader to complete the other tutorial first:

```markdown
<!-- tutorial-run: continues classifier-in-typescript.md -->
```

The suite then runs the two tutorials in one folder, as one chain.

### One command line for each shell

The suite runs a command without a shell. Write each line of a run block so
that a reader can type it in a POSIX shell (Linux, macOS) and in PowerShell
(Windows) with the same result:

- Use `/` in each path. A `\` is a markup error.
- Do not use `|`, `>`, `<`, `;`, `&`, `$`, `*` or a backtick outside double
  quotes. Put a word with spaces in double quotes.
- Use `mkdir <folder>` only for a new folder whose parent exists, and
  `cd <folder>` only for a folder that exists. A flag such as `-p` is a markup
  error. The current folder stays the same for the next blocks.
- A line that starts with `#` is a comment.

A run block can set a variable for one command, in the POSIX form. Then give
the PowerShell form in a `powershell norun` block after it, with the variable,
the command and the removal of the variable. Say which shell each block is
for:

````markdown
In a POSIX shell (Linux, macOS):

```shell
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate docs
```

In PowerShell (Windows):

```powershell norun
$env:MISSION_CONTROL__EXTENSIONS__PROJECT = "allow"
mission-control kb validate docs
Remove-Item Env:MISSION_CONTROL__EXTENSIONS__PROJECT
```
````

The suite fails the tutorial when the PowerShell block is absent or does not
agree with the run block.

### Expected output

A `stdout` or `stderr` block belongs to the run block before it. That run
block must have one command, and no other run block or file block can be
between them. The suite changes each CRLF to LF, removes the spaces at the
end of each line and the empty lines at the end, and on Windows changes each
`\` of the output to `/`. Then:

- A line that is only `...` matches zero or more lines.
- A `...` in a longer line matches zero or more characters.
- Each other line must be equal.

Use `...` only for a version, a digest, a time or a path of the machine. Show
each other line as the command prints it, so a change of the output fails the
tutorial. Do not show the output of a tool other than `mission-control`,
because it changes with each version of the tool.

### Stand-ins

A block that downloads a kit from a release has the words
`norun stand-in=<name>:<folder>`. The suite does not run it. It copies the kit
of the commit under test to the folder, in place of the download. The
stand-ins are `kit-typescript` (`kits/typescript/kit`) and `kit-scala`
(`kits/scala/kit`). Write the release tag as `--branch "vX.Y.Z"`, so that
`scripts/versions.mbtx` sets it at each release.

## Code examples

The build does not compile code in a page below `docs/`. In a page below
`docs/`, a `moonbit` or `mbt` block must say `notest`. The build fails without
it.

````text
```moonbit notest
let version = @contracts.version()
```
````

## Planning documents

Local AI planning documents belong in `.dev/` (gitignored), never in `docs/`.
The build also rejects any tracked or unexcluded file under `docs/superpowers/`.

## Preview and check

Run these tasks from the repository root.

| Task | What it does |
| --- | --- |
| `mise run dev:site` | Builds the site, serves it at `http://127.0.0.1:4173/mission-control/` and rebuilds when a source file changes |
| `mise run build:site -- --main` | Builds the site as `main` does, into `_site/` |
| `mise run check:site` | Checks the built site: links, titles, the feed and planning documents |
| `mise run test:site` | Tests the site packages, highlighting and browser behavior against the built site |
| `mise run checks -- draft user-docs-quality` | Scores pages under `docs/` against the user documentation quality rubric |

Use `mise run test:site -- --port 4178` if another project uses the default
browser test port, 4174.

Before you open a pull request, run `mise run build:site -- --main` and
`mise run check:site`. CI runs them too.
