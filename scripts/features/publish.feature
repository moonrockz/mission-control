Feature: Publish to mooncakes.io
  The publish script publishes the public modules in dependency order. A network failure that a retry can fix
  is tried again. A version that mooncakes.io already holds counts as published, so a second release run for
  the same tag succeeds.

  Scenario Outline: Classify the result of moon publish
    Given moon publish exits with <code> and prints "<output>"
    Then the outcome is "<outcome>"

    Examples:
      | code | output                                                                                                                                       | outcome           |
      | 0    | Server status: 200 OK                                                                                                                        | published         |
      | 255  | Server status: 409 Conflict, detail: Version Error: The version you are attempting to upload (0.2.0) is duplicated with an existing version. | already published |
      | 255  | Server status: 401 Unauthorized                                                                                                              | failed            |
      | 255  | Server status: 503 Service Unavailable                                                                                                       | transient         |
      | 1    | connection reset by peer                                                                                                                     | transient         |
      | 1    | Check failed                                                                                                                                 | failed            |

  Scenario Outline: Retry only the failures that a retry can fix
    Then a command that exits with <code> and prints "<output>" is transient: "<transient>"

    Examples:
      | code | output                       | transient |
      | 0    | timed out                    | no        |
      | 1    | request timed out            | yes       |
      | 1    | Connection reset by peer     | yes       |
      | 1    | HTTP 502 Bad Gateway         | yes       |
      | 1    | HTTP 503 Service Unavailable | yes       |
      | 1    | API rate limit exceeded      | yes       |
      | 1    | HTTP 403 rate limit exceeded | no        |
      | 1    | HTTP 401 Unauthorized        | no        |
      | 1    | HTTP 409 timeout             | no        |
      | 255  | Prebuilt wasm asset does not exist | yes |
      | 1    | Check failed                 | no        |
      | 1    | HTTP 503 for asset 4013abc       | yes       |
      | 1    | see the notes thereof            | no        |
      | 1    | unexpected EOF                   | yes       |
      | 1    | wrote 15020 bytes                | no        |
      | 1    | TimeoutError: request failed     | yes       |
      | 1    | kind: UnexpectedEof              | yes       |

  Scenario: Every module in the publish list is a workspace member
    Then every module in the publish list is in moon.work

  Scenario: Each module comes after the modules that it imports
    Then each module in the publish list comes after the modules that it imports

  Scenario: An imported workspace module is not in the publish list
    Given a workspace module with moon.mod:
      """
      name = "moonrockz/numerics"
      version = "0.10.0"
      """
    And a workspace module with moon.mod:
      """
      name = "moonrockz/rego"
      version = "0.10.0"
      import {
        "moonrockz/numerics@0.10.0",
      }
      """
    And the fixture publish list "moonrockz/rego"
    When I check the publish order of the fixture
    Then the publish order problems are "moonrockz/rego imports moonrockz/numerics, which is not in the list"

  Scenario: An imported workspace module comes later in the publish list
    Given a workspace module with moon.mod:
      """
      name = "moonrockz/numerics"
      version = "0.10.0"
      """
    And a workspace module with moon.mod:
      """
      name = "moonrockz/rego"
      version = "0.10.0"
      import {
        "moonrockz/numerics@0.10.0",
      }
      """
    And the fixture publish list "moonrockz/rego, moonrockz/numerics"
    When I check the publish order of the fixture
    Then the publish order problems are "moonrockz/rego imports moonrockz/numerics, which comes later"

  Scenario: A module outside the workspace is not necessary in the publish list
    Given a workspace module with moon.mod:
      """
      name = "moonrockz/rego"
      version = "0.10.0"
      import {
        "moonbitlang/x@0.5.9",
      }
      """
    And the fixture publish list "moonrockz/rego"
    When I check the publish order of the fixture
    Then the publish order problems are ""

  Scenario: The publish list of the repository has every imported workspace module in order
    When I check the publish order of the repository
    Then the publish order problems are ""

  Scenario: The two copies of the publish list agree
    Then the publish list is the one in release.mbtx

  Scenario: The two copies of the failure classes agree
    Then the failure classes are the ones in release.mbtx

  Scenario Outline: Classify a failed command
    Given moon publish exits with 1 and prints "<output>"
    Then the failure class is "<class>"

    Examples:
      | output                                      | class             |
      | 409 Conflict: is duplicated with an existing version | already published |
      | HTTP 403 rate limit exceeded                | refused           |
      | HTTP 409 timeout                            | conflict          |
      | HTTP 502 Bad Gateway                        | transient         |
      | Check failed                                | other             |
