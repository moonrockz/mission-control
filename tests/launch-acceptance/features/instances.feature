Feature: Instances
  Separate copies of Mission Control run at the same time and do not change each other.

  Each scenario has an empty folder, which is `/` in the texts, and its own base folder
  `/base` in it. A command uses the instance `review-42`, which has a free port, when the
  scenario names no other one.

  Scenario: Valid name
    When a user runs "mission-control stop --instance review-42"
    Then the command exits with 0

  Scenario: Name with 33 characters
    When a user runs "mission-control web --no-open --instance abcdefghijklmnopqrstuvwxyz1234567"
    Then the command exits with 2
    And standard error has "'abcdefghijklmnopqrstuvwxyz1234567' is not a valid value of '--instance'"
    And standard error has "a name has 1 to 32 lower-case letters, digits and hyphens, and starts with a letter"

  Scenario: Path characters
    When a user runs "mission-control web --no-open --instance ../stable"
    Then the command exits with 2
    And standard error has "'../stable' is not a valid value of '--instance'"
    And nothing is at "/base"

  Scenario: Option before environment
    Given the environment variable "MISSION_CONTROL_INSTANCE" is "nightly"
    When a user runs "mission-control web --no-open --port 0 --instance insiders --format jsonl"
    Then the command exits with 0
    And the last record is "web.ready" of the instance "insiders"
    And the instances that run are "insiders"

  Scenario: No name
    Given the environment variable "MISSION_CONTROL_INSTANCE" is ""
    When a user runs "mission-control stop --format jsonl"
    Then the last record is "server.stopped" of the instance "stable"

  Scenario: Test with its own home
    Given the instance "stable" runs
    Then a folder is at "/base/instances/stable"

  @unix
  Scenario: File rights on Linux
    Given the instance "review-42" runs
    Then the rights of "/base/instances/review-42" are "rwx------"
    And the rights of "/base/instances/review-42/server.json" are "rw-------"

  Scenario: Projects are separate
    Given the instance "stable" runs
    And the instance "nightly" runs
    And the folder "/code/docs"
    When a user runs "mission-control project add /code/docs --instance nightly"
    Then the project list of the instance "nightly" is "/code/docs"
    And the project list of the instance "stable" is ""

  Scenario: Login is separate
    Given the instance "stable" runs
    And the instance "nightly" runs
    When the browser "first" opens the link of the instance "nightly"
    Then the browser "first" can use the instance "nightly"
    And the instance "stable" refuses the browser "first" with 403

  Scenario: Stop is separate
    Given the instance "stable" runs
    And the instance "nightly" runs
    When a user runs "mission-control stop --instance nightly"
    Then the command exits with 0
    And the instances that run are "stable"
