Feature: OKF validation
  Validation reports sorted findings from the OKF v0.3 and v0.2 conformance rules and
  from advisory rules, with severities and rules that the caller chooses.

  Background:
    Given the file "index.md":
      """
      ---
      okf_version: "0.2"
      ---
      # Table

      * [Orders](/tables/orders.md) - Orders
      """
    And the file "tables/orders.md":
      """
      ---
      type: Table
      title: Orders
      description: Orders
      ---
      See [returns](/tables/returns.md).
      """
    And the clock is "2026-10-23T00:00:00Z"

  Scenario: A conformant bundle with a broken link has no error
    When the knowledge at "" is validated
    Then there are no errors
    And the findings are:
      | severity | rule        | path              |
      | warning  | link-broken | /tables/orders.md |

  Scenario: A concept without a type is an error
    Given the file "tables/customers.md" with the text "---\ntype: \"\"\n---\n"
    When the knowledge at "" is validated
    Then the findings include "error concept-missing-type /tables/customers.md"

  Scenario: Severity overrides, turned-off rules and strict mode
    Given the rule "link-broken" has the severity "error"
    And the rule "concept-not-indexed" is turned off
    When the knowledge at "" is validated
    Then the findings are:
      | severity | rule        | path              |
      | error    | link-broken | /tables/orders.md |
    And the result fails

  Scenario: Warnings fail only in strict mode
    When the knowledge at "" is validated
    Then the result passes
    And the result fails in strict mode

  Scenario: A report restricted to one document
    Given the file "tables/customers.md" with the text "---\ntype: \"\"\n---\n"
    When the knowledge at "" is validated
    And the report is restricted to "/tables/orders.md"
    Then the findings are:
      | severity | rule        | path              |
      | warning  | link-broken | /tables/orders.md |
    And the result passes

  Scenario: Staleness uses the supplied clock
    Given the file "tables/old.md" with the text "---\ntype: Table\ntitle: Old\ndescription: Old\nstale_after: 2026-01-01T00:00:00Z\n---\n"
    When the knowledge at "" is validated
    Then the findings include "warning stale-after-passed /tables/old.md"

  Scenario: OKF v0.3 conformance accepts non-concept Markdown and rejects log frontmatter
    Given the file "v3/index.md":
      """
      ---
      okf_version: "0.3"
      title: Acme
      description: Acme finance bundle.
      license: CC-BY-4.0
      x-acme-domain: finance
      ---
      # Metric

      * [Revenue](/metrics/revenue.md) - Revenue
      """
    And the file "v3/README.md" with the text "# Readme"
    And the file "v3/metrics/revenue.md":
      """
      ---
      type: Metric
      title: Revenue
      description: Revenue
      x-acme-owner: data-platform
      ---
      """
    When the knowledge at "v3" is validated for OKF v0.3
    Then there are no errors
    And the findings include "warning markdown-not-concept /README.md"

  Scenario: Log with frontmatter fails OKF v0.3 conformance
    Given the file "v3/index.md" with the text "---\nokf_version: \"0.3\"\n---\n"
    And the file "v3/log.md" with the text "---\ntitle: Bad log\n---\n## 2026-10-20\n* Added.\n"
    When the knowledge at "v3" is validated for OKF v0.3
    Then the findings include "error log-has-frontmatter /log.md"

  Scenario: OKF v0.3 advisory checks report malformed stale_after and misused superseded_by
    Given the file "v3/index.md" with the text "---\nokf_version: \"0.3\"\nlicense: \"not a license\"\n---\n"
    And the file "v3/metrics/bad.md":
      """
      ---
      type: Metric
      title: Bad
      description: Bad
      status: stable
      superseded_by: /metrics/other.md
      stale_after: "soon"
      generated: { by: "plain-name", at: "2026-06-25" }
      verified:
        - { by: "human:alice" }
      ---
      """
    When the knowledge at "v3" is validated for OKF v0.3
    Then there are no errors
    And the findings include "warning stale-after-malformed /metrics/bad.md"
    And the findings include "warning superseded-by-not-deprecated /metrics/bad.md"
    And the findings include "warning actor-invalid /metrics/bad.md"
    And the findings include "warning timestamp-date-only /metrics/bad.md"
    And the findings include "warning verified-incomplete /metrics/bad.md"
    And the findings include "warning license-invalid /index.md"

  Scenario: concept-missing-description checks written frontmatter and skips plain Markdown without frontmatter
    Given the file "v3/index.md" with the text "---\nokf_version: \"0.3\"\n---\n"
    And the file "v3/plain.md" with the text "# Plain Guide\n"
    And the file "v3/metrics/no-desc.md":
      """
      ---
      type: Metric
      title: No Description
      ---
      """
    When the knowledge at "v3" is validated for OKF v0.3
    Then the findings include "warning concept-missing-description /metrics/no-desc.md"
    And the findings do not include "warning concept-missing-description /plain.md"
