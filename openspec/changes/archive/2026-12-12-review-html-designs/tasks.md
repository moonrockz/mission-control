# Tasks

Wave 1 of [issue #184](https://github.com/moonrockz/mission-control/issues/184#campaign-with-landing-waves). The five groups correspond to campaign tasks 9.1–9.5. Use the [design](design.md) and the [example](mockups/index.html) for the walkthrough.

## 1. Select a design and resolve local files (moonbase-q7d)

- [x] 1.1 Implement DOC-1 in the workspace scan, packet projection and scorecard paths. In `pkgs/server/`, test the live packet and `evaluate_workspace_sdlc` with HTML alone, Markdown alone, both schema choices and the default when both exist. Compare role order, progress, diagnostics and stage facts. Edit the unselected file and check that membership and scores stay fixed.
- [x] 1.2 Add packet references and reads for DOC-2. Test shared targets, nested assets, missing files, changed dependencies, old revisions, refused paths and limits with isolated fixtures. Prove reference deduplication and order independence in `tests/server-laws/`. Document the read contract and reasons for refusal.
- [x] 1.3 Keep HTML as a bundle asset. Verify import and export with HTML alone and both formats in `tests/okf-openspec-acceptance/`. Compare names and original HTML bytes. Document the distinction between bundle assets and packet roles.

## 2. Read a static example (moonbase-q7d)

- [x] 2.1 Add the inline images, accessible links, static Preview and inert Source from UI-1. Verify styles, figures, disclosures, fragment links and source line numbers offline with an HTML design from the shared template.
- [x] 2.2 Keep captures, descriptions and Back available when loading fails. Verify missing images and disabled scripts in a keyboard-only browser test. Document the static reader and capture its real UI in the reader guide.

## 3. Try the example in isolation (moonbase-q7d)

- [x] 3.1 Add the host permission check and isolated context of UI-2. Verify that opening a page starts no script and that interaction cannot use application data, workspace commands, the desktop bridge, network, external navigation or real review actions. Keep interaction disabled on a host that cannot meet the conditions.
- [x] 3.2 Add Start, Reset and Close. Test failure, timeout, loss of permission and selection changes during startup and after a successful start. Prove in `tests/web-laws/` that late replies cannot reopen a closed preview. Document the controls and host limitations.

## 4. Return to the original review (moonbase-q7d)

- [x] 4.1 Add file and Source comments from REV-1. Test a stale write after a CSS-only edit with neither log changed. Restart the server and verify the original revision, caller, dependencies and anchor survive in history. In `tests/resource-acceptance/`, replay a log with ordinary and preview threads and check that the earlier comment stays off the later rendering. Update the comment guide with the revision history.
- [x] 4.2 Restore the reading position, focus and mode. Verify a return from each referring document and check that sample approval leaves real comments, read flags and sign-off unchanged. Capture the return action in the reader guide.

## 5. Verify the complete walkthrough (moonbase-q7d)

- [x] 5.1 Check the proposal and design links to the same page and seven captures with `mise run validate:openspec`. Keep real-change reads in that suite. Use fixture copies in browser tests.
- [x] 5.2 Regenerate the web bundle with `mise run web:bundle`. Run `mise run test:browser` in Chromium, Firefox and WebKit. Repeat the walkthrough in the desktop shell. Record keyboard, narrow layout, isolation, fallback and return results for each host in issue #184.
