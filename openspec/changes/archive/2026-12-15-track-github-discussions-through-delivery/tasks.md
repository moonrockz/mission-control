# Tasks

## 1. Save a Discussion alongside existing issues

Bead: moonbase-9bx.1

- [x] 1.1 Capture schema 1 issue fixtures from `cf649b2c` with an open promotion, a pending publication and a completed delivery. In `tests/work-intake-acceptance/` add a failing test that inspects Discussion 73, confirms it, loses the reply, restarts and opens both kinds offline. Assert the item counts and identities.
- [x] 1.2 Implement GH-1. Run the real machine with a fake `gh`. Check literal variables, the exact query and empty input. Refuse altered calls, unsupported URLs, invalid output, excess bytes on either pipe, partial errors, null data and mismatched identities. Verify unchanged storage on failure.
- [x] 1.3 Implement WRK-1 with shared access and lock checks. In `tests/work-intake-laws/` generate retries, renamed repositories and equal source numbers. Check one item per identity, separate workspaces and instances, concurrent confirmation and refresh without lost links. Verify the law detects an extra record even when replies have the same ID.
- [x] 1.4 Implement CLI-1 and document inspect, track, list and show. Verify text, mixed JSONL round trips, registered schemas and both RPC generations. Check that only an unsupported command prompts an upgrade. Test a timeout, a malformed reply, denied writes and an old client with a Discussion ID. Count requests to exclude write replay. Replay the issue fixtures and compare IDs, approvals, links and read-only file bytes.

## 2. Follow the request from an accepted workaround to a verified fix

Bead: moonbase-9bx.2

- [x] 2.1 Bind the [D73 example](design.md#answered-discussion) in `tests/work-intake-acceptance/` with MoonSpec. Record Draft revision 1 and select it with valid inputs. Assert the Ready handoff refusal and absence of change files and links. Confirm the test fails if publication succeeds or a missing revision causes the refusal.
- [x] 2.2 Implement INT-1 promotion. Check preview, a 161 character title and its replacement, a stale digest, a read-only bundle and a refresh during approval. Interrupt after each write and retry after a title change. Check one discovery, one Draft, no imported conversation and no overwritten edits.
- [x] 2.3 Reuse handoff and publication for revision 3. Reject missing evidence and stale documents. Use the shared lookup after publication. Check that the first result and a retry after a lost reply identify the same published Discussion and stream. Validate the single generated change. Verify the clean checkout at the full merge commit, a dirty checkout, an open or wrong stream, failed or stale checks, a later revision 4 and removal of the accepted answer. Resume both interrupted issue fixtures without duplicate writes.
- [x] 2.4 Document and run the quiet hours journey through the CLI with a local Git repository and fake GitHub CLI. Check the call log for only the expected reads. Run the issue, Today, ledger and intent sync regressions, `mise run check` and `mise run validate:openspec`. Record the revision, results and gaps.

## Verification

Tested `633cfdbb294169481f1b5e98f1f9669fac3d9c23` on Linux x64.
See the [quiet hours CLI walkthrough](../../../../docs/guides/track-github-discussions.md).

- The debug and release CLIs used temporary Git repositories and a local
  fake `gh`. The release journeys logged 23 Discussion reads and 16 issue
  reads, all matching the expected calls. Neither journey wrote to GitHub.
  Live GitHub and other operating systems remain untested.
- Ten concurrent confirmations saved one item. Restart and offline lookup
  preserved it. The upgrade, rollback and second upgrade preserved existing
  issue bytes and approval digests. The new client requested an upgrade on
  the old server without replaying a write.
- The accepted answer left the request in Draft. The D73 scenario caught
  both a missing revision and an unexpected publication. The CLI published
  Ready revision 3, and `openspec validate quiet-hours --strict` passed.
  Delivery required the clean merge and fresh passing checks. Revision 4
  and removal of the answer preserved the evidence for revision 3.
- The issue regression reproduced false verification when duplicate check
  names masked missing evidence. The corrected reader refused that record.
  All 1,517 focused native tests passed after review corrections.
- The combined `mise run check` began before the final review corrections.
  Lint, validation, launch, Rego Wasm, extension kits, tutorials and build
  passed. Two Wasm shutdown tests exceeded their five-second limits.
  With the same assertions, `MOON_TEST_JOBS=4 mise run test` passed all
  4,126 Wasm, 2,860 Wasm GC, 4,226 JavaScript and 4,299 native tests,
  including issue, Today, ledger and intent sync regressions. The combined
  command was not repeated.
- Chromium, WebKit and Firefox passed `mise run test:browser` in the Linux
  CI image before the final work record and reply validation changes.
  The browser code did not change afterward.
- Final lint and repository validation passed. `mise run validate:openspec`
  passed all 142 strict validations and 22 acceptance tests.
