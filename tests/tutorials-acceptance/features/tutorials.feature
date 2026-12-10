Feature: Tutorials of the docs site
  Each chain of tutorials of `docs/tutorials/` runs with the real command, on Linux, macOS
  and Windows. A tutorial chain is one tutorial, or tutorials that continue each other.

  Scenario: Each chain of the tutorials has a scenario
    Then each chain of the tutorials has a scenario in the feature "tutorials.feature"

  Scenario: Validate your first knowledge bundle
    When the suite runs the chain of "validate-your-first-bundle.md"
    Then the chain "validate-your-first-bundle.md" passes

  # "Test a rule pack with an extension" continues the TypeScript tutorial in its folder,
  # so one chain runs both, and the TypeScript tutorial runs one time.
  Scenario: Write a classifier extension in TypeScript and test a rule pack with it
    When the suite runs the chain of "test-a-rule-pack-with-an-extension.md"
    Then the chain "test-a-rule-pack-with-an-extension.md" passes

  Scenario: Write a check extension in Scala
    When the suite runs the chain of "check-in-scala.md"
    Then the chain "check-in-scala.md" passes
