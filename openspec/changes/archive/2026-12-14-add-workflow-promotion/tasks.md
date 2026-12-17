# Tasks

## 1. Review the source change

- [x] 1.1 Create the impact preview, owner decision and reviewable change for the owning source. Test a stale preview, missing authority and protected source in tests/improvements-acceptance/.
- [x] 1.2 Verify human review, merged content and inherited inputs. Exercise an open request, altered merge, matching squash, delayed merge event after a revert and a source change between preview and adoption in a repository fixture. Document proof and synchronization.

## 2. Transition participants

- [x] 2.1 Resolve new starts from the merged revision. Test a new run before and after synchronization and verify the source stays independent from trial pins.
- [x] 2.2 Commit guarded participant transitions and audit outcomes. Check idempotence, expiry ordering and isolation with property-based laws in tests/improvements-laws/. Document changed pins and rollback after a partial result.

## 3. Adopt selectively

- [x] 3.1 Implement explicit selection, preview and per-run checks. Test a mixed batch with stale, revoked, incompatible, unselected and eligible runs, then interrupt and resume. Advance an unselected run on its original workflow after restart.
- [x] 3.2 Document the adoption decisions and dictionary terms. Verify the recorded outcomes and fresh preview path with the repository fixture.

## Workflow follow-up

- Record review and verification on [#119](https://github.com/moonrockz/mission-control/issues/119). Tick tasks and archive after the campaign passes Strict checks.
