Feature: One version across the workspace
  All modules share one version. The check lists each place that has another version. The set command
  changes the version of each module, the imports between modules and the version strings in the sources.

  Scenario: Read the version
    Given the text:
      """
      name = "moonrockz/smithy"

      version = "0.1.0"
      """
    Then the module version is "0.1.0"

  Scenario: A file with no version line has no version
    Given the text:
      """
      name = "moonrockz/smithy"
      """
    Then there is no module version

  Scenario: Set the version keeps everything else
    Given the text:
      """
      # A comment

      name = "moonrockz/smithy"

      version = "0.1.0"

      description = "Smithy"
      """
    When I set the module version to "0.0.1"
    Then the result is:
      """
      # A comment

      name = "moonrockz/smithy"

      version = "0.0.1"

      description = "Smithy"
      """

  Scenario: Only sibling imports change
    Given the text:
      """
      import {
        "moonrockz/smithy-syntax@0.1.0",
        "moonrockz/expect@0.6.1",
        "moonrockz/moonspec@0.11.0",
      }
      """
    When I set the imports of "moonrockz/smithy-syntax,moonrockz/smithy" to "0.0.1"
    Then the result is:
      """
      import {
        "moonrockz/smithy-syntax@0.0.1",
        "moonrockz/expect@0.6.1",
        "moonrockz/moonspec@0.11.0",
      }
      """

  Scenario: A lib file version
    Given the text:
      """
      pub fn version() -> String {
        "0.1.0"
      }
      """
    When I replace the quoted "0.1.0" with "0.0.1"
    Then the result is:
      """
      pub fn version() -> String {
        "0.0.1"
      }
      """

  Scenario: Mismatches are listed
    Given a file "pkgs/smithy/moon.mod" with the text:
      """
      name = "moonrockz/smithy"

      version = "0.1.0"
      """
    When I look for versions other than "0.0.1"
    Then the mismatches are "pkgs/smithy/moon.mod: found 0.1.0, expected 0.0.1"

  Scenario: A sibling import and a third-party import in a module
    Given a file "a/moon.mod" with the text:
      """
      name = "moonrockz/a"

      version = "0.0.1"
      """
    And a file "b/moon.mod" with the text:
      """
      name = "moonrockz/b"

      version = "0.0.1"

      import {
        "moonrockz/a@0.1.0",
        "moonrockz/expect@0.6.1",
      }
      """
    When I look for versions other than "0.0.1"
    Then the mismatches are "b/moon.mod: found 0.1.0, expected 0.0.1"

  Scenario: A version string in a source file
    Given a file "apps/cli/shell/cli_wbtest.mbt" with the text:
      """
      inspect(@contracts.version(), content="0.1.0")
      """
    When I look for versions other than "0.0.1"
    Then the mismatches are "apps/cli/shell/cli_wbtest.mbt: found 0.1.0, expected 0.0.1"

  Scenario: An unrelated version-like string in a version file is left alone
    Given a file "pkgs/contracts/contract.mbt" with the text:
      """
      pub let spec : String = "1.0.0"

      let current_version : String = "0.1.0"
      """
    When I look for versions other than "0.1.0"
    Then the mismatches are ""
    When I look for versions other than "0.0.1"
    Then the mismatches are "pkgs/contracts/contract.mbt: found 0.1.0, expected 0.0.1"

  Scenario: Set changes only the version of a version file
    Given a file "apps/cli/shell/cli_wbtest.mbt" with the text:
      """
      inspect("1.0.0", content="1.0.0")
      inspect(@contracts.version(), content="0.1.0")
      """
    When I set the versions of the files to "0.0.1"
    Then the result is:
      """
      inspect("1.0.0", content="1.0.0")
      inspect(@contracts.version(), content="0.0.1")
      """

  Scenario Outline: Only plain X.Y.Z versions without leading zeros
    Then "<text>" is a version: "<answer>"

    Examples:
      | text       | answer |
      | 0.0.2      | yes    |
      | 1.10.20    | yes    |
      | 0.0.2-rc   | no     |
      | 01.0.0     | no     |
      | 1.00.0     | no     |
      | 1.2        | no     |
      | v1.2.3     | no     |
      | 1234567890.0.0 | no |

  Scenario: The root version must be a version
    Given the text:
      """
      name = "moonrockz/x"
      version = "0.0.2-rc"
      """
    Then the root version check gives "The root moon.mod version 0.0.2-rc is not a version of the form X.Y.Z."

  Scenario: The root moon.mod must have a version line
    Given the text:
      """
      name = "moonrockz/x"
      """
    Then the root version check gives "The root moon.mod has no version line."

  Scenario: A malformed sibling import version is a mismatch
    Given a file "a/moon.mod" with the text:
      """
      name = "moonrockz/a"
      version = "0.0.2"
      """
    And a file "b/moon.mod" with the text:
      """
      name = "moonrockz/b"
      version = "0.0.2"
      import {
        "moonrockz/a@0.0.02",
      }
      """
    When I look for versions other than "0.0.2"
    Then the mismatches are "b/moon.mod: found 0.0.02, expected 0.0.2"

  Scenario: The version type is the one in release.mbtx
    Then the version type is the one in release.mbtx

  Scenario: Tools version changes keep the extension ownership lock in step
    Given a file "tests/openspec-ext-fixtures/openspec/extensions.lock.json" with the text:
      """
      {"version": "0.1.0", "files": {"schema.yaml": "12345"}}
      """
    When I set the versions of the files to "0.1.1"
    Then the result is:
      """
      {"version": "0.1.1", "files": {"schema.yaml": "12345"}}
      """

  Scenario: The tools CLI keeps its own version in a workspace check
    Given a file "apps/cli/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-cli"

      version = "0.1.0"
      """
    And a file "apps/tools/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-tools"

      version = "0.3.0"

      import {
        "moonrockz/mission-control-cli@0.1.0",
      }
      """
    When I look for versions other than "0.1.0" with the independent module "apps/tools/moon.mod"
    Then the mismatches are ""

  Scenario: A stale workspace import in the tools CLI is a workspace mismatch
    Given a file "apps/cli/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-cli"

      version = "0.2.0"
      """
    And a file "apps/tools/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-tools"

      version = "0.3.0"

      import {
        "moonrockz/mission-control-cli@0.1.0",
      }
      """
    When I look for versions other than "0.2.0" with the independent module "apps/tools/moon.mod"
    Then the mismatches are "apps/tools/moon.mod: found 0.1.0, expected 0.2.0"

  Scenario: The tools family checks its module, its version text and the extension lock
    Given a file "apps/tools/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-tools"

      version = "0.2.0"
      """
    And a file "apps/tools/version.mbt" with the text:
      """
      let tools_version : String = "0.1.0"
      """
    And a file "tests/openspec-ext-fixtures/openspec/extensions.lock.json" with the text:
      """
      {
        "format": 2,
        "version": "0.2.0"
      }
      """
    When I look for tools versions other than "0.2.0"
    Then the mismatches are "apps/tools/version.mbt: found 0.1.0, expected 0.2.0"

  Scenario: The tools family checks the import of the tools module in the tests module
    Given a file "tests/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-tests"

      version = "0.13.0"

      import {
        "moonrockz/openspec-ext@0.13.0",
        "moonrockz/mission-control-tools@0.1.0",
      }
      """
    When I look for tools versions other than "0.2.0"
    Then the mismatches are "tests/moon.mod: found 0.1.0, expected 0.2.0"

  Scenario: The workspace check does not check the import of the tools module
    Given a file "tests/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-tests"

      version = "0.13.0"

      import {
        "moonrockz/mission-control-tools@0.2.0",
      }
      """
    And a file "apps/tools/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-tools"

      version = "0.2.0"
      """
    When I look for versions other than "0.13.0" with the independent module "apps/tools/moon.mod"
    Then the mismatches are ""

  Scenario: Set the tools version in the import of the tests module
    Given a file "tests/moon.mod" with the text:
      """
      version = "0.13.0"
        "moonrockz/openspec-ext@0.13.0",
        "moonrockz/mission-control-tools@0.1.0",
      """
    When I set the versions of the files to "0.2.0"
    Then the result is:
      """
      version = "0.13.0"
        "moonrockz/openspec-ext@0.13.0",
        "moonrockz/mission-control-tools@0.2.0",
      """

  Scenario: A tools file without its version text is a mismatch
    Given a file "apps/tools/version.mbt" with the text:
      """
      let other : String = "0.2.0"
      """
    When I look for tools versions other than "0.2.0"
    Then the mismatches are "apps/tools/version.mbt: found no version, expected 0.2.0"

  Scenario: Set the tools version in its files
    Given a file "apps/tools/version.mbt" with the text:
      """
      let tools_version : String = "0.1.0"
      """
    And a file "tests/openspec-ext-fixtures/openspec/extensions.lock.json" with the text:
      """
      "version": "0.1.0"
      """
    When I set the versions of the files to "0.2.0"
    Then the result is:
      """
      let tools_version : String = "0.2.0"|"version": "0.2.0"
      """

  Scenario: The desktop app has the version, but it is not a member of the workspace
    Given the text:
      """
      members = [
        ".",
        "./pkgs/contracts",
      ]
      """
    Then the module folders are ".,pkgs/contracts,apps/desktop-host"

  Scenario: An old version of the desktop app is a mismatch
    Given a file "pkgs/server/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-server"

      version = "0.5.0"
      """
    And a file "apps/desktop-host/moon.mod" with the text:
      """
      name = "moonrockz/mission-control-desktop-host"

      version = "0.4.0"

      import {
        "moonrockz/mission-control-server@0.4.0",
        "moonbit-community/proton@0.11.1",
      }
      """
    And a file "apps/desktop-host/proton.project.json" with the text:
      """
      { "package": { "product_name": "Mission Control Desktop", "version": "0.4.0" } }
      """
    When I look for versions other than "0.5.0"
    Then the mismatches are "apps/desktop-host/moon.mod: found 0.4.0, expected 0.5.0|apps/desktop-host/moon.mod: found 0.4.0, expected 0.5.0|apps/desktop-host/proton.project.json: found 0.4.0, expected 0.5.0"

  Scenario: An old version in the consumer skill release line and link tag is a tools mismatch
    Given a file "apps/openspec-ext/factory_bundle/files/skills/mission-control/SKILL.md" with the text:
      """
      This skill is from `mission-control-tools` 0.1.0.

      See [Stages](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/SOFTWARE_FACTORY.md#stages-of-a-change).
      See [Ledger](https://github.com/moonrockz/mission-control/blob/tools-v0.1.0/docs/guides/factory-ledger.md).
      """
    When I look for tools versions other than "0.2.0"
    Then the mismatches are "apps/openspec-ext/factory_bundle/files/skills/mission-control/SKILL.md: found 0.1.0, expected 0.2.0|apps/openspec-ext/factory_bundle/files/skills/mission-control/SKILL.md: found 0.1.0, expected 0.2.0"

  Scenario: Set the tools version updates both the release line and link tags in the consumer skill
    Given a file "apps/openspec-ext/factory_bundle/files/skills/mission-control/SKILL.md" with the text:
      """
      This skill is from `mission-control-tools` 0.2.0.

      See [Stages](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/SOFTWARE_FACTORY.md#stages-of-a-change).
      See [Ledger](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/docs/guides/factory-ledger.md).
      """
    When I set the versions of the files to "0.4.0"
    Then the result is:
      """
      This skill is from `mission-control-tools` 0.4.0.

      See [Stages](https://github.com/moonrockz/mission-control/blob/tools-v0.4.0/SOFTWARE_FACTORY.md#stages-of-a-change).
      See [Ledger](https://github.com/moonrockz/mission-control/blob/tools-v0.4.0/docs/guides/factory-ledger.md).
      """
