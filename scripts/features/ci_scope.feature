Feature: Scope of a CI run
  A run without new code needs only lint, validate and the checks of the requirements. A code run
  defaults to Linux only; pull request labels (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`)
  select optional slices additively, each with its own cache record.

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

  Scenario: Output for a requirement-only change
    Given a pull request that changes "openspec/ears.yaml"
    And the pull request has the label "ci:full"
    When the script looks at the changes
    Then the output with the code "ab12" is:
      """
      changes=requirements
      code=ab12
      linux-selected=false
      windows-selected=false
      macos-selected=false
      binaries-selected=false
      """

  Scenario: Output for an unlabeled code pull request is Linux only
    Given a pull request that changes "apps/cli/main.mbt"
    When the script looks at the changes
    Then the output with the code "ab12" is:
      """
      changes=code
      code=ab12
      linux-selected=true
      windows-selected=false
      macos-selected=false
      binaries-selected=false
      """

  Scenario: Output for a labeled code pull request adds only requested slices
    Given a pull request that changes "apps/cli/main.mbt"
    And the pull request has the label "ci:macos"
    And the pull request has the label "ci:binaries"
    When the script looks at the changes
    Then the output with the code "ab12" is:
      """
      changes=code
      code=ab12
      linux-selected=true
      windows-selected=false
      macos-selected=true
      binaries-selected=true
      """

  Scenario: Each job of the CI workflow reads its slice scope
    Then each job of "ci.yml" has the condition "needs.lint.outputs.linux-scope == 'run'", except:
      | job                 |
      | lint                |
      | site                |
      | binaries            |
      | cross-build         |
      | smoke-tests-windows |
      | smoke-tests-macos   |
      | ci-ok               |
      | test-browser        |
    And the job "test-browser" of "ci.yml" has the condition "needs.lint.outputs.linux-scope == 'run' && needs.lint.outputs.browser-required != 'false'"
    And the job "site" of "ci.yml" has the condition "needs.lint.outputs.linux-scope == 'run' || needs.lint.outputs.site-required == 'true'"
    And the job "binaries" of "ci.yml" has the condition "needs.lint.outputs.binaries-scope == 'run'"
    And the job "cross-build" of "ci.yml" has the condition "needs.lint.outputs.binaries-scope == 'run'"
    And the job "smoke-tests-windows" of "ci.yml" has the condition "needs.lint.outputs.windows-scope == 'run'"
    And the job "smoke-tests-macos" of "ci.yml" has the condition "needs.lint.outputs.macos-scope == 'run'"

  Scenario: ci-ok needs every other job in ci.yml and splits smoke tests per OS
    Then the job "ci-ok" of "ci.yml" needs each other job, except:
      | job |
    And the job "ci-ok" of "ci.yml" has the condition "always()"
    And the job "smoke-tests-linux" of "ci.yml" runs on '["ubuntu-latest"]'
    And the job "smoke-tests-windows" of "ci.yml" runs on '["windows-latest"]'
    And the job "smoke-tests-macos" of "ci.yml" runs on '["macos-latest"]'
    And the workflow "smoke-tests.yml" has 1 job
    And the job "ci-ok" of "ci.yml" saves passing slice caches before failing

  Scenario: Each native binary with a build of its own has its own job
    Then the job "binary" of "binaries.yml" builds "linux-x64,linux-x64-musl,linux-arm64,darwin-arm64,darwin-x64,windows-x64"
    And the job "binaries" of "ci.yml" calls "./.github/workflows/binaries.yml"
    And the job "cross-build" of "ci.yml" needs "binaries"
    And the job "binaries" of "release.yml" calls "./.github/workflows/binaries.yml"
    And the job "build" of "release.yml" needs "binaries"

  Scenario: Linking the native tests does not use all the memory of a Linux runner
    Then the job "test" of "ci.yml" limits "mise run test -- native" to two test jobs
    And the job "validate" of "release.yml" limits "mise run check" to two test jobs

  Scenario: Release workflows gate publication through release-ok and release-tools-ok
    Then the job "release-ok" of "release.yml" has the condition "always() && (github.event_name != 'push' || github.event.before != '0000000000000000000000000000000000000000')"
    And the job "release-ok" of "release.yml" needs "test-browser"
    And the job "release-ok" of "release.yml" needs "site"
    And the job "test-browser" of "release.yml" has the condition "(needs.plan.outputs.release == 'true' || needs.plan.outputs.dry_run == 'true') && needs.plan.outputs.skip-browser != 'true' && needs.plan.outputs.ci-browser-passed != 'true'"
    And the job "release-ok" of "release.yml" needs "verify-macos"
    And the job "release-ok" of "release.yml" needs "verify-windows"
    And the job "release-ok" of "release.yml" needs "smoke-darwin-x64"
    And the job "release-ok" of "release.yml" needs "smoke-windows-arm64"
    And the job "publish" of "release.yml" needs "release-ok"
    And the job "publish" of "release.yml" needs "verify-promotion"
    And the job "publish" of "release.yml" has the condition "!cancelled() && needs.plan.result == 'success' && ((needs.plan.outputs.release == 'true' && needs.plan.outputs.publish-mooncakes == 'true' && needs.release-ok.result == 'success') || (needs.plan.outputs.promote == 'true' && needs.verify-promotion.result == 'success'))"
    And the job "release" of "release.yml" needs "publish"
    And the job "release" of "release.yml" needs "release-ok"
    And the job "release" of "release.yml" has the condition "!cancelled() && needs.plan.result == 'success' && needs.build.result == 'success' && needs.release-ok.result == 'success' && (needs.publish.result == 'success' || (needs.publish.result == 'skipped' && needs.plan.outputs.publish-mooncakes == 'false')) && needs.plan.outputs.release == 'true' && needs.plan.outputs.promote != 'true'"
    And the job "promote" of "release.yml" needs "verify-promotion"
    And the job "promote" of "release.yml" needs "publish"
    And the job "promote" of "release.yml" has the condition "!cancelled() && needs.plan.result == 'success' && needs.verify-promotion.result == 'success' && needs.publish.result == 'success' && needs.plan.outputs.promote == 'true'"
    And the job "release-ok" of "release.yml" rechecks admin permission on active smoke overrides
    And the job "verify-macos" of "release.yml" has the condition "!cancelled() && needs.build.result == 'success' && needs.plan.outputs.skip-macos-smoke != 'true'"
    And the job "verify-windows" of "release.yml" has the condition "!cancelled() && needs.build.result == 'success' && needs.plan.outputs.skip-windows-smoke != 'true'"
    And the job "release-tools-ok" of "release-tools.yml" has the condition "always()"
    And the job "release-tools-ok" of "release-tools.yml" needs "smoke-macos"
    And the job "release-tools-ok" of "release-tools.yml" needs "smoke-windows"
    And the job "release-tools-ok" of "release-tools.yml" rechecks admin permission on active smoke overrides
    And the job "release" of "release-tools.yml" needs "release-tools-ok"
    And the job "release" of "release-tools.yml" has the condition "!cancelled() && needs.plan.result == 'success' && needs.release-tools-ok.result == 'success' && needs.plan.outputs.release == 'true'"
