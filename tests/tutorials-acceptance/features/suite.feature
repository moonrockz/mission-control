Feature: Tutorial suite
  The suite runs the commands of each tutorial with the real command, without a shell,
  and compares the output with the blocks of the page. These scenarios use the fixture
  tutorials of `fixtures/`, which run no `kb` command, so they run on each system.

  Scenario: Tutorial that passes
    When the suite runs the tutorials of the fixture folder "passing"
    Then the run has 1 chains
    And the chain "version.md" passes
    And the chain "version.md" runs the tutorials "version.md"
    And the folder of the chain "version.md" has "notes/docs/index.md"
    And the folder of the chain "version.md" has "notes/extension/src"

  Scenario: Wrong line of the standard output
    When the suite runs the tutorials of the fixture folder "wrong-output"
    Then the chain "version.md" fails with "tutorials-acceptance/fixtures/wrong-output/version.md:19: the standard output of `mission-control version` differs"
    And the chain "version.md" fails with "  expected: mission-control has another version"
    And the chain "version.md" fails with "differs (exit code 0)"
    And the chain "version.md" fails with "standard error (last 40 lines):"

  Scenario: Wrong exit code
    When the suite runs the tutorials of the fixture folder "wrong-exit"
    Then the chain "version.md" fails with "tutorials-acceptance/fixtures/wrong-exit/version.md:11: `mission-control version` exits with 0, and the block expects 1"

  Scenario: Markup error before the first command
    When the suite runs the tutorials of the fixture folder "markup-error"
    Then the chain "pipe.md" fails with "tutorials-acceptance/fixtures/markup-error/pipe.md:15: the command `mission-control version | more` has `|`"
    And the chain "pipe.md" runs no command

  Scenario: Download of a kit that the suite does not run
    When the suite runs the tutorials of the fixture folder "stand-in"
    Then the chain "kit.md" passes
    And the folder of the chain "kit.md" has "extension/kit/classify.ts"

  Scenario: Tutorial that continues another tutorial
    When the suite runs the tutorials of the fixture folder "chain"
    Then the run has 1 chains
    And the chain "second.md" passes
    And the chain "second.md" runs the tutorials "first.md, second.md"

  Scenario: Chain that continues a missing or broken tutorial
    When the suite runs the tutorials of the fixture folder "broken-chain"
    Then the run has 4 chains
    And the chain "good.md" passes
    And the chain "lost.md" fails with "broken-chain/lost.md:4: the tutorial continues `missing.md`, which is not a tutorial of the folder"
    And the chain "lost.md" runs no command
    And the chain "bad.md" fails with "broken-chain/bad.md:11: the command `mission-control version | more` has `|`"
    And the chain "after-bad.md" fails with "broken-chain/after-bad.md:4: the tutorial continues `bad.md`, which has a markup error"

  Scenario: Folder commands that a shell refuses
    When the suite runs the tutorials of the fixture folder "folders"
    Then the chain "nested.md" fails with "nested.md:11: `mkdir build/js`: the folder `build` does not exist"
    And the chain "existing.md" fails with "existing.md:11: `mkdir notes`: the folder `notes` exists"
    And the chain "missing.md" fails with "missing.md:11: `cd missing`: the folder `missing` does not exist"

  Scenario: Program that is not on the path
    When the suite runs the tutorials of the fixture folder "no-program"
    Then the chain "tool.md" fails with "the program `mission-control-no-such-tool` is not on the PATH"
    And the chain "tool.md" fails with "mise run test:tutorials"

  Scenario: Two broken tutorials
    When the suite runs the tutorials of the fixture folder "two-broken"
    Then the run has 2 chains
    And the chain "first.md" fails with "two-broken/first.md:15: the standard output of `mission-control version` differs"
    And the chain "second.md" fails with "two-broken/second.md:15: the standard output of `mission-control version` differs"

  Scenario: Permit in the environment of the developer
    Given the environment of the suite has the variable "MISSION_CONTROL__EXTENSIONS__PROJECT=allow"
    When the suite runs the tutorials of the fixture folder "passing"
    Then the run fails before the first chain with "MISSION_CONTROL__EXTENSIONS__PROJECT"

  Scenario: Configuration file above the folder of the run
    Given the folder above the folders of the chains has a file mission-control.toml that uses a rule pack
    When the suite runs the tutorials of the fixture folder "passing"
    Then the run fails before the first chain with "kb.use"
    And the run fails before the first chain with "mission-control.toml"

  # The kb commands find a bundle below a folder whose name starts with `.`, such as the
  # temporary folder `~/.t3/tmp` of an agent environment, so the suite runs there.
  Scenario: Chain with a kb command below a dot folder
    Given the temporary folder of the suite is below a folder ".tmp"
    When the suite runs the tutorials of the fixture folder "kb-bundle"
    Then the run has 1 chains
    And the chain "bundle.md" passes
