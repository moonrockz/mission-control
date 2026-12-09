// The scenarios of the capability `resource/extensions`. A scenario has the
// name of its scenario in the specification. The feature is a MoonBit value,
// because a pure test has no file system on the wasm targets.

///|
let contract_feature : String =
  #|Feature: Contract of an extension call
  #|
  #|  A team keeps its release notes in files with the media type
  #|  text/x-team-notes. The extension team-notes gives the outline of such a
  #|  file. The text of the example is "Fixes", a line end, and
  #|  "No crash on start.".
  #|
  #|  # Extension names
  #|
  #|  Scenario: Valid name
  #|    When a caller makes an extension name from the text "team-notes"
  #|    Then the library accepts the text and writes the name as "team-notes"
  #|
  #|  Scenario Outline: Refused texts
  #|    When a caller makes an extension name from the text "<text>"
  #|    Then the library raises a typed error with the rule "<rule>" that names the text
  #|
  #|    Examples:
  #|      | text        | rule             |
  #|      | Team        | InvalidCharacter |
  #|      | -notes      | FirstNotLetter   |
  #|      | notes-      | LastIsHyphen     |
  #|      | team--notes | AdjacentHyphens  |
  #|      | 9notes      | FirstNotLetter   |
  #|      | team_notes  | InvalidCharacter |
  #|      |             | Empty            |
  #|
  #|  Scenario: Refused texts, a text of 65 letters
  #|    When a caller makes an extension name from a text of 65 letters
  #|    Then the library raises a typed error with the rule "TooLong" that names the text
  #|
  #|  # Call port
  #|
  #|  Scenario: Port in a different module
  #|    Given a call port in the test module that gives the reply of the example for each request
  #|    When a caller asks the port for the outline of the text of the example
  #|    Then the caller gets this outline:
  #|      """
  #|      0 Section 1 0-24 "Fixes"
  #|      0.0 Paragraph 6-24
  #|      """
  #|
  #|  # Call errors
  #|
  #|  Scenario: Error of the guest
  #|    Given a call port whose guest reports the error "line 3: no heading"
  #|    When a caller calls each port
  #|    Then the call error has the cause "guest error" and the message "line 3: no heading"
  #|
  #|  Scenario: Capability that the host does not give
  #|    Given a call port whose guest asks for "a network request to example.org", and the host does not give it
  #|    When a caller calls each port
  #|    Then the call error has the cause "refused capability" and the message "a network request to example.org"
  #|
  #|  Scenario: Two limits
  #|    Given a call port that reaches the limit of "instructions"
  #|    And a call port that reaches the limit of "the memory of the guest"
  #|    When a caller calls each port
  #|    Then the two call errors have the causes "limit of instructions" and "limit of the memory of the guest", and the causes are different
  #|
  #|  Scenario: Request that is too large for the transfer
  #|    Given a call port that reaches the limit of "the memory of the transfer"
  #|    And a call port that reaches the limit of "the memory of the guest"
  #|    When a caller calls each port
  #|    Then the two call errors have the causes "limit of the memory of the transfer" and "limit of the memory of the guest", and the causes are different
  #|
  #|  # Message of a call error
  #|
  #|  Scenario: Long message
  #|    Given a call port whose guest reports an error with a message of 5000 letters
  #|    When a caller calls each port
  #|    Then the message of the call error is the first 1024 letters of that message
  #|
  #|  Scenario: Character outside the Basic Multilingual Plane at the cut
  #|    Given a call port whose guest reports an error with 1023 times the letter "a", then "😀b"
  #|    When a caller calls each port
  #|    Then the message of the call error is 1023 times the letter "a", then "😀"
  #|    And a program writes the message as UTF-8 in 1027 bytes
  #|
  #|  Scenario: Line end and escape character in a message
  #|    Given a call port whose guest reports an error with "no heading", a line end, "docs/a.md: error forged", the character U+001B and "[2J"
  #|    When a caller calls each port
  #|    Then the message of the call error is "no heading", the character U+FFFD, "docs/a.md: error forged", the character U+FFFD and "[2J"
  #|    And the message of the call error has no control character
  #|
  #|  # Stop of a call port
  #|
  #|  Scenario: Port that the host stopped
  #|    Given a call port that its host stopped for the failed calls
  #|    When a caller calls each port
  #|    Then the call error has the cause "stop for the failed calls"
  #|    And the port answers that it is stopped for the failed calls
  #|
  #|  Scenario: Port after one failed call
  #|    Given a call port whose guest reports the error "line 3: no heading"
  #|    When a caller calls each port
  #|    Then the call error has the cause "guest error"
  #|    And the port answers that it is not stopped
  #|
  #|  # Export names
  #|
  #|  Scenario: Extension of a later version only
  #|    Given a call port of an extension that has only the export "outline_v2"
  #|    When a caller asks the port for the outline of the text of the example
  #|    Then the caller gets the call error that names the export "outline_v1"
  #|    And the port got a call only for the export "outline_v1"
  #|
  #|  Scenario: Function name that is not valid
  #|    When a caller makes the export name of the function "Outline" and the version 1
  #|    And a caller makes the export name of the function "outline" and the version 0
  #|    And a caller makes the export name of the function "outline" and the version 1
  #|    Then the results for the export names are "refused InvalidCharacter", "refused VersionBelowOne" and "outline_v1"
  #|
  #|  # Encoding of a request and a reply
  #|
  #|  Scenario: Unknown key
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "origin": "guest", "selector": {"TextSpan": {"start": 0, "end": 5}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "UnknownKey $.parts[0] origin"
  #|
  #|  Scenario: Null title
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "title": null, "selector": {"TextSpan": {"start": 0, "end": 5}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "NullValue $.parts[0].title"
  #|
  #|  Scenario: Bytes that are not UTF-8
  #|    Given the text of the example
  #|    When the library reads a reply with the bytes 0xFF 0xFE
  #|    Then the library gives no outline and refuses the reply with the error "NotUtf8"
  #|
  #|  Scenario: Byte order mark
  #|    Given the text of the example
  #|    When the library reads a reply with the bytes 0xEF 0xBB 0xBF and then this JSON document:
  #|      """
  #|      {"parts":[]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "NotJson"
  #|
  #|  Scenario: Part without a selector
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph"}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "MissingKey $.parts[0] selector"
  #|
  #|  Scenario: Title that is a number
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": {"Section": {"level": 1}}, "title": 7, "selector": {"TextSpan": {"start": 0, "end": 24}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "WrongValue $.parts[0].title Text"
  #|
  #|  # Key that an object has two times
  #|
  #|  Scenario: Two kinds in one part
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "List", "kind": "Paragraph", "selector": {"TextSpan": {"start": 0, "end": 5}}}]}
  #|      """
  #|    Then the outline is:
  #|      """
  #|      0 Paragraph 0-5
  #|      """
  #|
  #|  # Nesting of a reply
  #|
  #|  Scenario: Two million nested arrays
  #|    Given the text of the example
  #|    When the library reads a reply of 2000000 arrays, each inside the one before it
  #|    Then the reply has 4000000 bytes
  #|    And the library gives no outline and refuses the reply with the error "NestedTooDeep 128"
  #|
  #|  Scenario: Outline at the limit of its depth
  #|    Given the text of the example
  #|    When the library reads a reply with sections that are nested 32 deep
  #|    Then the outline has 32 parts
  #|
  #|  # Cases in a request and a reply
  #|
  #|  Scenario: The two forms
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [
  #|        {"kind": "Paragraph", "selector": {"TextSpan": {"start": 0, "end": 5}}},
  #|        {"kind": {"Section": {"level": 2}}, "title": "No crash", "selector": {"TextSpan": {"start": 6, "end": 24}}}
  #|      ]}
  #|      """
  #|    Then the outline is:
  #|      """
  #|      0 Paragraph 0-5
  #|      1 Section 2 6-24 "No crash"
  #|      """
  #|
  #|  Scenario: Tag field
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": {"kind": "section", "level": 2}, "title": "Fixes", "selector": {"TextSpan": {"start": 0, "end": 24}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "WrongCaseForm $.parts[0].kind"
  #|
  #|  # Same request, same bytes
  #|
  #|  Scenario: Two requests for one text
  #|    Given the text of the example
  #|    When a caller writes the request for the outline of the text 2 times
  #|    Then the requests have equal bytes
  #|
  #|  # Outline request
  #|
  #|  Scenario: Request of the example
  #|    Given the text of the example
  #|    When a caller writes the request for the outline of the text
  #|    Then the request is this JSON document:
  #|      """
  #|      {"media_type":"text/x-team-notes","text":"Fixes\nNo crash on start."}
  #|      """
  #|
  #|  # Surrogate that is not in a pair
  #|
  #|  Scenario: Lone surrogate before a word
  #|    Given a text of a high surrogate with no low surrogate, then " ok"
  #|    When a caller writes the request for the outline of the text
  #|    Then the request is this JSON document:
  #|      """
  #|      {"media_type":"text/x-team-notes","text":"� ok"}
  #|      """
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"TextSpan": {"start": 2, "end": 4}}}]}
  #|      """
  #|    Then the part "0" has the text "ok"
  #|
  #|  Scenario: Lone surrogate on each target
  #|    Given a text of a low surrogate with no high surrogate before it, then "x"
  #|    When a caller writes the request for the outline of the text
  #|    Then the request is this JSON document:
  #|      """
  #|      {"media_type":"text/x-team-notes","text":"�x"}
  #|      """
  #|
  #|  # Outline reply
  #|
  #|  Scenario: Reply of the example
  #|    Given the text of the example
  #|    When the library reads the reply of the example
  #|    Then the outline is:
  #|      """
  #|      0 Section 1 0-24 "Fixes"
  #|      0.0 Paragraph 6-24
  #|      """
  #|
  #|  Scenario: Custom kind
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": {"Custom": {"name": "slide"}}, "selector": {"TextSpan": {"start": 0, "end": 5}}}]}
  #|      """
  #|    Then the outline is:
  #|      """
  #|      0 Custom slide 0-5
  #|      """
  #|
  #|  Scenario: Selector in a named scheme
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"Scheme": {"scheme": "office.selector/1", "value": "slide[2]"}}}]}
  #|      """
  #|    Then the outline is:
  #|      """
  #|      0 Paragraph office.selector/1:slide[2]
  #|      """
  #|
  #|  Scenario: Character outside the Basic Multilingual Plane
  #|    Given the text "😀 ok"
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"TextSpan": {"start": 2, "end": 4}}}]}
  #|      """
  #|    Then the part "0" has the text "ok"
  #|
  #|  Scenario: Number with a fraction
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"TextSpan": {"start": 1.5, "end": 5}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "WrongValue $.parts[0].selector.TextSpan.start Integer"
  #|
  #|  Scenario: Integer in a different form
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"TextSpan": {"start": 0.0, "end": 1e1}}}]}
  #|      """
  #|    Then the outline is:
  #|      """
  #|      0 Paragraph 0-10
  #|      """
  #|
  #|  # Outline rules of a reply
  #|
  #|  Scenario: Two sections in their order
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [
  #|        {"kind": {"Section": {"level": 1}}, "title": "Fixes", "selector": {"TextSpan": {"start": 0, "end": 10}}},
  #|        {"kind": {"Section": {"level": 1}}, "title": "Start", "selector": {"TextSpan": {"start": 10, "end": 24}}}
  #|      ]}
  #|      """
  #|    Then the outline is:
  #|      """
  #|      0 Section 1 0-10 "Fixes"
  #|      1 Section 1 10-24 "Start"
  #|      """
  #|
  #|  # Reply that breaks an outline rule
  #|
  #|  Scenario: Negative start
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"TextSpan": {"start": -1, "end": 4}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidRange $.parts[0].selector.TextSpan -1 4 NegativeStart"
  #|
  #|  Scenario: End before the start
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"TextSpan": {"start": 9, "end": 4}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidRange $.parts[0].selector.TextSpan 9 4 EndBeforeStart"
  #|
  #|  Scenario: Scheme name that is not valid
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"Scheme": {"scheme": "a b", "value": "x"}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidSchemeName $.parts[0].selector.Scheme.scheme a b InvalidCharacter"
  #|
  #|  Scenario: Title on a paragraph
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "title": "Intro", "selector": {"TextSpan": {"start": 0, "end": 5}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidOutline UnexpectedTitle 0"
  #|
  #|  Scenario: Custom kind without a name
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": {"Custom": {"name": ""}}, "selector": {"TextSpan": {"start": 0, "end": 5}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidOutline EmptyCustomKind 0"
  #|
  #|  Scenario: Range after the end of the text
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": "Paragraph", "selector": {"TextSpan": {"start": 6, "end": 30}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidOutline RangePastTextEnd 0"
  #|
  #|  Scenario: Part outside its parent
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": {"Section": {"level": 1}}, "title": "Fixes", "selector": {"TextSpan": {"start": 0, "end": 10}}, "parts": [
  #|        {"kind": "Paragraph", "selector": {"TextSpan": {"start": 8, "end": 14}}}
  #|      ]}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidOutline RangeOutsideParent 0.0"
  #|
  #|  Scenario: Section without a title
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [{"kind": {"Section": {"level": 1}}, "selector": {"TextSpan": {"start": 0, "end": 24}}}]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidOutline MissingSectionTitle 0"
  #|
  #|  Scenario: One part that is not valid
  #|    Given the text of the example
  #|    When the library reads this reply:
  #|      """
  #|      {"parts": [
  #|        {"kind": "Paragraph", "selector": {"TextSpan": {"start": 0, "end": 5}}},
  #|        {"kind": "Paragraph", "title": "Intro", "selector": {"TextSpan": {"start": 6, "end": 24}}}
  #|      ]}
  #|      """
  #|    Then the library gives no outline and refuses the reply with the error "InvalidOutline UnexpectedTitle 1"
  #|
  #|  # Limits of a reply
  #|
  #|  Scenario: Too many parts
  #|    Given a text of 50001 letters
  #|    When the library reads a reply of 50001 paragraphs
  #|    Then the library gives no outline and refuses the reply with the error "TooManyParts 50000"
  #|
  #|  Scenario: Parts that are too deep
  #|    Given the text of the example
  #|    When the library reads a reply with sections that are nested 33 deep
  #|    Then the library gives no outline and refuses the reply with the error "PartsTooDeep" for the limit 32
  #|
  #|  Scenario: Reply that is too large
  #|    Given the text of the example
  #|    And the limit of 1000 bytes for a reply
  #|    When the library reads a reply of 1001 bytes that is not a JSON document
  #|    Then the library gives no outline and refuses the reply with the error "TooManyBytes 1001 1000"
  #|
  #|  # Values of the reply limits
  #|
  #|  Scenario: Limit of zero parts
  #|    When a caller makes the limits of a reply with 0 parts
  #|    Then the library raises a typed error that names the limit "Parts" and the value 0
  #|
  #|  # Set of extensions
  #|
  #|  Scenario: Three names
  #|    Given a set with "team-notes" as loaded and "team-score" as unavailable because the program has no host
  #|    When a caller asks the set for "team-notes", "team-score" and "team-links"
  #|    Then the answers are "loaded", "unavailable: no host" and "no extension"
  #|    And the caller gets the outline of the example through the call port of "team-notes"
  #|
  #|  Scenario: Empty set
  #|    Given a set without extensions
  #|    When a caller asks the set for "team-notes"
  #|    Then the answer is "no extension"
  #|
  #|  Scenario: Long message of a failed load
  #|    Given a set with "team-notes" as unavailable because its load failed with a message of 5000 letters
  #|    When a caller asks the set for "team-notes"
  #|    Then the answer is a failed load with the first 1024 letters of that message
  #|
  #|  # One answer for a name
  #|
  #|  Scenario: Three questions about one name
  #|    Given a set with a source that counts its questions and has "team-notes" and "team-score"
  #|    When a caller asks the set for "team-notes" 3 times
  #|    Then the source counts 1 questions about "team-notes"
  #|    And the caller gets the answer "unavailable: load failed: no memory" 3 times
  #|
  #|  Scenario: Name that no caller asks for
  #|    Given a set with a source that counts its questions and has "team-notes" and "team-score"
  #|    When a caller asks the set for "team-notes" 1 times
  #|    Then the source counts 0 questions about "team-score"
  #|

///|
test "acceptance: contract of an extension call" {
  let options = @moonspec.RunOptions([
    @moonspec.FeatureSource::Text(
      "features/extension_contract.feature", contract_feature,
    ),
  ])
  // The count shows that the runner read each scenario of the feature: 54
  // scenarios, and 7 from the examples of `Refused texts`.
  let ran : Array[String] = []
  @moonspec.run_or_fail_sync(() => ContractWorld(ran), options)
  @expect.expect(ran.length()).to_equal(61)
}
