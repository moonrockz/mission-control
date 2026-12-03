Feature: Project commands
  A person, a script or an agent manages the projects from the command line.

  Scenario: No server runs
    Given the instances that run are ""
    When a user runs "mission-control project list"
    Then the command exits with 0
    And the instances that run are "review-42"
    And no browser opens

  Scenario: New project
    Given the folder "/code/docs"
    When a user runs "mission-control project add /code/docs"
    Then the command exits with 0
    And standard output is the line "Added docs (1) /code/docs"

  Scenario: Project that is in the list
    Given the project "/code/docs"
    When a user runs "mission-control project add /code/docs"
    Then the command exits with 0
    And standard output is the line "Already in the list: docs (1) /code/docs"

  Scenario: Folder does not exist
    When a user runs "mission-control project add /code/nope"
    Then the command exits with 1
    And standard error has "/code/nope does not exist"

  Scenario: Two projects
    Given the project "/code/research"
    And the project "/work/docs"
    When a user runs "mission-control project list"
    Then the command exits with 0
    And the lines of standard output are:
      """
      1  research  /code/research
      2  docs      /work/docs
      """

  Scenario: No projects
    When a user runs "mission-control project list"
    Then the command exits with 0
    And standard output is empty
    And standard error has "No projects."

  Scenario: Current folder
    Given the project "/code/research"
    And the folder "/code/research/data"
    When a user runs "mission-control project show" in "/code/research/data"
    Then the command exits with 0
    And standard output has "/code/research"
    And standard output has "Folder found"
    And standard output has "never"

  Scenario: Current folder is in no project
    Given the project "/code/research"
    And the folder "/work"
    When a user runs "mission-control project show" in "/work"
    Then the command exits with 1
    And standard error has "no project contains /work"
    And standard error has "mission-control project add"

  Scenario: Remove by name
    Given the project "/code/docs"
    And the file "/code/docs/a.md" with the text "keep"
    When a user runs "mission-control project remove docs"
    Then the command exits with 0
    And standard output is the line "Removed docs (1) /code/docs. Its files are still there."
    And the project list is ""
    And the text of the file "/code/docs/a.md" is "keep"

  Scenario: No project given
    When a user runs "mission-control project remove"
    Then the command exits with 2
    And standard error has "the argument PROJECT is missing"

  Scenario: Unknown project
    When a user runs "mission-control project show nope"
    Then the command exits with 1
    And standard error has "no project matches 'nope'"

  Scenario: Folder that no longer exists
    Given the project "/code/old"
    And the user can delete the folder "/code/old"
    When a user runs "mission-control project list"
    Then standard output has "Folder not found"
    When a user runs "mission-control project remove /code/old"
    Then the command exits with 0
    And the project list is ""

  Scenario: Two projects with one name
    Given the project "/work/docs"
    And the project "/home/docs"
    When a user runs "mission-control project remove docs"
    Then the command exits with 1
    And standard error has "1  /work/docs"
    And standard error has "2  /home/docs"
    And the project list is "/work/docs, /home/docs"

  Scenario: Add from the terminal
    Given the folder "/code/docs"
    When the view "first" connects
    And a user runs "mission-control project add /code/docs"
    Then the view "first" lists "/code/docs"
    And the view "first" gets no other project to open

  Scenario: Folder behind a link
    Given the folder "/code/docs/api"
    And the link "/link" to the folder "/code/docs"
    When a user runs "mission-control project add ." in "/link"
    Then standard output is the line "Added docs (1) /code/docs"
    When a user runs "mission-control project show" in "/link/api"
    Then the command exits with 0
    And standard output has "/code/docs"
    When a user runs "mission-control web /code --no-open"
    And a user runs "mission-control web --no-open" in "/link/api"
    Then the link opens "/code/docs"
    When a user runs "mission-control project show /link"
    Then the command exits with 0
    When a user runs "mission-control project remove /link"
    Then the command exits with 0
    And standard output is the line "Removed docs (1) /code/docs. Its files are still there."
    And the project list is "/code"

  @windows
  Scenario: Windows path
    Given the folder "C:\code\docs"
    When a user runs "mission-control project add C:\code\docs"
    Then the command exits with 0
    And the project list is "C:\code\docs"

  Scenario: List for a script
    Given the project "/code/research"
    And the project "/work/docs"
    When a user runs "mission-control project list --format jsonl"
    Then standard output has 2 lines, and each is a "project" record

  Scenario: Empty list for a script
    When a user runs "mission-control project list --format jsonl"
    Then the command exits with 0
    And standard output is empty
