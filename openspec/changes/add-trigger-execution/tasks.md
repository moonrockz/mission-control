# Tasks

## 1. Reserve an occurrence

- [ ] 1.1 Add the pure evaluator and reservation store with production dispatch disabled. Prove replay, loop limits, cooldown and duplicate suppression in tests/triggers-laws.
- [ ] 1.2 Race two workers and interrupt each durable transition in tests/triggers-acceptance. Verify one result per eligible rule after interruption between two reservations, safe recovery and visible uncertainty. Document retry limits.

## 2. Execute a permitted action

- [ ] 2.1 Connect the four adapters through a required decision port. Test trusted registry lookup, missing providers, model restrictions, issue receipt loss and duplicate item suppression with isolated fixtures.
- [ ] 2.2 Validate verdicts and attach input and output references. Verify the budget example for all three verdicts and an invalid response. Check Verdict and Action item in the dictionary and check the run guide examples.

## 3. Control active revisions

- [ ] 3.1 Bind immutable rule sets at run start. Check legacy runs, failed starts, missing snapshots, selected adoption, stale previews and unchanged workflow digest checks.
- [ ] 3.2 Serialize pause, resume, adoption and start across workers. Test queued and running actions across restart and document the outcome of each control.

## Workflow follow-up

- Record the review and wave gate on [#118](https://github.com/moonrockz/mission-control/issues/118). Tick tasks after the integration branch passes Strict and archive in the campaign archive wave.
