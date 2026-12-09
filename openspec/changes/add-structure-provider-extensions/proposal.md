# Proposal

## Why

Mission Control gives an outline only to a Markdown file. A file of each other text format has an outline without parts, so the app shows it as one block, no classifier can give a fact about a part of it, and a comment cannot point to a part. The structure provider contract is open, and its only user outside the product code is a person who writes MoonBit.

Example: the repository `notes` has release notes in files `*.tnote`. The team has a parser for the format in Scala. With this change the team builds the parser into the extension `team-notes`, declares it as the structure provider for `tnote`, and the resource view of `releases/1.4.tnote` has the section `Fixes` and its paragraph as parts. A classifier rule of the team's rule pack can then give the fact `type: Fix` to that paragraph.

The changes `add-extension-contract` and `add-extension-host` give the call and the host. This change is the first use of an extension.

## What Changes

- The declaration of an extension can have the key `structure`, with a media type and a list of file extensions. The extension is then the structure provider of that media type.
- Only the configuration can make an extension a structure provider. A bundle and the command line cannot, because they cannot declare an extension.
- An extension cannot take the media type or a file extension of the Markdown provider, or of an extension with an earlier name. The command reports such a declaration and registers no provider for it.
- The package `moonrockz/resource/extension` gets a structure provider that asks an extension for the outline, and a function that makes a provider registry from the built-in providers and the declarations.
- The server makes the resource view of a document with the provider registry of its workspace. It reads the file of an extension only when a client asks for the view of a document whose file extension the declaration names.
- When the extension is unavailable or its call fails, the reply is a view without parts with a problem of the kind no outline, which names the extension and the reason. This is the reply that a Markdown file with an error has today.

Limits of this change, stated plainly:

- A bundle has only Markdown files as its documents (`pkgs/okf/bundle.mbt`). Thus `mission-control kb validate`, the rules and the scores do not read a file of a different format, and a structure provider of an extension has no effect on them. Its effect is in the resource view of a file, which the app shows and which a comment uses.
- The request has the text of a resource. A format that is not text, such as `.docx`, is not possible in this change. The open change `add-docx-format-adapter` keeps Markdown as the only stored form of a document, and this change does not conflict with it.

Out of scope:

- Documents of a media type that is not Markdown in a bundle, and rules and scores for them. This needs its own proposal, and the owner decides it.
- A structure provider for a format that is not text.
- A replacement of the Markdown provider by an extension.
- A command of the command line that prints the outline of a file.
- A change of how the web UI shows a file of a different format. The UI shows the parts that the reply has.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `resource/structure`: new requirements for the structure provider of an extension, for an extension that gives no outline, and for a provider registry with the providers of extensions.
- `cli/configuration`: new requirements for the structure declaration of an extension and for a declaration that names a media type or a file extension that is taken.
- `app/resource-views`: the pure view function takes the provider registry in its context; new requirements for the structure providers of a workspace and for the view of a document whose extension gives no outline.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave A, after `add-extension-host`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module `moonrockz/resource`: the package `moonrockz/resource/extension` gets the structure provider of an extension and the registry function.
- Published module `moonrockz/okf`: `pkgs/okf/packs/settings.mbt` reads the key `structure`.
- Published module `moonrockz/mission-control-cli`: the command reports a structure declaration that is not valid or that names a taken media type or file extension.
- Published module `moonrockz/mission-control-server`: the context of the pure view function gets the provider registry, and `read_resource_view` reads the file of an extension for a document that needs it.
- No change to a wire type: the reply of `read_resource_view` already has parts and problems.
- Tests: a guest for the format of the example in `tests/extension-guests/`, laws in `tests/resource-laws/`, scenarios in `tests/resource-acceptance/` and `tests/cli-acceptance/`, tests in `pkgs/server`, and launch scenarios in `tests/launch-acceptance/` that run the native form and the wasm form of the real command.
- Documents: `docs/guides/extensions.md` and the README of `pkgs/resource`.
