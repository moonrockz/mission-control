Feature: Composed workspace source discovery and trusted mount resolution
  Workspaces compose auto-discovered in-tree sources with layered configured
  mounts under strict trust, TreePath, and real-path symlink containment rules.

  Scenario: Workspace discovers OpenSpec, root OKF bundle, and local dictionary
    Given a workspace folder "/code/payments"
    And folder "/code/payments/openspec" exists
    And file "/code/payments/index.md" declares okf_version "0.3"
    And folder "/code/payments/.mission-control/dictionary" exists
    When sources are composed for workspace "/code/payments"
    Then composed sources include in-tree "openspec" with role "intent", status "available", and path "/code/payments/openspec"
    And composed sources include in-tree "dictionary" with role "dictionary", status "available", and path "/code/payments/.mission-control/dictionary"
    And composed sources have 2 in-tree sources
    And composed sources include bundle "." in the workspace with kind "okf 0.3" found by "okf-scan, legacy"
    And composed sources have 1 bundles in the workspace

  Scenario: In-tree symlink escaping workspace reports EscapesWorkspace with lexical path only
    Given a workspace folder "/code/payments"
    And folder "/code/payments/openspec" exists
    And path "/code/payments/openspec" resolves via realpath to "/etc"
    When sources are composed for workspace "/code/payments"
    Then composed sources include in-tree "openspec" with role "intent", status "escapes_workspace", and path "/code/payments/openspec"

  Scenario: Missing workspace skips in-tree discovery and still resolves trusted mounts
    Given a missing workspace folder "/code/missing-ws"
    And folder "/org/pci-kb" exists
    And file "/org/pci-kb/index.md" declares okf_version "0.3"
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"
      """
    When sources are composed for workspace "/code/missing-ws"
    Then composed sources have 0 in-tree sources
    And composed sources have 0 bundles in the workspace
    And composed sources include resolved mount "org-kb" with trust "user_mount", status "available", and path "/org/pci-kb"
    And composed sources include bundle "." in mount "org-kb" with kind "okf 0.3", found by "declared, okf-scan, legacy", and access "read-only"

  Scenario: RealPath timeout on workspace root skips in-tree discovery and marks relative mounts unavailable
    Given a workspace folder "/code/payments"
    And realpath times out for "/code/payments"
    And folder "/org/pci-kb" exists
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"
      """
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.mounts.shared]
      kind = "folder"
      role = "dictionary"
      path = "shared/glossary"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources have 0 in-tree sources
    And composed sources include resolved mount "org-kb" with trust "user_mount", status "available", and path "/org/pci-kb"
    And composed sources include resolved mount "shared" with trust "project_mount", status "unavailable", and path "/code/payments/shared/glossary"

  Scenario: Layered mounts enforce UserOverride as LocalMount and refuse traversal, symlink escape, write, shadowing, and unknown kind
    Given a workspace folder "/code/payments"
    And folder "/org/pci-kb" exists
    And folder "/code/payments/shared/glossary" exists
    And folder "/code/payments/shared/link" exists
    And path "/code/payments/shared/link" resolves via realpath to "/etc"
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"
      """
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "shared/glossary"

      [workspace.mounts.escape]
      kind = "folder"
      role = "knowledge-base"
      path = "../secrets"

      [workspace.mounts.symlink-escape]
      kind = "folder"
      role = "dictionary"
      path = "shared/link"

      [workspace.mounts.writable]
      kind = "folder"
      role = "dictionary"
      path = "shared/glossary"
      access = "read-write"

      [workspace.mounts.s3-bucket]
      kind = "s3"
      role = "policy"
      path = "shared/glossary"
      """
    And config file "/code/payments/mission-control.user.toml" has text:
      """
      [workspace.mounts.override-host]
      kind = "folder"
      role = "knowledge-base"
      path = "/etc"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include resolved mount "org-kb" with trust "user_mount", status "available", and path "/org/pci-kb"
    And composed sources include refused mount "org-kb" with trust "project_mount" and reason "ShadowsTrustedMount"
    And composed sources include refused mount "escape" with trust "project_mount" and reason "InvalidPath(PathTraversal)"
    And composed sources include refused mount "symlink-escape" with trust "project_mount" and reason "EscapesWorkspace"
    And composed sources include refused mount "writable" with trust "project_mount" and reason "WriteAccessNotAllowed"
    And composed sources include refused mount "s3-bucket" with trust "project_mount" and reason "UnknownMountKind(s3)"
    And composed sources include refused mount "override-host" with trust "local_mount" and reason "InvalidPath(AbsolutePath)"

  Scenario: Malformed project config, oversized config, and invalid mount name produce problems without hiding trusted mounts
    Given a workspace folder "/code/payments"
    And folder "/org/pci-kb" exists
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"

      [workspace.mounts."Bad Name"]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/bad"
      """
    And config file "/code/payments/mission-control.toml" has text:
      """
      not = [valid toml
      """
    And config file "/etc/mission-control/mission-control.toml" exceeds the size limit
    When sources are composed for workspace "/code/payments"
    Then composed sources include resolved mount "org-kb" with trust "user_mount", status "available", and path "/org/pci-kb"
    And composed problems include "config_too_large" for "/etc/mission-control/mission-control.toml"
    And composed problems include "invalid_mount_name" for "/home/ada/.config/mission-control/mission-control.toml"
    And composed problems include "config_parse_failed" for "/code/payments/mission-control.toml"

  Scenario: Bundle inside a knowledge base mount
    Given a workspace folder "/code/payments"
    And folder "/org/kb" exists
    And file "/org/kb/bundles/fx/index.md" declares okf_version "0.3"
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/kb"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include a mounted source "org-kb"
    And composed sources include bundle "." in mount "org-kb" with kind "folder", found by "declared", and access "read-only"
    And composed sources include bundle "bundles/fx" in mount "org-kb" with kind "okf 0.3", found by "okf-scan", and access "read-only"

  Scenario: Access of bundles
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And folder "/org/kb" exists
    And file "/org/kb/bundles/fx/index.md" declares okf_version "0.3"
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/kb"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "kb/finance" in the workspace with status "available" and access "read-write"
    And composed sources include bundle "bundles/fx" in mount "org-kb" with kind "okf 0.3", found by "okf-scan", and access "read-only"
