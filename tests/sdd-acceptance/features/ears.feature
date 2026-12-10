Feature: EARS facts in SDD framework documents
  The four fixtures state the same four behaviors as EARS sentences. The EARS
  classifier gives the same pattern for the same behavior in each framework,
  when a caller gives it the sentence without the ID before it. A whole line
  that starts with an ID does not parse. The server finds EARS text by itself
  only in OpenSpec requirements. These scenarios record the current behavior.

  Scenario Outline: Save is event driven in each framework
    Given the fixture "<fixture>"
    When the EARS classifier reads the sentence after "<marker>" in "<path>"
    Then the EARS pattern is "event-driven"

    Examples:
      | fixture  | marker                                | path                                     |
      | openspec | ### Requirement: Save a bookmark      | openspec/specs/bookmarks/spec.md         |
      | bmad-v6  | FR1:                                  | _bmad-output/planning-artifacts/prd.md   |
      | lid      | **BKMK-SAVE-001**:                    | docs/intent/bookmarks/bookmarks-specs.md |
      | spec-kit | **FR-001**:                           | specs/001-bookmarks/spec.md              |

  Scenario Outline: Duplicate is unwanted behaviour in each framework
    Given the fixture "<fixture>"
    When the EARS classifier reads the sentence after "<marker>" in "<path>"
    Then the EARS pattern is "unwanted-behaviour"

    Examples:
      | fixture  | marker                                       | path                                     |
      | openspec | ### Requirement: Refuse a duplicate bookmark | openspec/specs/bookmarks/spec.md         |
      | bmad-v6  | FR2:                                         | _bmad-output/planning-artifacts/prd.md   |
      | lid      | **BKMK-SAVE-002**:                           | docs/intent/bookmarks/bookmarks-specs.md |
      | spec-kit | **FR-002**:                                  | specs/001-bookmarks/spec.md              |

  Scenario Outline: List is event driven in each framework
    Given the fixture "<fixture>"
    When the EARS classifier reads the sentence after "<marker>" in "<path>"
    Then the EARS pattern is "event-driven"

    Examples:
      | fixture  | marker                          | path                                     |
      | openspec | ### Requirement: List bookmarks | openspec/specs/bookmarks/spec.md         |
      | bmad-v6  | FR3:                            | _bmad-output/planning-artifacts/prd.md   |
      | lid      | **BKMK-LIST-001**:              | docs/intent/bookmarks/bookmarks-specs.md |
      | spec-kit | **FR-003**:                     | specs/001-bookmarks/spec.md              |

  Scenario Outline: Remove is event driven in each framework
    Given the fixture "<fixture>"
    When the EARS classifier reads the sentence after "<marker>" in "<path>"
    Then the EARS pattern is "event-driven"

    Examples:
      | fixture  | marker                             | path                                                          |
      | openspec | ### Requirement: Remove a bookmark | openspec/changes/add-bookmark-removal/specs/bookmarks/spec.md |
      | bmad-v6  | FR4:                               | _bmad-output/planning-artifacts/prd.md                        |
      | lid      | **BKMK-DEL-001**:                  | docs/intent/bookmarks/bookmarks-specs.md                      |
      | spec-kit | **FR-001**:                        | specs/002-bookmark-removal/spec.md                            |

  Scenario Outline: A requirement line with its ID does not parse
    Given the fixture "<fixture>"
    When the EARS classifier reads the whole line of "<marker>" in "<path>"
    Then the EARS problem is "expected-system" with no pattern

    Examples:
      | fixture  | marker             | path                                     |
      | bmad-v6  | FR1:               | _bmad-output/planning-artifacts/prd.md   |
      | lid      | **BKMK-SAVE-001**: | docs/intent/bookmarks/bookmarks-specs.md |
      | spec-kit | **FR-001**:        | specs/001-bookmarks/spec.md              |

  Scenario: The view of an OpenSpec requirement has its pattern
    Given the fixture "openspec"
    When the server makes the resource view of "openspec/specs/bookmarks/spec.md"
    Then the requirement part "Save a bookmark" has the fact "ears-pattern" with the value "event-driven"
    And the requirement part "Refuse a duplicate bookmark" has the fact "ears-pattern" with the value "unwanted-behaviour"

  Scenario Outline: The view of a requirements file of a different framework has no EARS fact
    Given the fixture "<fixture>"
    When the server makes the resource view of "<path>"
    Then the view has no fact with the key "ears-pattern"
    And the view has no fact with the key "ears-problem"

    Examples:
      | fixture  | path                                     |
      | bmad-v6  | _bmad-output/planning-artifacts/prd.md   |
      | lid      | docs/intent/bookmarks/bookmarks-specs.md |
      | spec-kit | specs/001-bookmarks/spec.md              |
