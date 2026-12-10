Feature: Extensions of a run of the command
  The command reads the file of an extension only when a run uses the extension. The checks
  that read nothing come first: the host of the program, the trust of the declaration and
  the permit of the machine. A test double for the host counts the modules that it loads,
  and a test double for the files counts each read of a file.

  Background:
    Given the user "ana" with the home folder "/home/ana"

  Scenario: Cloned repository without the permit
    Given the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the command reads the file "/w/extensions/team-notes.wasm" 0 times
    And the host loads 0 modules
    And the extension "team-notes" is unavailable because "the user configuration does not have the permit `extensions.project"
    And the reason of "team-notes" names "the file `mission-control.toml` of a project"

  Scenario: Permit of the user file
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [extensions]
      project = "allow"
      """
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is loaded
    And the command reads the file "/w/extensions/team-notes.wasm" 1 times
    And the command prints no warning

  Scenario: Permit of the environment
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is loaded

  Scenario: Trusted declaration without the permit
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      """
    And the module file "/opt/ext/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is loaded
    And the command reads the file "/opt/ext/team-notes.wasm" 1 times

  Scenario: Wrong value of the permit
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [extensions]
      project = "yes"
      """
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "the user configuration does not have the permit"
    And the command reads the file "/w/extensions/team-notes.wasm" 0 times
    And the command warns "`extensions.project` has a wrong value"
    And the command warns "/home/ana/.config/mission-control/mission-control.toml"

  Scenario: Repository that gives the permit to itself
    Given the configuration file "/w/mission-control.toml":
      """
      [extensions]
      project = "allow"

      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "the user configuration does not have the permit"
    And the command reads the file "/w/extensions/team-notes.wasm" 0 times
    And the command warns "`extensions.project` has no effect in a file of a project"
    And the command warns "/w/mission-control.toml"
    And the command warns "/home/ana/.config/mission-control/mission-control.toml"

  Scenario: Permit in the local override file
    Given the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the configuration file "/w/mission-control.local.toml":
      """
      [extensions]
      project = "allow"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "the user configuration does not have the permit"
    And the command reads the file "/w/extensions/team-notes.wasm" 0 times
    And the command warns "/w/mission-control.local.toml"

  Scenario: Program without a host
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      """
    And the module file "/opt/ext/team-notes.wasm" of 8 bytes
    And the program has no extension host
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "the program has no extension host"
    And the command reads the file "/opt/ext/team-notes.wasm" 0 times

  Scenario: Extension without a declaration
    Given the configuration file "/w/mission-control.toml":
      """
      [kb]
      disable = ["link-broken"]
      """
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "no declaration names it"
    And the host loads 0 modules

  Scenario: File outside the project
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "../shared/team-notes.wasm"
      """
    And the module file "/shared/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "is outside the project folder `/w`"
    And the reason of "team-notes" names "/shared/team-notes.wasm"
    And the command reads the file "/shared/team-notes.wasm" 0 times

  Scenario: File outside the project that is absent
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "../shared/absent.wasm"
      """
    And the module file "/shared/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "is outside the project folder `/w`"
    And the reason of "team-notes" names "/shared/absent.wasm"
    And the command lists the folder "/shared" 0 times

  Scenario: Folder link out of the project with an absent file
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/absent.wasm"
      """
    And the module file "/shared/team-notes.wasm" of 8 bytes
    And the path "/w/extensions" is a link to "/shared"
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "is outside the project folder `/w`"
    And the command lists the folder "/shared" 0 times
    And the command lists the folder "/w/extensions" 0 times

  Scenario: Link to a file outside the project
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/shared/team-notes.wasm" of 8 bytes
    And the path "/w/extensions/team-notes.wasm" is a link to "/shared/team-notes.wasm"
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "is outside the project folder `/w`"
    And the reason of "team-notes" names "extensions/team-notes.wasm"
    And the command reads the file "/shared/team-notes.wasm" 0 times
    And the command reads the file "/w/extensions/team-notes.wasm" 0 times

  Scenario: Absolute path in a project file
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      """
    And the module file "/opt/ext/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "has an absolute path"
    And the reason of "team-notes" names "/opt/ext/team-notes.wasm"
    And the command reads the file "/opt/ext/team-notes.wasm" 0 times

  Scenario: File outside the project in the local override file
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb]
      disable = ["link-broken"]
      """
    And the configuration file "/w/mission-control.local.toml":
      """
      [kb.extensions.team-notes]
      file = "../shared/team-notes.wasm"
      """
    And the module file "/shared/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "is outside the project folder `/w`"
    And the command reads the file "/shared/team-notes.wasm" 0 times

  Scenario: Project file that changes the file of a user declaration
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      """
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "../shared/other.wasm"
      """
    And the module file "/opt/ext/team-notes.wasm" of 8 bytes
    And the module file "/shared/other.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "is outside the project folder `/w`"
    And the command reads the file "/shared/other.wasm" 0 times
    And the command reads the file "/opt/ext/team-notes.wasm" 0 times

  Scenario: Absolute path in the user file
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      sha256 = "9f2c0000000000000000000000000000000000000000000000000000000000aa"
      memory_mib = 128
      deadline_ms = 5000
      """
    And the module file "/opt/ext/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is loaded
    And the command reads the file "/opt/ext/team-notes.wasm" 1 times
    And the host gets a module of 8 bytes with 128 MiB of memory and a deadline of 5000 milliseconds
    And the host gets the digest "9f2c0000000000000000000000000000000000000000000000000000000000aa"

  Scenario: Relative path in a configuration file of the config directory
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/.config/mission-control/config.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is loaded
    And the command reads the file "/w/extensions/team-notes.wasm" 1 times

  Scenario: File that is too large
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 67108865 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "has 67108865 bytes, and the limit is 67108864 bytes"
    And the command reads the file "/w/extensions/team-notes.wasm" 0 times

  Scenario: File with the largest size
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 67108864 bytes
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is loaded

  Scenario: File that is absent
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "the file `extensions/team-notes.wasm` is absent"

  Scenario: File of a trusted declaration that is absent
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      """
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "the file `/opt/ext/team-notes.wasm` is absent"

  Scenario: Folder in place of a file
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the path "/w/extensions/team-notes.wasm" is a folder
    When a run uses the extension "team-notes"
    Then the extension "team-notes" is unavailable because "the path `extensions/team-notes.wasm` is a folder, not a regular file"
    And the host loads 0 modules

  Scenario: Declaration that nothing uses
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module file "/w/extensions/team-checks.wasm" of 8 bytes
    When a run uses the extension "team-checks"
    Then the extension "team-checks" is loaded
    And the command reads the file "/w/extensions/team-notes.wasm" 0 times
    And the rule plans have no finding about "team-notes"

  Scenario: Extension that two bundles use
    Given the machine gives the permit for the extensions of a project
    And the configuration file "/w/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the module file "/w/extensions/team-notes.wasm" of 8 bytes
    When the rule plans of 2 bundles each use the extension "team-notes"
    Then the command reads the file "/w/extensions/team-notes.wasm" 1 times
    And the host loads 2 modules
    And each rule plan has its own call port

  Scenario: Server of the native form with the permit of the environment
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    When the user runs the command serve
    Then the server gets the permit "allow"
    And the server gets the extension host of the program

  Scenario: Server of the wasm form
    Given the program has no extension host
    When the user runs the command serve
    Then the server gets the permit "deny"
    And the server gets no extension host

  Scenario: Server with the permit of the user file
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [extensions]
      project = "allow"
      """
    When the user runs the command serve
    Then the server gets the permit "allow"
    And the server gets the extension host of the program

  Scenario: Server in a repository that gives the permit to itself
    Given the configuration file "/w/mission-control.toml":
      """
      [extensions]
      project = "allow"
      """
    When the user runs the command serve
    Then the server gets the permit "deny"
    And the server gets the extension host of the program
    And the command serve warns "/w/mission-control.toml"
    And the command serve warns "/home/ana/.config/mission-control/mission-control.toml"

  Scenario: Server with a wrong value of the permit
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [extensions]
      project = "yes"
      """
    When the user runs the command serve
    Then the server gets the permit "deny"
    And the command serve warns "`extensions.project` has a wrong value"
    And the command serve warns "/home/ana/.config/mission-control/mission-control.toml"

  Scenario: Server on a machine with a correct permit
    Given the configuration file "/home/ana/.config/mission-control/mission-control.toml":
      """
      [extensions]
      project = "deny"
      """
    When the user runs the command serve
    Then the server gets the permit "deny"
    And the command serve prints no warning
