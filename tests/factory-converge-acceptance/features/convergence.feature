Feature: Delivery convergence of a branch
  Scenario: Requirements only
    Given commit "a" adds 1500 lines to "openspec/changes/add-widget/proposal.md"
    And commit "b" adds 1500 lines to "openspec/changes/add-widget/specs/widget/spec.md"
    When the branch is measured
    Then the report has 2 commits
    And the report has 3000 requirement lines
    And the report has 0 delivery lines
    And the report has 2 commits after the last delivery commit
    And the report has 3000 requirement lines after the last delivery commit

  Scenario: Delivery after requirements
    Given commit "a" adds 800 lines to "openspec/changes/add-widget/design.md"
    And commit "b" adds 120 lines to "pkgs/widget/widget.mbt"
    When the branch is measured
    Then the report has 0 commits after the last delivery commit
    And the report has 0 requirement lines after the last delivery commit
    And the report has 800 requirement lines
    And the report has 120 delivery lines

  Scenario: Requirements after the last delivery commit
    Given commit "a" adds 120 lines to "pkgs/widget/widget.mbt"
    And commit "b" adds 300 lines to "openspec/changes/add-widget/design.md"
    And commit "c" adds 200 lines to "openspec/changes/add-gadget/design.md"
    When the branch is measured
    Then the report has 2 commits after the last delivery commit
    And the report has 500 requirement lines after the last delivery commit

  Scenario: Guidance is delivery
    Given commit "a" adds 900 lines to "openspec/changes/add-widget/design.md"
    And commit "b" adds 40 lines to "SOFTWARE_FACTORY.md"
    When the branch is measured
    Then the report has 0 commits after the last delivery commit

  Scenario: Main specs are delivery
    Given commit "a" adds 900 lines to "openspec/changes/add-widget/design.md"
    And commit "b" adds 40 lines to "openspec/specs/widget/spec.md"
    When the branch is measured
    Then the report has 0 commits after the last delivery commit

  Scenario: A commit that only removes delivery lines is a delivery commit
    Given commit "a" adds 900 lines to "openspec/changes/add-widget/design.md"
    And commit "b" removes 30 lines from "apps/cli/main.mbt"
    When the branch is measured
    Then the report has 0 commits after the last delivery commit
    And the report has 0 delivery lines

  Scenario: A binary delivery file is a delivery commit
    Given commit "a" adds 900 lines to "openspec/changes/add-widget/design.md"
    And commit "b" changes the binary file "docs/assets/brand/logo.png"
    When the branch is measured
    Then the report has 0 commits after the last delivery commit

  Scenario: An empty commit counts toward the commit budget
    Given commit "a" adds 120 lines to "pkgs/widget/widget.mbt"
    And commit "b" changes no file
    When the branch is measured
    Then the report has 2 commits
    And the report has 1 commits after the last delivery commit

  Scenario: Change with ticked tasks
    Given commit "a" adds 40 lines to "openspec/changes/add-widget/tasks.md"
    And the file "openspec/changes/add-widget/tasks.md" at HEAD contains:
      """
      # Tasks

      - [x] 1.1 One
      - [x] 1.2 Two
      - [X] 1.3 Three
      - [ ] 2.1 Four
      - [ ] 2.2 Five
      - [ ] 2.3 Six
      - [ ] 2.4 Seven
      - [ ] 2.5 Eight
      - [ ] 2.6 Nine
        - [ ] 2.7 Ten
      - [ ] 2.8 Eleven
      - [ ] 2.9 Twelve
      """
    When the branch is measured
    Then the report names "add-widget" with 3 ticked tasks and 9 open tasks

  Scenario: Changes are in the order of their names
    Given commit "a" adds 40 lines to "openspec/changes/add-zed/tasks.md"
    And commit "b" adds 40 lines to "openspec/changes/add-check-extensions/tasks.md"
    And the file "openspec/changes/add-zed/tasks.md" at HEAD contains:
      """
      - [ ] 1.1 One
      """
    And the file "openspec/changes/add-check-extensions/tasks.md" at HEAD contains:
      """
      - [x] 1.1 One
      """
    When the branch is measured
    Then the report names the changes "add-check-extensions, add-zed"

  Scenario: A change without a tasks file has no task count
    Given commit "a" adds 40 lines to "openspec/changes/add-widget/proposal.md"
    When the branch is measured
    Then the report names no change

  Scenario: Batch of requirements
    Given commit "a" adds 3698 lines to "openspec/changes/add-widget/proposal.md"
    When the branch is measured
    Then the check names the line budget
    And the check does not name the commit budget

  Scenario: Branch in budget
    Given commit "a" adds 500 lines to "openspec/changes/add-widget/proposal.md"
    And commit "b" adds 400 lines to "openspec/changes/add-widget/design.md"
    When the branch is measured
    Then the check names no budget

  Scenario: Many small requirement commits
    Given commit "a" adds 10 lines to "openspec/changes/add-widget/proposal.md"
    And commit "b" adds 10 lines to "openspec/changes/add-widget/design.md"
    And commit "c" adds 10 lines to "openspec/changes/add-widget/tasks.md"
    And commit "d" adds 10 lines to "openspec/changes/add-widget/design.md"
    And commit "e" adds 10 lines to "openspec/changes/add-widget/design.md"
    And commit "f" adds 10 lines to "openspec/changes/add-widget/design.md"
    When the branch is measured
    Then the check names the commit budget
    And the check does not name the line budget

  Scenario: Budgets from the caller
    Given the arguments "--max-lines 100 --max-commits 1"
    And commit "a" adds 101 lines to "openspec/changes/add-widget/proposal.md"
    When the branch is measured
    Then the check names the line budget
    And the check does not name the commit budget

  Scenario: Budget that is not a number
    Given the arguments "--max-lines many"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: Budget of zero
    Given the arguments "--max-commits 0"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: Unknown argument
    Given the arguments "--head topic"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: Argument without a value
    Given the arguments "--base"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: Option two times
    Given the arguments "--base main --base topic"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: JSON report in budget
    Given the arguments "--json"
    And commit "a" adds 500 lines to "openspec/changes/add-widget/proposal.md"
    When the branch is measured
    Then the check names no budget
    And the JSON report is one line that contains:
      """
      "ok":true
      "exceeded":[]
      """

  Scenario: JSON report over the line budget
    Given the arguments "--json"
    And commit "a" adds 3698 lines to "openspec/changes/add-widget/proposal.md"
    When the branch is measured
    Then the JSON report is one line that contains:
      """
      "ok":false
      "exceeded":[{"LineBudget":{"lines":3698,"budget":2000}}]
      """

  Scenario: JSON report over the commit budget
    Given the arguments "--json"
    And commit "a" adds 10 lines to "openspec/changes/add-widget/proposal.md"
    And commit "b" adds 10 lines to "openspec/changes/add-widget/design.md"
    And commit "c" adds 10 lines to "openspec/changes/add-widget/tasks.md"
    And commit "d" adds 10 lines to "openspec/changes/add-widget/design.md"
    And commit "e" adds 10 lines to "openspec/changes/add-widget/design.md"
    And commit "f" adds 10 lines to "openspec/changes/add-widget/design.md"
    When the branch is measured
    Then the JSON report is one line that contains:
      """
      "ok":false
      "exceeded":[{"CommitBudget":{"commits":6,"budget":5}}]
      """

  Scenario: Keys of a JSON report
    Given the arguments "--json"
    When the branch is measured
    Then the JSON report is one line that contains:
      """
      {"tool":"mission-control-tools","version":"
      ","command":"factory converge","base":"origin/main","ok":true,"commits":0,"requirement_lines":0,"delivery_lines":0,"commits_after_last_delivery":0,"requirement_lines_after_last_delivery":0,"tasks":[],"budgets":{"lines":2000,"commits":5},"exceeded":[]}
      """
