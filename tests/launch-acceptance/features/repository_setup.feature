Feature: Review local repository setup from the terminal
  Each change uses the location and choices that the person reviewed.

  Background:
    Given an isolated home for repository setup

  Scenario: Cancel before registering an existing checkout
    Given the git repository "/code/research"
    And the file "/code/research/notes.txt" with the text "local work"
    When a user runs "mission-control setup --existing . --interactive" in "/code/research" with standard input:
      """
      no
      """
    Then the command exits with 0
    And standard output has "Location · /code/research"
    And standard output has "Cancelled. No changes made."
    And nothing is at "/code/research/mission-control.toml"
    And nothing is at "/code/research/kb"
    And the text of the file "/code/research/notes.txt" is "local work"
    And the project list is ""
    When a user runs "mission-control setup --existing /code/research --workflow"
    Then the command exits with 0
    And standard output has "Register the local checkout"
    And standard output has "Add · kb/product.md"
    When a user confirms "mission-control setup --existing /code/research --workflow" with the last review
    Then the command exits with 0
    And the text of the file "/code/research/notes.txt" is "local work"
    When a user runs "mission-control setup --existing . --workflow" in "/code/research"
    Then the command exits with 0
    And standard output has "Product · keep"
    And standard output has "Workflow · keep"
    And standard output does not have "Add ·"

  Scenario: Only the reviewed additions can create a starter
    When a user runs "mission-control setup --starter garden --no-product"
    Then the command exits with 0
    And standard output has "Product · skip"
    And standard output has "--confirm"
    And nothing is at "/base/instances/review-42/repositories/garden"
    When a user confirms "mission-control setup --starter garden" with the last review
    Then the command exits with 1
    And nothing is at "/base/instances/review-42/repositories/garden"
    When a user runs "mission-control setup --starter garden --no-product"
    And a user confirms "mission-control setup --starter garden --no-product" with the last review
    Then the command exits with 0
    And standard output has "Repository setup complete"
    And a folder is at "/base/instances/review-42/repositories/garden/.git"
    And nothing is at "/base/instances/review-42/repositories/garden/kb/product.md"
    And nothing is at "/base/instances/review-42/repositories/garden/kb/calendar-reminder.md"
    When a user reviews the returned project and workspace
    Then the command exits with 0
    And standard output has "Selected workspace · urn:mc:ws:"
    And standard output has "Location · /base/instances/review-42/repositories/garden"
    When a user confirms "--reset-demo" for the returned project
    Then the command exits with 1
    And a folder is at "/base/instances/review-42/repositories/garden/.git"

  Scenario: A demo name cannot replace an existing folder
    Given the file "/base/instances/review-42/demos/orbit/notes.txt" with the text "keep"
    When a user runs "mission-control setup --demo orbit --interactive" with standard input:
      """
      yes
      """
    Then the command exits with 1
    And standard output has "Conflict ·"
    And standard output does not have "Apply this review?"
    And the text of the file "/base/instances/review-42/demos/orbit/notes.txt" is "keep"
    And nothing is at "/base/instances/review-42/demos/orbit/.git"

  Scenario: Try an example separately from private work, restart, reset and exit
    Given the git repository "/code/research"
    And the file "/code/research/notes.txt" with the text "local work"
    When a user runs "mission-control setup --existing /code/research --demo-copy --interactive" with standard input:
      """
      yes
      """
    Then the command exits with 0
    And standard output has "Orbit Calendar demo"
    And standard output has "Project · urn:mc:proj:"
    And nothing is at "/base/instances/review-42/demos/research-demo/notes.txt"
    And the text of the file "/code/research/notes.txt" is "local work"
    And nothing is at "/code/research/kb"
    Given the file "/base/instances/review-42/demos/research-demo/notes.txt" with the text "my edit"
    When a user runs "mission-control stop"
    Then the command exits with 0
    When a user confirms "--reset-demo" for the returned project
    Then the command exits with 0
    And standard output has "Repository setup complete"
    And the text of the file "/base/instances/review-42/demos/research-demo/notes.txt" is "my edit"
    And nothing is at "/base/instances/review-42/demos/orbit-calendar/notes.txt"
    And a folder is at "/base/instances/review-42/demos/orbit-calendar/.git"
    When a user confirms "--exit-demo" for the returned project
    Then the command exits with 0
    And a folder is at "/base/instances/review-42/demos/orbit-calendar/.git"
    And the text of the file "/code/research/notes.txt" is "local work"
