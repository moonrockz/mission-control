# Tasks

## 1. Inspect the GitHub Projects of a tracked issue

Bead: moonbase-cvm.1

- [x] 1.1 In `tests/work-intake-acceptance/`, start with a failing inspection of calendar issue 42 from [P42](design.md#p42-two-boards-disagree). Assert two selectable results, distinct references even with equal titles, unchanged private files and no change to Today. Check an empty list, a null Status, a null option name and another field type separately.
- [x] 1.2 Implement GH-1 in the server core and machine. Run the real machine with a fake `gh`. Check the exact read, literal ID, empty input and limits on both pipes. Reject altered calls, timeouts, invalid UTF-8, duplicate keys, partial errors, nulls, wrong content, missing fields, invalid option types, unsafe links, repeated IDs, archived rows and incomplete pages. Test 20 and 21 rows at inspection and confirmation.
- [x] 1.3 Implement the CLI-1 query, projection and confirmation references with the WRK-1 lookup. Check zero provider calls for a Discussion, unknown work, wrong workspace and denied reads. Exercise text, `work.project` JSONL, registered schema, invalid replies and an unsupported server. Document the inspection command and local retention. Run the example with fake data.

## 2. Keep the selected links across refresh and restart

Bead: moonbase-cvm.2

- [x] 2.1 Bind the full [P42 scenario](design.md#p42-two-boards-disagree) with MoonSpec in `tests/work-intake-acceptance/`. Confirm it fails before link support and detects a duplicate work item, a missing board and false verification independently.
- [x] 2.2 Implement WRK-1 confirmation and offline listing. Check separate instances and workspaces, denied writes before provider access, changed identity, changed Status, inaccessible and removed items, corrupt private files, symlinks and interrupted replacement. Compare saved bytes on refusal. Verify only the selected observation changes.
- [x] 2.3 In `tests/work-intake-laws/`, generate retries, row order changes, renames, item replacements and Status changes back to the initial value with and without an intervening local save. Compare the stale refusal with the accepted unchanged observation. Assert one link per board, no stale overwrite and stable issue identity. Exercise concurrent confirmations, a lost reply and restart against the server. Compare counts, times and IDs.
- [x] 2.4 Connect CLI-1 link and list. Check text and JSONL for preview, saved and empty results. Document the complete journey and run it with a temporary repository and fake `gh`. Count one read per online operation, zero reads offline and no GitHub writes. Check the old server refuses without write replay.
- [x] 2.5 Replay pending promotion and publication fixtures, then refresh after a verified merge. Compare approval digests, evidence and legacy records. Roll back to `fd504106`, list mixed work and refresh the issue. Upgrade and check both links. Run issue, Discussion, Today and delivery regressions, `mise run check` and `mise run validate:openspec`. Record the tested revision, results and gaps.

## Verification

Tested `3b41b2ca01c312f52412d4660d6b75bb2b26a7a0` on Linux x64.
See the [two-board walkthrough](../../../../docs/guides/link-github-projects.md).

- P42 failed before linking was available. The scenario also detected a
  missing board, a duplicate work item and false delivery verification
  in separate negative tests. The generated tests covered retries,
  reordered rows, renames, item replacements and Status changes.
- The release CLI used temporary Git repositories and a fake `gh`.
  The first journey logged 45 reads, including 41 exact Projects queries.
  Ten overlapping confirmations saved two links on one issue. Offline
  listing made no requests. Replaying a lost reply after restart kept the
  saved time and bytes. Both inspection and confirmation accepted 20
  items and refused 21. Neither journey wrote to GitHub.
- The client requested an upgrade on the old server without replaying
  the write. After rollback to `fd504106`, the old CLI listed both an
  issue and a Discussion and refreshed the issue. Both links survived
  the next upgrade. A second instance could not reuse the selection.
- Pending promotion and publication fixtures resumed after linking.
  The delivery journey logged five reads. Revision 3 passed strict
  OpenSpec validation and stayed published after revision 4. Failed
  or stale checks could not verify delivery. Refreshing the board after
  a verified merge preserved the entire issue record, including approval
  and merge evidence.
- The first combined check caught a stale web bundle and an interrupted
  write test that counted its own temporary file. Regenerating the bundle
  and checking the temporary file separately resolved both failures.
- A clean `mise run check` passed all eight stages with four test jobs
  and the same prebuilt release CLI. All 4,131 Wasm, 2,862 Wasm GC,
  4,229 JavaScript and 4,307 native tests passed, including issue,
  Discussion, Today and delivery regressions. Both release builds passed
  all ten launch scenarios. `mise run validate:openspec` passed 143
  strict validations and 22 acceptance tests.
- The site build and checks passed. Chromium, WebKit and Firefox passed
  the browser suite in the Linux CI image. That run started before the
  final validation changes and bundle regeneration. The web source
  stayed unchanged. Live GitHub and other operating systems remain
  untested.
