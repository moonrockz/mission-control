Feature: Factory situation and verification ledger
  As a software factory operator
  I want an event-sourced ledger of reviews, findings, evidence, and situations
  So that agents resume cleanly, never repeat fruitless loops, and merge safely offline

  Scenario: Scope-bound one-review rule and single-use owner authorization
    Given an open change "add-widget" requiring check "test:wasm"
    When a "code" review "rev-1" is recorded for scope "stage-1" at revision "r1"
    And a "code" review "rev-2" is attempted for scope "stage-1" at revision "r2"
    Then the last command is rejected with "ReviewBudgetReached"
    When owner "damian" authorizes an additional "code" review for scope "stage-1"
    And a "code" review "rev-2" is recorded for scope "stage-1" at revision "r2"
    And a "code" review "rev-3" is attempted for scope "stage-1" at revision "r3"
    Then the last command is rejected with "ReviewBudgetReached"

  Scenario: Behavioral finding requires matching reproduction and fresh passing evidence
    Given an open change "add-widget" requiring check "test:wasm"
    And a review "rev-1" opened behavioral blocker finding "F1" on check "test:wasm" requiring reproduction
    When passing evidence "ev-unrelated" is recorded for check "lint" on digest "d1" without addressing "F1"
    And closing finding "F1" with evidence "ev-unrelated" is attempted on digest "d1"
    Then the last command is rejected with "EvidenceDoesNotAddressFinding"
    When failed behavioral reproduction "ev-repro" is recorded for check "test:wasm" on digest "d0" addressing "F1"
    And passing behavioral evidence "ev-fix" is recorded for check "test:wasm" on digest "d1" addressing "F1" with reproduction "ev-repro"
    And finding "F1" is closed with evidence "ev-fix" on digest "d1"
    Then landing readiness on digest "d1" is "Ready"
    And landing readiness on digest "d2" is "Blocked"

  Scenario: Atomic loop-breaker blocks identical retry until inputs change
    Given an open change "add-widget" requiring check "test:wasm"
    And a blocker situation "S1" is opened on digest "d1"
    When failed attempt 1 is recorded on situation "S1" and digest "d1"
    And failed attempt 2 is recorded on situation "S1" and digest "d1"
    Then the last command persisted 2 events atomically
    And pre-flight attempt check on situation "S1" and digest "d1" is "Blocked"
    And pre-flight attempt check on situation "S1" and digest "d2" is "Allowed"

  Scenario: Offline merge preserves independent appends and rejects competing closes
    Given two offline streams for change "add-widget" with independent situations "SA" and "SB"
    When the two offline streams are merged
    Then the offline merge succeeds with 3 events
    Given two offline streams for change "add-widget" with competing closes
    When the two offline streams are merged
    Then the offline merge fails with "ChangeAlreadyClosed"
