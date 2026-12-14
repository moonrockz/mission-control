Feature: A bounded workflow trial

  Scenario: Offline deadline
    Given an owner approved two issue triggers
    When the server restarts at the deadline with reserved work
    Then no issue opens and the original rules resume

  Scenario: Independent decisions
    Given an owner approved two issue triggers
    When the owner cancels with the second provider inside the call
    Then the late issue remains and each closure needs its own grant
