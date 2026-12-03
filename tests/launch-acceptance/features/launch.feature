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

  Scenario: Start the window
    Given the desktop app is in "/base/desktop/review-42"
    When a user runs "mission-control desktop"
    Then the command exits with 0
    And the app in "/base/desktop/review-42" gets the arguments "--instance review-42"
    And the instances that run are "review-42"
    And standard output is the line "Opened the window of Mission Control."
    And standard error has "Mission Control VERSION is running at http://127.0.0.1:SERVER_PORT."

  Scenario: Window with a server that runs
    Given the desktop app is in "/base/desktop/review-42"
    And the instance "review-42" runs
    When a user runs "mission-control desktop"
    Then the command exits with 0
    And the app in "/base/desktop/review-42" gets the arguments "--instance review-42"
    And the server is the same

  Scenario: Window for the current folder
    Given the desktop app is in "/base/desktop/review-42"
    And the folder "/code/my docs"
    When a user runs "mission-control desktop ." in "/code/my docs"
    Then the command exits with 0
    And the app in "/base/desktop/review-42" gets the arguments "--instance review-42 --folder '/code/my docs'"
    And the project list is "/code/my docs"

  Scenario: Window for a folder that does not exist
    Given the desktop app is in "/base/desktop/review-42"
    When a user runs "mission-control desktop /code/nope"
    Then the command exits with 1
    And standard error has "/code/nope does not exist"
    And no desktop app starts
    And the instances that run are ""

  Scenario: App for the instance
    Given the desktop app is in "/base/desktop/dev"
    And the desktop app is in "/base/desktop/stable"
    When a user runs "mission-control desktop --instance dev"
    Then the command exits with 0
    And the app in "/base/desktop/dev" gets the arguments "--instance dev"
    And the instances that run are "dev"

  Scenario: App for the channel
    Given the desktop app is in "/base/desktop/stable"
    When a user runs "mission-control desktop --instance dev"
    Then the command exits with 0
    And the app in "/base/desktop/stable" gets the arguments "--instance dev"
    And the instances that run are "dev"

  Scenario: App of the environment variable
    Given the desktop app is in "/base/desktop/review-42"
    And the desktop app is in "/other app"
    And the variable MISSION_CONTROL_DESKTOP names the app in "/other app"
    When a user runs "mission-control desktop"
    Then the command exits with 0
    And the app in "/other app" gets the arguments "--instance review-42"

  Scenario: Not installed
    When a user runs "mission-control desktop"
    Then the command exits with 1
    And standard output is empty
    And standard error has "the desktop app is not installed"
    And standard error has "mission-control web"
    And the instances that run are ""

  Scenario: The server of the window does not answer
    Given the desktop app is in "/base/desktop/review-42"
    And the desktop app does not start the server
    When a user runs "mission-control desktop"
    Then the command exits with 1
    And standard error has "The server did not answer in 10 seconds."
    And standard error has "The last lines of /base/instances/review-42/server.log:"
    And standard error has "no window"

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

  Scenario: Window is started
    Given the desktop app is in "/base/desktop/review-42"
    When a user runs "mission-control desktop --format jsonl"
    Then the last record is "desktop.started" of the instance "review-42"
    And standard output has 1 lines, and each is a "desktop.started" record

  Scenario: Nothing to stop
    When a user runs "mission-control stop --format jsonl"
    Then the last record is "server.stopped" of the instance "review-42"
    And the last record says that no server ran
