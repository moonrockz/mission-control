Feature: Port parity tracking and source spec drift detection

  Scenario: Passing offline status with present target specs
    Given a port manifest pinning commit "1b9a565a75929469951b1a0e41ad7e5273023b37" with entries:
      | source             | target           | status      | note |
      | event-primitives   | event-primitives | ported      |      |
      | sqlite-event-store |                  | not-started |      |
    And target spec "event-primitives" exists
    When offline port status is evaluated
    Then the report is ok
    And the report counts are total 2, ported 1, partial 0, in_progress 0, not_started 1, out_of_scope 0

  Scenario: Missing target spec for a ported capability fails status
    Given a port manifest pinning commit "1b9a565a75929469951b1a0e41ad7e5273023b37" with entries:
      | source           | target           | status | note |
      | event-primitives | event-primitives | ported |      |
    When offline port status is evaluated
    Then the report is not ok
    And the report has problem "missing-target-spec" for "event-primitives"

  Scenario: Source check detects unmapped and unknown capabilities
    Given a port manifest pinning commit "1b9a565a75929469951b1a0e41ad7e5273023b37" with entries:
      | source      | target | status      | note |
      | removed-cap |        | not-started |      |
    And the pinned source commit has capabilities "event-primitives,testing-kits"
    When port check is evaluated
    Then the report is not ok
    And the report has problem "unknown-source-capability" for "removed-cap"
    And the report has problem "unmapped-source-capability" for "event-primitives"
    And the report has problem "unmapped-source-capability" for "testing-kits"

  Scenario: Source check detects added, modified, and deleted capabilities including non-spec files
    Given a port manifest pinning commit "1b9a565a75929469951b1a0e41ad7e5273023b37" with entries:
      | source           | target           | status      | note |
      | event-primitives | event-primitives | ported      |      |
      | storage          | storage          | ported      |      |
      | storage/jsonl    | storage/jsonl    | ported      |      |
      | legacy-cap       |                  | not-started |      |
    And target spec "event-primitives" exists
    And target spec "storage" exists
    And target spec "storage/jsonl" exists
    And the pinned source commit has capabilities "event-primitives,legacy-cap,storage,storage/jsonl"
    And the compared source commit "2222222222222222222222222222222222222222" has capabilities "event-primitives,snapshots,storage,storage/jsonl"
    And the changed source paths are:
      | path                                     |
      | openspec/specs/event-primitives/design.md |
      | openspec/specs/storage/jsonl/spec.md     |
      | openspec/specs/snapshots/spec.md         |
      | openspec/specs/legacy-cap/spec.md        |
      | openspec/specs/.gitkeep                  |
    When port check is evaluated against compare ref "origin/main"
    Then the report is not ok
    And the report drift is:
      | capability       | change   |
      | event-primitives | modified |
      | legacy-cap       | deleted  |
      | snapshots        | added    |
      | storage/jsonl    | modified |
    And the JSON report is one line containing:
      """
      "command":"port check"
      "ok":false
      "code":"source-drift"
      """
