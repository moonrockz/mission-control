# Design

## Context

See [proposal.md](proposal.md) for the motivation. This design covers the contract only. The host that runs a WebAssembly module is in the change `add-extension-host`.

Observed facts that shape the design:

- A structure provider is the trait `StructureProvider` (`pkgs/resource/view/registry.mbt:21`). It has three methods, and each is synchronous: `media_type`, `extensions` and `outline`. The method `outline` gets a `@text.DocumentText` and gives an `Outline` or raises `StructureError`.
- A position in a `DocumentText` counts Unicode code points from 0. A surrogate that is not in a pair is one code point (`pkgs/resource/text/document.mbt:16`).
- `Outline::from_drafts` (`pkgs/resource/view/structure.mbt:835`) makes an outline from a tree of part drafts and raises `OutlineError` (`structure.mbt:470`) when a draft breaks a rule: a range past the end of the text, a range outside the parent, ranges out of order, a level that is not valid, a section without a title, a title on a part that cannot have one, and an empty custom kind. It has no limit for the number of parts or for the depth.
- The package `pkgs/resource/view` has no target restriction, and the module `moonrockz/resource` is pure and builds for the four targets.
- The wire types of `pkgs/contracts/app` write a case without values as the text of its name, for example `"PolicyRoot"`.
- The owner prefers the wrapper form for a union in JSON: `{"CaseName": {...}}`, and no tag field.
- The carrier in this campaign is one Extism call: the host gives bytes and gets bytes. Measured on Windows, with `moonrockz/extism@0.3.1` on its native target: a guest of 80 KB loads in 7 ms and answers a small call in 1 ms; a guest of 3.8 MB that has a JavaScript engine loads in 233 ms and answers a small call in 17 ms. Issue #106 has the numbers.

## Goals / Non-Goals

**Goals:**

- One small, pure package that each later change of the campaign builds on.
- A contract that a host and a test double implement in the same way, so that the pure code has tests on the four targets with no WebAssembly engine.
- A reply that cannot make an outline which a structure provider in MoonBit could not make.
- A contract that a guest in each language can write with the JSON library of that language.

**Non-Goals:**

- The requests and the replies of a classifier and of a check. They need types of `moonrockz/okf`, which depends on `moonrockz/resource`, and their changes define them there.
- A description in WIT. See FIX-1.
- A stream of data, a call in the other direction, and a call that runs in the background.

## Decisions

The worked example is the extension `team-notes` of the specification. A caller wants the outline of a file `releases/1.4.tnote`. The sections follow that call from the name to the outline.

#### Outline call

```mermaid
sequenceDiagram
    participant Caller as Caller (adapter)
    participant Codec as Codec (this package)
    participant Port as Call port
    participant Guest as Extension
    Caller->>Codec: media type and text
    Codec-->>Caller: request bytes
    Caller->>Port: outline_v1, request bytes
    Port->>Guest: call
    Guest-->>Port: reply bytes or an error
    Port-->>Caller: reply bytes or a call error
    Caller->>Codec: reply bytes, limits, length of the text
    Codec-->>Caller: outline or a typed error
```

