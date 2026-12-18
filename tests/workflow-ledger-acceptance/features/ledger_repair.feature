Feature: Repair and undo of damaged private ledger records
  A person or a script previews, confirms with the preview digest, reads the
  repaired records without restarting the running server, and undoes the repair
  from the terminal.

  Background:
    Given a registered project folder without Git
    When I run these CLI commands:
      """
      ledger link l-1 --from work:bead-1 --to run:run-1 --relation executes-for --producer pm:alex --rationale "One issue"
      ledger link l-2 --from work:bead-2 --to run:run-1 --relation executes-for --producer pm:alex --rationale "Two issue"
      ledger link l-3 --from work:bead-3 --to run:run-1 --relation executes-for --producer pm:alex --rationale "Three issue"
      ledger link l-4 --from work:bead-4 --to run:run-1 --relation executes-for --producer pm:alex --rationale "Four issue"
      """
    Then the CLI exits with 0

  Scenario: Full path from damaged file to good ledger and back with undo
    Given half of the lines 2 and 2 of the private links is gone
    When I run CLI:
      """
      ledger check
      """
    Then the CLI exits with 1
    And CLI stdout contains "has 1 problem. 3 records are readable."
    When I run CLI:
      """
      ledger repair preview --producer pm:alex
      """
    Then the CLI exits with 0
    And CLI stdout contains "Repair preview for"
    And CLI stdout contains "Confirm this repair:"
    And CLI stdout contains "mission-control ledger repair confirm --digest sha256:"
    And the repair preview printed a confirmation command and changed no file
    When I run CLI:
      """
      ledger repair confirm --digest sha256:0000000000000000000000000000000000000000000000000000000000000000 --producer pm:alex
      """
    Then the CLI exits with 1
    And CLI stderr contains "The preview is old"
    And the check changed no file of the private ledger
    When I run the printed repair confirmation command
    Then the CLI exits with 0
    And CLI stdout contains "Repaired private ledger of"
    And CLI stdout contains "Producer: pm:alex"
    And CLI stdout contains "Saved copies: repairs/"
    When I run CLI:
      """
      ledger check
      """
    Then the CLI exits with 0
    And CLI stdout contains "is good. 4 records are readable."
    And CLI stdout contains "Repairs:"
    And CLI stdout contains "pm:alex"
    And the JSONL ledger check lists the confirmed repair identifier and copy folder
    When I run CLI:
      """
      ledger links
      """
    Then the CLI exits with 0
    And CLI stdout contains "l-1"
    And CLI stdout contains "l-3"
    And CLI stdout contains "l-4"
    When I undo the confirmed ledger repair as "pm:alex"
    Then the CLI exits with 0
    And CLI stdout contains "Original bytes restored from saved copies."
    And the check changed no file of the private ledger
    When I run CLI:
      """
      ledger check
      """
    Then the CLI exits with 1
    And CLI stdout contains "has 1 problem. 3 records are readable."
    And CLI stdout contains "undone"

  Scenario: Per-record choice option and stale preview after another change
    Given half of the lines 2 and 2 of the private links is gone
    When I preview a per-record set-aside choice for line 2 with reason "Lost link 2"
    Then the CLI exits with 0
    Given half of the lines 4 and 4 of the private links is gone
    When I confirm the saved repair preview with the old digest and line 2 choice
    Then the CLI exits with 1
    And CLI stderr contains "The preview is old"
    And the check changed no file of the private ledger
    When I preview and confirm the repair with JSONL output as "pm:alex"
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger check --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL check has 4 readable records and these findings:
      """
      """
