Feature: Server
  One background server keeps the state and the work of an instance.

  Scenario: No server runs
    Given the instances that run are ""
    When a user runs "mission-control web --no-open"
    Then the command exits with 0
    And the instances that run are "review-42"

  Scenario: A server runs
    Given the instance "review-42" runs
    When a user runs "mission-control web --no-open"
    Then the command exits with 0
    And the server is the same

  Scenario: Starter ends
    When a user runs "mission-control web --no-open"
    And a user runs "mission-control status"
    Then standard output is the line "review-42  VERSION  http://127.0.0.1:SERVER_PORT  0 views"

  @unix
  Scenario: Terminal closes
    When a user runs "mission-control web --no-open" in a terminal and the terminal closes
    And a user runs "mission-control status"
    Then standard output is the line "review-42  VERSION  http://127.0.0.1:SERVER_PORT  0 views"

  Scenario: Two starts at the same time
    When two commands "mission-control web --no-open" run at the same time
    Then both commands exit with 0 and have the same address
    And the instances that run are "review-42"

  Scenario: Server was killed
    Given the server runs in a process that the system can kill
    And the project "/code/docs"
    When the operating system kills the server
    And a user runs "mission-control web --no-open"
    Then the command exits with 0
    And the project list is "/code/docs"

  Scenario: Server cannot start
    Given the file "/base/instances/review-42/projects.json" with the text "half of a li"
    When a user runs "mission-control web --no-open"
    Then the command exits with 1
    And standard error has "the server did not start. /base/instances/review-42/projects.json cannot be used."
    And standard error has "The last lines of /base/instances/review-42/server.log:"

  Scenario: Request from another machine
    Given the instance "review-42" runs
    Then no program listens on the port of the server at "127.0.0.2"

  Scenario: Command finds the port in use
    Given another program listens on port PORT
    When a user runs "mission-control web --no-open --port PORT"
    Then the command exits with 1
    And standard error has "another program uses port PORT"
    And standard error has "--port"
    And the instances that run are ""

  Scenario: Older server
    Given a server with the version "0.0.1" runs
    When a user runs "mission-control web --no-open"
    Then the command exits with 0
    And standard error has "0.0.1 is running. To use VERSION: mission-control stop, then mission-control web."
    And standard output is one line that has only the link
    And the server is the same

  Scenario: Stop without open calls
    Given the server runs on port PORT
    When a user runs "mission-control stop"
    Then the instances that run are ""
    And a program can listen on port PORT

  Scenario: Project folder is free
    Given the folder "/code/docs"
    When a user runs "mission-control web . --no-open" in "/code/docs"
    Then the command exits with 0
    And the user can delete the folder "/code/docs"
    And the instances that run are "review-42"
