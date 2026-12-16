# Proposal

## Why

The front page of the documentation site lists the parts of Mission Control, such as the web UI, the desktop app and the libraries. It does not say what a person gets from them. A product manager who opens the page cannot see that product work and engineering work share one record, and an engineer cannot see where the agents and the gates fit.

## What Changes

- The front page follows one example idea from the first note to a recorded result. Each step says what a person does, what is checked there and what the record then contains.
- The page explains three terms where it first uses them: product development lifecycle (PDLC), software development lifecycle (SDLC) and spec-driven development (SDD).
- The links to each app, tool and library, to the documentation and to the API reference stay on the page, in a shorter list below the story.
- The steps are the stages and the gate of the built-in product lifecycle, with the same names. A test compares them.
- Pictures of the app show Home and a review in the light theme and the dark theme. A script takes them again from an example project.
- The browser test of the site also covers a phone width, reduced motion and the new page without JavaScript.
- The writing guide tells contributors how to change the new page.

## Capabilities

### New Capabilities

### Modified Capabilities

- `docs-site` adds four requirements for the front page: the links that stay, the names of the product lifecycle, the mark on a step that has no guide in the version, and access for each visitor. The capability has no front page requirement today.

## Tracking

No tracker issue exists for this change. The owner selected the page direction and approved the plan on 2026-12-16. On the same day the owner asked for the checks in each step and selected a mockup with them. The link to the roadmap needs the planning concepts of [pull request 268](https://github.com/moonrockz/mission-control/pull/268), and the pictures show the app after [pull request 282](https://github.com/moonrockz/mission-control/pull/282). So this change merges after both.

## Impact

Changes `site/pages/index.html`, `site/assets/`, the browser test in `apps/site/scripts/`, one task script with its example project, and `docs/WRITING_FOR_THE_SITE.md`. The page adds one font file with its license.

No published module changes. The change adds no domain concept. The names of the steps come from the built-in lifecycle `product-lifecycle-v1`.

Out of scope: the documentation pages, the header, the theme colors, the search, the API pages, and the app that the pictures show.