The caller is an adapter of a later change. In this change the caller is a test. The [Outline call](#outline-call) diagram shows that the codec does no call and the port reads no JSON.

The function `request_outline(port, media_type, text, limits~)` does the steps of the diagram in this order: it writes the request, it calls the export `outline_v1` one time, and it reads the reply. Its error `OutlineCallError` has two cases, `CallFailed(ExtensionCallError)` and `ReplyRefused(OutlineReplyError)`. The code review of this change added the function: without it, no code of the library names the export, and each adapter would write the three steps again. The writer and the reader stay public, because a guest in MoonBit and the conformance tests use them alone.

### PKG-1. The contract is a package of `moonrockz/resource`

The package is `moonrockz/resource/extension`, in the folder `pkgs/resource/extension`. It imports `moonrockz/resource/view` and `moonrockz/resource/text` and no other module.

The first function that the contract serves is the outline, and its types are in `moonrockz/resource/view`. The module `moonrockz/okf` already depends on `moonrockz/resource`, so its packages can use the names, the port and the set of extensions for a classifier and a check. A package of the same module needs no entry in the publish lists.

Alternative: a new module `moonrockz/extension`. It gives a release its own version, which nothing needs now, and it costs a module in `moon.work` and in the two publish lists. Alternative: the package `moonrockz/resource/view`. That package is already large, and a caller that wants only the port would import all of it.

### PORT-1. The port is synchronous: an export name and bytes in, bytes out

```mbt nocheck
pub(open) trait ExtensionPort {
  fn call(Self, ExportName, BytesView) -> Bytes raise ExtensionCallError
  fn stop_reason(Self) -> StopReason?
}
```

This is a proposed interface. `stop_reason` is the question of the requirement "Stop of a call port". A host can stop a port after some failed calls or after a total time (the host change). A caller that gets the stop cause reports nothing for that call, and the rule plan asks the question one time after its rules and reports the stop one time. Without the question, each document after a stop would get its own finding with the same cause. The two traits that the campaign serves first, `StructureProvider` and `Classifier`, are synchronous, and the call of the host library is synchronous. A port that is asynchronous would force a change of these two traits and of each of their callers.

The port does not know an outline, a fact or a finding. Thus the host of the next change implements one method, and a later function, such as a check, needs no change to the host.

Alternative: one typed method for each function (`outline`, `classify`, `check`). Then each host and each test double implements the codec again, and the pure code has fewer tests. Alternative: a function value in place of a trait. A trait lets the host keep its state, such as the instance, in the value.

### PORT-2. A call error has eight causes

```mbt nocheck
pub(all) suberror ExtensionCallError {
  NoExport(ExportName)
  Guest(GuestMessage)
  Denied(GuestMessage)
  MemoryLimit(MemoryKind)
  InstructionLimit
  TimeLimit
  Engine(GuestMessage)
  Stopped(StopReason)
}

pub(all) enum MemoryKind {
  GuestMemory
  TransferMemory
}

pub(all) enum StopReason {
  FailedCalls
  TotalTime
}
```

The caller treats the causes in different ways. `NoExport` means that the extension is for a different contract version. `Guest` is an error that the guest reports on purpose, and its message is for the author of the document. `Denied` means that the guest asked for a capability that the host does not give, such as the network, and its message names the capability; it is for the author of the extension. `Engine` covers a trap and each other failure. `Stopped` means that the host made no call.

`MemoryLimit(GuestMemory)`, `InstructionLimit` and `TimeLimit` are for the person who sets the limits of the declaration. `MemoryLimit(TransferMemory)` is a fixed limit of the host for the bytes of a request and a reply. A user who raises the memory of the guest does not change it, so the error must say which memory it is. The review of this change found that one cause for the two memories gives a user a wrong instruction.

`GuestMessage` is a text of at most 1024 code points with no surrogate that is not in a pair. A message becomes a part of a finding, and the size of a finding must not depend on a guest. The limit counts code points and not UTF-16 code units: a cut between the two units of a pair leaves a lone surrogate, and `@utf8.encode` of such a text stops the program on the native and wasm-gc targets (the review of this change ran this case). The repository cuts a text by code points in `pkgs/server/core/dictionary.mbt` already.

### VER-1. The contract version is in the name of the export

The export for an outline in this version is `outline_v1`. A later version of the contract adds `outline_v2`, and an extension can have the two exports. The library of a release calls one version.

Alternative: a call `describe` that gives the versions. It adds a call, a reply format and a failure before the first real call. Alternative: a `version` key in each request. Then a guest of version 1 must read and refuse a request of version 2, and a guest with a strict reader fails in a way that is hard to read.

### ENC-1. A request and a reply are JSON in UTF-8

Each of the three guest languages has a JSON library. The carrier gives bytes, and JSON needs no generated code in the guest.

Cost: the host copies the text of the resource into the request, and the guest parses it. For the example, the request is some bytes more than the text. The measured time of a small call is 1 ms for a small guest. A change of the encoding is a new contract version.

Alternative: the types of the WebAssembly component model. The host of this campaign does not run components. Alternative: MessagePack or Protocol Buffers. Each needs a library or generated code in each guest language, for a gain that no measurement shows yet.

### ENC-2. A case has the wrapper form

A case without values is the text of its name. A case with values is an object with the case name as its one key. The kinds are `{"Section": {"level": N}}`, `{"Heading": {"level": N}}`, `"Paragraph"`, `"List"`, `"ListItem"`, `"Table"`, `"CodeBlock"`, `"Quote"` and `{"Custom": {"name": TEXT}}`. The selectors are `{"TextSpan": {"start": N, "end": N}}` and `{"Scheme": {"scheme": TEXT, "value": TEXT}}`.

This is the form that the owner prefers, and it is the form that `pkgs/contracts/app` has for a case without values. The case names are the names of the MoonBit types, so a reader of the code finds them.

### ENC-3. The reader of a reply is strict

A reply with an unknown key, a null value or a case in a different form is refused as a whole. The output of a Rego classifier has the same rule (`okf/rego-rules`, "Rego classifier output that is not valid"). A wrong key name in a guest, such as `titel`, gives an error and not a part without a title.

Cost: a new key in a reply needs a new contract version. That is the purpose of VER-1.

The reader refuses a reply before it makes a part. A caller thus gets a full outline or no outline.

One case is not strict. `@json.parse` of the core library keeps the last value of a key that an object has two times, on each of the four targets (the review of this change ran this case). The reader does the same, the specification says so, and a fixture has the case, so a change of the core library shows as a failed test. A reader that refuses such an object needs its own scanner for JSON. No kit writes a key two times, and one reader with one rule cannot disagree with itself, so this design adds no scanner.

### ENC-5. The reader checks the nesting before a function that calls itself

`@json.parse` reads two million nested arrays with no error on the four targets. A function that then goes through the value and calls itself, such as `@value.Value::from_json` of `moonrockz/rego`, ends the program with a stack overflow for that value on native and wasm-gc (the review of the classifier change ran this case). A reply of 4 MiB can hold such a value.

So the package gives one function, `read_reply_document`, that each reader of a reply calls first: the outline reader of this change, and the classifier reader and the check reader of the later changes. It checks the bytes of the reply against the byte limit, decodes the UTF-8, checks the nesting and then parses the JSON. The nesting check goes through the text one time with a counter, and it does not count a bracket inside a JSON string. It has no function that calls itself, and it refuses more than 128 levels before the parser makes a value. An outline at the depth 32 has 67 levels: the root object, two levels for each depth, and two for a kind or a selector.

The first form of this design had a function `check_nesting` that goes through the parsed value with its own stack. The check on the text is in its place: it needs no stack, and the parser does not make two million arrays that the reader then refuses. Cost: a reply that is too deep and is also not JSON gets the nesting error and not the JSON error.

### ENC-4. A range counts code points

A range in a reply counts code points of the text of the request, as `TextRange` does. A string in JavaScript and in Scala counts UTF-16 code units, and a string in Python counts code points. The guest kits of the change `add-extension-guest-kits` give a function for the conversion. The specification has a scenario with a character outside the Basic Multilingual Plane, and the conformance fixtures have that case.

A `DocumentText` can have a surrogate that is not in a pair, and UTF-8 cannot hold it. The writer of a request puts U+FFFD in its place. The count of code points does not change, so each range of the reply is correct for the text of the resource.

### OUT-1. A reply becomes an outline through `Outline::from_drafts`

The reader makes a tree of `PartDraft` values and gives it to `Outline::from_drafts` with the length of the text. The outline rules are thus the same code for a provider in MoonBit and for an extension.

A reply can break a rule before `Outline::from_drafts` runs. `TextRange::TextRange` raises `RangeError` for a negative start and for an end before the start, and `SelectorScheme::SelectorScheme` raises `SelectorSchemeError` for a name that is not valid. The reader has one typed error, `OutlineReplyError`, with a case for each `OutlineError` that a reply can cause, for the two range rules and for the scheme rule. The existing provider code changes an error that "cannot occur" into `abort` (`pkgs/resource/view/structure.mbt`, near line 720). The reader of a reply has no such case: each error of a constructor becomes a case of `OutlineReplyError`, because a guest decides the input.

A guest does not give part keys. `Outline::from_drafts` makes them from the order, as it does for the Markdown provider.

### LIM-1. The reader has limits for a reply

`Outline::from_drafts` has no limit for the number or the depth of the parts. A reply from a guest is input that the product does not trust, so the reader counts before it builds:

| Limit | Default | Reason for the value (an estimate, not a measurement) |
| --- | --- | --- |
| Bytes of the reply | 4194304 | A compact reply of 50000 paragraphs has about 3000000 bytes (60 bytes for a part). A reply with titles or with white space reaches the byte limit before the part limit. |
| Parts | 50000 | A part is at least one block of text. A document with more blocks than this is not a document that a person reviews. |
| Depth | 32 | Markdown has six heading levels, and a list inside a list inside a quote adds some levels. |
| Nesting of the JSON | 128 | ENC-5. This limit is fixed, and a caller cannot raise it. |

The reader checks the bytes before it parses the JSON, and the nesting before it reads a part. It checks the number and the depth while it reads the parts, before `Outline::from_drafts`. The caller can give lower or higher limits. A limit is 1 or more: the constructor of the limits refuses zero and a negative number with a typed error. The values are parameters, so a later change can move a default without a new contract version.

A depth limit above 62 has no effect. An outline with parts at depth `d` has `2 * d + 3` levels of JSON, so the fixed nesting limit of 128 refuses a reply at depth 63 before the depth limit reads it. The default of 32 is under this value. Task 3.4 tests the limits, and it does not prove that the defaults are right for each real document.

### SET-1. A set of extensions has three answers for a name

```mbt nocheck
pub(all) enum ExtensionState {
  Loaded(&ExtensionPort)
  Unavailable(UnavailableReason)
}

pub(all) enum UnavailableReason {
  NoHost
  NoPermit(String)
  FileRefused(String)
  DigestDifferent(String)
  LoadFailed(GuestMessage)
}
```

The detail of `LoadFailed` is a `GuestMessage`, because the text can come from the module or from the engine: it has at most 1024 code points, as the message of a call error has. The other three texts are from the host and from the declaration.

`ExtensionSet::get(name)` gives `ExtensionState?`, and `None` means that no extension has the name. The three answers are different for the user: an extension that is not declared is an error in a rule pack, and an extension that is unavailable is a state of this machine or of this program.

The set has a source: a function from a name to an answer. The set asks the source at the first question about a name and keeps the answer. Thus a program loads the module of an extension only when some code needs it, and one time only.

The set is in this package because the code that reads it is in `moonrockz/resource` and in `moonrockz/okf`, and the code that fills it is in the host of a different module. A program without a host makes the set from the declarations alone, with the reason `NoHost` for each name.

### FIX-1. The conformance fixtures are JSON files

The folder `kits/contract/v1/outline/` has one file for each case. A fixture has these keys:

| Key | Value |
| --- | --- |
| `request` | The request, as a JSON value. |
| `reply` | The reply, as a JSON value. A fixture has this key or the next one. |
| `reply_base64` | The exact bytes of the reply in Base64, for a case that a JSON value cannot hold: bytes that are not UTF-8, a byte order mark, a key two times, a null, a nesting of two million arrays, a number in a form that a JSON writer changes (`0.0`, `1e1`), or an exact number of bytes. |
| `limits` | Optional. The limits of the reader for this case, such as `{"bytes": 1000}`. Without the key, the reader has the default limits. |
| `expected` | `{"Outline": [...]}` with one text for each part of the outline in a fixed form, or `{"Error": "..."}` with the name of the error and its values. |

`kits/contract/README.md` states the form of a fixture, of an expected outline and of an expected error.

The review of this change found that a fixture with only a request, a reply and a result cannot hold the scenarios "Reply that is too large" and "Bytes that are not UTF-8". A kit reads the `request` of each fixture and the `reply` of a fixture that has one. It does not read `reply_base64`.

Two fixtures are smaller than their scenarios, because a fixture of some megabytes helps no kit. The fixture of the nesting has 129 arrays, and the fixture of the part limit gives a limit of 3 parts and has 4 parts. The acceptance feature and the unit tests run the two scenarios with their full size.

A task script, `scripts/extension-fixtures.mbtx`, writes the same data into a generated MoonBit file, because a pure package has no file system in its tests. The script also refuses a file that does not have the keys of a fixture. `mise run validate` fails when the generated file is old. `.gitattributes` gets an entry with `eol=lf` for `kits/contract/**` and for the generated file, as each other generated file and its inputs have, so that a checkout on Windows gives the same bytes.

The tests are in the suite `tests/resource-extension-acceptance`, which also has the generated file. The suite `tests/resource-acceptance` starts the server and Git and runs only on native and wasm. The contract is pure, so its scenarios and its fixtures have a suite of their own that runs on the four targets. The suite runs each case. The guest kits of the change `add-extension-guest-kits` read the same files in their own test tools. One set of cases thus tests the host side and each guest side.

The plan at the start of the campaign had a WIT file as the normative description. This design changed it. The carrier is JSON over one call, a WIT file would be a second description of the same contract, and the map from WIT types to JSON would be one more thing to specify and to test. The fixtures test the bytes that go over the call. A WIT description fits a component carrier, and issue #106 holds that decision.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The strict reader refuses a reply that a later version of a kit writes with a new key. | VER-1: a new key is a new export, and the old export stays. The fixtures have the case. |
| A guest counts UTF-16 code units and gives wrong ranges for a text with a character outside the Basic Multilingual Plane. | ENC-4: the kits give the conversion, and a fixture has the case. A wrong range that is past the end of the text or outside its parent is refused. A wrong range that is inside its parent is not found. |
| The default limits are too low for a real document. | LIM-1: the limits are parameters. The error names the limit, so the user knows which value to raise. |
| JSON costs time for a large text. | ENC-1 states the cost. The benchmark of issue #106 must include a large document before a decision about the encoding. |
| The generated fixture file is different on a different system. | The script writes the text of the JSON files in the order of their names by code units, with LF line ends. `.gitattributes` fixes LF line ends for the fixtures and for the generated file. Task 4.2 runs the check on a Windows checkout with `core.autocrlf=true`, and `mise run validate` runs on Linux in CI. |
| A guest writes a reply that stops the program: a deep nesting, a lone surrogate in a message, or a range that a constructor refuses. | ENC-5, PORT-2 and OUT-1. Each case has a fixture and a test on native and wasm-gc, the two targets where the review saw the stop. |

## Open Questions

- Does a later contract version give a guest a table of line starts, so that a guest does not scan the text for lines? No function of this campaign needs it for an outline.
