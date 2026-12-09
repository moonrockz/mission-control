# Proposal

## Why

Mission Control gives an outline only to a Markdown file. The resource view of a file of each other text format has no part, so no classifier can give a fact about a part of it, and a client of the server cannot ask about a part. The structure provider contract is open, and its only user outside the product code is a person who writes MoonBit.

Example: the repository `notes` has release notes in files `*.tnote`. The team has a parser for the format in Scala. With this change the team builds the parser into the extension `team-notes`, declares it as the structure provider for `tnote`, and the reply of the server command `read_resource_view` for `releases/1.4.tnote` has the section `Fixes` and its paragraph as parts. A classifier rule of the team's rule pack can then give the fact `type: Fix` to that paragraph.

The changes `add-extension-contract` and `add-extension-host` give the call and the host. This change is the first use of an extension.

This change gives a command of the server, and it gives no screen. No screen of the app opens a file that is not Markdown: the Knowledge Base, the Review reader and the comments list only Markdown files. The adversarial review found this after the owner approved the wave plan. The design has the question for the owner about the next step.

## What Changes

- The declaration of an extension can have the key `structure`, with a media type and a list of file extensions. The extension is then the structure provider of that media type.
- Only a project file can make an extension a structure provider. A bundle and the command line cannot, because they cannot declare an extension. The system file, the user file and the local override file cannot, because the server does not read them, and the command reports the key there.
- An extension cannot take the media type or a file extension of the Markdown provider, or of an extension with an earlier name. The command reports such a declaration and registers no provider for it.
- The package `moonrockz/resource/extension` gets a structure provider that asks an extension for the outline, and a structure plan that makes a provider registry from the built-in providers and the declarations and that says which extension a path needs.
- The server makes the resource view of a document with the provider registry of its workspace. It reads the file of an extension only when a client asks for the view of a document whose provider in that registry is the provider of the extension. A request for a Markdown file reads no module, also when a declaration wrongly names `md`.
- The server uses a new call port for each request for a view, so two requests for one text give equal views.
- When the extension is unavailable or its call fails, the reply is a view without parts with a problem of the kind no outline, which names the extension and the reason. This is the reply that a Markdown file with an error has today. A file whose structure declaration was refused has the same kind of problem, with the reason of the refusal.

Limits of this change, stated plainly:

- No screen of the app opens a file of a declared format. The effect of this change is in the reply of `read_resource_view`, for a client of the server.
- A bundle has only Markdown files as its documents (`pkgs/okf/bundle.mbt`). Thus `mission-control kb validate`, the rules and the scores do not read a file of a different format, and a structure provider of an extension has no effect on them.
- The request has the text of a resource. A format that is not text, such as `.docx`, is not possible in this change. The open change `add-docx-format-adapter` keeps Markdown as the only stored form of a document, and this change does not conflict with it.

Out of scope:

- Documents of a media type that is not Markdown in a bundle, and rules and scores for them. This needs its own proposal, and the owner decides it.
- A structure provider for a format that is not text.
- A replacement of the Markdown provider by an extension.
- A command of the command line that prints the outline of a file.
- A screen of the app that lists or opens a file of a declared format, and a comment on such a file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `resource/structure`: the requirement "Same text, same outline" states what the provider of an extension promises; new requirements for the structure provider of an extension, for an extension that gives no outline, for a provider registry with the providers of extensions, and for the structure declaration of a path.
- `cli/configuration`: new requirements for the structure declaration of an extension, for the files that can make an extension a structure provider, and for a declaration that names a media type or a file extension that is taken.
- `app/resource-views`: the pure view function takes the provider registry in its context, and the bounded reads include the file of an extension; new requirements for the structure providers of a workspace, for the call port of a view request, for the view of a document whose extension gives no outline, and for a document of a refused structure declaration.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave A, after `add-extension-host`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module `moonrockz/resource`: the package `moonrockz/resource/extension` gets the structure provider of an extension and the structure plan.
- Published module `moonrockz/okf`: `pkgs/okf/packs/settings.mbt` reads the key `structure`.
- Published module `moonrockz/mission-control-cli`: the command reports a structure declaration that is not valid, that is in a file that is not a project file, or that names a taken media type or file extension.
- Published module `moonrockz/mission-control-server`: the context of the pure view function gets the provider registry, and `read_resource_view` reads the file of an extension for a document that needs it.
- No change to a wire type: the reply of `read_resource_view` already has parts and problems.
- Tests: a guest for the format of the example in `tests/extension-guests/`, laws in `tests/resource-laws/`, scenarios in `tests/resource-extension-acceptance/` and `tests/cli-acceptance/`, tests in `pkgs/server`, and launch scenarios in `tests/launch-acceptance/` that run the native form and the wasm form of the real command.
- Documents: `docs/guides/extensions.md` and the README of `pkgs/resource`.
