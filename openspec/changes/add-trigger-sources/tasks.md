# Tasks

## 1. Observe runs and branch conditions

- [ ] 1.1 Connect a committed stream reader and periodic recovery to the server lifetime. Replay each supported event with a fake clock and check stable identities in tests/triggers-acceptance.
- [ ] 1.2 Add branch and pull request sampling with bounded backoff. Test budget re-entry, missing tools, repeated results and late replies for a former head. Document polling limits.

## 2. Watch files within permitted roots

- [ ] 2.1 Add worktree and external root observation through a permit interface that refuses by default. Test real containment, links, permit loss, unavailable roots and distinct worktrees on supported platforms.
- [ ] 2.2 Add filters, debounce and complete snapshot comparisons. Test save bursts, rename ambiguity and exclusions in tests/triggers-laws and document which offline differences can be recovered.

## 3. Recover time and observations

- [ ] 3.1 Add elapsed and recurring sources. Verify timer reset with and without a complete history, gap, overlap, leap day, unsupported zone and late startup with a deterministic clock and document the schedule syntax.
- [ ] 3.2 Persist versioned checkpoints with the observation handoff. Interrupt a scan and a cursor update in tests/triggers-acceptance and verify restart does not lose committed work or invent deletions.

## Workflow follow-up

- Record the review and wave gate on [#118](https://github.com/moonrockz/mission-control/issues/118). Tick tasks after the integration branch passes Strict and archive in the campaign archive wave.
