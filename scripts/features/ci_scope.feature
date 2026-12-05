Feature: Scope of a CI run
  A run without new code needs only lint, validate and the checks of the requirements. The script finds
  what changed, and gives a name to the code, so a later run of the pull request finds an earlier result.

  Scenario Outline: A requirement file or a code file
    Given a pull request that changes "<path>"
    When the script looks at the changes
    Then the pull request changes <kind>

    Examples:
      | path                                         | kind         |
      | openspec/changes/a/tasks.md                  | requirements |
      | openspec/changes/archive/2026-12-04-a/b.md   | requirements |
      | openspec/specs/cli/launch/spec.md            | requirements |
      | openspec/ears.yaml                           | requirements |
      | openspec/config.yaml                         | code         |
      | openspec/schemas/mission-control/schema.yaml | code         |
      | openspec/specs.md                            | code         |
      | openspec/ears.yaml.txt                       | code         |
      | tests/openspec/specs/a/spec.md               | code         |
      | docs/guides/desktop.md                       | code         |
      | .github/workflows/ci.yml                     | code         |
      | README.md                                    | code         |

  Scenario: One code file is enough
    Given a pull request that changes "openspec/specs/cli/launch/spec.md"
    And the pull request changes "apps/cli/main.mbt"
    When the script looks at the changes
    Then the pull request changes code
    And the reason is "1 code file changed, for example apps/cli/main.mbt"

  Scenario: No changed file
    Given a pull request without a changed file
    When the script looks at the changes
    Then the pull request changes code
    And the reason is "git found no changed file"

  Scenario: Base of a pull request
    The event of a later push also has the old head of the branch. After a failed run, the difference to it
    can be one tick in a task list.

    Given the event "pull_request" with:
      """json
      {"action": "synchronize", "before": "1111111111111111111111111111111111111111"}
      """
    Then the base is the first parent of the merge commit

  Scenario: Base of a push
    Given the event "push" with:
      """json
      {"before": "3333333333333333333333333333333333333333"}
      """
    Then the base is "3333333333333333333333333333333333333333"

  Scenario Outline: No base
    Given the event "<event>" with:
      """json
      <payload>
      """
    Then there is no base, because "<reason>"

    Examples:
      | event             | payload                                                  | reason                                                   |
      | workflow_dispatch | {}                                                       | a run by hand tests everything                           |
      | schedule          | {}                                                       | the script does not know the event `schedule`            |
      | push              | {"before": "0000000000000000000000000000000000000000"}   | `0000000000000000000000000000000000000000` is no commit  |
      | push              | {"before": "--output=x"}                                 | `--output=x` is no commit                                |
      | push              | {"before": "333333333333333333333333333333333333333"}    | `333333333333333333333333333333333333333` is no commit   |
      | push              | {"before": "33333333333333333333333333333333333333333"}  | `33333333333333333333333333333333333333333` is no commit |
      | push              | {"before": "333333333333333333333333333333333333333G"}   | `333333333333333333333333333333333333333G` is no commit  |
      | push              | {}                                                       | the event `push` names no base commit                    |
      | merge_group       | {"merge_group": {}}                                      | a merge group tests everything                           |

  Scenario: Output for the workflow
    Given a pull request that changes "openspec/ears.yaml"
    When the script looks at the changes
    Then the output with the code "ab12" is:
      """
      changes=requirements
      code=ab12
      """

  Scenario: Each job of the CI workflow reads the scope
    Then each job of "ci.yml" has the condition "needs.lint.outputs.scope != 'specs'", except:
      | job               |
      | lint              |
      | smoke-tests-macos |
      | macos-passed      |
      | ci-ok             |
    And the job "smoke-tests-macos" of "ci.yml" has the condition "needs.lint.outputs.macos-scope != 'specs'"

  Scenario: The necessary check has each job except the tests on macOS
    Then the job "ci-ok" of "ci.yml" needs each other job, except:
      | job               |
      | smoke-tests-macos |
      | macos-passed      |
    And the job "ci-ok" of "ci.yml" has the condition "always()"
    And the job "smoke-tests" of "ci.yml" runs on '["ubuntu-latest", "windows-latest"]'
    And the job "smoke-tests-macos" of "ci.yml" runs on '["macos-latest"]'

  Scenario: Each native binary with a build of its own has its own job
    Then the job "binary" of "binaries.yml" builds "linux-x64,linux-x64-musl,linux-arm64,darwin-arm64,darwin-x64,windows-x64"
    And the job "binaries" of "ci.yml" calls "./.github/workflows/binaries.yml"
    And the job "cross-build" of "ci.yml" needs "binaries"
    And the job "binaries" of "release.yml" calls "./.github/workflows/binaries.yml"
    And the job "build" of "release.yml" needs "binaries"

  Scenario: A release needs the tests on macOS and Windows
    Then the job "publish" of "release.yml" needs "smoke-tests"
    And the job "smoke-tests" of "release.yml" runs on '["macos-latest", "windows-latest"]'
