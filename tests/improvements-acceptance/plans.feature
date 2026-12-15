Feature: Reviewed improvement plans

  Scenario: Repeated failed checks
    Given a private project journal
    When two distinct attempts fail and a reviewer dismisses the pattern
    Then replay retains the dismissal and a worker cannot accept it

  Scenario: Human review of assisted claims
    Given a private project journal
    When the reviewer merges a personal and an assisted claim
    Then an agent cannot add a hidden citation or see revoked evidence

  Scenario: Two draft contexts
    Given a private project journal
    When a person drafts directly and with assistance in both contexts
    Then stale parents and revoked requests cannot add a run

  Scenario: Historical evidence
    Given a private project journal
    When a person cites two completed runs
    Then the independent draft leaves both runs closed
