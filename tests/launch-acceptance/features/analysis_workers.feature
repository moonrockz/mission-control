Feature: Analysis workers keep the hub responsive
  Large workspace analysis runs in a supervised child worker process so hub RPCs stay
  responsive, warm reloads reuse the same worker, and stopping the server leaves no
  orphan worker processes behind.

  Scenario: Large workspace analysis keeps the hub responsive and leaves no orphan worker
    Given a large synthetic workspace "/big"
    And the project "/big"
    When the view "board" connects
    And the view "board" loads the board for "/big" while polling the hub every 100 ms
    Then the hub stayed responsive without disconnecting
    When the view "board" reloads the warm board for "/big"
    Then the server log shows one reused worker for the default instance
    When a user runs "mission-control stop"
    Then the command exits with 0
    And no analysis worker process remains running
