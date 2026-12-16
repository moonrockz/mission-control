# Design

## Context

Telescope writes the front page from `site/pages/index.html`. It copies the HTML into a `main` element with a maximum width of 76rem. `site/assets/landing.css` gives the layout. The header, the theme switch and the theme colors come from the site shell. The [proposal](proposal.md) gives the reason for the change.

The main address of the site shows the newest release. The branch `main` shows at `/next/`. So a merged page comes to the main address with the next release.

## Goals / Non-Goals

**Goals:** A visitor understands in one scroll how an idea becomes software and how its result comes back. Each claim has a source in the same version of the repository.

**Non-Goals:** The page is not a guide. It does not repeat commands or settings that a guide has. It has no JavaScript of its own.

## Decisions

The example is the idea "Offline search" from the [workflow ledger guide](../../../docs/guides/workflow-ledger.md). Maya, a researcher, writes it down because field engineers lose signal underground. The same idea goes through each step of the page. The guide has the commands for most of these steps, and each step links to the guide that has the details.

### PAGE-1. One idea on one line

The story is an ordered list of seven steps. An item has a name, a short heading, the text, a link to a guide and a small record. The record shows what Mission Control knows after that step, so the reader sees it grow.

The names come from the built-in lifecycle `product-lifecycle-v1`, so a visitor finds the same words in the app. A step of the page is not always a stage of that lifecycle:

| Step of the page | In `product-lifecycle-v1` |
| --- | --- |
| Intake | The stage `intake`. Its "not now" decision belongs to this stage. |
| Plan | Not a stage. It is the milestone and the roadmap that the idea supports. |
| Refine | The stages `explore` and `refine`. The page tells them as one step. |
| Ready | The gate `ready` between `refine` and `deliver`. The page says that a person decides here. |
| Deliver, Release, Improve | The stages with the same names. |

The page text does not call Plan or Ready a stage.

The color of the line has a meaning: rose for product work, indigo for engineering work, gold for a decision of a person. The step name is always in text, so the color is never the only signal.

On a wide screen, the record is beside the text. On a phone, it is below the text. We also considered two parallel lines, one for product and one for engineering. They show the two sides better, but a phone has no space for both. A grid of features was the third option. It does not show that the parts use one record.

### PAGE-2. The page uses the shell and its colors

Styles stay below `.mc-home` and use the theme tokens of Telescope. Only the three line colors and the dark band of the installation are new. A rule for each new color follows the same selectors as the shell: the system preference and the choice in the header. Full-width bands go beyond `main` with CSS, because the shell has no option for it.

Headings use the font Gabarito. The site serves the file itself, with the license (SIL Open Font License 1.1) beside it. A request to a font service would send the address of each visitor to a third party. Body text keeps the font of the shell.

Telescope adds the base address of the version only to `href` and `src`. An address in `srcset` or in a style sheet is thus relative to its file.

A browser that supports scroll-driven animations can fill the marker of a step when the step comes into view. Only this decoration moves. Text never fades, because a half-visible text has less contrast than its color says. The rule is inside `@supports` and `prefers-reduced-motion: no-preference`.

### PAGE-3. Each claim has a source

| Step | Claim | Source |
| --- | --- | --- |
| Intake | A note needs no branch and no run. A "not now" decision keeps its reason. | `docs/guides/workflow-ledger.md` |
| Plan | A milestone has conditions, linked work and a confidence. | `docs/guides/planning.md`, from pull request 268 |
| Refine | OpenSpec and Superpowers files stay as they are. The command `mission-control intent` shows drift and drafts an update that a person approves. The app has no view for it, and the page does not say that it has. | `docs/guides/intent-sync.md` |
| Ready | The hand-off checks the revision, the content, the status and the gate artifacts. | `docs/guides/workflow-ledger.md` |
| Deliver | Agents work in stages. Rules score documents, and a gate can hold a change. | `docs/guides/agent-sessions.md`, `docs/guides/workflows-and-scoring.md` |
| Release | The outcome is `Unknown` until a person records it. | `docs/guides/workflow-ledger.md` |
| Improve | Feedback points to the release and the revision. | `docs/guides/workflow-ledger.md` |

A guide with the status `proposed` is not a source. Each step links to its guide, so the browser test can find a step whose guide is missing or proposed. The test reads the status from the front matter of the guide. While the branch does not contain pull request 268, `docs/guides/planning.md` is missing and the Plan step has the mark "Not released yet". This change merges after that pull request, so the merged page has no mark. The rule stays for the next planned feature.

A test cannot know whether a sentence is true, so a reviewer also compares the page with this table.

### PAGE-4. The links stay in a list

The cards become two lists: "Apps and tools" and "MoonBit libraries". The browser test reads the packages from `site/site.json` and has the names of the five guides for apps and tools. It fails when one of them has no link. The links to the repository on GitHub, such as the requirements, show the branch `main` in each version. The link to the API reference keeps the marker `mission-control-route://api-index`, which the build replaces with the address of the active version.

### PIC-1. A task takes the pictures

`mise run site:pictures` copies a new example project into a temporary folder, starts the real command on it, and takes each picture in Chromium. It writes WebP files for the light theme and the dark theme at twice the CSS size. The roadmap and the review also get a close-up for phones, because a full screen is not readable at 390 pixels.

The example project is part of this change. Its people are invented. A small substitute for the command `gh` gives the assigned work of Home, so the pictures have no data of a real person or of the machine, and no label of a service that the visitor does not use. The task runs on Linux and macOS, because the substitute is a shell command. The task is not a check of CI, because a picture can differ by a pixel between machines. A contributor runs it when the app changes.

### TEST-1. The site test covers the new page

`apps/site/scripts/browser-test.ts` already checks links, themes, contrast and the page without JavaScript. It gets the new structure, the mark of a planned step, a width of 390 pixels, the reduced motion preference and the focus of each link. It also fails when an element with text is partly transparent. The headline does not contain the product name, so the test reads the name from the header and from the title of the page.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A picture becomes old when the app changes. | One task makes all pictures again. The writing guide says when to run it. |
| The contrast test does not see a color that comes from a shadow. | A band sets its background color on the element that contains the text. |
| A claim becomes false when a feature changes. | PAGE-3 names the guide for each claim. |
| Pull request 268 does not merge soon. | This change waits. Only the owner can decide to merge the page earlier, with the mark and without the roadmap picture. |

## Migration Plan

The page needs no migration. To go back, revert the commit. The addresses of the documentation do not change.
