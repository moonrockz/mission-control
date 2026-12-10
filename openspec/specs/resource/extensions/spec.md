# resource/extensions Specification

## Purpose

An extension is a WebAssembly module that a team builds from a different programming language and that Mission Control calls for an outline, for facts or for findings. This capability is the contract of such a call: the names, the call port, the call errors, the encoding of a request and a reply, the request and the reply for an outline, the limits of a reply, and the set of extensions that a program has.

The examples use one extension. A team keeps its release notes in files with the extension `tnote`, in the media type `text/x-team-notes`. The extension `team-notes` gives the outline of such a file. For the text `Fixes\nNo crash on start.` it gives this reply:

```json
{
  "parts": [
    {
      "kind": { "Section": { "level": 1 } },
      "title": "Fixes",
      "selector": { "TextSpan": { "start": 0, "end": 24 } },
      "parts": [
        { "kind": "Paragraph", "selector": { "TextSpan": { "start": 6, "end": 24 } } }
      ]
    }
  ]
}
```

## Requirements

### Requirement: Extension names
The library SHALL accept an extension name only when it has from 1 to 64 characters, each character is an ASCII lower-case letter, a digit or a hyphen, the first character is a letter, the last character is not a hyphen, and no two hyphens are adjacent. IF a text is not such a name, THEN the library SHALL raise a typed error that names the text.

#### Scenario: Valid name
- **WHEN** a caller makes an extension name from the text `team-notes`
- **THEN** the library accepts the text and writes the name as `team-notes`

#### Scenario: Refused texts
- **WHEN** a caller makes an extension name from the texts `Team`, `-notes`, `notes-`, `team--notes`, `9notes`, `team_notes`, the empty text and a text of 65 letters
- **THEN** the library raises a typed error for each text

### Requirement: Call port
The library SHALL define an open contract for the call of an extension. A caller SHALL give the name of an export and the bytes of a request, and SHALL get the bytes of a reply or a typed call error.

#### Scenario: Port in a different module
- **WHEN** a module outside `moonrockz/resource` implements the contract with a value that gives the reply of the example for each request
- **THEN** a caller gets the outline of the example through that value with no change to `moonrockz/resource`

### Requirement: Call errors
The library SHALL give each call error one of these causes: the extension does not have the export, the guest reported an error, the guest asked for a capability that the host does not give, a limit of memory, the limit of instructions, the limit of time, a failure of the engine, or a stop of the call port. A memory cause SHALL say if the limit is of the memory of the guest or of the memory of the transfer. A stop cause SHALL say if its reason is the failed calls or the total time.

#### Scenario: Error of the guest
- **WHEN** the guest of `team-notes` reports the error `line 3: no heading`
- **THEN** the call error has the cause of a guest error and the message `line 3: no heading`

#### Scenario: Capability that the host does not give
- **WHEN** a guest asks the host for a network request, and the host gives no network
- **THEN** the call error has the cause of a refused capability and names the request

#### Scenario: Two limits
- **WHEN** one call reaches the limit of instructions and a different call reaches the limit of the memory of the guest
- **THEN** the two call errors have different causes, and each cause names its limit

#### Scenario: Request that is too large for the transfer
- **WHEN** a call reaches the limit of the memory that the host uses to give the request to the guest
- **THEN** the call error has the memory cause and says that the limit is of the transfer, and not of the guest

### Requirement: Message of a call error
The library SHALL keep at most 1024 code points of a message of the guest or of the engine, and SHALL cut a longer message between two code points. IF a message has a surrogate that is not in a pair, THEN the library SHALL write the character U+FFFD in its place. IF a message has a control character, which is a character from U+0000 to U+001F or from U+007F to U+009F, THEN the library SHALL write the character U+FFFD in its place.

#### Scenario: Long message
- **WHEN** a guest reports an error with a message of 5000 letters
- **THEN** the call error has the first 1024 letters of the message

#### Scenario: Character outside the Basic Multilingual Plane at the cut
- **WHEN** a guest reports an error whose message is 1023 times the letter `a`, then the character `😀`, then the letter `b`
- **THEN** the message of the call error is 1023 times the letter `a` and then the character `😀`, and a program writes it as UTF-8 with no error

#### Scenario: Line end and escape character in a message
- **WHEN** a guest reports an error whose message is `no heading`, then a line end, then `docs/a.md: error forged`, then the character U+001B, then `[2J`
- **THEN** the message of the call error has the character U+FFFD in the place of the line end and in the place of U+001B, and it has no control character

### Requirement: Stop of a call port
The contract of the call port SHALL have a question for the stop of the port. A call port that its host stopped SHALL answer with the reason of the stop, and each other call port SHALL answer that it is not stopped.

