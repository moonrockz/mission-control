# Proposal

## Why

Mission Control has three open points in its MoonBit code: a structure provider gives the outline of a resource, a classifier gives facts about its parts, and a check gives findings. A team that writes Scala, TypeScript or Python cannot use these points today. The team must write MoonBit and build Mission Control again, or it must write Rego, which cannot parse a format and cannot use a library of the team.

Example: a team keeps its release notes in files with the extension `tnote`, in the media type `text/x-team-notes`. The team has a parser for that format in Scala. Mission Control gives each such file an outline without parts, because no structure provider names `tnote`. No rule can select a part of these files.

This change is the first of six in the campaign of issue #106. It defines the contract of a call from Mission Control to an extension: a WebAssembly module that a team builds from a different language. The other changes of the campaign need this contract before they can load an extension or call it.

## What Changes

- The module `moonrockz/resource` gets the package `moonrockz/resource/extension`. The package is pure and builds for the four targets.
- The package defines the name of an extension, with a smart constructor.
- The package defines an open call port: a caller gives the name of an export and the bytes of a request, and gets the bytes of a reply or a typed call error. A caller can ask a port if it is stopped, and why. A host and a test double implement the port.
- The package defines the eight causes of a call error: no such export, an error of the guest, a refused capability, a limit of memory, of instructions or of time, a failure of the engine, and a stop of the call port. A message of a call error has at most 1024 code points.
- The name of an export has the contract version, for example `outline_v1`. There is no handshake call.
- A request and a reply are each one JSON document in UTF-8. A value that is one of several cases has the wrapper form: `"Paragraph"` or `{"Section": {"level": 2}}`. A reply with an unknown key or a null value is refused. A reply that is nested more than 128 levels is refused before a reader that calls itself reads it. For a key that an object has two times, the last value is read. A request has U+FFFD in the place of a surrogate that is not in a pair.
- A reply that breaks an outline rule gives a typed error and does not stop the program.
- The package defines the request and the reply for an outline, version 1. The reply becomes an outline through the same rules as the outline of each structure provider of the capability `resource/structure`.
- The package reads a reply with limits for its bytes, its number of parts and its depth.
- The package defines a set of extensions. For a name, the set says that the extension is loaded, that it is unavailable with a reason, or that no extension has the name.
- The repository gets conformance fixtures in JSON under `kits/contract/v1/`. The tests of the package read them, and the guest kits of a later change read the same files.

Out of scope:

- A host that loads a WebAssembly module. The change `add-extension-host` adds it.
- A structure provider, a classifier or a check that calls an extension. The changes `add-structure-provider-extensions`, `add-classifier-extensions` and `add-check-extensions` add them, and the last two define their own requests and replies.
- A kit for a guest language. The change `add-extension-guest-kits` adds the kits.
- A description of the contract in WIT, and a call through the WebAssembly component model. The carrier in this campaign is one call with bytes. Issue #106 holds the decision about a different engine.
- A call from an extension back into Mission Control, and a network call or a model call from an extension.
- A change to the outline rules of `resource/structure`.

## Capabilities

### New Capabilities

- `resource/extensions`: the contract of a call to an extension: the names, the call port, the call errors, the encoding of a request and a reply, the request and the reply for an outline, the limits of a reply, and the set of extensions.

### Modified Capabilities

None.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave A.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module `moonrockz/resource`: one new package, `moonrockz/resource/extension`. The module gets no new dependency. No existing package of the module changes.
- New folder `kits/contract/v1/` with the conformance fixtures, and a generated MoonBit file with the same data for the tests. `mise run validate` checks that the generated file is not old.
- New task script `scripts/extension-fixtures.mbtx` and its mise task.
- Tests: laws in `tests/resource-laws/` and scenarios in `tests/resource-extension-acceptance/`.
- Documents: the README of `pkgs/resource` and `docs/guides/product-layout.md`.
- No command, no server reply and no file format on disk changes in this change.
