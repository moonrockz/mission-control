Feature: Investigate a failed calendar check
  Scenario: A9001 A passing rerun
    Given attempt 1 of calendar run 9001 failed on the midnight reminder test
    When Maya inspects the run and confirms tracking
    Then one work item records attempt 1 and its commit without creating intent
    When attempt 2 passes and Maya opens the item offline after restart
    Then attempt 1 is still failed and delivery is unverified
    When Maya previews and approves the midnight reminder request
    Then one discovery refers to attempt 1 and one Draft also names its commit
    And the passing rerun does not authorize publication
