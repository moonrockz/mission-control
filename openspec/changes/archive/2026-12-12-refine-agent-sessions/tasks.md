# Tasks

## 1. Carry turn choices through the agent commands

- [x] 1.1 Extend the provider and turn records in RPC-1. Update MoonBit callers, API documentation and generated interfaces. Verify old payloads and new choices with four-target codec tests and round-trip laws in `tests/agents-laws/`.
- [x] 1.2 Add typed effort and provider option checks to start and send. Verify both argument builders and provider copies with fixtures for defaults, explicit choices, unavailable options and resume. Establish support for each advertised combination before enabling it.
- [x] 1.3 Exercise both dialects in `tests/agents-acceptance/` and the native server in `pkgs/server/agents_wbtest.mbt`. Check model overrides on follow-ups, refusal before commit, duplicate replay after provider disablement, permission limits and unchanged terminal JSONL keys with populated RPC options.

## 2. Compose next to a rule

- [x] 2.1 Replace the drawer controls with the shared composer in UI-1 and UI-3. Update the state tests and `tests/web-laws/` for provider changes, target binding, effective policies, frozen requests and draft preservation.
- [x] 2.2 Update the Rules and agent scenarios in `tests/launch-browser/`. Verify keyboard selection, Escape, a 320 CSS pixel composer, invalid file recovery and actual options reaching the fake CLI. Retain reconnect, retry, verification and apply assertions.
- [x] 2.3 Document the prompt and the two retry paths in the web guide. Capture the drawer in a neutral workspace and verify its labels. Regenerate the bundle with `mise run web:bundle` and run `mise run validate:web-bundle`.

## 3. Open Sessions and continue work

- [x] 3.1 Add optional short target labels and order scoped results as in HIST-1. Test interleaved path and URN sessions, older summaries, restart and absence of prompt text in list responses. Document the ordering and check the public interfaces.
- [x] 3.2 Implement UI-2 in the strip, sidebar, main area, palette and drawer. Exercise click, key 6, no workspace, entry from a contextual draft and return to the drawer in shell and state tests. Check that Process still shows its placeholder.
- [x] 3.3 Handle workspace and request generations, selection and reconnect. Test delayed replies across A to B to A, pending submits, session changes, stale events, failures and empty results in state tests and web laws.
- [x] 3.4 Exercise agent brand marks, Active and Archived filters, local archive and restore, search, narrow sidebar focus, new and resumed sessions and a single mounted composer in the browser suite. Use state and rendered view fixtures for permanently closed sessions, which have no close command in the UI. Update the navigation table and Agent sessions in the web guide. Check the new screenshot against the active workspace name and rebuild the bundle.

## 4. Verify the integrated change

- [x] 4.1 Run `mise run check` and `mise run test:browser`. Confirm coverage on Chromium, WebKit and Firefox with isolated CLI fixtures. Check both appearances and all theme contrast laws.
- [x] 4.2 Review the guide against the running interface. Run `mise run checks -- draft user-docs-quality`, `mise run build:site -- --main` and `mise run check:site`.
