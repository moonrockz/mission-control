Feature: Review improvement work across clients

  Scenario: A verified agent reports a problem for a person to check
    Given an isolated project with a verified improvement owner
    When an agent contributes feedback and a person reviews the outcome
    Then the owner can record the return check without a trial

  Scenario: A reviewer shares evidence and makes a scoped trial decision
    Given an isolated project with a verified improvement owner
    When the reviewer accepts a cited learning and drafts both kinds of plan
    Then the workbench requires a fresh selection and reports the owner's cancellation
