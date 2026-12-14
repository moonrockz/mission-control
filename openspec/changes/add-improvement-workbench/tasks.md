# Tasks

## 1. Find improvement work

- [ ] 1.1 Add shared server queries and commands with versioned responses. Test permission filtering, stale requests and per-run results in tests/improvements-acceptance/.
- [ ] 1.2 Connect Home, participant status and timeline links. Test both starts, pending inputs and waiting roles in tests/web-laws/. Update the Home guide and affected screenshots.

## 2. Operate from both clients

- [ ] 2.1 Connect Automation to evidence, detection, review, drafting and trigger editing. Test all producer choices and navigation with keyboard and narrow layouts. Update the workflow guide.
- [ ] 2.2 Connect trial, compensation, promotion and adoption decisions and history. Test explicit selections, expiry, stale previews and focus recovery in tests/launch-browser/. Refresh the guide, screenshots and embedded bundle. Verify bundle freshness.
- [ ] 2.3 Expose equivalent CLI commands and versioned JSONL. Test readable reports, refusals and mixed outcomes through tests/launch-acceptance/. Check the CLI guide examples against the real command.

## 3. Verify the complete loop

- [ ] 3.1 Run mise run test:launch on native and Wasm and mise run test:browser in Chromium, Firefox and WebKit. Cover both starts, fresh approval after edits, cancellation, expiry across restart, queued and running actions, separate compensation, reviewed merge, new runs, automatic transition and selective adoption.
- [ ] 3.2 Verify the cross-client audit history and denied disclosures. Run web laws, dictionary, user guide, screenshot and site checks and record the results on #119.

## Workflow follow-up

- Record review and verification on [#119](https://github.com/moonrockz/mission-control/issues/119). Tick tasks and archive after the campaign passes Strict checks.
