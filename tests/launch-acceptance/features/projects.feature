Feature: Projects
  The list of the folders that the user works in.

  Scenario: Inspect a registered folder without writing to it
    Given the project "/code/research"
    When a user runs "mission-control setup . --status" in "/code/research"
    Then the command exits with 0
    And standard output has "No product linked yet."
    And standard output has "/code/research"
    And the project list is "/code/research"

  Scenario: First project
    Given the folder "/code/research"
    When a user runs "mission-control project add /code/research --format jsonl"
    Then the command exits with 0
    And the last record is the project "research" with the path "/code/research"
    And the project list is "/code/research"

  Scenario: Path of a file
    Given the project "/code/research"
    And the file "/code/notes.txt" with the text "a note"
    When a user runs "mission-control project add /code/notes.txt"
    Then the command exits with 1
    And standard error has "/code/notes.txt is not a folder"
    And the project list is "/code/research"

  Scenario: Another way to write the path
    Given the project "/code/research"
    When a user runs "mission-control web /code/research/../research/ --no-open"
    Then the command exits with 0
    And the link opens "/code/research"
    And the project list is "/code/research"

  Scenario: Same name
    Given the project "/work/docs"
    And the project "/home/docs"
    When a user runs "mission-control project list"
    Then standard output has "docs (work)"
    And standard output has "docs (home)"

  Scenario: Folder in a project
    Given the project "/code/research"
    And the project "/code/research/papers"
    And the folder "/code/research/papers/2026"
    When a user runs "mission-control web --no-open" in "/code/research/papers/2026"
    Then the link opens Home with "/code/research/papers" in context

  Scenario: Other folder
    Given the project "/code/research"
    And the project "/code/docs"
    When a user runs "mission-control web /code/research --no-open"
    And a user runs "mission-control web --no-open" in "/"
    Then the link opens Home with "/code/research" in context

  Scenario: Files stay
    Given the project "/code/research"
    And the file "/code/research/a.md" with the text "keep"
    When a user runs "mission-control project remove /code/research"
    Then the project list is ""
    And the text of the file "/code/research/a.md" is "keep"

  Scenario: Folder was moved
    Given the project "/code/research"
    When a user moves the folder "/code/research" to "/code/moved"
    And the view "first" connects
    Then the view "first" lists "/code/research" as missing

  Scenario: Two views
    Given the folder "/code/docs"
    When the view "first" connects
    And the view "second" connects
    And the view "first" adds the project "/code/docs"
    Then the view "second" lists "/code/docs"

  Scenario: Project that was never opened
    Given the project "/code/docs"
    When a user runs "mission-control project show docs --format jsonl"
    Then the last record has the time when the user added it and no time of the last open

  Scenario: Removed and added again
    Given the project "/code/one"
    And the project "/code/two"
    And the project "/code/docs"
    Then re-adding "/code/docs" produces the same project URN

  Scenario: Newer format
    Given the file "/base/instances/review-42/projects.toml" with the text "format = 99"
    When a user runs "mission-control web --no-open"
    Then the command exits with 1
    And standard error has "/base/instances/review-42/projects.toml"
    And the text of the file "/base/instances/review-42/projects.toml" is "format = 99"
    And the instances that run are ""

  Scenario: Special characters in the name of a folder
    Given the folder "/code/a b&c#d%20+é"
    When a user runs 'mission-control project add "/code/a b&c#d%20+é"'
    Then the command exits with 0
    When a user runs "mission-control project list --format jsonl"
    Then the last record is the project "a b&c#d%20+é" with the path "/code/a b&c#d%20+é"
    When a user runs 'mission-control web "/code/a b&c#d%20+é" --no-open'
    Then the link opens "/code/a b&c#d%20+é"
    And the project list is "/code/a b&c#d%20+é"

  Scenario: Registered checkout guidance survives a restart
    Given the project "/code/research"
    When a user runs "mission-control setup /code/research"
    Then the command exits with 0
    And standard output has "No product linked yet."
    When a user runs "mission-control stop"
    Then the command exits with 0
    When a user runs "mission-control setup . --status" in "/code/research"
    Then the command exits with 0
    And standard output has "research"
    And standard output has "No people or teams saved yet."
