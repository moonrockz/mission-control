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
