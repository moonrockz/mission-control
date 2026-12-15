Feature: Improvement evidence

  Scenario: Recover a completed run
    Given a private project journal
    When a committed run is collected twice after restart
    Then the two run events and a late verdict survive once

  Scenario: Correlate distinct references
    Given a private project journal
    When CI and automation report one failed attempt and CI reports a retry
    Then the reviewer sees two failures until CI access is revoked

  Scenario: Attribute feedback to the person
    Given a private project journal
    When a reviewer submits feedback for a product, work item and step twice
    Then the original author, time and supporting references survive and changes conflict

  Scenario: Late trial outcome
    Given a private project journal
    When a provider records a result after rollback
    Then the result retains trial attribution and another project cannot see it

  Scenario: Refuse unauthorized writes
    Given a private project journal
    When a worker tries to contribute and a person cites a restricted source
    Then both requests fail and revoked authority hides the project
