Feature: Keep a personal instance through an upgrade

  Sam used Mission Control before it had account records. The next saved change
  adds them, and Sam loses nothing.

  @account_records
  Scenario Outline: The file changes only when Sam saves
    Given Sam has a setup file of version <version>
    When Sam opens setup
    Then the setup file is the same as before
    And Sam sees every earlier choice
    When Sam chooses the persona "engineer" and restarts the server
    Then the setup file has version 4 with Sam as its one Account
    And Sam sees every earlier choice with the persona "engineer"
    And the earlier setup file is still beside it

    Examples:
      | version |
      | 1       |
      | 2       |
      | 3       |

  @account_records
  Scenario: A linked Account keeps its identity and its credentials
    Given Sam has a setup file of version 3
    When Sam chooses the persona "engineer" and restarts the server
    Then the Account keeps its ID, link history and saved credential references

  @account_records
  Scenario: Two clients save first at the same time
    Given Sam has no setup file
    When the browser and the CLI each save a first choice
    Then both choices are in one Account
    And a restart keeps that Account

  @account_records
  Scenario Outline: Two clients save first over an earlier file
    Given Sam has a setup file of version <version>
    When the browser and the CLI each save a first choice
    Then both choices are in one Account
    And the earlier setup file is still beside it
    And a restart keeps that Account

    Examples:
      | version |
      | 1       |
      | 2       |
      | 3       |

  @account_records
  Scenario: The upgrade cannot write
    Given Sam has a setup file of version 3
    And the instance folder does not accept the earlier copy
    When Sam tries to choose the persona "engineer"
    Then the server refuses and the setup file is the same as before
    When the folder accepts it again and Sam chooses the persona "engineer"
    Then the setup file has version 4 with Sam as its one Account

  @account_records
  Scenario Outline: A file that the server cannot trust
    Given Sam has an upgraded setup file that is "<damage>"
    When Sam tries to choose the persona "architect"
    Then the server refuses and the setup file is the same as before
    And a restart does not create another owner

    Examples:
      | damage                   |
      | cut short                |
      | from the future          |
      | of another Account       |
      | set to require a sign-in |

  @account_records
  Scenario: Return to the earlier file in a separate instance
    Given Sam has a setup file of version 3
    When Sam chooses the persona "engineer" and restarts the server
    And Sam puts the earlier file into a new instance
    Then the new instance shows the earlier choices and the same Account ID
    And the first instance still has the persona "engineer"
