# Tasks

## 1. Record a run fact

- [x] 1.1 Define scoped occurrence, evidence and correlation types. Add tests/improvements-laws/ and tests/improvements-acceptance/ under the existing tests module. Verify that moon test discovers both packages. Check duplicate delivery and event ordering with property-based laws on all supported targets.
- [x] 1.2 Connect the project store and committed run adapter. Test a crash before acknowledgement and replay through the server. Document the recovery boundary.

## 2. Collect related evidence

- [x] 2.1 Add delivery health and verdict, trigger and CI adapters. Test one attempt with two references, a genuine retry and an unavailable range.
- [x] 2.2 Add attributed feedback for work and products. Test duplicate submissions, conflicting payloads and a completed run. Document source identity and feedback in the guide and dictionary.

## 3. Read evidence safely

- [x] 3.1 Add authorized queries and trial attribution. Test project isolation, revoked access, derived counts, a missing source and late results.
- [x] 3.2 Document reader and collector permissions. Verify the examples against acceptance fixtures and run the dictionary and guide checks.

## Workflow follow-up

- Record review and verification on [#119](https://github.com/moonrockz/mission-control/issues/119). Tick tasks and archive after the campaign passes Strict checks.