#### Scenario: Port that the host stopped
- **WHEN** a test double of the call port is stopped for the reason of the failed calls, and a caller calls it and then asks the question
- **THEN** the call ends with the stop cause, and the answer to the question is the reason of the failed calls

#### Scenario: Port after one failed call
- **WHEN** one call of a call port ends with a guest error, and the caller asks the question
- **THEN** the answer is that the port is not stopped

### Requirement: Export names
The library SHALL name the export of an extension function with the name of the function, the text `_v` and the number of the contract version. The library SHALL call the export `outline_v1` for an outline. IF an extension does not have the export that the library calls, THEN the library SHALL report the call error that names that export, and SHALL NOT call a different export.

#### Scenario: Extension of a later version only
- **WHEN** an extension has the export `outline_v2` and does not have the export `outline_v1`, and a caller asks for an outline
- **THEN** the caller gets the call error that names `outline_v1`, and the library does not call `outline_v2`

### Requirement: Parts of an export name
The library SHALL accept a function name only when it has from 1 to 32 characters, each character is an ASCII lower-case letter, a digit or an underscore, and the first character is a letter. The library SHALL accept a contract version only when it is 1 or more. IF a caller gives a function name or a contract version that breaks a rule, THEN the library SHALL raise a typed error that names the rule.

#### Scenario: Function name that is not valid
- **WHEN** a caller makes an export name from the function name `Outline` and the version 1, and a different export name from the function name `outline` and the version 0
- **THEN** the library raises a typed error for each, and the errors name the rule for the characters and the rule for the version

### Requirement: Encoding of a request and a reply
The library SHALL write each request and SHALL read each reply as one JSON document in UTF-8, with no byte order mark. The library SHALL write a key that can be absent only when the key has a value, and SHALL write no null value. IF a reply is not valid UTF-8 or is not one JSON document, THEN the library SHALL refuse the reply with a typed error that names the cause.

#### Scenario: Bytes that are not UTF-8
- **WHEN** a reply has the bytes `0xFF 0xFE`
- **THEN** the library refuses the reply with an error that names the encoding

#### Scenario: Byte order mark
- **WHEN** a reply has the bytes `0xEF 0xBB 0xBF` and then the JSON document `{"parts":[]}`
- **THEN** the library refuses the reply with the error for a text that is not one JSON document

### Requirement: Strict reader of a reply
IF a reply has a key that the contract version does not define, does not have a key that the contract version requires, has a value of a JSON type that the contract version does not give for its place, or has a null value, THEN the library SHALL refuse the reply with a typed error that names the cause.

#### Scenario: Unknown key
- **WHEN** a part of a reply has the key `origin`
- **THEN** the library refuses the reply with an error that names `origin`

#### Scenario: Null title
- **WHEN** a part of a reply has `"title": null`
- **THEN** the library refuses the reply

#### Scenario: Part without a selector
- **WHEN** a part of a reply has the key `kind` and no key `selector`
- **THEN** the library refuses the reply with an error that names the key `selector` and the place of the part

#### Scenario: Title that is a number
- **WHEN** a part of a reply has `"title": 7`
- **THEN** the library refuses the reply with an error that says that the value at the place of the title is not a text

### Requirement: Key that an object has two times
WHEN an object of a reply has one key more than one time, the library SHALL read the last value of that key and SHALL ignore each earlier value.

#### Scenario: Two kinds in one part
- **WHEN** a part of a reply is written as `{"kind": "List", "kind": "Paragraph", "selector": {"TextSpan": {"start": 0, "end": 5}}}`
- **THEN** the library reads a paragraph

### Requirement: Nesting of a reply
The library SHALL refuse a reply whose JSON arrays and objects are nested more than 128 deep, with a typed error that names the limit. The library SHALL make this check for the reply of each export, before each step that reads the reply with a function that calls itself.

#### Scenario: Two million nested arrays
- **WHEN** a reply of 4000000 bytes has 2000000 arrays, each inside the one before it
- **THEN** the library refuses the reply with an error that names the limit of the nesting, and the program does not stop

#### Scenario: Outline at the limit of its depth
- **WHEN** a reply has parts at the depth 32, each with a section kind and a range
- **THEN** the nesting of the reply is below the limit, and the library reads the outline

### Requirement: Cases in a request and a reply
WHEN a value is one of several cases and its case has no values, the library SHALL write and read the value as the text of the case name. WHEN a value is one of several cases and its case has values, the library SHALL write and read the value as an object whose one key is the case name. IF a reply gives a case in a different form or gives a case name that the contract version does not define, THEN the library SHALL refuse the reply.

#### Scenario: The two forms
- **WHEN** a reply has the kinds `"Paragraph"` and `{ "Section": { "level": 2 } }`
- **THEN** the library reads a paragraph and a section with the level 2

