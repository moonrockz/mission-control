Feature: Paths of the machine in the kb commands
  The real command reads a path of the machine in the form of its system. It finds a
  bundle below a folder whose name starts with a dot, names a path of Windows with `\` in
  the text output, and refuses a network path with a message.

  Background:
    Given the file "/code/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    And the file "/code/docs/decisions/0001.md" with the lines:
      """
      ---
      type: ""
      title: Use YAML
      description: Use YAML
      ---
      """

  Scenario: Worktree below a dot folder
    Given the file "/home/.t3/worktrees/repo/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      """
    When a user runs "mission-control kb validate docs" in "/home/.t3/worktrees/repo"
    Then the command exits with 0
    And standard error does not have "no OKF bundle"

  @windows
  Scenario: Drive path with backslash and the text form of Windows
    When a user runs "mission-control kb validate C:\code\docs" in "/code"
    Then the command exits with 0
    And standard output has the raw text "docs\decisions\0001.md:"
    And standard output does not have the raw text "docs/decisions"

  @windows
  Scenario: Network path that the command refuses
    When a user runs "mission-control kb validate \\localhost\C$\code\docs" in "/code"
    Then the command exits with 2
    And standard error has "the kb commands do not read a network path yet"
    And standard error has "Map the share to a drive letter"
