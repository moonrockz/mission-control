# Tasks

## 1. Read and simulate

- [ ] 1.1 Add contract operations and terminal routes for list, show and history. Check text, JSONL schemas and unsupported servers in tests/cli-acceptance and document the command examples.
- [ ] 1.2 Implement simulation and explicit evaluation. Compare the same event through both paths and verify a dry run has no executor, cursor, cooldown or approval changes.

## 2. Review and control triggers

- [ ] 2.1 Add preview, save and selected adoption. Test exact-byte conflicts, layer drift, unsafe paths, unrelated text preservation and per-run results. Document the review sequence.
- [ ] 2.2 Add pause, resume, grant and revoke with request identity checks. Verify operation rights and duplicate request behavior including read revocation between attempts through shared handlers and terminal fixtures.

## 3. Respond to pending work

- [ ] 3.1 Add approval and action item queries, approval, rejection and response. Verify concurrent decisions and question routing across clients. Document nonzero exits and safe reasons.
- [ ] 3.2 Add JSONL round-trip laws in tests/cli-laws. Run the documented budget scenario with the real native and Wasm command in tests/launch-acceptance and verify one stored outcome.

## Workflow follow-up

- Record the review and wave gate on [#118](https://github.com/moonrockz/mission-control/issues/118). Tick tasks after the integration branch passes Strict and archive in the campaign archive wave.
