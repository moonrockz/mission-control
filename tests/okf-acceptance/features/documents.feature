Feature: OKF documents
  A bundle loads into immutable documents with kinds, Concept IDs, typed
  frontmatter, derived trust and lifecycle facts, and every unknown key kept.

  Background:
    Given the file "index.md":
      """
      ---
      okf_version: "0.2"
      ---
      # Tables

      * [Customers](/tables/customers.md) - One row per customer
      """
    And the file "log.md":
      """
      # Log

      ## 2026-10-20

      * **Creation**: Started.
      """
    And the file "tables/customers.md":
      """
      ---
      type: BigQuery Table
      title: Customers
      description: One row per customer
      owner_team: data-platform
      sources:
        - id: ga4-schema
          resource: https://example.com/schema
      verified: {by: "human:jsmith", at: "2026-06-30T14:00:00Z"}
      stale_after: 2026-09-01T00:00:00Z
      ---
      # Customers
      """
    And the file "metrics/revenue.md":
      """
      ---
      type: Metric
      status: archived
      ---
      # Revenue
      """
    And the file "computations/revenue.py" with the text "print(1)"

  Scenario: Load a bundle
    When the bundle at "" is loaded
    Then the documents are:
      | path                 | kind       |
      | /index.md            | root index |
      | /log.md              | log        |
      | /metrics/revenue.md  | concept    |
      | /tables/customers.md | concept    |
    And the assets are "/computations/revenue.py"
    And the Concept ID of "/tables/customers.md" is "tables/customers"
    And the OKF version is "0.2"

  Scenario: Typed fields, extension keys and scalar text
    When the bundle at "" is loaded
    Then the keys of "/tables/customers.md" are "type, title, description, owner_team, sources, verified, stale_after"
    And the field "owner_team" of "/tables/customers.md" is "data-platform"
    And the field "stale_after" of "/tables/customers.md" is "2026-09-01T00:00:00Z"
    And the source ids of "/tables/customers.md" are "ga4-schema"
    And the trust tier of "/tables/customers.md" is "human-reviewed"
    And the trust tier of "/metrics/revenue.md" is "unverified"
    And the display title of "/metrics/revenue.md" is "revenue"

  Scenario: Lifecycle status and staleness
    When the bundle at "" is loaded
    Then "/tables/customers.md" is stale at "2026-09-02T00:00:00Z"
    And "/tables/customers.md" is not stale at "2026-08-31T00:00:00Z"
    And the effective status of "/tables/customers.md" is "stable"
    And the effective status of "/metrics/revenue.md" is "archived"

  Scenario: Status default turned off
    Given the options set no status default
    When the bundle at "" is loaded
    Then the effective status of "/tables/customers.md" is ""

  Scenario: Invalid and duplicate frontmatter stay as data
    Given the file "tables/orders.md":
      """
      ---
      type: Table
      title: [unclosed
      ---
      # Orders
      """
    And the file "tables/returns.md":
      """
      ---
      title: A
      title: B
      ---
      """
    And the file "notes/plain.md" with the text "# Plain"
    When the bundle at "" is loaded
    Then "/tables/orders.md" has a frontmatter error
    And "/tables/returns.md" has a frontmatter error
    And "/notes/plain.md" has no frontmatter and no error
    And the documents include "/tables/customers.md"

  Scenario: Grouped bundles and strays
    Given the file "bundles/morphir/ir/index.md" with the text "---\nokf_version: \"0.2\"\n---\n"
    And the file "bundles/morphir/cli/index.md" with the text "---\nokf_version: \"0.2\"\n---\n"
    And the file "bundles/notes.md" with the text "# Notes"
    And the file "bundles/README.md" with the text "# Read me"
    When the bundles under "bundles" are discovered
    Then the bundles are:
      | label       | group   |
      | morphir/cli | morphir |
      | morphir/ir  | morphir |
    And the strays are "bundles/notes.md"

  Scenario: Known OKF v0.3 version
    Given the file "v3/index.md" with the text "---\nokf_version: \"0.3\"\n---\n"
    When the bundles under "v3" are discovered
    Then the OKF version is "0.3"
    And the OKF version is known

  Scenario: Unknown OKF version
    Given the file "next/index.md" with the text "---\nokf_version: \"0.4\"\n---\n"
    When the bundles under "next" are discovered
    Then the OKF version is "0.4"
    And the OKF version is unknown

  Scenario: Blank and single-scalar list values
    Given the file "metrics/tags.md":
      """
      ---
      type: Metric
      tags: "sales, orders"
      empty_tags: ""
      ---
      """
    When the bundle at "" is loaded
    Then the tags of "/metrics/tags.md" are single tag "sales, orders"
    And the list field "empty_tags" of "/metrics/tags.md" is empty

  Scenario: Date-only stale_after works by default in v0.3 and is rejected in v0.2
    Given the file "metrics/daily.md":
      """
      ---
      type: Metric
      stale_after: "2026-09-01"
      ---
      """
    When the bundle at "" is loaded
    Then "/metrics/daily.md" is stale at "2026-09-01T00:00:00Z"
    And "/metrics/daily.md" is not stale at "2026-08-31T23:59:59Z"

  Scenario: Explicit v0.2 preset rejects date-only stale_after
    Given the options use the OKF v0.2 preset
    And the file "metrics/daily.md":
      """
      ---
      type: Metric
      stale_after: "2026-09-01"
      ---
      """
    When the bundle at "" is loaded
    Then the freshness of "/metrics/daily.md" at "2026-09-01T00:00:00Z" is "malformed"
    And "/metrics/daily.md" is stale at "2026-09-01T00:00:00Z"

  Scenario: Current vs historical verifications and team actors
    Given the file "metrics/stale-review.md":
      """
      ---
      type: Metric
      generated: { by: "agent/1.0", at: "2026-06-25T10:00:00Z" }
      verified:
        - { by: "human:alice", at: "2026-06-20T09:00:00Z" }
        - { by: "human:bob" }
      ---
      """
    And the file "metrics/team-review.md":
      """
      ---
      type: Metric
      generated: { by: "service:catalog-sync", at: "2026-06-20T09:00:00Z" }
      verified: { by: "team:finance-fpa", at: "2026-06-25T10:00:00Z" }
      sources:
        - resource: https://example.com/policy
          author: "team:ga4-docs"
      ---
      """
    When the bundle at "" is loaded
    Then the trust tier of "/metrics/stale-review.md" is "unverified"
    And "/metrics/stale-review.md" has 1 historical verification
    And the trust tier of "/metrics/team-review.md" is "machine-confirmed"

  Scenario: Malformed stale_after is never fresh
    Given the file "metrics/bad-date.md":
      """
      ---
      type: Metric
      stale_after: "next Tuesday"
      ---
      """
    When the bundle at "" is loaded
    Then the freshness of "/metrics/bad-date.md" at "2026-09-01T00:00:00Z" is "malformed"
    And "/metrics/bad-date.md" is stale at "2026-09-01T00:00:00Z"

  Scenario: Current knowledge filter and supersession lookup
    Given the file "metrics/legacy.md":
      """
      ---
      type: Metric
      status: deprecated
      superseded_by: /metrics/current.md
      ---
      """
    And the file "metrics/current.md":
      """
      ---
      type: Metric
      status: stable
      ---
      """
    And the file "metrics/wip.md":
      """
      ---
      type: Metric
      status: draft
      ---
      """
    And the file "metrics/loop-a.md":
      """
      ---
      type: Metric
      status: deprecated
      superseded_by: /metrics/loop-b.md
      ---
      """
    And the file "metrics/loop-b.md":
      """
      ---
      type: Metric
      status: deprecated
      superseded_by: /metrics/loop-a.md
      ---
      """
    When the bundle at "" is loaded
    Then the current concepts are "/metrics/current.md, /metrics/wip.md, /tables/customers.md"
    And the replacement of "/metrics/legacy.md" is "/metrics/current.md"
    And "/metrics/loop-a.md" has no replacement

  Scenario: Non-concept Markdown files, dot-paths and bundle metadata
    Given the file "v3/index.md":
      """
      ---
      okf_version: "0.3"
      title: Acme finance
      description: Finance metrics and computations.
      license: CC-BY-4.0
      ---
      """
    And the file "v3/README.md" with the text "# Readme"
    And the file "v3/notes.md" with the text "---\ntitle: Untyped\n---\n"
    And the file "v3/metrics/revenue.md" with the text "---\ntype: Metric\n---\n"
    And the file "v3/.git/config" with the text "hidden"
    And the file "v3/.github/notes.md" with the text "---\ntype: Note\n---\n"
    When the bundle at "v3" is loaded
    Then the documents are:
      | path                | kind        |
      | /README.md          | non-concept |
      | /index.md           | root index  |
      | /metrics/revenue.md | concept     |
      | /notes.md           | non-concept |
    And the assets are ""
    And the bundle title is "Acme finance"
    And the bundle description is "Finance metrics and computations."
    And the bundle license is "CC-BY-4.0"

  Scenario: Attested Computation resolution and attestability
    Given the file "attesters/sql.py" with the text "def check(): return True"
    And the file "computations/rev.md":
      """
      ---
      type: Attested Computation
      runtime: bigquery
      parameters:
        - { name: year, type: integer, required: true }
        - { name: untyped }
      attester:
        resource: /attesters/sql.py
      ---
      ## Computation

      ```sql
      SELECT 1
      ```
      """
    And the file "computations/indented.md":
      """
      ---
      type: Attested Computation
      runtime: bigquery
      attester:
        resource: /attesters/sql.py
      ---
      # Computation

          SELECT 1
      """
    And the file "computations/no-attester.md":
      """
      ---
      type: Attested Computation
      runtime: bigquery
      ---
      # Computation

      ```sql
      SELECT 1
      ```
      """
    When the bundle at "" is loaded
    Then "/computations/rev.md" is attestable with 1 parameter
    And "/computations/indented.md" is not attestable
    And "/computations/no-attester.md" is not attestable
