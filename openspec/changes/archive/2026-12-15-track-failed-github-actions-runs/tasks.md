# Tasks

## 1. Save one failed GitHub Actions attempt

Bead: moonbase-mie.1

- [x] 1.1 Start [A9001](design.md#a9001-a-passing-rerun) in `tests/work-intake-acceptance/` with a failing inspection and confirmation. Bind the first three steps with MoonSpec. Assert no side effects at inspection and one private item at confirmation. Check unsupported links and denied local access with zero provider calls.
- [x] 1.2 Implement GH-1 in the core, server and machine. Use fake `gh` with both exact GET forms. Test the real GitHub CLI with a local socket fixture for integers around 2^53, the signed 64-bit limit, overflow and repeated conclusion keys. Reject mismatched repository fields as in the GitHub example payloads. Check null labels, wrong identities, bad commits, incomplete replies, invalid UTF-8, duplicate keys, timeouts and both pipe limits. Check failure, active, successful, cancelled and timed out attempts separately.
- [x] 1.3 Implement WRK-1 storage, access checks and new RPCs. Add laws in `tests/work-intake-laws/` for retries, alternate URL forms, changed global ID formats both during confirmation and on later inspection, changed numeric repository IDs, scopes, simultaneous confirmations and changed attempts with the same commit. Compare file bytes and IDs on refusal and retry. Exercise a crash, corrupt files and symlinks.
- [x] 1.4 Connect CLI-1 and register the JSONL schema. Test text and JSONL across inspect, track, list and show. Document and run the URL examples in a temporary repository with fake `gh`. Count one read per online command, zero offline and no GitHub writes. Confirm that a passing rerun leaves the original failure available after restart.

## 2. Decide whether to promote the failure

Bead: moonbase-mie.2

- [x] 2.1 Complete A9001 and confirm it fails before INT-1. Check that replacing the failed attempt with a passing one, creating a Draft during tracking or marking delivery verified each fails the scenario independently.
- [x] 2.2 Implement INT-1 preview, approval and recovery. Check missing titles through the CLI and direct RPCs before any write. Test that the explicit URL and commit survive in the approved Draft. Check a stale digest, an edited file, an interrupted discovery write and a retry after a lost reply. Verify exactly one discovery and one Draft offline.
- [x] 2.3 Document and exercise both stopping points. Confirm a passing rerun cannot publish a Draft or verify delivery. Then publish the reviewed Ready revision through the existing handoff and check the reserved merge and fresh evidence. Exercise a later revision and unrelated evidence.
- [x] 2.4 Upgrade from `7fd39b4e`, roll back and upgrade again with mixed work. Check all older RPCs, including mutation by ID, and the mixed lookup after publication. Check both directions with matching versions. Reject incompatible versions before dispatch and unsupported commands without replay. Compare legacy records, Project links and approval digests. Run intake, ledger, Today and delivery regressions, `mise run check` and `mise run validate:openspec`. Record the tested revision, results and gaps.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.

## Verification

Tested `cb03e1e1fc12afc244485f0e8170e3ae109fcd51` on Linux x64.
See [Track a failed GitHub Actions run](../../../../docs/guides/track-github-actions.md).

- A9001 failed first on unsupported inspection and then on the missing
  product title. The completed journey rejects a substituted passing
  attempt, premature Draft, false verification and unauthorized publication
  in separate negative tests.
- In temporary repositories, the release CLI used a fake `gh` for both
  GET forms. Ten concurrent confirmations saved one private record.
  A forced server exit, offline restart and retry preserved its ID,
  timestamp and bytes. Changed observations, invalid UTF-8, duplicate
  keys, timeouts, both pipe limits, corrupt records, interrupted writes
  and symlinks were exercised. A second instance refused the reference.
- GitHub CLI 2.105.0 used a local Unix socket for ten GETs. Both paths
  preserved exact integers around 2^53 and through the signed 64-bit
  maximum. Overflow and duplicate conclusions were refused.
- A passing rerun left the original failure intact. Offline promotion
  required a title and current digest. Recovery kept one discovery and
  one Draft. Revision 3 required a verified Ready handoff. Revision 4
  preserved that delivery link. Only fresh passing checks at the selected
  merge verified delivery. The delivery journey made three GitHub reads,
  all before offline review. Neither journey wrote to GitHub.
- Upgrade, rollback to `7fd39b4e` and re-upgrade preserved issue and
  Discussion records, a Project link and the approval digest. Older
  RPCs refused Actions mutations by ID. Unsupported commands requested
  an upgrade without replay. Versions 0.17 and 0.18 refused mismatches
  in both directions before any provider read.
- Review corrections covered provider replies that already carry a
  confirmation or name another run, the 256-character Unicode boundary
  and the distinction between a JSONL preview and a saved work ID.
- After formatting, the first full test run exceeded the existing
  five-second shutdown test limit during concurrent builds. The unchanged
  test passed three isolated runs and the clean full run.
  `MOON_TEST_JOBS=4 mise run check` passed all eight stages. All 4,210
  Wasm, 2,924 Wasm GC, 4,297 JavaScript and 4,395 native tests passed.
  Both launch configurations passed ten scenarios. OpenSpec validation
  passed 146 items and 22 acceptance tests.
- The site build and checks passed. Chromium, WebKit and Firefox passed
  the Linux browser suite. That build started before the final review
  corrections. Web source was unchanged. Live GitHub, macOS and Windows
  remain untested.
