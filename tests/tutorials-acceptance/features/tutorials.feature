Feature: Tutorials of the docs site
  Each chain of tutorials of `docs/tutorials/` runs with the real command, on Linux, macOS
  and Windows. A tutorial chain is one tutorial, or tutorials that continue each other.

  Scenario: Each chain of the tutorials has a scenario
    Then each chain of the tutorials has a scenario in the feature "tutorials.feature"

  Scenario: Validate your first knowledge bundle
    When the suite runs the chain of "validate-your-first-bundle.md"
    Then the chain "validate-your-first-bundle.md" passes

  Scenario: Write a classifier extension in TypeScript
    When the suite runs the chain of "classifier-in-typescript.md"
    Then the chain "classifier-in-typescript.md" passes

  Scenario: Write a check extension in Scala
    When the suite runs the chain of "check-in-scala.md"
    Then the chain "check-in-scala.md" passes
