Feature: Access
  Only the user of the machine can open and control Mission Control.

  The browser test shows that the token leaves the address, and that a view connects
  again after a reload. A browser in these scenarios is a program that sends the same
  requests.

  Background:
    Given the instance "review-42" runs

  Scenario: Control request without the secret
    When a program sends "POST /control/stop"
    Then the status is 403
    And the instances that run are "review-42"

  Scenario: Second browser in the time limit
    When the browser "first" opens the link
    And the browser "second" opens the same link
    Then the browser "first" can use the instance "review-42"
    And the browser "second" can use the instance "review-42"

  Scenario: Two instances in one browser
    Given the instance "nightly" runs
    When the browser "first" opens the link
    And the browser "first" opens the link of the instance "nightly"
    Then the browser "first" can use the instance "review-42"
    And the browser "first" can use the instance "nightly"

  Scenario: Another local server reads the cookie
    When the browser "first" opens the link
    And a program sends "POST /hub/negotiate?negotiateVersion=1" with the cookie of "first"
    Then the status is 403

  Scenario: Keys of two sessions
    When the browser "first" opens the link
    And the browser "second" opens the same link
    And a program sends "POST /hub/negotiate?negotiateVersion=1" with the cookie of "first" and the key of "second"
    Then the status is 403

  Scenario: One browser signs out
    When the browser "first" opens the link
    And the browser "second" opens the same link
    And a program sends "POST /session/end" as "first"
    Then the status is 204
    And the instance "review-42" refuses the browser "first" with 403
    And the browser "second" can use the instance "review-42"
    When a program sends "POST /hub/negotiate?negotiateVersion=1" as "first"
    Then the status is 403
    When a user runs "mission-control project list"
    Then the command exits with 0
    When the browser "first" opens the link
    Then the browser "first" can use the instance "review-42"

  Scenario: Sign-out from one of two instances in one browser
    Given the instance "nightly" runs
    When the browser "first" opens the link
    And the browser "first" opens the link of the instance "nightly"
    And a program sends "POST /session/end" as "first"
    Then the status is 204
    And the instance "review-42" refuses the browser "first" with 403
    And the browser "first" can use the instance "nightly"

  Scenario: Sign-out with the key of another browser
    When the browser "first" opens the link
    And the browser "second" opens the same link
    And a program sends "POST /session/end" with the cookie of "first" and the key of "second"
    Then the status is 403
    And the browser "first" can use the instance "review-42"
    And the browser "second" can use the instance "review-42"

  Scenario: Address without a link
    When a program sends "GET /"
    Then the status is 403
    And the page has "mission-control web --instance review-42"

  Scenario: Web page of another site
    When the browser "first" opens the link
    And a program sends "POST /hub/negotiate?negotiateVersion=1" as "first" with the "Origin" "https://example.com"
    Then the status is 403

  Scenario: Name that points to the machine
    When the browser "first" opens the link
    And a program sends "GET /" as "first" with the "Host" "attacker.example:SERVER_PORT"
    Then the status is 403

  Scenario: Path of a project file
    Given the project "/code/docs"
    And the file "/code/docs/notes.txt" with the text "private"
    When the browser "first" opens the link
    And a program sends "GET /code/docs/notes.txt" as "first"
    Then the status is 404
    When a program sends "GET /notes.txt" as "first"
    Then the status is 404
