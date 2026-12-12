Feature: Dictionary commands
  A person, a script or an agent records and checks the domain terms of a workspace from the command line.

  Scenario: Add a term, show it and audit a guide
    Given the folder "/code/app/.mission-control/dictionary"
    And the file "/code/app/docs/guide.md" with the lines:
      """
      # Guide

      A ship train is late.
      """
    When a user runs 'mission-control dictionary add "Release train" --definition "A group of changes that go out together." --alt "ship train"' in "/code/app"
    Then the command exits with 0
    And standard output has "added  Release train  <https://mission-control.local/dict/release-train>  .mission-control/dictionary/local.ttl"
    When a user runs 'mission-control dictionary show "ship train"' in "/code/app"
    Then the command exits with 0
    And standard output has "Release train  <https://mission-control.local/dict/release-train>"
    And standard output has "non-preferred labels: ship train"
    And standard output has "definition: A group of changes that go out together."
    When a user runs "mission-control dictionary audit docs/guide.md" in "/code/app"
    Then the command exits with 1
    And standard output has "docs/guide.md:3: 'ship train' is a non-preferred label. Use 'Release train'."
    And standard output has "1 finding in 1 file"
    And the instances that run are ""

  Scenario: Dictionary file in the canonical form
    Given the folder "/code/app/.mission-control/dictionary"
    When a user runs 'mission-control dictionary add "Release train" --definition "A group of changes that go out together."' in "/code/app"
    And a user runs "mission-control dictionary format --check" in "/code/app"
    Then the command exits with 0
    And standard output has "unchanged  .mission-control/dictionary/local.ttl"

  Scenario: Terms for a script
    Given the folder "/code/app/.mission-control/dictionary"
    When a user runs 'mission-control dictionary add "Release train" --definition "A group of changes that go out together."' in "/code/app"
    And a user runs 'mission-control dictionary add "Feature flag" --definition "A switch that turns a feature on."' in "/code/app"
    And a user runs "mission-control dictionary show --format jsonl" in "/code/app"
    Then the command exits with 0
    And standard output has 2 lines, and each is a "dictionary.term" record

  Scenario: First term of a workspace from a different folder
    Given the file "/code/app/docs/guide.md" with the text "A guide with no term."
    And the folder "/work"
    When a user runs 'mission-control dictionary add "Release train" --definition "A group of changes that go out together." --root /code/app' in "/work"
    Then the command exits with 0
    And a folder is at "/code/app/.mission-control/dictionary"
    And nothing is at "/work/.mission-control"
    When a user runs "mission-control dictionary audit docs/guide.md --root /code/app" in "/work"
    Then the command exits with 0
    And standard output has "0 findings in 1 file"

  Scenario: Folder with no dictionary
    Given the folder "/code/app"
    When a user runs "mission-control dictionary show" in "/code/app"
    Then the command exits with 2
    And standard error has "--root"
