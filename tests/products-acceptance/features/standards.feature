Feature: A server reads a locked vocabulary from the real workspace

  Scenario: Relative vocabulary identifiers survive an update
    Given a shared vocabulary and a local mapping
    When a new release changes only the guide
    Then the mapping keeps the same identifier and both origins

  Scenario Outline: A changed snapshot or lock cannot supply terms
    Given a shared vocabulary and a local mapping
    When the consumer changes the installed "<part>"
    Then the server reports "<problem>" and keeps only the local reviewer

    Examples:
      | part        | problem                           |
      | vocabulary  | content differs                   |
      | UTF-8 bytes | invalid UTF-8                     |
      | release     | missing manifest or differs       |
