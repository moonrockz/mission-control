Feature: A consumer installs one reviewed graph
  Scenario Outline: The active graph survives an unavailable or invalid publisher
    Given the team installed a diamond with two paths to governance
    When the team tries "<operation>"
    Then the result mentions "<detail>"
    And the previous lock and local files still work offline

    Examples:
      | operation      | detail                 |
      | offline        | four releases          |
      | cycle          | team/governance@1.0.0 -> team/engineering@1.0.0 |
      | conflict       | incompatible pins      |
      | wrong pin      | digest mismatch        |
      | no permission  | no approved source     |
      | unexpected     | unlisted file          |
      | renamed        | expected team/dry      |
      | incompatible   | unsupported feature    |
      | republished    | same release           |
      | traversal      | segment                    |
      | missing        | missing export         |
