Feature: Extension classifiers of a rule pack
  A classifier rule of a rule pack can ask an extension for its facts. Each scenario has the
  name of its scenario in the capability okf/extension-classifiers. A test double is the call
  port of the extension team-facts. Its guest is the guest of the example when a scenario
  names no other guest: it gives each paragraph that starts with a ticket the fact type: Fix,
  and the range of the ticket the fact ticket.

  The rule pack of the example is rules/notes.yaml of the policy root, with the classifier
  rule release-note-fixes, the selector in: { type: Release Note } and the key
  extension: team-facts. A release note has the type Release Note, the section Fixes and one
  paragraph that starts with its ticket. The short note has no frontmatter, the section Ab and
  the paragraph "PAY-1042 No crash on start of app.", which has the range 6 to 40.

  Scenario: Rule with a document selector
    Given the rule pack of the example
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    And the document "guide.md" of the bundle "notes":
      """
      ---
      type: Guide
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    And the view of "guide.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has the fact "0.0 type=Fix"
    And the view of "guide.md" in the bundle "notes" does not have the fact "0.0 type=Fix"
    And the extension got 1 requests

  Scenario: Extension together with a pattern
    When the rule pack "rules/notes.yaml" is parsed:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          extension: team-facts
          match: { kind: paragraph }
      """
    Then the parse raises an error at line 4 that names "release-note-fixes" and "`match`"

  Scenario: Value that is not an extension name
    When the rule pack "rules/notes.yaml" is parsed:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          extension: Team Facts
      """
    Then the parse raises an error at line 4 that names "release-note-fixes" and "`extension`"

  Scenario: Program without a host
    Given the extension "team-facts" is unavailable because the program has no host
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
        - name: section-topic
          match: { kind: section, title: "{topic}" }
          assert: { topic: "{topic}" }
      """
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the knowledge is validated
    Then the report has 1 findings of the rule "extension-unavailable"
    And each finding of the rule "extension-unavailable" names "team-facts"
    And the view of "releases/1.4.md" in the bundle "notes" has only the facts "0 topic=Fixes, whole type=Release Note"
    And the report has 0 findings of the rule "rego-classifier-failed"
    And the extension got 0 requests

  Scenario: Pack of a bundle that names an extension of the configuration
    Given the rule pack "design/rules/notes.yaml" of the bundle "design":
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
      """
    And the release note "releases/1.4.md" of the bundle "design" with the ticket "PAY-1042"
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the view of "releases/1.4.md" in the bundle "design" is made
    And the view of "releases/1.4.md" in the bundle "notes" is made
    Then the rule plan uses the extension "team-facts" for the bundle layer "design"
    And the view of "releases/1.4.md" in the bundle "design" has the fact "0.0 type=Fix"
    And the view of "releases/1.4.md" in the bundle "notes" has only the facts "whole type=Release Note"
    And the extension got 1 requests

  Scenario: View that is equal to the input of a Rego classifier
    Given the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: section-topic
          match: { kind: section, title: "{topic}" }
          assert: { topic: "{topic}" }
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
      """
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got 1 requests
    And the view of the request is equal to the input of a Rego classifier in the place of the extension classifier
    # The view has a fact of the classifier before it, so the two inputs are not equal only
    # because they are empty.
    And each request has the text "topic"

  Scenario: Fact of a lower layer
    Given the rule pack of the example
    And the rule pack "ops/rules/steps.yaml" of the bundle "ops":
      """
      pack: ops-steps
      classify:
        - name: ops-step
          match: { kind: paragraph }
          assert: { type: Step }
      """
    And the release note "releases/1.4.md" of the bundle "ops" with the ticket "PAY-1042"
    # The classifiers of the policy root run before the classifiers of a bundle, so the fact
    # of `ops-step` is not in the view at the time of the request. A fact of the caller is in
    # the view before each classifier: only the trust of the rule layer keeps it out.
    And the bundle "ops" gives the part "0.0" the fact "area=Deploy" before each classifier
    When the view of "releases/1.4.md" in the bundle "ops" is made
    # The bundle gave the facts, so the scenario does not pass without them.
    Then the view of "releases/1.4.md" in the bundle "ops" has the fact "0.0 type=Step"
    And the view of "releases/1.4.md" in the bundle "ops" has the fact "0.0 area=Deploy"
    And the extension got 1 requests
    And no request has the text "Step"
    And no request has the text "Deploy"

  Scenario: Request without a path
    Given the rule pack of the example
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    And the document "releases/1.3.md" of the bundle "notes":
      """
      ---
      type: Release Note
      ---
      ## Fixes

      OTHER-DOCUMENT text.
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got 1 requests
    And each request has only the keys "classifier, view"
    And the view of each request has only the keys "lines, parts, ranges, resource"
    And no request has the text "1.4"
    And no request has the text "releases"
    And no request has the text "OTHER-DOCUMENT"
    And no request has the text "origin"
    And no request has the text "notes/"

  Scenario: Two rules for one extension
    Given the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          extension: team-facts
        - name: release-note-owners
          extension: team-facts
      """
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got the requests of the classifiers "release-note-fixes, release-note-owners"
    # The two rules are in one rule layer, so they call through one port.
    And the rule plan made 1 call ports

  # The program gives the fact `member-of` to a document of a live OpenSpec change. Its value
  # is an identifier, and the request has it as the input of a Rego classifier has it.
  Scenario: Containment fact of the caller
    Given the rule pack of the example
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    And the program gives each document the containment fact of "urn:mc:intent:add-status-5f0c9a1b"
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got 1 requests
    And each request has the text "member-of"
    And each request has the text "urn:mc:intent:add-status-5f0c9a1b"
    And the view of the request is equal to the input of a Rego classifier in the place of the extension classifier

  # The unit tests of the library run this scenario on the four targets. This suite runs on
  # the native and the JavaScript targets.
  Scenario: Line with a surrogate that is not in a pair
    Given the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: section-topic
          match: { kind: section, title: "{topic}" }
          assert: { topic: "{topic}" }
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
      """
    And the release note "releases/1.4.md" of the bundle "notes" has a surrogate that is not in a pair in its title and in a line
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got 1 requests
    And each request is valid UTF-8
    # The line of the title, the title of the part, the value of the fact of the classifier
    # before it, and the line of the paragraph.
    And each request has the character U+FFFD 4 times
    And the view of the request is equal to the input of a Rego classifier in the place of the extension classifier

  Scenario: Guest that keeps the facts of a bundle
    Given the guest counts its requests
    And the rule pack of the example
    And the rule pack "ops/rules/notes.yaml" of the bundle "ops":
      """
      pack: ops-notes
      classify:
        - name: ops-note-count
          extension: team-facts
      """
    And the document "guide.md" of the bundle "ops":
      """
      ---
      type: Guide
      ---
      ## Steps

      Do it.
      """
    And the release note "releases/1.4.md" of the bundle "ops" with the ticket "PAY-1042"
    # The guide is not a release note: only the classifier of the bundle calls for it.
    When the view of "guide.md" in the bundle "ops" is made
    And the view of "releases/1.4.md" in the bundle "ops" is made
    Then the extension got the requests of the classifiers "ops-note-count, release-note-fixes, ops-note-count"
    And the rule plan made 2 call ports
    # The port of the bundle had one call before the first call of the port of the policy root.
    And the fact "0 count=0" of "releases/1.4.md" in the bundle "ops" has the origin of the policy root
    And the fact "0 count=1" of "releases/1.4.md" in the bundle "ops" has the origin of the bundle layer "ops"

  Scenario: Plan of one bundle and a knowledge of five bundles
    Given the rule pack of the example
    And the scope of the rule plan is the bundle "ops"
    And the bundles "apps, ops, qa, web, zeta" each have a release note for each of the tickets "PAY-1003, PAY-1004"
    When the knowledge is validated
    Then the extension got the requests for the tickets "PAY-1003, PAY-1004"
    And the rule plan made 1 call ports
    And the view of "releases/PAY-1004.md" in the bundle "ops" has the fact "0.0 type=Fix"
    And the view of "releases/PAY-1004.md" in the bundle "web" has only the facts "whole type=Release Note"

  Scenario: Two rules that read one view
    Given the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
      rules:
        - name: note-needs-fix
          severity: error
          select: { type: Release Note }
          parts: { of: { type: Fix }, min: 1 }
        - name: note-needs-a-fix
          severity: error
          select: { type: Release Note }
          parts: { of: { type: Fix }, min: 1 }
      """
    And the document "releases/1.4.md" of the bundle "notes":
      """
      ---
      type: Release Note
      ---
      ## Fixes

      No ticket: no crash on start.
      """
    When the knowledge is validated
    # Each of the two rules read the view: the note has no fix.
    Then the report has 1 findings of the rule "note-needs-fix"
    And the report has 1 findings of the rule "note-needs-a-fix"
    And the extension got 1 requests

  Scenario: Reply of the example
    Given the rule pack of the example without a document selector
    And the short note "releases/1.4.md" of the bundle "notes"
    And the guest gives the reply:
      """
      {
        "facts": [
          { "part": "0.0", "key": "type", "value": "Fix" },
          { "part": "0.0", "start": 6, "end": 14, "key": "ticket", "value": "PAY-1042" }
        ]
      }
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the request has the part "0.0" from 6 to 40
    And the view of "releases/1.4.md" in the bundle "notes" has only the facts "0.0 type=Fix, 0.0[6..14] ticket=PAY-1042"
    And the view of "releases/1.4.md" in the bundle "notes" has no problem

  Scenario: Reply without a fact
    Given the rule pack of the example without a document selector
    And the short note "releases/1.4.md" of the bundle "notes"
    And the guest gives the reply:
      """
      { "facts": [] }
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got 1 requests
    And the view of "releases/1.4.md" in the bundle "notes" has no fact
    And the view of "releases/1.4.md" in the bundle "notes" has no problem

  Scenario: Part that the outline does not have
    Given the rule pack of the example without a document selector
    And the short note "releases/1.4.md" of the bundle "notes"
    And the guest gives the reply:
      """
      { "facts": [{ "part": "9", "key": "type", "value": "Fix" }] }
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has no fact
    And the view of "releases/1.4.md" in the bundle "notes" has the problem "release-note-fixes in rules/notes.yaml: extension team-facts: unknown part `9`"

  Scenario: One fact object that is not valid
    Given the rule pack of the example without a document selector
    And the short note "releases/1.4.md" of the bundle "notes"
    And the guest gives the reply:
      """
      {
        "facts": [
          { "part": "0.0", "key": "type", "value": "Fix" },
          { "part": "0.0", "start": 6, "end": 99, "key": "ticket", "value": "PAY-1042" }
        ]
      }
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has no fact
    And the view of "releases/1.4.md" in the bundle "notes" has the problem "release-note-fixes in rules/notes.yaml: extension team-facts: range 6..99 is outside part `0.0`"

  Scenario: Origin in the reply
    Given the rule pack of the example without a document selector
    And the short note "releases/1.4.md" of the bundle "notes"
    And the guest gives the reply:
      """
      { "facts": [{ "part": "0.0", "key": "type", "value": "Fix", "origin": "policy-root" }] }
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has no fact
    And the view of "releases/1.4.md" in the bundle "notes" has the problem "release-note-fixes in rules/notes.yaml: extension team-facts: unknown key `origin` in fact object"

  # The unit tests of the library run this scenario on the four targets.
  Scenario: Value that is nested too deep
    Given the rule pack of the example without a document selector
    And the short note "releases/1.4.md" of the bundle "notes"
    And the guest gives a fact whose value is a list that is nested 2000000 levels deep
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has no fact
    And the view of "releases/1.4.md" in the bundle "notes" has the problem "release-note-fixes in rules/notes.yaml: extension team-facts: the reply is nested more than 128 deep"

  Scenario: Pack of a bundle and an extension of the configuration
    Given the rule pack "rules/root.yaml" of the policy root:
      """
      pack: root-notes
      rules:
        - name: note-needs-fix
          severity: error
          select: { type: Release Note }
          parts: { of: { type: Fix }, min: 1 }
        - name: note-needs-fix-of-a-layer
          severity: error
          trust-lower-facts: true
          select: { type: Release Note }
          parts: { of: { type: Fix }, min: 1 }
      """
    And the rule pack "design/rules/notes.yaml" of the bundle "design":
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
      """
    And the release note "releases/1.4.md" of the bundle "design" with the ticket "PAY-1042"
    When the knowledge is validated
    Then the fact "0.0 type=Fix" of "releases/1.4.md" in the bundle "design" has the origin of the bundle layer "design"
    # A rule of the policy root does not count the fact of the bundle layer without the permit.
    And the report has 1 findings of the rule "note-needs-fix"
    And the report has 0 findings of the rule "note-needs-fix-of-a-layer"

  Scenario: Too many fact objects
    Given the rule pack of the example without a document selector
    And the host limit has a base of 4 fact objects
    And the guest gives 9 fact objects
    # A document of 2 lines: the limit is 4 times 2.
    And the document "releases/1.4.md" of the bundle "notes":
      """
      ## Ab
      PAY-1042 x
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has no fact
    And the view of "releases/1.4.md" in the bundle "notes" has the problem "release-note-fixes in rules/notes.yaml: extension team-facts: output has more than 8 fact objects"

  Scenario: Thirty-third extension classifier
    Given the rule pack "rules/many.yaml" of the policy root has 32 extension classifiers for release notes
    And the rule pack "ops/rules/more.yaml" of the bundle "ops":
      """
      pack: ops-more
      classify:
        - name: one-more
          extension: team-facts
      """
    And the release note "releases/1.4.md" of the bundle "ops" with the ticket "PAY-1042"
    When the knowledge is validated
    Then the report has 1 findings of the rule "rule-pack-invalid"
    And each finding of the rule "rule-pack-invalid" names "ops/rules/more.yaml"
    And each finding of the rule "rule-pack-invalid" names "exceeds the limit of 32 extension classifiers"
    # The 32 classifiers of the policy root ran for the one release note.
    And the extension got 32 requests
    And no request has the text "one-more"

  Scenario: Instruction limit
    Given each call of the guest reaches the instruction limit
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
        - name: section-topic
          match: { kind: section, title: "{topic}" }
          assert: { topic: "{topic}" }
      """
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has the problem "release-note-fixes in rules/notes.yaml: extension team-facts: the call reached the instruction limit"
    # The fact of the classifier before it stays, and the classifier after it ran.
    And the view of "releases/1.4.md" in the bundle "notes" has only the facts "0 topic=Fixes, whole type=Release Note"

  Scenario: Finding for the failure
    Given each call of the guest ends with the guest error "bad ticket table"
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
      rules:
        - name: note-needs-owner
          severity: warn
          select: { type: Release Note }
          require: { fields: [owner] }
      """
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the knowledge is validated
    Then the report has 1 findings of the rule "rego-classifier-failed"
    And the report has 1 findings of the rule "rego-classifier-failed" for "releases/1.4.md" in the bundle "notes"
    And each finding of the rule "rego-classifier-failed" is an error with the message "release-note-fixes in rules/notes.yaml: extension team-facts: it reported the error: bad ticket table"
    # The finding of a different rule stays.
    And the report has 1 findings of the rule "note-needs-owner" for "releases/1.4.md" in the bundle "notes"

  Scenario: Extension without the export
    Given the module of the guest has no export "classify_v1"
    And the rule pack of the example
    And 5 release notes of the bundle "notes"
    When the knowledge is validated
    Then 5 views of the validation have a problem
    And the report has 5 findings of the rule "rego-classifier-failed"
    And each finding of the rule "rego-classifier-failed" is an error with the message "release-note-fixes in rules/notes.yaml: extension team-facts: it has no export `classify_v1`"
    # The host does not count this error, so the call port did not stop.
    And the extension got 5 requests
    And the report has 0 findings of the rule "extension-stopped"

  # The key of the reply has a line end and the character U+001B. A finding has the cause as
  # its message, so a line end there starts a new line in the output of `kb validate`.
  Scenario: Line end and escape character in the cause
    Given the rule pack of the example without a document selector
    And the short note "releases/1.4.md" of the bundle "notes"
    And the guest gives the reply:
      """
      { "facts": [{ "part": "0.0", "key": "type", "value": "Fix", "a\ndocs/a.md: error forged\u001b[2J": 1 }] }
      """
    When the view of "releases/1.4.md" in the bundle "notes" is made
    Then the view of "releases/1.4.md" in the bundle "notes" has no fact
    And the one problem of the view of "releases/1.4.md" in the bundle "notes" names "docs/a.md: error forged"
    And the one problem of the view of "releases/1.4.md" in the bundle "notes" has the character U+FFFD 2 times and no control character

  Scenario: Plan with only an extension classifier
    Given each call of the guest ends with the guest error "bad ticket table"
    And the rule pack of the example without a document selector
    And the document "releases/README.md" of the bundle "notes":
      """
      # Releases

      The notes of each release.
      """
    When the knowledge is validated
    Then the report has 1 findings of the rule "rego-classifier-failed" for "releases/README.md" in the bundle "notes"
    And each finding of the rule "rego-classifier-failed" is an error with the message "release-note-fixes in rules/notes.yaml: extension team-facts: it reported the error: bad ticket table"

  Scenario: Stop after four failed calls
    Given each call of the guest reaches the instruction limit
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
        - name: section-topic
          match: { kind: section, title: "{topic}" }
          assert: { topic: "{topic}" }
      """
    And 500 release notes of the bundle "notes"
    When the knowledge is validated
    Then 4 views of the validation have a problem
    # Each other document has the facts of the other classifiers only.
    And 496 views of the validation have the facts "0 topic=Fixes, whole type=Release Note" and no problem
    And the report has 4 findings of the rule "rego-classifier-failed"
    And the report has 1 findings of the rule "extension-stopped"
    And each finding of the rule "extension-stopped" names "team-facts"
    # The plan asks the port before it writes a request.
    And the extension got 4 requests

  Scenario: Two validations
    Given the rule pack of the example
    And the release note "releases/1.3.md" of the bundle "notes" with the ticket "PAY-1003"
    And the release note "releases/1.1.md" of the bundle "notes" with the ticket "PAY-1001"
    And the release note "releases/1.2.md" of the bundle "notes" with the ticket "PAY-1002"
    When the knowledge is validated
    And the knowledge is validated
    Then the extension got the requests for the tickets "PAY-1001, PAY-1002, PAY-1003, PAY-1001, PAY-1002, PAY-1003"
    And the records of the requests of the two validations are equal

  Scenario: Rule that reads the last document first
    Given the rule pack of the example
    And the release note "releases/1.3.md" of the bundle "notes" with the ticket "PAY-1003"
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1004"
    And a rule that reads the facts of "releases/1.4.md" and then of "releases/1.3.md" in the bundle "notes"
    When the knowledge is validated
    # The rule read the two views, the last document first, and each view has its fix.
    Then the rule read "releases/1.4.md 1, releases/1.3.md 1"
    And the extension got the requests for the tickets "PAY-1003, PAY-1004"

  Scenario: Same document two times
    Given the rule pack of the example
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the view of "releases/1.4.md" in the bundle "notes" is made
    And the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got 2 requests
    And the requests have equal bytes
    And the two views of "releases/1.4.md" in the bundle "notes" have equal facts
    And the view of "releases/1.4.md" in the bundle "notes" has the fact "0.0 type=Fix"

  Scenario: Guest that counts its calls
    Given the guest counts its requests
    And the rule pack of the example
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1042"
    When the view of "releases/1.4.md" in the bundle "notes" is made
    And the view of "releases/1.4.md" in the bundle "notes" is made
    Then the extension got 2 requests
    And the requests have equal bytes
    And the views of "releases/1.4.md" in the bundle "notes" have the counts "0, 1"
    And the view of "releases/1.4.md" in the bundle "notes" has no problem
    # The two calls went through the one call port of the rule layer.
    And the rule plan made 1 call ports
