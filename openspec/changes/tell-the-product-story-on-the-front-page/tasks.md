# Tasks

## 1. The story on the front page

- [x] 1.1 Write the six stages and the gate of `product-lifecycle-v1` with what is checked in each one, the introduction, the installation and the two lists of links in `site/pages/index.html`, with the styles and the font. Verify with the site build and its link check.
- [x] 1.2 Change the browser test to the new structure. Make it fail for each of these: a package or a named guide without a link; a step with a name that the product lifecycle does not have, or without its checks; a step with no guide and no mark, or with a mark although its guide is there; a stage or a gate that the test cannot read; a horizontal scroll, also with text of 200%, or a record that is not below its text at 390 pixels; a focus that is hidden or not in reading order; low contrast or partly transparent text in a stored theme or in the theme of the system; motion with the reduced motion preference; missing text without JavaScript. Verify with the site test, and show that it fails on a page without one of the links and on a page with a wrong mark.
- [x] 1.3 Change the section about the landing page in `docs/WRITING_FOR_THE_SITE.md`. Verify with the site build.

## 2. Pictures from an example project

- [x] 2.1 Add the task `site:pictures` with a new example project and the answers of the substitute for `gh` that Home needs. Verify on Linux that one run writes the pictures of Home and the review in both themes, each also for a phone, and that no picture shows Jira, a real person or a path of the machine.
- [x] 2.2 After pull requests 268 and 282 merge, add the link to the planning guide, remove the mark "Not released yet" and take the pictures from the new Home and Review. Verify with the site test.
- [x] 2.3 Describe the task in `docs/WRITING_FOR_THE_SITE.md` and remove the old pictures `app-light.png` and `app-dark.png`. Verify that no file in `site/` and `docs/` refers to them.

## 3. Check of the complete page

- [x] 3.1 Compare each claim with its source in the table of PAGE-3. Run the site build, the site test, lint and validate on the final branch.

## Workflow follow-up

- An independent review of the design, the product story and the code comes before the pull request.
- Archive the change after the owner accepts the page.
