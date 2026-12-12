Feature: Workspace products and intrinsic vocabulary from real folders

  Scenario: Product suite with custom attributes, subfolder components, inline charter, requirements, and component interactions
    Given a real temporary workspace with a product suite bundle "kb/office"
    When the server inspects workspace products
    Then the reply includes suite "Microsoft Office" with version "365" and attribute "x-license-tier" = "enterprise"
    And product "Word" belongs to suite "Microsoft Office" and has component "Editor"
    And component "Editor" has an inline charter and requirement "Editor v1" version "1.0.0"
    And component "Editor" has connection to "Renderer" with relation "calls" and protocol "IPC"

  Scenario: Component-only bundle, linked charter, and mounted bundle
    Given a real temporary workspace with a standalone component bundle and a mounted product bundle
    When the server inspects workspace products
    Then standalone component "Standalone CLI" has a linked charter from "/charter.md"
    And mounted product "Auth Service" is reported under bundle "shared:auth" with read-only access

  Scenario: Intrinsic vocabulary loads in every real workspace
    Given an empty real temporary workspace
    When the server inspects workspace dictionary
    Then graph "urn:mc:dict:intrinsic" is present with origin "Intrinsic" and class "ProductSuite"

  Scenario: Zero-bundle product creation, sparse update, Git archive, and restore
    Given an empty real temporary workspace registered on a running server
    When I create product "Eventing Scala" in bundle "kb/eventing-scala" at "/product.md" with bootstrap enabled
    Then "kb/eventing-scala/index.md" and "kb/eventing-scala/product.md" exist on disk
    And active product "Eventing Scala" is reported with version "1.0.0"
    When I update product "kb/eventing-scala" "/product.md" to version "1.1.0"
    Then active product "Eventing Scala" is reported with version "1.1.0"
    When I archive product "kb/eventing-scala" "/product.md" with note "Sunset"
    Then archived product "Eventing Scala" is reported and active products count is 0
    When I restore archived product "kb/eventing-scala" "/product.md"
    Then active product "Eventing Scala" is reported with version "1.1.0"

  Scenario: Recycle bin soft-delete, byte-exact restore, and permanent purge
    Given an empty real temporary workspace registered on a running server
    When I create product "Pricing Spike" in bundle "kb/spike" at "/product.md" with bootstrap enabled
    And I move product "kb/spike" "/product.md" to the recycle bin
    Then "kb/spike/product.md" is absent from disk and recycle bin has 1 entry
    When I restore the first recycle bin entry
    Then "kb/spike/product.md" exists on disk and recycle bin has 0 entries
    When I move product "kb/spike" "/product.md" to the recycle bin
    And I permanently purge all recycle bin entries
    Then "kb/spike/product.md" is absent from disk and recycle bin has 0 entries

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
