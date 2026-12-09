// The scenarios of the structure provider of an extension, from the
// capability `resource/structure`. A scenario has the name of its scenario in
// the specification. The feature is a MoonBit value, because a pure test has
// no file system on the wasm targets.

///|
let structure_feature : String =
  #|Feature: Structure provider of an extension
  #|
  #|  A team keeps its release notes in files with the media type
  #|  text/x-team-notes and the file extension tnote. The extension team-notes
  #|  gives the outline of such a file. The text of the example is "Fixes", a
  #|  line end, and "No crash on start.".
  #|
  #|  # Structure provider of an extension
  #|
  #|  Scenario: Outline of a release note
  #|    Given a set of extensions where "team-notes" is loaded and gives the reply of the example
  #|    And the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the provider for the outline of the text of the example 1 times
  #|    Then the provider gives this outline:
  #|      """
  #|      0 Section 1 0-24 "Fixes"
  #|      0.0 Paragraph 6-24
  #|      """
  #|
  #|  Scenario: Provider that no caller asks
  #|    Given a set of extensions where "team-notes" is loaded and gives the reply of the example
  #|    When a caller makes the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote" and asks it for no outline
  #|    Then the provider names the media type "text/x-team-notes" and the file extensions "tnote"
  #|    And the set of extensions gets 0 questions about "team-notes"
  #|
  #|  # Extension that gives no outline
  #|
  #|  Scenario: Extension without a permit
  #|    Given a set of extensions where "team-notes" is unavailable because it has no permit
  #|    And the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the provider for the outline of the text of the example 1 times
  #|    Then the provider returns the error of a provider that cannot read a text, with the media type "text/x-team-notes"
  #|    And the message of the error names "team-notes" and "the permit"
  #|    And the caller gets no outline
  #|
  #|  Scenario: Error of the guest
  #|    Given a set of extensions where the guest of "team-notes" reports the error "line 3: no heading"
  #|    And the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the provider for the outline of the text of the example 1 times
  #|    Then the provider returns the error of a provider that cannot read a text, with the media type "text/x-team-notes"
  #|    And the message of the error names "team-notes" and "line 3: no heading"
  #|    And the caller gets no outline
  #|
  #|  Scenario: Reply with a range after the end of the text
  #|    Given a set of extensions where "team-notes" is loaded and gives a reply with a paragraph of the range 0 to 500
  #|    And the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the provider for the outline of the text of the example 1 times
  #|    Then the provider returns the error of a provider that cannot read a text, with the media type "text/x-team-notes"
  #|    And the message of the error names "team-notes" and "an outline rule"
  #|    And the caller gets no outline
  #|
  #|  Scenario: Call that reaches the time limit
  #|    Given a set of extensions where the call of "team-notes" ends with the cause of the time limit
  #|    And the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the provider for the outline of the text of the example 1 times
  #|    Then the provider returns the error of a provider that cannot read a text, with the media type "text/x-team-notes"
  #|    And the message of the error names "team-notes" and "the time limit"
  #|    And the caller gets no outline
  #|
  #|  # Same text, same outline
  #|
  #|  Scenario: Two calls of an extension with one text
  #|    Given a set of extensions where "team-notes" is loaded and gives the reply of the example
  #|    And the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the provider for the outline of the text of the example 2 times
  #|    Then the guest gets 2 requests with equal bytes
  #|    And the 2 outlines are equal, with equal keys, kinds, titles and selectors
  #|
  #|  Scenario: Guest that counts its calls
  #|    Given a set of extensions where the guest of "team-notes" adds the number of its earlier calls to the title of each section
  #|    And the provider of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the provider for the outline of the text of the example 2 times
  #|    Then the guest gets 2 requests with equal bytes
  #|    And the outlines have the titles "Fixes 0" and "Fixes 1"
  #|    And the provider returns no error
  #|
  #|  # Provider registry with extensions
  #|
  #|  Scenario: Markdown and one extension
  #|    Given the structure declaration of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller makes the registry from the default Markdown registry and the declarations
  #|    Then the registry gives the provider "markdown" for "docs/guide.md"
  #|    And the registry gives the provider "team-notes" for "releases/1.4.TNOTE"
  #|    And the caller gets no problem
  #|
  #|  Scenario: Extension that names the extension of Markdown
  #|    Given the structure declaration of "team-notes" for the media type "text/x-team-notes" and the file extensions "md"
  #|    When a caller makes the registry from the default Markdown registry and the declarations
  #|    Then the registry gives the provider "markdown" for "docs/guide.md"
  #|    And the registry has no provider for the media type "text/x-team-notes"
  #|    And the caller gets one problem, which names "team-notes" and the file extension "md"
  #|
  #|  Scenario: Two extensions for one media type
  #|    Given the structure declaration of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    And the structure declaration of "alpha-notes" for the media type "text/x-team-notes" and the file extensions "anote"
  #|    When a caller makes the registry from the default Markdown registry and the declarations
  #|    Then the registry gives the provider "alpha-notes" for "notes/a.anote"
  #|    And the registry gives the provider "none" for "releases/1.4.tnote"
  #|    And the caller gets one problem, which names "team-notes" and the media type "text/x-team-notes"
  #|
  #|  # Structure declaration of a path
  #|
  #|  Scenario: Path of a registered declaration
  #|    Given the structure declaration of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the plan for the path "releases/1.4.TNOTE"
  #|    Then the plan gives the extension "team-notes" and no problem
  #|    And the set of extensions gets 0 questions about "team-notes"
  #|
  #|  Scenario: Markdown path and a declaration that names the extension of Markdown
  #|    Given the structure declaration of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote, md"
  #|    When a caller asks the plan for the path "docs/guide.md"
  #|    Then the plan gives no extension and no problem
  #|
  #|  Scenario: Path of a refused declaration
  #|    Given the structure declaration of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote, md"
  #|    When a caller asks the plan for the path "releases/1.4.tnote"
  #|    Then the plan gives no extension, and the problem that names "team-notes" and the file extension "md"
  #|    And the set of extensions gets 0 questions about "team-notes"
  #|
  #|  Scenario: Path that no declaration names
  #|    Given the structure declaration of "team-notes" for the media type "text/x-team-notes" and the file extensions "tnote"
  #|    When a caller asks the plan for the path "data/table.csv"
  #|    Then the plan gives no extension and no problem
  #|

///|
test "acceptance: structure provider of an extension" {
  let options = @moonspec.RunOptions([
    @moonspec.FeatureSource::Text(
      "features/extension_structure.feature", structure_feature,
    ),
  ])
  // The count shows that the runner read each scenario of the feature.
  let ran : Array[String] = []
  @moonspec.run_or_fail_sync(() => StructureWorld(ran), options)
  @expect.expect(ran).to_equal([
    "Outline of a release note", "Provider that no caller asks", "Extension without a permit",
    "Error of the guest", "Reply with a range after the end of the text", "Call that reaches the time limit",
    "Two calls of an extension with one text", "Guest that counts its calls", "Markdown and one extension",
    "Extension that names the extension of Markdown", "Two extensions for one media type",
    "Path of a registered declaration", "Markdown path and a declaration that names the extension of Markdown",
    "Path of a refused declaration", "Path that no declaration names",
  ])
}
