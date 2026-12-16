Feature: Product list command
  Users, scripts, and agents list the declared products, product suites, and
  standalone components of a project from the command line, using the same
  server list_products operation as the web UI, in text or JSONL format.

  Scenario: Products of the current project
    Given the file "kb/billing/index.md":
      """
      ---
      okf_version: "0.3"
      title: Billing Bundle
      ---
      """
    And the file "kb/billing/product.md":
      """
      ---
      type: Product
      title: Billing
      version: "2.1.0"
      versioning_strategy: semver
      lifecycle: active
      owner: finance-team
      ---
      ## Charter
      Billing manages customer invoicing and payment collection.
      """
    And the file "kb/billing/ledger/component.md":
      """
      ---
      type: Component
      title: Ledger Service
      lifecycle: active
      owner: finance-team
      ---
      ## Charter
      Stores double-entry financial records.
      """
    And the file "kb/billing/invoicing/component.md":
      """
      ---
      type: Component
      title: Invoicing Engine
      lifecycle: active
      owner: finance-team
      ---
      ## Charter
      Generates monthly PDF invoices.
      """
    And the file "kb/billing/req-1.md":
      """
      ---
      type: Requirements
      title: Billing Spec v2
      version: "2.1.0"
      ---
      Must reconcile daily.
      """
    And the file "kb/billing/req-2.md":
      """
      ---
      type: Requirements
      title: Tax Spec
      version: "2.0.0"
      ---
      Must compute VAT.
      """
    And the file "kb/billing/req-3.md":
      """
      ---
      type: Requirements
      title: Audit Trail
      date: "2026-06-01"
      ---
      Must log every write.
      """
    When I run "mission-control product list"
    Then the exit code is 0
    And line 1 of standard output is "NAME     KIND     VERSION  LIFECYCLE  OWNER         COMPONENTS  REQS  CHARTER  PROBLEMS  BUNDLE"
    And line 2 of standard output is "Billing  product  2.1.0    active     finance-team  2           3     ok       0         kb/billing"

  Scenario: Project with only standalone components
    Given the file "kb/payments-api/index.md":
      """
      ---
      okf_version: "0.3"
      title: Payments API Bundle
      ---
      """
    And the file "kb/payments-api/component.md":
      """
      ---
      type: Component
      title: payments-api
      lifecycle: active
      owner: payments
      ---
      ## Charter
      Processes card authorizations.
      """
    And the file "kb/payments-api/req.md":
      """
      ---
      type: Requirements
      title: Payments SLA
      version: "1.0.0"
      ---
      99.99% availability.
      """
    When I run "mission-control product list"
    Then the exit code is 0
    And line 1 of standard output is "NAME          KIND       VERSION  LIFECYCLE  OWNER     COMPONENTS  REQS  CHARTER  PROBLEMS  BUNDLE"
    And line 2 of standard output is "payments-api  component  -        active     payments  0           1     ok       1         kb/payments-api"

  Scenario: Project with no declared products or components
    Given the file "kb/notes/index.md":
      """
      ---
      okf_version: "0.3"
      title: General Notes
      ---
      Nothing declared here.
      """
    When I run "mission-control product list"
    Then the exit code is 0
    And standard error mentions "No products declared"
    And standard output is empty

  Scenario: Unknown project
    When I run "mission-control product list nope"
    Then the exit code is 1
    And standard error mentions "no project matches 'nope'"
    And standard output is empty

  Scenario: JSONL output for a declared product
    Given the file "kb/billing/index.md":
      """
      ---
      okf_version: "0.3"
      title: Billing Bundle
      ---
      """
    And the file "kb/billing/product.md":
      """
      ---
      type: Product
      title: Billing
      version: "2.1.0"
      versioning_strategy: semver
      lifecycle: active
      owner: finance-team
      x-tier: enterprise
      ---
      ## Charter
      Billing manages customer invoicing.
      """
    And the file "kb/billing/ledger/component.md":
      """
      ---
      type: Component
      title: Ledger Service
      lifecycle: active
      owner: finance-team
      ---
      ## Charter
      Stores double-entry financial records.
      """
    And the file "kb/billing/req.md":
      """
      ---
      type: Requirements
      title: Billing Spec
      version: "2.1.0"
      ---
      Must reconcile daily.
      """
    When I run "mission-control product list --format jsonl"
    Then the exit code is 0
    And standard output has 1 "product" records
    And each line has the key v and one record key
    And the "product" records have the version "0.2.0"
    And standard output mentions "\"project\":\"urn:mc:proj:"
    And standard output mentions "\"workspace\":\"urn:mc:ws:"
    And standard output mentions "\"kind\":\"Product\""
    And standard output mentions "\"title\":\"Billing\""
    And standard output mentions "\"version\":\"2.1.0\""
    And standard output mentions "\"versioning_strategy\":\"SemVer\""
    And standard output mentions "\"lifecycle\":\"Active\""
    And standard output mentions "\"owner\":\"finance-team\""
    And standard output mentions "\"bundle_label\":\"kb/billing\""
    And standard output mentions "\"charter\":{\"Present\":{\"source\":\"InlineSection\""
    And standard output does not mention "\"status\":\"present\""
    And standard output mentions "\"requirements\":[{\"title\":\"Billing Spec\""
    And standard output mentions "\"connections\":[]"
    And standard output mentions "\"components\":[{\"title\":\"Ledger Service\""
    And standard output mentions "\"problem_count\":0"

  Scenario: JSONL output for a standalone component bundle
    Given the file "kb/payments-api/index.md":
      """
      ---
      okf_version: "0.3"
      title: Payments API Bundle
      ---
      """
    And the file "kb/payments-api/component.md":
      """
      ---
      type: Component
      title: payments-api
      lifecycle: active
      owner: payments
      ---
      ## Charter
      Processes card authorizations.
      """
    When I run "mission-control product list --format jsonl"
    Then the exit code is 0
    And standard output has 1 "product" records
    And each line has the key v and one record key
    And the "product" records have the version "0.2.0"
    And standard output mentions "\"kind\":\"Component\""
    And standard output mentions "\"lifecycle\":\"Active\""
    And standard output mentions "\"member_products\":[]"
    And standard output does not mention "\"suite\""
    And standard output mentions "\"title\":\"payments-api\""
    And standard output mentions "\"bundle_label\":\"kb/payments-api\""
    And standard output mentions "\"charter\":{\"Present\":{\"source\":\"InlineSection\""
    And standard output does not mention "\"status\":\"present\""
    And standard output mentions "\"requirements\":[]"
    And standard output mentions "\"connections\":[]"
    And standard output mentions "\"problem_count\":1"

  Scenario: Empty JSONL list
    Given the file "kb/notes/index.md":
      """
      ---
      okf_version: "0.3"
      title: General Notes
      ---
      Nothing declared here.
      """
    When I run "mission-control product list --format jsonl"
    Then the exit code is 0
    And standard output is empty

  Scenario: Unavailable workspace
    Given the server gives the products:
      """
      {"Unavailable":"workspace folder /w is unavailable"}
      """
    When I run "mission-control product list"
    Then the exit code is 1
    And standard error mentions "workspace folder /w is unavailable"
    And standard output is empty

  Scenario: JSONL output includes capabilities, archived capabilities, and baseline policy on demand
    Given the file "mission-control.toml":
      """
      [policy.baseline]
      scheme = "demo-v1"
      minimum_assurance = "independent-review"
      """
    And the file "kb/demo/index.md":
      """
      ---
      okf_version: "0.3"
      title: Demo Suite
      ---
      """
    And the file "kb/demo/product.md":
      """
      ---
      type: Product
      title: Billing
      lifecycle: active
      owner: finance
      ---
      ## Charter
      Handles invoices.
      """
    And the file "kb/demo/api.md":
      """
      ---
      type: Component
      title: Billing API
      product: /product.md
      source_paths: [pkgs/billing]
      ---
      """
    And the file "kb/demo/cap-active.md":
      """
      ---
      type: Capability
      title: Approve invoices
      description: Approve customer invoices safely.
      availability: available
      components: [/api.md]
      ---
      """
    And the file "kb/demo/cap-archived.md":
      """
      ---
      type: Capability
      title: Legacy export
      archived: true
      archived_at: "2026-01-01"
      components: [/api.md]
      ---
      """
    When I run "mission-control product list --format jsonl"
    Then the exit code is 0
    And standard output has 1 "product" records
    And standard output has 1 "product.capability" records
    And standard output has 0 "product.policy_baseline" records
    And each line has the key v and one record key
    And the "product" records have the version "0.2.0"
    And the "product.capability" records have the version "0.2.0"
    And standard output mentions "\"title\":\"Approve invoices\""
    And standard output mentions "\"policy_summary\":{"
    And standard output does not mention "Legacy export"

  Scenario: JSONL output with --include-archived and --include-baseline emits archived capabilities and baseline summary
    Given the file "mission-control.toml":
      """
      [policy.baseline]
      scheme = "demo-v1"
      minimum_assurance = "independent-review"
      """
    And the file "kb/demo/index.md":
      """
      ---
      okf_version: "0.3"
      title: Demo Suite
      ---
      """
    And the file "kb/demo/cap-archived.md":
      """
      ---
      type: Capability
      title: Legacy export
      archived: true
      archived_at: "2026-01-01"
      ---
      """
    When I run "mission-control product list --format jsonl --include-archived --include-baseline"
    Then the exit code is 0
    And standard output has 1 "product.capability" records
    And standard output has 1 "product.policy_baseline" records
    And each line has the key v and one record key
    And the "product.capability" records have the version "0.2.0"
    And the "product.policy_baseline" records have the version "0.2.0"
    And standard output mentions "\"title\":\"Legacy export\""
    And standard output mentions "\"archived\":true"
    And standard output mentions "\"effective_minimum\":\"IndependentReview\""

  Scenario: Catalog-free JSONL output with --include-baseline emits only the workspace baseline
    Given the file "mission-control.toml":
      """
      [policy.baseline]
      scheme = "solo-v1"
      minimum_assurance = "independent-review"
      """
    When I run "mission-control product list --format jsonl --include-baseline"
    Then the exit code is 0
    And standard output has 0 "product" records
    And standard output has 0 "product.capability" records
    And standard output has 1 "product.policy_baseline" records
    And each line has the key v and one record key
    And standard output mentions "\"effective_minimum\":\"IndependentReview\""

  Scenario: Resources of declared types show their own type
    Given the file ".mission-control/dictionary/types.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .
      acme:EnterpriseSuite rdfs:label "Enterprise Suite" ; rdfs:subClassOf mc:ProductSuite .
      acme:RegulatedCapability rdfs:label "Regulated Capability" ; rdfs:subClassOf mc:Capability .
      """
    And the file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      title: Catalog
      ---
      """
    And the file "kb/suite.md":
      """
      ---
      type: Enterprise Suite
      title: Office
      description: Documents and mail.
      ---
      ## Charter
      Office work.
      """
    And the file "kb/approve.md":
      """
      ---
      type: Regulated Capability
      title: Approve invoices
      description: Approve customer invoices safely.
      availability: available
      ---
      """
    When I run "mission-control product list"
    Then the exit code is 0
    And line 2 of standard output is "Office            Enterprise Suite      -        -          -      0           0     ok       0         kb"
    And line 3 of standard output is "Approve invoices  Regulated Capability  -        available  -      0           0     -        0         kb"
    When I run "mission-control product list --format jsonl"
    Then the exit code is 0
    And standard output mentions "\"kind\":\"Suite\",\"title\":\"Office\""
    And standard output mentions "\"declared_type\":{\"iri\":\"https://acme.example/terms#EnterpriseSuite\",\"label\":\"Enterprise Suite\"}"
    And the "product.capability" records have the version "0.2.0"
    And standard output mentions "\"declared_type\":{\"iri\":\"https://acme.example/terms#RegulatedCapability\",\"label\":\"Regulated Capability\"}"