#### Scenario: Tag field
- **WHEN** a reply has the kind `{ "kind": "section", "level": 2 }`
- **THEN** the library refuses the reply

### Requirement: Same request, same bytes
The library SHALL write equal bytes for equal requests.

#### Scenario: Two requests for one text
- **WHEN** a caller writes the request for the outline of the same media type and the same text two times
- **THEN** the two requests have equal bytes

### Requirement: Outline request
The library SHALL give an extension, in the request for an outline, the media type and the text of one resource. The request SHALL NOT have the path or the identifier of the resource, the text of a different resource, or a time.

#### Scenario: Request of the example
- **WHEN** a caller asks for the outline of a resource with the media type `text/x-team-notes` and the text `Fixes\nNo crash on start.`
- **THEN** the request is the JSON object with the key `media_type` and the value `text/x-team-notes`, and the key `text` and the value of that text, and it has no other key

### Requirement: Surrogate that is not in a pair
WHEN a text that the library writes into a request has a surrogate that is not in a pair, the library SHALL write the character U+FFFD in its place, so that each position in the text of the request is the same position in the text of the resource. The library SHALL do this for each text of the request of each export.

#### Scenario: Lone surrogate before a word
- **WHEN** the text of a resource is a high surrogate with no low surrogate, then the text ` ok`
- **THEN** the text of the request is U+FFFD and then ` ok`, and a reply with the range 2 to 4 gives a part with the two code points `ok`

#### Scenario: Lone surrogate on each target
- **WHEN** the text of a resource has a low surrogate with no high surrogate before it
- **THEN** the library writes the request with no error on the targets wasm, wasm-gc, js and native, and the four requests have equal bytes

### Requirement: Outline reply
The library SHALL read the reply for an outline as an object with the key `parts`, which has the parts at the top of the outline in their order. Each part SHALL have a kind and a selector, a section SHALL have a title, and each part can have the key `parts` with the parts inside it. The library SHALL read a selector as a range from a start to an end, in code points of the text of the request, or as a value in a named scheme.

#### Scenario: Reply of the example
- **WHEN** the library reads the reply of the example for the text `Fixes\nNo crash on start.`
- **THEN** the outline has the part `0`, a section with the level 1, the title `Fixes` and the range 0 to 24, and the part `0.0`, a paragraph with the range 6 to 24

#### Scenario: Custom kind
- **WHEN** a part of a reply has the kind `{ "Custom": { "name": "slide" } }`
- **THEN** the part of the outline has a custom kind with the name `slide`

#### Scenario: Selector in a named scheme
- **WHEN** a part of a reply has the selector `{ "Scheme": { "scheme": "office.selector/1", "value": "slide[2]" } }`
- **THEN** the selector of the part of the outline is the value `slide[2]` in the scheme `office.selector/1`

#### Scenario: Character outside the Basic Multilingual Plane
- **WHEN** the text of the request is `😀 ok` and a reply has one paragraph with the range 2 to 4
- **THEN** the range of the part has the two code points `ok`

### Requirement: Integers of an outline reply
The library SHALL read a start, an end and a level only from a JSON number whose value is an integer from -2147483648 to 2147483647, in each form that JSON has for that value. IF a start, an end or a level is a number with a different value, THEN the library SHALL refuse the reply with a typed error that names the place of the number.

#### Scenario: Number with a fraction
- **WHEN** a part of a reply has the start `1.5`
- **THEN** the library refuses the reply with an error that says that the value at the place of the start is not an integer

#### Scenario: Integer in a different form
- **WHEN** a part of a reply has the start `0.0` and the end `1e1`
- **THEN** the library reads the range 0 to 10

### Requirement: Outline rules of a reply
The library SHALL make the outline of a reply with the outline rules of the capability `resource/structure`: the order of the parts, a range with a start of zero or more and an end that is not before the start, a range inside the text and inside the parent part, a level of one or more, a title on each section and on no other part, a name of a custom kind that is not empty, and a valid name of a selector scheme. The library SHALL make the part keys from the order of the parts.

#### Scenario: Two sections in their order
- **WHEN** a reply has two sections at the top, with the ranges 0 to 10 and 10 to 24
- **THEN** the outline has the parts `0` and `1` with these ranges

### Requirement: Reply that breaks an outline rule
IF the parts of a reply break an outline rule, THEN the library SHALL give no outline, and SHALL raise the typed error of the reply reader, which names the rule and the place of the part. The library SHALL NOT stop the program for a reply.

#### Scenario: Negative start
- **WHEN** a part of the reply has the range -1 to 4
- **THEN** the library gives no outline and raises an error that names the rule for the start of a range

