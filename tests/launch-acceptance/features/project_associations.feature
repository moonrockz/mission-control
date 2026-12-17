Feature: Project setup in the terminal
  The saved direct links explain which active Products count today.

  Background:
    Given the file "/code/research/kb/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Catalog
      ---
      """
    And the file "/code/research/kb/alpha.md" with the lines:
      """
      ---
      type: Product
      title: Alpha
      ---
      """
    And the file "/code/research/kb/suite.md" with the lines:
      """
      ---
      type: Product Suite
      title: Tools
      products: [/alpha.md]
      ---
      """
    When a user runs "mission-control setup /code/research" with standard input:
      """
      1

      """
    Then the command exits with 0
    And standard output has "Project setup · Incomplete"
    And the project list is "/code/research"

  Scenario: Resume, review two links, remove one and reopen after the last Suite member leaves
    When a user runs "mission-control setup" with standard input:
      """
      3
      8
      9
      1
      y
      """
    Then the command exits with 0
    And standard output has "Direct links · 2"
    And standard output has "Products · 1"
    And standard output has "Project setup · Complete"
    When a user runs "mission-control setup" with standard input:
      """
      3
      5
      Alpha
      8
      1
      y
      """
    Then standard output has "Remove · Product · Alpha"
    When a user runs "mission-control stop"
    Given the file "/code/research/kb/suite.md" with the lines:
      """
      ---
      type: Product Suite
      title: Tools
      products: []
      ---
      """
    When a user runs "mission-control setup . --status" in "/code/research"
    Then the command exits with 0
    And standard output has "Project setup · Incomplete"
    And standard output has "Direct links · 1"
    And standard output has "Products · 0"
    And standard output has "No active members"

  Scenario: Review a Component of a Suite and save files separately from the Project link
    When a user runs "mission-control setup" with standard input:
      """
      3
      4
      Reader
      2
      kb
      /reader.md
      Read documents
      1.0.0
      n
      """
    Then the command exits with 0
    And standard output has "kb/reader.md"
    And nothing is at "/code/research/kb/reader.md"
    When a user runs "mission-control setup" with standard input:
      """
      3
      4
      Reader
      2
      kb
      /reader.md
      Read documents
      1.0.0
      y
      1
      n
      """
    Then the command exits with 0
    And standard output has "Saved Studio files · kb/reader.md"
    And standard output has "Review links"
    When a user runs "mission-control setup --status"
    Then standard output has "Workspace component · Reader"
    And standard output has "Direct links · 0"
    When a user runs "mission-control setup" with standard input:
      """
      3
      5
      Reader
      8
      1
      y
      """
    Then standard output has "Saved in Config DB"
    When a user runs "mission-control setup --status"
    Then standard output has "Direct links · 1"
    And standard output has "Products · 1"
    And standard output has "→ Tools"
    And standard output has "→ Alpha"

  Scenario: Create a Product and a Suite in one draft and save both direct links
    When a user runs "mission-control setup" with standard input:
      """
      3
      2
      Beta
      kb
      /beta.md
      Second product
      1.0.0
      y
      3
      Library
      1
      2
      3
      1
      kb
      /library.md
      Both products
      1.0.0
      y
      1
      y
      """
    Then the command exits with 0
    And standard output has "Select at least one member Product."
    And standard output has "Saved Studio files · kb/beta.md"
    And standard output has "Saved Studio files · kb/library.md"
    And standard output has "Saved in Config DB"
    When a user runs "mission-control setup --status"
    Then standard output has "Direct links · 2"
    And standard output has "Products · 2"
    And standard output has "Product Suite · Library"
    And standard output has "→ Alpha"
    And standard output has "→ Beta"
