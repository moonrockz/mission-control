Feature: Bundle discovery
  The server finds the knowledge bundles of a workspace and of its knowledge
  base mounts with an ordered list of strategies, and reports each bundle with
  its kind and the strategies that found it.

  Scenario: Built-in strategies in order
    When the default strategy list is built
    Then the strategy list is "declared, okf-scan, legacy"

  Scenario: Duplicate strategy identifier refused
    When a strategy list is built with the strategy "okf-scan" twice
    Then building the strategy list fails naming "okf-scan"

  Scenario: Declared folder without index
    Given a workspace folder "/code/payments"
    And folder "/code/payments/glossary" exists
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.bundles.glossary]
      path = "glossary"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "glossary" in the workspace with kind "folder" found by "declared"

  Scenario: Absolute declared path refused
    Given a workspace folder "/code/payments"
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.bundles.org]
      path = "/org/kb"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources have 0 bundles in the workspace
    And composed problems include "invalid_bundle_entry" naming "org"
    And composed problems include "invalid_bundle_entry" naming "/code/payments/mission-control.toml"
    And composed problems include "invalid_bundle_entry" naming "reason"

  Scenario: Declared root in user configuration refused
    Given a workspace folder "/code/payments"
    And folder "/code/payments/notes" exists
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.bundles.notes]
      path = "notes"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources have 0 bundles in the workspace
    And composed problems include "invalid_bundle_entry" naming "notes"
    And composed problems include "invalid_bundle_entry" naming "/home/ada/.config/mission-control/mission-control.toml"
    And composed problems include "invalid_bundle_entry" naming "reason"

  Scenario: Declared folder that is missing
    Given a workspace folder "/code/payments"
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.bundles.old]
      path = "old-kb"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "old-kb" in the workspace with status "unavailable: folder missing" and access "read-write"

  Scenario: Mount without index
    Given a workspace folder "/code/payments"
    And folder "/org/kb" exists
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/kb"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "." in mount "org-kb" with kind "folder", found by "declared", and access "read-only"

  Scenario: Nested OKF bundles found at depth
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/bundles/morphir/morphir-cli/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/bundles/morphir/morphir-ir/index.md" declares okf_version "0.3"
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "kb/bundles/morphir/morphir-cli" in the workspace with kind "okf 0.3" found by "okf-scan"
    And composed sources include bundle "kb/bundles/morphir/morphir-ir" in the workspace with kind "okf 0.3" found by "okf-scan"
    And composed sources have 2 bundles in the workspace

  Scenario: OKF bundle inside an OKF bundle
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/fx/index.md" declares okf_version "0.3"
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "kb/finance" in the workspace with kind "okf 0.3" found by "okf-scan"
    And composed sources have no bundle at "kb/finance/fx"

  Scenario: Older bundle without okf_version
    Given a workspace folder "/code/payments"
    And file "/code/payments/notes/index.md" exists
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "notes" in the workspace with kind "folder" found by "legacy"

  Scenario: Legacy rule turned off
    Given a workspace folder "/code/payments"
    And file "/code/payments/notes/index.md" exists
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.discovery]
      legacy = false
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources have no bundle at "notes"

  Scenario: Declared folder with an OKF index
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.bundles.finance]
      path = "kb/finance"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "kb/finance" in the workspace with kind "okf 0.3" found by "declared, okf-scan"

  Scenario: Folder found by two strategies
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/index.md" declares okf_version "0.3"
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "kb" in the workspace with kind "okf 0.3" found by "okf-scan, legacy"
    And composed sources have 1 bundles at "kb"

  Scenario: Project mount over a workspace folder
    Given a workspace folder "/code/payments"
    And file "/code/payments/shared/kb/finance/index.md" declares okf_version "0.3"
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.mounts.shared-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "shared/kb"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources have 1 bundles at "finance"
    And composed sources include bundle "finance" in mount "shared-kb" with kind "okf 0.3", found by "okf-scan, legacy", and access "read-only"
    And composed sources have no bundle at "shared/kb/finance"

  Scenario: Folder limit reached
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And folder "/code/payments/z-bulk" has 8200 empty subfolders
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "kb/finance" in the workspace with kind "okf 0.3" found by "okf-scan"
    And composed problems include "discovery_limit_reached" naming "okf-scan"
    And composed problems include "discovery_limit_reached" naming "workspace"
    And composed problems include "discovery_limit_reached" naming "8192"
    And composed problems include "discovery_limit_reached" naming "folders"

  Scenario: Stable bundle identifier
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    When sources are composed for workspace "/code/payments"
    And sources are composed again for workspace "/code/payments"
    Then both replies give the bundle "kb/finance" the same identifier

  Scenario: Symbolic link out of the workspace
    Given a workspace folder "/code/payments"
    And folder "/code/payments/kb/linked" exists
    And path "/code/payments/kb/linked" resolves via realpath to "/etc"
    And file "/etc/index.md" declares okf_version "0.3"
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.bundles.linked]
      path = "kb/linked"
      """
    When sources are composed for workspace "/code/payments"
    Then composed sources include bundle "kb/linked" in the workspace with status "escapes_container" and access "read-write"
    And no file below "/etc" was read

  Scenario: OKF scan does not follow a link out of the workspace
    Given a workspace folder "/code/payments"
    And folder "/code/payments/kb/linked" exists
    And path "/code/payments/kb/linked" resolves via realpath to "/outside"
    And file "/outside/index.md" declares okf_version "0.3"
    When sources are composed for workspace "/code/payments"
    Then composed sources have no bundle at "kb/linked"
    And no file below "/outside" was read
