// The scenarios of the capability `resource/extension-host` that need the
// engine. Each scenario has the name of its scenario in the specification.

///|
let host_feature : String =
  #|Feature: Extension host
  #|
  #|  Scenario: Outline of the example through the host
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller asks for the outline of the text "Fixes|No crash on start." with the media type "text/x-team-notes"
  #|    Then the reply is "0 Section 1 0-24 \"Fixes\"; 0.0 Paragraph 6-24"
  #|
  #|  Scenario: Changed module
  #|    Given the guest "notes"
  #|    And the declaration has the digest of the module
  #|    And one byte of the module changes
  #|    When the caller loads the extension
  #|    Then the extension is unavailable because the digest is different, and the reason has the two digests
  #|
  #|  Scenario: Module with the digest of the declaration
  #|    Given the guest "notes"
  #|    And the declaration has the digest of the module
  #|    When the caller loads the extension
  #|    Then the extension is loaded
  #|
  #|  Scenario: Declaration without a digest
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    Then the extension is loaded
  #|
  #|  Scenario: File that is not a module
  #|    Given a module file with the text "hello"
  #|    When the caller loads the extension
  #|    Then the extension is unavailable because the load failed, and the reason has "not a valid WebAssembly module"
  #|
  #|  Scenario: Import that the host does not give
  #|    Given the guest "launch"
  #|    When the caller loads the extension
  #|    Then the extension is unavailable because the load failed, and the reason has "launch"
  #|    And the reason has "env"
  #|
  #|  Scenario: Module above the size limit
  #|    Given a module of 67108865 bytes
  #|    When the caller loads the extension
  #|    Then the extension is unavailable because the load failed, and the reason has "67108864"
  #|
  #|  Scenario: Engine without an instruction limit
  #|    Given the guest "notes"
  #|    And an engine that does not enforce the limit of instructions
  #|    When the caller loads the extension
  #|    Then the extension is unavailable because the load failed, and the reason has "instructions"
  #|
  #|  Scenario: Host as the native command makes it
  #|    Given the guest "notes"
  #|    And a host that asks the engine for the limits that it enforces
  #|    When the caller loads the extension
  #|    And the caller asks for the outline of the text "Fixes|No crash on start." with the media type "text/x-team-notes"
  #|    Then the reply is "0 Section 1 0-24 \"Fixes\"; 0.0 Paragraph 6-24"
  #|
  #|  Scenario: File of the machine
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "open"
  #|    Then the reply is "0 0"
  #|
  #|  Scenario: Environment
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "environ"
  #|    Then the reply is "0:0:0 0:0:0"
  #|
  #|  Scenario: Network request
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "http"
  #|    Then the call ends with the cause "refused capability"
  #|    And the message of the error has "https://example.com"
  #|
  #|  Scenario: Output of a guest
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "print"
  #|    Then the reply is "10485760"
  #|
  #|  Scenario: Time in two runs
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "clock"
  #|    And the caller loads the extension
  #|    And the caller calls the export "clock"
  #|    Then the reply of each call is "0:0 0:0"
  #|
  #|  Scenario: Random bytes in two runs
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "random"
  #|    And the caller loads the extension
  #|    And the caller calls the export "random"
  #|    Then the replies of the two calls are equal
  #|    And the reply is not "0: 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0"
  #|
  #|  Scenario: Loop without an end
  #|    Given the guest "notes"
  #|    And the limit of 50 million instructions
  #|    When the caller loads the extension
  #|    And the caller calls the export "spin"
  #|    Then the call ends with the cause "instruction limit"
  #|
  #|  Scenario: Memory
  #|    Given the guest "notes"
  #|    And the limit of 16 MiB of memory
  #|    When the caller loads the extension
  #|    And the caller calls the export "grow"
  #|    Then the call ends with the cause "memory limit of the guest"
  #|
  #|  Scenario: Time
  #|    Given the guest "notes"
  #|    And the limit of 20000 million instructions
  #|    And the limit of 200 milliseconds for a call
  #|    When the caller loads the extension
  #|    And the caller calls the export "spin"
  #|    Then the call ends with the cause "time limit"
  #|
  #|  Scenario: Loop of instructions that fill memory
  #|    Given the guest "notes"
  #|    And the limit of 128 MiB of memory
  #|    And the limit of 50 million instructions
  #|    And the limit of 3000 milliseconds for a call
  #|    When the caller loads the extension
  #|    And the caller calls the export "fill"
  #|    Then the call ends with the cause "time limit" or "instruction limit"
  #|    And the call ends in less than 5000 milliseconds
  #|
  #|  Scenario: Request above the memory of the transfer
  #|    Given the guest "notes"
  #|    And the limit of 128 MiB of memory
  #|    When the caller loads the extension
  #|    And the caller calls the export "count" with a request of 40 MiB
  #|    Then the call ends with the cause "memory limit of the transfer"
  #|
  #|  Scenario: Slow guest
  #|    Given the guest "notes"
  #|    And the limit of 1000 milliseconds for the total time
  #|    And a clock that counts 300 milliseconds for each call
  #|    When the caller loads the extension
  #|    And the caller calls the export "count" 10 times
  #|    Then the reply of the call 4 is "4"
  #|    And the calls 5 to 10 end with the cause "stop: total time"
  #|    And the call port is stopped because of "total time"
  #|
  #|  Scenario: Declaration with one limit
  #|    Given the guest "notes"
  #|    And the limit of 128 MiB of memory
  #|    When the caller loads the extension
  #|    And the caller calls the export "reserve" with the request "100"
  #|    Then the reply is "100 MiB"
  #|    And the limits of the declaration are 128 MiB, 4000 million instructions and 60000 milliseconds
  #|
  #|  Scenario: Declaration without a limit
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "reserve" with the request "100"
  #|    Then the call ends with the cause "guest error"
  #|    And the message of the error is "no memory of 100 MiB"
  #|    And the limits of the declaration are 64 MiB, 4000 million instructions and 60000 milliseconds
  #|
  #|  Scenario: Two loads of one module
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "count" 3 times
  #|    And the caller loads the extension
  #|    And the caller calls the export "count"
  #|    Then the reply of the call 3 is "3"
  #|    And the reply is "1"
  #|
  #|  Scenario: Call after a trap
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "trap"
  #|    And the caller calls the export "count"
  #|    Then the call 1 ends with the cause "engine failure"
  #|    And the reply is "1"
  #|
  #|  Scenario: Call after an error of the guest
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "count"
  #|    And the caller calls the export "count" with the request "fail"
  #|    And the caller calls the export "count"
  #|    Then the call 2 ends with the cause "guest error"
  #|    And the reply is "3"
  #|
  #|  Scenario: Guest that fails in each call
  #|    Given the guest "notes"
  #|    And the limit of 1 million instructions
  #|    When the caller loads the extension
  #|    And the caller calls the export "spin" 10 times
  #|    Then the calls 1 to 4 end with the cause "instruction limit"
  #|    And the calls 5 to 10 end with the cause "stop: failed calls"
  #|
  #|  Scenario: Question after a stop
  #|    Given the guest "notes"
  #|    And the limit of 1 million instructions
  #|    When the caller loads the extension
  #|    And the caller calls the export "spin" 4 times
  #|    Then the call port is stopped because of "failed calls"
  #|
  #|  Scenario: Port that is not stopped
  #|    Given the guest "notes"
  #|    And the limit of 1 million instructions
  #|    When the caller loads the extension
  #|    And the caller calls the export "spin" 3 times
  #|    Then the calls 1 to 3 end with the cause "instruction limit"
  #|    And the call port is not stopped
  #|
  #|  Scenario: Error that the guest reports
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "fail"
  #|    Then the call ends with the cause "guest error"
  #|    And the message of the error is "line 3: no heading"
  #|
  #|  Scenario: Export that the module does not have
  #|    Given the guest "facts"
  #|    When the caller loads the extension
  #|    And the caller calls the export "outline"
  #|    Then the call ends with the cause "no export"
  #|    And the message of the error is "outline_v1"
  #|
  #|  Scenario: Index outside an array
  #|    Given the guest "notes"
  #|    When the caller loads the extension
  #|    And the caller calls the export "index"
  #|    Then the call ends with the cause "engine failure"
  #|
  #|  Scenario: Note of the example in the guest of the example
  #|    Given the guest "team_notes"
  #|    When the caller loads the extension
  #|    And the caller asks for the outline of the text "Fixes|No crash on start." with the media type "text/x-team-notes"
  #|    Then the reply is "0 Section 1 0-24 \"Fixes\"; 0.0 Paragraph 6-24"
  #|
  #|  Scenario: Note with three blocks
  #|    Given the guest "team_notes"
  #|    When the caller loads the extension
  #|    And the caller asks for the outline of the text "Fixes|No crash on start.|Faster search.||Known issues||Changes|None.|" with the media type "text/x-team-notes"
  #|    Then the reply is "0 Section 1 0-39 \"Fixes\"; 0.0 Paragraph 6-39; 1 Section 1 41-53 \"Known issues\"; 2 Section 1 55-68 \"Changes\"; 2.0 Paragraph 63-68"
  #|
  #|  Scenario: Note with a character outside the basic plane
  #|    Given the guest "team_notes"
  #|    When the caller loads the extension
  #|    And the caller asks for the outline of the text "Fixes 🐛|Done." with the media type "text/x-team-notes"
  #|    Then the reply is "0 Section 1 0-13 \"Fixes 🐛\"; 0.0 Paragraph 8-13"
  #|
  #|  Scenario: Empty note
  #|    Given the guest "team_notes"
  #|    When the caller loads the extension
  #|    And the caller asks for the outline of the text "" with the media type "text/x-team-notes"
  #|    Then the reply is ""
  #|
  #|  Scenario: Block without a title
  #|    Given the guest "team_notes"
  #|    When the caller loads the extension
  #|    And the caller asks for the outline of the text "Fixes||  No crash on start." with the media type "text/x-team-notes"
  #|    Then the call ends with the cause "guest error"
  #|    And the message of the error is "line 3: no heading"
  #|
  #|  Scenario: Release note of the example in the classifier guest of the example
  #|    Given the guest "team_facts"
  #|    When the caller loads the extension
  #|    And the caller calls the export "classify" with the request "{\"classifier\":\"release-note-fixes\",\"view\":{\"lines\":[{\"end\":5,\"number\":1,\"part\":\"0\",\"start\":0,\"text\":\"## Ab\"},{\"end\":40,\"number\":2,\"part\":\"0.0\",\"start\":6,\"text\":\"PAY-1042 No crash on start of app.\"}],\"parts\":[{\"end\":41,\"facts\":{},\"first_line\":1,\"key\":\"0\",\"kind\":\"section\",\"last_line\":2,\"level\":2,\"start\":0,\"title\":\"Ab\"},{\"end\":40,\"facts\":{},\"first_line\":2,\"key\":\"0.0\",\"kind\":\"paragraph\",\"last_line\":2,\"parent\":\"0\",\"start\":6}],\"ranges\":[],\"resource\":{\"facts\":{}}}}"
  #|    Then the reply is "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\"},{\"part\":\"0.0\",\"start\":6,\"end\":14,\"key\":\"ticket\",\"value\":\"PAY-1042\"}]}"
  #|
  #|  Scenario: Release note with three paragraphs
  #|    Given the guest "team_facts"
  #|    When the caller loads the extension
  #|    And the caller calls the export "classify" with the request "{\"classifier\":\"release-note-fixes\",\"view\":{\"lines\":[{\"end\":8,\"number\":1,\"part\":\"0\",\"start\":0,\"text\":\"## Fixes\"},{\"end\":22,\"number\":2,\"part\":\"0.0\",\"start\":9,\"text\":\"OPS-7 Faster.\"},{\"end\":23,\"number\":3,\"part\":\"0\",\"start\":23,\"text\":\"\"},{\"end\":39,\"number\":4,\"part\":\"0.1\",\"start\":24,\"text\":\"pay-1 lower case\"},{\"end\":40,\"number\":5,\"part\":\"0\",\"start\":40,\"text\":\"\"},{\"end\":63,\"number\":6,\"part\":\"0.2\",\"start\":41,\"text\":\"TEAMS-204 Search again\"}],\"parts\":[{\"end\":63,\"facts\":{},\"first_line\":1,\"key\":\"0\",\"kind\":\"section\",\"last_line\":6,\"level\":2,\"start\":0,\"title\":\"Fixes\"},{\"end\":22,\"facts\":{},\"first_line\":2,\"key\":\"0.0\",\"kind\":\"paragraph\",\"last_line\":2,\"parent\":\"0\",\"start\":9},{\"end\":39,\"facts\":{},\"first_line\":4,\"key\":\"0.1\",\"kind\":\"paragraph\",\"last_line\":4,\"parent\":\"0\",\"start\":24},{\"end\":63,\"facts\":{},\"first_line\":6,\"key\":\"0.2\",\"kind\":\"paragraph\",\"last_line\":6,\"parent\":\"0\",\"start\":41}],\"ranges\":[],\"resource\":{\"facts\":{}}}}"
  #|    Then the reply is "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\"},{\"part\":\"0.0\",\"start\":9,\"end\":14,\"key\":\"ticket\",\"value\":\"OPS-7\"},{\"part\":\"0.2\",\"key\":\"type\",\"value\":\"Fix\"},{\"part\":\"0.2\",\"start\":41,\"end\":50,\"key\":\"ticket\",\"value\":\"TEAMS-204\"}]}"
  #|
  #|  Scenario: Release note without a ticket
  #|    Given the guest "team_facts"
  #|    When the caller loads the extension
  #|    And the caller calls the export "classify" with the request "{\"classifier\":\"release-note-fixes\",\"view\":{\"lines\":[{\"end\":5,\"number\":1,\"part\":\"0\",\"start\":0,\"text\":\"## Ab\"},{\"end\":24,\"number\":2,\"part\":\"0.0\",\"start\":6,\"text\":\"No crash on start.\"}],\"parts\":[{\"end\":25,\"facts\":{},\"first_line\":1,\"key\":\"0\",\"kind\":\"section\",\"last_line\":2,\"level\":2,\"start\":0,\"title\":\"Ab\"},{\"end\":24,\"facts\":{},\"first_line\":2,\"key\":\"0.0\",\"kind\":\"paragraph\",\"last_line\":2,\"parent\":\"0\",\"start\":6}],\"ranges\":[],\"resource\":{\"facts\":{}}}}"
  #|    Then the reply is "{\"facts\":[]}"
  #|
  #|  Scenario: Request without a view
  #|    Given the guest "team_facts"
  #|    When the caller loads the extension
  #|    And the caller calls the export "classify" with the request "{\"classifier\":\"release-note-fixes\"}"
  #|    Then the call ends with the cause "guest error"
  #|    And the message of the error is "the request has no view"
  #|
  #|  Scenario: Release note of the example in the check guest of the example
  #|    Given the guest "team_checks"
  #|    When the caller loads the extension
  #|    And the caller calls the export "check" with the request "{\"rule\":\"release-note-fix-has-ticket\",\"view\":{\"lines\":[{\"end\":3,\"number\":1,\"start\":0,\"text\":\"---\"},{\"end\":22,\"number\":2,\"start\":4,\"text\":\"type: Release Note\"},{\"end\":26,\"number\":3,\"start\":23,\"text\":\"---\"},{\"end\":35,\"number\":4,\"part\":\"0\",\"start\":27,\"text\":\"## Fixes\"},{\"end\":36,\"number\":5,\"part\":\"0\",\"start\":36,\"text\":\"\"},{\"end\":64,\"number\":6,\"part\":\"0.0\",\"start\":37,\"text\":\"PAY-1042 No crash on start.\"},{\"end\":65,\"number\":7,\"part\":\"0\",\"start\":65,\"text\":\"\"},{\"end\":90,\"number\":8,\"part\":\"0.1\",\"start\":66,\"text\":\"Faster start of the app.\"}],\"parts\":[{\"end\":91,\"facts\":{},\"first_line\":4,\"key\":\"0\",\"kind\":\"section\",\"last_line\":8,\"level\":2,\"start\":27,\"title\":\"Fixes\"},{\"end\":64,\"facts\":{\"type\":[\"Fix\"]},\"first_line\":6,\"key\":\"0.0\",\"kind\":\"paragraph\",\"last_line\":6,\"parent\":\"0\",\"start\":37},{\"end\":90,\"facts\":{\"type\":[\"Fix\"]},\"first_line\":8,\"key\":\"0.1\",\"kind\":\"paragraph\",\"last_line\":8,\"parent\":\"0\",\"start\":66}],\"ranges\":[],\"resource\":{\"facts\":{\"type\":[\"Release Note\"]}}},\"targets\":[\"0.0\",\"0.1\"]}"
  #|    Then the reply is "{\"findings\":[{\"part\":\"0.0\",\"message\":\"PAY-1042 is still open\",\"hint\":\"Close the ticket or move the fix.\",\"points\":\"2\"},{\"part\":\"0.1\",\"message\":\"the fix names no ticket\"}]}"
  #|
  #|  Scenario: Release note with a ticket that is not open
  #|    Given the guest "team_checks"
  #|    When the caller loads the extension
  #|    And the caller calls the export "check" with the request "{\"rule\":\"release-note-fix-has-ticket\",\"view\":{\"lines\":[{\"end\":3,\"number\":1,\"start\":0,\"text\":\"---\"},{\"end\":22,\"number\":2,\"start\":4,\"text\":\"type: Release Note\"},{\"end\":26,\"number\":3,\"start\":23,\"text\":\"---\"},{\"end\":35,\"number\":4,\"part\":\"0\",\"start\":27,\"text\":\"## Fixes\"},{\"end\":36,\"number\":5,\"part\":\"0\",\"start\":36,\"text\":\"\"},{\"end\":57,\"number\":6,\"part\":\"0.0\",\"start\":37,\"text\":\"OPS-7 Faster search.\"},{\"end\":58,\"number\":7,\"part\":\"0\",\"start\":58,\"text\":\"\"},{\"end\":86,\"number\":8,\"part\":\"0.1\",\"start\":59,\"text\":\"PAY-1042 No crash on start.\"},{\"end\":87,\"number\":9,\"part\":\"0\",\"start\":87,\"text\":\"\"},{\"end\":105,\"number\":10,\"part\":\"0.2\",\"start\":88,\"text\":\"pay-1 lower case.\"}],\"parts\":[{\"end\":106,\"facts\":{},\"first_line\":4,\"key\":\"0\",\"kind\":\"section\",\"last_line\":10,\"level\":2,\"start\":27,\"title\":\"Fixes\"},{\"end\":57,\"facts\":{\"type\":[\"Fix\"]},\"first_line\":6,\"key\":\"0.0\",\"kind\":\"paragraph\",\"last_line\":6,\"parent\":\"0\",\"start\":37},{\"end\":86,\"facts\":{\"type\":[\"Fix\"]},\"first_line\":8,\"key\":\"0.1\",\"kind\":\"paragraph\",\"last_line\":8,\"parent\":\"0\",\"start\":59},{\"end\":105,\"facts\":{\"type\":[\"Fix\"]},\"first_line\":10,\"key\":\"0.2\",\"kind\":\"paragraph\",\"last_line\":10,\"parent\":\"0\",\"start\":88}],\"ranges\":[],\"resource\":{\"facts\":{\"type\":[\"Release Note\"]}}},\"targets\":[\"0.0\",\"0.1\",\"0.2\"]}"
  #|    Then the reply is "{\"findings\":[{\"part\":\"0.1\",\"message\":\"PAY-1042 is still open\",\"hint\":\"Close the ticket or move the fix.\",\"points\":\"2\"},{\"part\":\"0.2\",\"message\":\"the fix names no ticket\"}]}"
  #|
  #|  Scenario: Check request without targets
  #|    Given the guest "team_checks"
  #|    When the caller loads the extension
  #|    And the caller calls the export "check" with the request "{\"rule\":\"release-note-fix-has-ticket\",\"view\":{\"lines\":[],\"parts\":[],\"ranges\":[],\"resource\":{\"facts\":{}}}}"
  #|    Then the call ends with the cause "guest error"
  #|    And the message of the error is "the request has no targets"
  #|
  #|  Scenario: Check request without a view
  #|    Given the guest "team_checks"
  #|    When the caller loads the extension
  #|    And the caller calls the export "check" with the request "{\"rule\":\"release-note-fix-has-ticket\",\"targets\":[]}"
  #|    Then the call ends with the cause "guest error"
  #|    And the message of the error is "the request has no view"
  #|

///|
test "acceptance: extension host" {
  let options = @moonspec.RunOptions([
    @moonspec.FeatureSource::Text(
      "features/extension_host.feature", host_feature,
    ),
  ])
  // The count shows that the runner read each scenario of the feature.
  let ran : Array[String] = []
  @moonspec.run_or_fail_sync(() => HostWorld(ran), options)
  @expect.expect(ran.length()).to_equal(45)
}
