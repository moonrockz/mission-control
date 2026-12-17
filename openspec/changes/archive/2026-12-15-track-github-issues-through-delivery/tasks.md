# Tasks

## 1. Inspect and track one GitHub issue across retries

Bead: moonbase-3co.1

- [x] 1.1 Bind the R1 example in `tests/work-intake-acceptance/` with MoonSpec. Exercise inspect, track, lost reply, restart, retry and offline show through public requests with a recorded GitHub fixture. Confirm the test fails before implementation.
- [x] 1.2 Add the typed source key, GitHub single-issue adapter and CLI preview. Exercise the fixed issue read through the real machine with a fake `gh`. Reject altered requests and mismatched responses. Check an unassigned issue, unsupported URLs, a pull request, an unavailable provider and a changed identity. Verify no writes or changes to Today.
- [x] 1.3 Add local tracking, list and show with workspace access checks and text and JSONL replies. Verify process races, a renamed repository, equal numbers in separate repositories, separate workspaces and instances, and recovery after a lost reply.
- [x] 1.4 In `tests/work-intake-laws/`, generate repeated requests and assert both stable identity and unchanged count. Inject a duplicate with the original reply to prove that R1 and the law both fail. Document the track-only path and record the check results and revision.

## 2. Promote a tracked issue into a draft and bind its Ready handoff

Bead: moonbase-3co.2

- [x] 2.1 Exercise promotion preview and explicit approval in the acceptance suite. Check a 161-character title and its reviewed replacement, the selected bundle, proposed draft, stale plan refusal, denied write and absence of body text or unapproved writes.
- [x] 2.2 Reserve and resume a discovery and Draft. Interrupt after each write, retry and check the discovery and document counts. Verify that a conflicting file or a later user edit survives.
- [x] 2.3 Refine the reminder example and record the selected revision and handoff through the existing ledger. Exercise a Draft, stale bytes, missing gate evidence and a valid Ready revision. Document recovery without a live run.

## 3. Follow the exact change back to verification from the issue

Bead: moonbase-3co.3

- [x] 3.1 Bind OpenSpec materialization to revision 3. Verify failure before publication on stale inputs or a replacement document, a racing revision, recovery after lost acknowledgement, no overwrite on a conflicting retry and strict validation of the generated change.
- [x] 3.2 Verify the reserved local factory stream and compare the reader with the tools. Test a reused slug, an ambiguous commit, an early close, a verified merge with checks recorded before closure, abandonment, a closed issue without evidence, a failed check, stale evidence and a different merge revision. Verify that revision 4 cannot replace the original delivery link.
- [x] 3.3 Run and document the complete CLI journey. Check for one local item and no GitHub writes. Run the repository gates, the Today, ledger and intent sync regressions and strict OpenSpec validation. Record the tested revision, results and any gaps.

## Verification

Tested the implementation committed as `e487da1470fbc26e372cb1cd5eff8727e7150b6d`
on Linux x64. See the [CLI walkthrough](../../../../docs/guides/track-github-issues.md).

- The first R1 test failed at the missing issue reader. MoonSpec and the
  generated retry law passed after implementation. Both negative controls
  detected a second item even with the original reply ID.
- A temporary Git repository and a local fake `gh` exercised the debug and
  release CLIs. The release run logged 16 fixed issue GETs and no writes.
  Ten concurrent CLI confirmations returned one item. Restart, offline
  lookup, a second instance, sibling workspaces, changed identity, PR refusal,
  oversized output and invalid UTF-8 were checked. No live GitHub account
  or external repository was used.
- The reminder journey covered preview, explicit approval, three revisions,
  missing gate evidence and a Ready handoff. The generated `fix-reminders`
  passed `openspec validate fix-reminders --strict`. Revision 4 left the
  published revision 3 link intact. In a separate race, revision 4 won,
  stale publication stopped and the corrected request succeeded. A changed
  document identity and an archived change's occupied origin were refused.
  Removing the index and interrupting the final work update allowed repair
  only after all output bytes matched.
- The real local factory CLI recorded a passing check at a temporary merge.
  The release CLI reported verified delivery for the same merge and check.
  Matching failure, stale inputs, a different checkout, a dirty tree,
  abbreviated and different revisions, early closure, a different opening
  slug and abandonment produced no false verification.
- The initial `mise run check` run reported three failures. A formatter
  process was killed, the desktop workspace lacked the new dependency and
  the server shutdown timing test exceeded its five-second bound. After
  adding the dependency, `mise run lint` and `mise run validate` passed.
  The shutdown test passed alone and in the full Wasm rerun. The combined
  command was not rerun. All eight steps passed across the runs.
- Target runs passed 4,119 Wasm, 2,857 Wasm GC, 4,221 JavaScript and
  4,290 native tests. The build, native and Wasm launch scenarios, Rego
  SDKs, extension kits, tutorials, publish and release script tests, and
  strict OpenSpec validation passed. The walkthrough scored 100/100.
- `mise run test:browser -- --defer-webkit` passed on Chromium and Firefox,
  including Today regressions. WebKit lacks shared libraries on this host.
  Full browser CI and non-Linux platforms remain unverified locally.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
