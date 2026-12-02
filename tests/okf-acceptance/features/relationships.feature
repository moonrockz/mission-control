Feature: OKF relationships
  Body links resolve to their targets, and the link graph gives outbound links,
  backlinks, orphans and broken links.

  Background:
    Given the file "index.md":
      """
      ---
      okf_version: "0.2"
      ---
      # Tables

      * [Orders](/tables/orders.md) - Orders
      """
    And the file "tables/orders.md":
      """
      ---
      type: Table
      ---
      # Orders

      See [Customers](customers.md), [rev](../metrics/revenue.md#daily),
      [home](https://example.com), [top](#orders) and [gone](/tables/returns.md).

      ```
      [Customers](/tables/customers.md)
      ```

      ![Diagram](/assets/flow.png)
      """
    And the file "tables/customers.md":
      """
      ---
      type: Table
      ---
      # Customers
      """
    And the file "metrics/revenue.md":
      """
      ---
      type: Metric
      ---
      Uses [customers](/tables/customers.md) and [spec](/../../spec/a.md).
      """

  Scenario: Links and their kinds
    When the bundle at "" is loaded
    Then the links of "/tables/orders.md" are:
      | text      | destination                 | line | kind          |
      | Customers | customers.md                | 6    | relative      |
      | rev       | ../metrics/revenue.md#daily | 6    | relative      |
      | home      | https://example.com         | 7    | external      |
      | top       | #orders                     | 7    | anchor        |
      | gone      | /tables/returns.md          | 7    | bundle-rooted |

  Scenario: Backlinks, broken links and escapes
    When the bundle at "" is loaded
    Then the backlinks of "/tables/customers.md" are "/metrics/revenue.md, /tables/orders.md"
    And the broken links are "/metrics/revenue.md -> /../../spec/a.md, /tables/orders.md -> /tables/returns.md"
    And the link from "/metrics/revenue.md" to "/../../spec/a.md" escapes the bundle

  Scenario: Relative links from the bundle root
    Given the file "computations/revenue.md":
      """
      ---
      type: Attested Computation
      ---
      Run with [the skill](skills/run-on-bq.md).
      """
    And the file "skills/run-on-bq.md" with the text "---\ntype: Playbook\n---\n"
    And the options use the bundle root as the link base
    When the bundle at "" is loaded
    Then the backlinks of "/skills/run-on-bq.md" are "/computations/revenue.md"

  Scenario: Orphans without index links
    When the bundle at "" is loaded
    Then the orphans are "/tables/orders.md"

  Scenario: Index links count as backlinks
    Given index links count as backlinks
    When the bundle at "" is loaded
    Then the orphans are ""

  Scenario: Percent-encoded links resolve and keep their raw destination
    Given the file "notes/my concept.md" with the text "---\ntype: Note\n---\n"
    And the file "notes/ref.md":
      """
      ---
      type: Note
      ---
      See [My Concept](my%20concept.md).
      """
    When the bundle at "" is loaded
    Then the backlinks of "/notes/my concept.md" are "/notes/ref.md"

  Scenario: Path fields targeting concepts add directed edges to the graph
    Given the file "metrics/legacy.md":
      """
      ---
      type: Metric
      status: deprecated
      superseded_by: /metrics/revenue.md
      ---
      """
    When the bundle at "" is loaded
    Then the backlinks of "/metrics/revenue.md" are "/metrics/legacy.md, /tables/orders.md"
    And the path-field edge from "/metrics/legacy.md" for "superseded_by" targets "/metrics/revenue.md"

  Scenario: Bare path field uses v0.2 fallback only on v0.2 or unversioned bundles
    Given the file "v2/index.md" with the text "---\nokf_version: \"0.2\"\n---\n"
    And the file "v2/computations/rev.md":
      """
      ---
      type: Attested Computation
      executor:
        resource: skills/run-on-bq.md
      ---
      """
    And the file "v2/skills/run-on-bq.md" with the text "---\ntype: Playbook\n---\n"
    When the bundle at "v2" is loaded
    Then the backlinks of "/skills/run-on-bq.md" are "/computations/rev.md"

  Scenario: Bare path field does not use bundle-root fallback on v0.3 bundles
    Given the file "v3/index.md" with the text "---\nokf_version: \"0.3\"\n---\n"
    And the file "v3/computations/rev.md":
      """
      ---
      type: Attested Computation
      executor:
        resource: skills/run-on-bq.md
      ---
      """
    And the file "v3/skills/run-on-bq.md" with the text "---\ntype: Playbook\n---\n"
    When the bundle at "v3" is loaded
    Then the backlinks of "/skills/run-on-bq.md" are ""

  Scenario: Related documents in both directions at depth 1
    When the bundle at "" is loaded
    Then the documents related to "/tables/customers.md" at depth 1 in direction "both" are "/metrics/revenue.md, /tables/customers.md, /tables/orders.md"

  Scenario: Related documents that a document relies on
    When the bundle at "" is loaded
    Then the documents related to "/tables/orders.md" at depth 1 in direction "out" are "/metrics/revenue.md, /tables/customers.md, /tables/orders.md"

  Scenario: Related documents stop at the index
    When the bundle at "" is loaded
    Then the documents related to "/tables/customers.md" at depth 2 in direction "in" are "/index.md, /metrics/revenue.md, /tables/customers.md, /tables/orders.md"

  Scenario: Documents that still link to a missing file
    When the bundle at "" is loaded
    Then the documents with a broken link to "tables/returns.md" are "/tables/orders.md"
