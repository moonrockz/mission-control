Feature: Launch commands
  One command opens, inspects or stops Mission Control.

  The browser of each scenario is a program that writes the address that it gets.

  Scenario: First start
    When a user runs "mission-control web"
    Then the command exits with 0
    And standard output is one line that has only the link
    And the browser opens the link
    And the instances that run are "review-42"

  Scenario: Current folder
    Given the folder "/code/docs"
    When a user runs "mission-control web . --no-open" in "/code/docs"
    Then the project list is "/code/docs"
    And the link opens "/code/docs"

  Scenario: Folder that does not exist
    When a user runs "mission-control web /code/nope --no-open"
    Then the command exits with 1
    And standard error has "/code/nope does not exist"

  Scenario: No browser
    When a user runs "mission-control web --no-open"
    Then the command exits with 0
    And standard output is one line that has only the link
    And no browser opens

  Scenario: SSH session
    Given the environment variable "SSH_CONNECTION" is "192.0.2.1 50000 192.0.2.2 22"
    When a user runs "mission-control web"
    Then the command exits with 0
    And standard output is one line that has only the link
    And no browser opens

  Scenario: Browser does not open
    Given the environment variable "BROWSER" is "no-such-browser"
    When a user runs "mission-control web"
    Then the command exits with 0
    And standard output is one line that has only the link
    And standard error has "The browser did not open"

  Scenario: Other port
    Given the server runs on port PORT
    When a user runs "mission-control web --no-open --port OTHER_PORT"
    Then the command exits with 1
    And standard error has "already runs on port PORT, not on port OTHER_PORT"
    And the server is the same

  Scenario: Free port with a server that runs
    Given the instance "review-42" runs
    When a user runs "mission-control web --no-open --port 0"
    Then the command exits with 0
    And the server is the same

  Scenario: Not a port
    When a user runs "mission-control web --no-open --port 70000"
    Then the command exits with 2
    And standard error has "'70000' is not a valid value of '--port'"

  Scenario: Script reads the link
    When a user runs "mission-control web --no-open"
    Then standard output is one line that has only the link
    And standard error has "Mission Control VERSION is running."

  Scenario: Two instances
    Given the instance "stable" runs
    And the instance "nightly" runs
    When a user runs "mission-control status"
    Then the command exits with 0
    And each line of standard output starts with the instances "nightly, stable"
    When a user runs "mission-control status --instance stable"
    Then each line of standard output starts with the instances "stable"

  Scenario: Nothing runs
    When a user runs "mission-control status"
    Then the command exits with 0
    And standard output is empty
    And standard error has "Mission Control is not running."

  Scenario: Stop
    Given the server runs on port PORT
    When a user runs "mission-control stop"
    Then the command exits with 0
    And standard output is the line "Mission Control stopped."
    When a user runs "mission-control web --no-open --port PORT"
    Then the command exits with 0

  Scenario: Server already runs
    Given the instance "review-42" runs
    When a user runs "mission-control serve"
    Then the command exits with 1
    And standard error has "the instance review-42 already runs at http://127.0.0.1:SERVER_PORT"
    And the server is the same

  @unix
  Scenario: Ctrl+C stops the server
    Given the command "mission-control serve" runs and prints a link
    When the user stops this command with Ctrl+C
    Then this command exits with 0
    And the instances that run are ""
    And no browser opens

  @windows
  Scenario: Windows folder
    Given the folder "C:\code\docs"
    When a user runs "mission-control web C:\code\docs --no-open"
    Then the command exits with 0
    And the project list is "C:\code\docs"
    And the link opens "C:\code\docs"

  Scenario: Web is ready
    When a user runs "mission-control web --no-open --format jsonl"
    Then the last record is "web.ready" of the instance "review-42"
    And the last record has the version, the address and the link

  Scenario: Nothing to stop
    When a user runs "mission-control stop --format jsonl"
    Then the last record is "server.stopped" of the instance "review-42"
    And the last record says that no server ran
