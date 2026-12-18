Feature: Check of the private ledger records
  A person or a script sees each damaged record of a project, and not only the
  first one. The check changes no file.

  Background:
    Given a registered project folder without Git
    When I run these CLI commands:
      """
      ledger link l-1 --from work:bead-1 --to run:run-1 --relation executes-for --producer pm:alex --rationale "One issue"
      ledger link l-2 --from work:bead-2 --to run:run-1 --relation executes-for --producer pm:alex --rationale "One issue"
      ledger link l-3 --from work:bead-3 --to run:run-1 --relation executes-for --producer pm:alex --rationale "One issue"
      ledger link l-4 --from work:bead-4 --to run:run-1 --relation executes-for --producer pm:alex --rationale "One issue"
      """
    Then the CLI exits with 0

  Scenario: Good records
    When I run CLI:
      """
      ledger check
      """
    Then the CLI exits with 0
    And CLI stdout contains "is good. 4 records are readable."
    When I run CLI:
      """
      ledger check --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL check has 4 readable records and these findings:
      """
      """

  Scenario: Two damaged records in a script
    Given half of the lines 2 and 4 of the private links is gone
    When I run CLI:
      """
      ledger check --format jsonl
      """
    Then the CLI exits with 1
    And the JSONL check has 2 readable records and these findings:
      """
      DamagedRecord line 2 position 2: Restore SetAside
      DamagedRecord line 4 position 4: Restore SetAside
      """
    When I run CLI:
      """
      ledger check
      """
    Then the CLI exits with 1
    And CLI stdout contains "has 2 problems. 2 records are readable."
    And CLI stdout contains "Links, record 2: damaged"
    And CLI stdout contains "Cause: the line stops in the middle of the record"
    And CLI stdout contains "Choices: restore the record, if the project published it"
    And CLI stdout contains "Links, record 4: damaged"
    And the check changed no file of the private ledger

  Scenario: Other ledger commands name the check
    Given half of the lines 2 and 4 of the private links is gone
    When I run CLI:
      """
      ledger links
      """
    Then the CLI exits with 1
    And CLI stderr contains "is damaged"
    And CLI stderr contains "mission-control ledger check"

  Scenario: A possibly newer record and a damaged one
    Given the record 2 of the private links has the unknown entity "Sprint Goal"
    When I run CLI:
      """
      ledger check --format jsonl
      """
    Then the CLI exits with 1
    And the JSONL check has 3 readable records and these findings:
      """
      PossiblyNewer line 2 position 2: Update
      """
    Given half of the lines 4 and 4 of the private links is gone
    When I run CLI:
      """
      ledger check --format jsonl
      """
    Then the CLI exits with 1
    And the JSONL check has 2 readable records and these findings:
      """
      PossiblyNewer line 2 position 2: Update
      DamagedRecord line 4 position 4: Restore SetAside
      """

  Scenario: The copy of an unfinished write
    Given a write of the private links stopped in the middle of a line
    When I run CLI:
      """
      ledger check
      """
    Then the CLI exits with 0
    And CLI stdout contains "unfinished write"
    When I run these CLI commands:
      """
      ledger links
      ledger check
      """
    Then the CLI exits with 0
    And CLI stdout contains "is good. 4 records are readable."
    And CLI stdout contains "Copies of unfinished writes:"
