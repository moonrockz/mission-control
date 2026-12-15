# Tasks

## 1. Inspect and track one GitHub issue across retries

Bead: moonbase-3co.1

- [ ] 1.1 Bind the R1 example in `tests/work-intake-acceptance/` with MoonSpec. Exercise inspect, track, lost reply, restart, retry and offline show through public requests with a recorded GitHub fixture. Confirm the test fails before implementation.
- [ ] 1.2 Add the typed source key, GitHub single-issue adapter and CLI preview. Exercise the fixed issue read through the real machine with a fake `gh`. Reject altered requests and mismatched responses. Check an unassigned issue, unsupported URLs, a pull request, an unavailable provider and a changed identity. Verify no writes or changes to Today.
- [ ] 1.3 Add local tracking, list and show with workspace access checks and text and JSONL replies. Verify process races, a renamed repository, equal numbers in separate repositories, separate workspaces and instances, and recovery after a lost reply.
- [ ] 1.4 In `tests/work-intake-laws/`, generate repeated requests and assert both stable identity and unchanged count. Inject a duplicate with the original reply to prove that R1 and the law both fail. Document the track-only path and record the check results and revision.

## 2. Promote a tracked issue into a draft and bind its Ready handoff

Bead: moonbase-3co.2

- [ ] 2.1 Exercise promotion preview and explicit approval in the acceptance suite. Check a 161-character title and its reviewed replacement, the selected bundle, proposed draft, stale plan refusal, denied write and absence of body text or unapproved writes.
- [ ] 2.2 Reserve and resume a discovery and Draft. Interrupt after each write, retry and check the discovery and document counts. Verify that a conflicting file or a later user edit survives.
- [ ] 2.3 Refine the reminder example and record the selected revision and handoff through the existing ledger. Exercise a Draft, stale bytes, missing gate evidence and a valid Ready revision. Document recovery without a live run.

## 3. Follow the exact change back to verification from the issue

Bead: moonbase-3co.3

- [ ] 3.1 Bind OpenSpec materialization to revision 3. Verify failure before publication on stale inputs or a replacement document, a racing revision, recovery after lost acknowledgement, no overwrite on a conflicting retry and strict validation of the generated change.
- [ ] 3.2 Verify the reserved local factory stream and compare the reader with the tools. Test a reused slug, an ambiguous commit, an early close, a verified merge with checks recorded before closure, abandonment, a closed issue without evidence, a failed check, stale evidence and a different merge revision. Verify that revision 4 cannot replace the original delivery link.
- [ ] 3.3 Run and document the complete CLI journey. Check for one local item and no GitHub writes. Run the repository gates, the Today, ledger and intent sync regressions and strict OpenSpec validation. Record the tested revision, results and any gaps.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