#### Scenario: End before the start
- **WHEN** a part of the reply has the range 9 to 4
- **THEN** the library gives no outline and raises an error that names the rule for the end of a range

#### Scenario: Scheme name that is not valid
- **WHEN** a part of the reply has the selector `{ "Scheme": { "scheme": "a b", "value": "x" } }`
- **THEN** the library gives no outline and raises an error that names the rule for the name of a selector scheme

#### Scenario: Title on a paragraph
- **WHEN** a part of the reply has the kind `"Paragraph"` and the title `Intro`
- **THEN** the library gives no outline and raises an error that names the rule for a title

#### Scenario: Custom kind without a name
- **WHEN** a part of the reply has the kind `{ "Custom": { "name": "" } }`
- **THEN** the library gives no outline and raises an error that names the rule for a custom kind

#### Scenario: Range after the end of the text
- **WHEN** the text of the request has 24 code points and a part of the reply has the range 6 to 30
- **THEN** the library gives no outline and raises an error that names the rule for a range inside the text

#### Scenario: Part outside its parent
- **WHEN** a part with the range 0 to 10 has inside it a part with the range 8 to 14
- **THEN** the library gives no outline and raises an error that names the rule for a range inside the parent part

#### Scenario: Section without a title
- **WHEN** a part of the reply has the kind `{ "Section": { "level": 1 } }` and no title
- **THEN** the library gives no outline and raises an error that names the rule for a section title

#### Scenario: One part that is not valid
- **WHEN** a reply has two parts at the top, and only the second part breaks a rule
- **THEN** the library gives no outline, and a caller gets no part of that reply

### Requirement: Limits of a reply
The library SHALL read a reply with the limits that the caller gives for the bytes of the reply, the number of its parts and the depth of its nested parts. IF a reply exceeds a limit, THEN the library SHALL refuse the reply with a typed error that names the limit and SHALL give no part of that reply. The default limits SHALL be 4194304 bytes, 50000 parts and a depth of 32.

#### Scenario: Too many parts
- **WHEN** a caller reads a reply of 50001 parts with the default limits
- **THEN** the library refuses the reply with an error that names the limit of 50000 parts

#### Scenario: Parts that are too deep
- **WHEN** a caller reads a reply in which a part is at the depth 33 with the default limits
- **THEN** the library refuses the reply with an error that names the limit of the depth

#### Scenario: Reply that is too large
- **WHEN** a caller gives the limit of 1000 bytes and a reply has 1001 bytes
- **THEN** the library refuses the reply with an error that names the limit of 1000 bytes, and it does not parse the reply

### Requirement: Values of the reply limits
The library SHALL accept a limit for the bytes of a reply, for the number of its parts or for the depth of its nested parts only when the limit is 1 or more. IF a caller gives a limit below 1, THEN the library SHALL raise a typed error that names the limit and its value.

#### Scenario: Limit of zero parts
- **WHEN** a caller makes the limits of a reply with 0 parts
- **THEN** the library raises a typed error that names the limit of the parts and the value 0

### Requirement: Set of extensions
The library SHALL define a set of extensions that gives, for an extension name, one of three answers: the extension is loaded, with its call port; the extension is unavailable, with a reason; or no extension has that name. The reason SHALL be one of: the program has no host, no permit, a file that the host refused, a digest that is different, or a load that failed. The library SHALL keep a text with the detail of each reason except the first.

#### Scenario: Three names
- **WHEN** a set has `team-notes` as loaded and `team-score` as unavailable because the program has no host, and a caller asks for `team-notes`, `team-score` and `team-links`
- **THEN** the caller gets the call port of `team-notes`, the reason for `team-score`, and the answer that no extension has the name `team-links`

#### Scenario: Empty set
- **WHEN** a caller asks a set without extensions for `team-notes`
- **THEN** the caller gets the answer that no extension has that name

### Requirement: Detail of a load that failed
WHEN the reason of an unavailable extension is a load that failed, the library SHALL keep at most 1024 code points of the detail, as it does for the message of a call error.

#### Scenario: Long message of a failed load
- **WHEN** a set has `team-notes` as unavailable because its load failed with a message of 5000 letters, and a caller asks for `team-notes`
- **THEN** the detail of the reason has the first 1024 letters of the message

### Requirement: One answer for a name
The set of extensions SHALL ask its source for the answer of a name only WHEN a caller asks for that name the first time, and SHALL give that answer for each later question about the name.

#### Scenario: Three questions about one name
- **WHEN** a set has a source that counts its questions, and a caller asks for `team-notes` three times
- **THEN** the source counts one question, and the caller gets the same answer three times

#### Scenario: Name that no caller asks for
- **WHEN** a set has the declarations of `team-notes` and `team-score`, and a caller asks only for `team-notes`
- **THEN** the source gets no question about `team-score`
