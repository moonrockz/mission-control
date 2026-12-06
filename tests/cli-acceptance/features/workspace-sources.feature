Feature: Workspace sources CLI command
  Users inspect composed in-tree and mounted sources for a workspace in text
  or JSONL format, with configuration problems surfaced clearly.

  Scenario: List in-tree, resolved, missing, and refused sources in text mode
    Given the environment variable "HOME" is "/home/ada"
    And the environment variable "XDG_CONFIG_HOME" is "/home/ada/.config"
    And the folder "/w/openspec" exists
    And the folder "/org/pci-kb" exists
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"

      [workspace.mounts.archived-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/missing"
      """
    And the file "mission-control.toml":
      """
      [workspace.mounts.escape]
      kind = "folder"
      role = "dictionary"
      path = "../secrets"
      """
    When I run "mission-control workspace sources"
    Then the exit code is 0
    And standard output mentions "openspec"
    And standard output mentions "org-kb"
    And standard output mentions "archived-kb"
    And standard output mentions "missing"
    And standard output mentions "escape"
    And standard output mentions "refused"
    And standard output mentions "InvalidPath(PathTraversal)"

  Scenario: Problems go to stderr in text mode and to workspace.source.problem records in JSONL mode
    Given the environment variable "HOME" is "/home/ada"
    And the environment variable "XDG_CONFIG_HOME" is "/home/ada/.config"
    And the folder "/org/pci-kb" exists
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"
      """
    And the file "mission-control.toml":
      """
      not = [valid toml
      """
    When I run "mission-control workspace sources"
    Then the exit code is 0
    And standard output mentions "org-kb"
    And standard error mentions "/w/mission-control.toml"

  Scenario: JSONL output writes workspace.source and workspace.source.problem records
    Given the environment variable "HOME" is "/home/ada"
    And the environment variable "XDG_CONFIG_HOME" is "/home/ada/.config"
    And the folder "/org/pci-kb" exists
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"
      """
    And the file "mission-control.toml":
      """
      not = [valid toml
      """
    When I run "mission-control workspace sources --format jsonl"
    Then the exit code is 0
    And each line has the key v and one record key
    And JSONL records include a "workspace.source" record
    And JSONL records include a "workspace.source.problem" record

  Scenario: Bundle record
    Given the folder "/w/kb" exists
    And the folder "/w/kb/finance" exists
    And the file "kb/finance/index.md":
      """
      ---
      okf_version: 0.3
      ---
      # Finance
      """
    When I run "mission-control workspace sources --format jsonl"
    Then the exit code is 0
    And JSONL records include a "workspace.source" record
    And standard output mentions "\"origin_kind\":\"bundle\""
    And standard output mentions "\"bundle_kind\":\"okf\""
    And standard output mentions "\"okf_version\":\"0.3\""
    And standard output mentions "\"found_by\":[\"okf-scan\"]"

  Scenario: Unknown workspace argument exits with 1
    When I run "mission-control workspace sources nope"
    Then the exit code is 1
    And standard error mentions "nope"
