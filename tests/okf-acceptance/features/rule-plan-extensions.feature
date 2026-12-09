Feature: Extensions of a rule plan
  A rule plan reports an extension that it cannot use one time, and it reports
  a call port that its host stopped one time. The rule `team-check` of these
  scenarios is a test double of a rule of the policy root that names an
  extension: it calls the extension one time for each document, reports each
  reply and each failed call, and reports nothing for a stopped call.

  Scenario: Program without a host
    Given a knowledge of 3 documents
    And a rule that reports each document
    And the rule plan uses the extension "team-notes", which is unavailable because the program has no host
    When the knowledge is validated with the rule plan
    Then the report has 1 "extension-unavailable" finding, with the severity error, on the configuration
    And the "extension-unavailable" finding says "the extension `team-notes` is unavailable: the program has no extension host"
    And the report has 3 findings of the rule "each-document"

  Scenario: Extension without a declaration
    Given a knowledge of 3 documents
    And the rule plan uses the extension "team-links", which no declaration names
    When the knowledge is validated with the rule plan
    Then the report has 1 "extension-unavailable" finding, with the severity error, on the configuration
    And the "extension-unavailable" finding says "the extension `team-links` is unavailable: no declaration names it"

  Scenario: One finding for many documents
    Given a knowledge of 200 documents
    And the rule "team-check" calls the extension "team-notes" for each document
    And the rule plan uses the extension "team-notes", which is unavailable because the program has no host
    When the knowledge is validated with the rule plan
    Then the report has 1 "extension-unavailable" finding, with the severity error, on the configuration
    And the report has 0 findings of the rule "team-check"

  Scenario: Stop after four failed calls
    Given a knowledge of 500 documents
    And the rule "team-check" calls the extension "team-checks" for each document
    And the rule plan uses the extension "team-checks", whose call reaches the instruction limit for each document, and whose host stops it after 4 failed calls
    When the knowledge is validated with the rule plan
    Then the report has 4 findings of the rule "team-check"
    And the report has 1 "extension-stopped" finding, with the severity error, on the configuration
    And the "extension-stopped" finding says "the extension `team-checks`: the host stopped it in the configuration: four of its calls failed"
    And the extension got 4 calls

  Scenario: Stop for the total time
    Given a knowledge of 200 documents
    And the rule "team-check" calls the extension "team-checks" for each document
    And the rule plan uses the extension "team-checks", whose host stops it for the total time after 60 calls
    When the knowledge is validated with the rule plan
    Then the report has 60 findings of the rule "team-check"
    And the report has 1 "extension-stopped" finding, with the severity error, on the configuration
    And the "extension-stopped" finding says "the extension `team-checks`: the host stopped it in the configuration: its calls reached the limit for their total time"
    And the extension got 60 calls

  Scenario: Port that is not stopped
    Given a knowledge of 10 documents
    And the rule "team-check" calls the extension "team-checks" for each document
    And the rule plan uses the extension "team-checks", whose first 3 calls end with a limit
    When the knowledge is validated with the rule plan
    Then the report has 10 findings of the rule "team-check"
    And the report has 0 "extension-stopped" findings
    And the extension got 10 calls
