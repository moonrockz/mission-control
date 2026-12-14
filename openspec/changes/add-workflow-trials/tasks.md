# Tasks

## 1. Approve a bounded change

- [ ] 1.1 Build the preview, baseline and exact human approval command. Test changed content, selection, deadline, plan, pins, unauthorized actors and overlapping trials, protected overrides and boundaries just before start, at start and at expiry in tests/improvements-acceptance/.
- [ ] 1.2 Persist the selection and original pins and resolve participant configurations. Check isolation, restoration and unchanged sources with property-based laws in tests/improvements-laws/. Document eligibility and approval.

## 2. Stop and recover

- [ ] 2.1 Connect cancellation, expiry and recovery to every dispatch path and retry. Test a reserved action, a started provider and an offline expiry with a controlled clock and barriers.
- [ ] 2.2 Record completion, suppression and the trial comparison. Test missing samples, late results and completion of a participant. Document recovery and baseline measures.

## 3. Address external effects

- [ ] 3.1 Record effects and implement one human decision per remedy. Test separate issues, replay, revocation and uncertain provider outcomes with no automatic compensation.
- [ ] 3.2 Update the dictionary and operator guide. Verify the documented cancellation and remedy sequence against an acceptance fixture.

## Workflow follow-up

- Record review and verification on [#119](https://github.com/moonrockz/mission-control/issues/119). Tick tasks and archive after the campaign passes Strict checks.
