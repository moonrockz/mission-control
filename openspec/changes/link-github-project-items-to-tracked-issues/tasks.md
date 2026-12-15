# Tasks

## 1. Inspect the GitHub Projects of a tracked issue

Bead: moonbase-cvm.1

- [ ] 1.1 In `tests/work-intake-acceptance/`, start with a failing inspection of calendar issue 42 from [P42](design.md#p42-two-boards-disagree). Assert two selectable results, distinct references even with equal titles, unchanged private files and no change to Today. Check an empty list, a null Status, a null option name and another field type separately.
- [ ] 1.2 Implement GH-1 in the server core and machine. Run the real machine with a fake `gh`. Check the exact read, literal ID, empty input and limits on both pipes. Reject altered calls, timeouts, invalid UTF-8, duplicate keys, partial errors, nulls, wrong content, missing fields, invalid option types, unsafe links, repeated IDs, archived rows and incomplete pages. Test 20 and 21 rows at inspection and confirmation.
- [ ] 1.3 Implement the CLI-1 query, projection and confirmation references with the WRK-1 lookup. Check zero provider calls for a Discussion, unknown work, wrong workspace and denied reads. Exercise text, `work.project` JSONL, registered schema, invalid replies and an unsupported server. Document the inspection command and local retention. Run the example with fake data.

## 2. Keep the selected links across refresh and restart

Bead: moonbase-cvm.2

- [ ] 2.1 Bind the full [P42 scenario](design.md#p42-two-boards-disagree) with MoonSpec in `tests/work-intake-acceptance/`. Confirm it fails before link support and detects a duplicate work item, a missing board and false verification independently.
- [ ] 2.2 Implement WRK-1 confirmation and offline listing. Check separate instances and workspaces, denied writes before provider access, changed identity, changed Status, inaccessible and removed items, corrupt private files, symlinks and interrupted replacement. Compare saved bytes on refusal. Verify only the selected observation changes.
- [ ] 2.3 In `tests/work-intake-laws/`, generate retries, row order changes, renames, item replacements and Status changes back to the initial value with and without an intervening local save. Compare the stale refusal with the accepted unchanged observation. Assert one link per board, no stale overwrite and stable issue identity. Exercise concurrent confirmations, a lost reply and restart against the server. Compare counts, times and IDs.
- [ ] 2.4 Connect CLI-1 link and list. Check text and JSONL for preview, saved and empty results. Document the complete journey and run it with a temporary repository and fake `gh`. Count one read per online operation, zero reads offline and no GitHub writes. Check the old server refuses without write replay.
- [ ] 2.5 Replay pending promotion and publication fixtures, then refresh after a verified merge. Compare approval digests, evidence and legacy records. Roll back to `fd504106`, list mixed work and refresh the issue. Upgrade and check both links. Run issue, Discussion, Today and delivery regressions, `mise run check` and `mise run validate:openspec`. Record the tested revision, results and gaps.
