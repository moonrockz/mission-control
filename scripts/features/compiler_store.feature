Feature: Compiler store
  The Linux jobs of ci.yml reuse the results of the C compiler. A result is used again only for equal inputs, and a
  problem with the store never stops a job.

  # --- Names (task 1.1) ---

  Scenario Outline: Calendar week in the name
    Then the store at "<time>" is in the week <week>

    Examples:
      | time                     | week |
      | 1970-01-01T00:00:00.000Z | 0    |
      | 1970-01-04T23:59:59.999Z | 0    |
      | 1970-01-05T00:00:00.000Z | 1    |
      | 2026-12-27T23:59:59.999Z | 2973 |
      | 2026-12-28T00:00:00.000Z | 2974 |
      | 2027-01-01T12:00:00.000Z | 2974 |
      | 2027-01-03T23:59:59.999Z | 2974 |
      | 2027-01-04T00:00:00.000Z | 2975 |

  Scenario: Two runs of one week
    Then a run "11" and a run "12" on "2026-12-31T23:00:00.000Z" and "2027-01-01T01:00:00.000Z" read the same stores and save different ones

  Scenario: A store of the week before
    Then a run on "2027-01-04T00:00:00.000Z" does not read the store that a run on "2027-01-03T23:59:59.999Z" saved

  # The setup and the key (tasks 1.1 to 1.3) run the real `ccache`, so they are tests in the script.

  Scenario: Warning with more than one line
    Then the warning for a cause with a line break has one line

  # --- Report (task 1.4) ---

  Scenario: Each result from the store
    Given the log of the store is:
      """
      # /w/_build/native/release/build/moonrockz/mission-control-cli/native/native.c
      direct_cache_hit
      local_storage_hit
      # ./.mooncakes/moonbitlang/async/src/fs/stub.c
      direct_cache_miss
      preprocessed_cache_hit
      # 
      called_for_link
      """
    When the script reports the use of the store
    Then the summary has "The result for the C of the release command came from the store."
    And the summary has "| Result from the store | 2 |"
    And the summary has "| Compiled, and new in the store | 0 |"
    And the store has no new result

  Scenario: New result for the release command
    Given the log of the store is:
      """
      # ./_build/native/release/build/moonrockz/mission-control-cli/native/native.c
      cache_miss
      direct_cache_miss
      preprocessed_cache_miss
      # ./.mooncakes/moonbitlang/async/src/fs/stub.c
      direct_cache_hit
      """
    When the script reports the use of the store
    Then the summary has "This job compiled the C of the release command."
    And the summary has "| Compiled, and new in the store | 1 |"
    And the store has a new result

  Scenario: New result for a different file
    Given the log of the store is:
      """
      # ./_build/native/debug/build/moonrockz/mission-control-cli/native/native.c
      cache_miss
      """
    When the script reports the use of the store
    Then the summary has "This job did not build the release command."
    And the store has a new result

  Scenario: Result that the store cannot keep
    Given the log of the store is:
      """
      # ./_build/native/release/build/moonrockz/mission-control-cli/native/native.c
      internal_error
      """
    When the script reports the use of the store
    Then the summary has "This job compiled the C of the release command."
    And the summary has "| Compiled, and not kept | 1 |"
    And the store has no new result

  Scenario: Log that the script cannot read
    Given the log of the store is:
      """
      not a log
      """
    When the script reports the use of the store
    Then the report has a warning
    And the store has no new result

  Scenario: Job without the store
    Given the job has no log of the store
    When the script reports the use of the store
    Then the summary has "This job compiled without the store."
    And the report has no warning
    And the store has no new result

  # --- Linux jobs (task 2.1) ---

  Scenario Outline: The job uses the store between its setup and its build
    Then the steps of "<place>" have this order:
      | step                                    |
      | Install mise and the pinned toolchain   |
      | Use the compiler store                  |
      | <build>                                 |
      | Report the compiler store               |

    Examples:
      | place                                  | build                                 |
      | .github/workflows/ci.yml#build         | Build native                          |
      | .github/workflows/ci.yml#test-browser  | Run the browser store checks, the UI checks and the policy modules in Chromium, WebKit and Firefox |
      | .github/actions/smoke-tests/action.yml | Build the native release command once |

  Scenario: No step of the store can fail a job
    Then each step of the store has continue-on-error
    And each step of the store after a build also runs after a failure

  Scenario: One job saves the store
    Then only the job "build" of ".github/workflows/ci.yml" saves the store
    And it saves the store only with a new result

  Scenario: Only the Linux smoke job uses the store
    Then only the job "smoke-tests-linux" of ".github/workflows/ci.yml" sets the input of the store

  # --- Release files (task 2.3) ---

  Scenario: Release workflows do not use the store
    Then no release workflow uses the store

  Scenario Outline: Store in a release workflow
    When a contributor adds "<text>" to "<file>"
    Then the check of the release workflows names "<file>"

    Examples:
      | file                                         | text                                          |
      | .github/workflows/binaries.yml               | # uses: ./.github/actions/compiler-store      |
      | .github/workflows/release.yml                | # mise run ci:compiler-store -- prepare       |
      | .github/workflows/release-tools.yml          | # mise run ci:compiler-store -- prepare       |
      | .github/actions/fast-track-build/action.yml  | # uses: ./.github/actions/compiler-store      |
      | .github/actions/setup/action.yml             | # uses: ./.github/actions/compiler-store      |
      | .github/workflows/fast-track.yml             | # compiler-store: 'true'                      |
      | .github/workflows/post-release-verify.yml    | # compiler-store: 'true'                      |

  Scenario: Store on by default in the smoke tests
    When a contributor turns the store on by default in ".github/actions/smoke-tests/action.yml"
    Then the check of the release workflows names ".github/actions/smoke-tests/action.yml"
