# Design

## Context

See [proposal.md](proposal.md) for the motivation. The change `add-extension-contract` gives the outline request, the outline reply and the set of extensions. The change `add-extension-host` gives the declaration of an extension, the permit and the host.

Observed facts that shape the design:

- `StructureProvider` has the methods `media_type`, `extensions` and `outline` (`pkgs/resource/view/registry.mbt:21`). `outline` raises `StructureError`, which is `ParseFailed(media_type~, message~)` or `InvalidOutline(OutlineError)`.
- `ProviderRegistry::with_provider` refuses a second provider for a media type or for a file extension and keeps the first (`registry.mbt:78`).
- The Markdown provider names the file extensions `md` and `markdown` (`pkgs/okf/markdown/provider.mbt:311`).
- `load_bundle` makes a document only from a Markdown file; each other file is an asset (`pkgs/okf/bundle.mbt:46`). The checks and the scores read documents.
- The pure view function of the server uses `@markdown.default_registry()` (`pkgs/server/core/resource_view.mbt:137`). When the provider raises, the function gives a view without parts and the problem `NoOutline(reason)` (`resource_view.mbt:158`), and it runs no classifier.
- `read_resource_view` reads the text of a file with the rules of `read_document_text`, which include a limit of 2 MiB.
- The open change `add-docx-format-adapter` states that Markdown is the only stored form of a document and that a `.docx` file has no structure provider. The owner confirmed it on 2026-12-07.
- The owner decided on 2026-12-09 that only the policy root registers a structure provider, and that an extension does not replace a built-in provider. The reason is that each classifier gets the same outline, with no origin: a provider of a bundle would change the facts that a rule of the policy root counts.

## Goals / Non-Goals

**Goals:**

- A team gets an outline for a text format of its own with a declaration and a module, and with no MoonBit code.
- The outline of a Markdown file cannot change because of an extension.
- A problem with an extension has the same form in a reply as a Markdown file with an error has today.
- A request for a Markdown document costs no read and no load of an extension.

**Non-Goals:**

- Rules and scores for a file that is not Markdown.
- A format that is not text.
- A cache of outlines between requests.

## Decisions

The worked example is the repository `notes`, with this declaration and the file `releases/1.4.tnote`:

```toml
[kb.extensions.team-notes]
file = "extensions/team-notes.wasm"
structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
```

A user opens `releases/1.4.tnote` in the app, and the UI asks for its resource view.

#### View of a file of a declared format

```mermaid
sequenceDiagram
    participant UI
    participant Shell as Server shell (reads files)
    participant Pure as Pure view function
    participant Provider as Provider of team-notes
    participant Set as Set of extensions
    participant Host
    UI->>Shell: read_resource_view releases/1.4.tnote
    Shell->>Shell: read the text, find the declaration for tnote
    Shell->>Shell: permit and file checks, read the module bytes
    Shell->>Pure: text, context with the registry
    Pure->>Provider: outline(text)
    Provider->>Set: team-notes?
    Set->>Host: load (first question only)
    Host-->>Set: call port or a reason
    Provider-->>Pure: outline or StructureError
    Pure-->>Shell: view, problems
    Shell-->>UI: reply
```

The [View of a file of a declared format](#view-of-a-file-of-a-declared-format) diagram shows the two steps that the host change needs: the shell reads the bytes, because a read is asynchronous, and the pure function causes the load through the set, because the load and the call are synchronous.

### DECL-1. The key `structure` is in the declaration of the extension

One table has the module and what it is for. `pkgs/okf/packs/settings.mbt` reads the key into the declaration, with a `MediaType` and a list of file extensions in ASCII lower case. A declaration with a wrong `structure` key is not used at all, as each declaration with a problem.

The bundle scope cannot have the key, because it cannot have the table.

Alternative: a top-level table `kb.structure.<media type>` that names an extension. A media type has a slash, which is hard to write as a key, and two tables can then disagree.

### REG-1. Built-in providers first, then extensions in the order of their names

`moonrockz/resource/extension` gets a function that makes a `ProviderRegistry` from a registry of built-in providers and the structure declarations. It adds the provider of each declaration with `with_provider`, in the order of the extension names, and it turns each `RegistryError` into a typed problem. The existing rule of the registry, that the first provider wins, gives the two rules of the owner: an extension cannot take `md`, `markdown` or `text/markdown`, and the result does not depend on the order of the tables in a file.

The command and the server turn each problem into a finding of the configuration. The extension stays declared, so a classifier or a check of a later change can still use it. Only its structure provider is not registered.

### PROV-1. The provider is in the pure package and asks the set at the first outline

```mbt nocheck
pub struct ExtensionStructureProvider {
  name : ExtensionName
  media_type : @view.MediaType
  extensions : ReadOnlyArray[String]
  set : ExtensionSet
  limits : ReplyLimits
}
```

This is a proposed value, and it implements `StructureProvider`. `outline` writes the request, asks the set for the extension, calls `outline_v1` and reads the reply. It has tests on the four targets with a test double for the call port.

A provider that asks at the first outline, and not when the registry is made, is what keeps a request for a Markdown file free of a load.

### PROV-2. Each failure is `ParseFailed` with a message

| Cause | Message names |
| --- | --- |
| The set says unavailable | the extension and the reason, for example the permit `extensions.project` |
| The set has no such name | the extension |
| A call error | the extension and the cause: the export, the message of the guest, the limit |
| A refused reply | the extension and the rule of the contract or of the outline |

`ParseFailed` is the error that each caller of a provider already handles. The server gives the problem `NoOutline(reason)` for it. A new alternative of `StructureError` would force a change of each caller for no gain to the user, who reads the message.

A refused reply that breaks an outline rule is `ParseFailed` and not `InvalidOutline`. `InvalidOutline` means an error in a provider of the product. A reply of a guest is input.

### SRV-1. The context of the pure view function gets the registry

`ViewContext` gets a provider registry, with the default Markdown registry as its default. `resource_view_of` uses it in place of `@markdown.default_registry()`. The function stays pure in the meaning of its requirement: it reads no file.

The shell of the server makes the registry for a request. It reads the declarations of the workspace with the rule plan, as it does today for the classifiers of the plan. It compares the file extension of the requested path with the declarations. Only when one names it does the shell do the permit check, the file checks and the bounded read of the module.

The view of a file with a failed provider has no fact from a classifier, as today. A classifier that runs on a view without parts would give facts that a later, correct outline does not have.

### CLI-1. The command checks the declaration and never calls the provider

Each document of `kb validate` is a Markdown file of a bundle, so no document has the file extension of an extension. The command reads the declaration and reports its problems, and it reads no module for it. The specification states this, because a user who declares a provider for `tnote` can else expect findings for `releases/1.4.tnote`.

This is a limit that I found after the owner approved the wave plan, and issue #106 has it. A structure provider of an extension is useful in this campaign for the resource view. Rules and scores for other formats need a proposal for documents of other media types.

### DET-1. Equal outlines for equal texts depend on the guest

`resource/structure` has the requirement that a provider gives equal outlines for equal texts. The provider of an extension gives equal requests for equal texts, and the host gives a fixed clock and fixed random bytes. A guest that keeps state between its calls can still give different replies. The design of the host change (INST-1) states the limit, and the kits state the rule for an author.

### TEST-1. The launch scenarios run the real command in its two forms

`tests/launch-acceptance/` gets scenarios that start the server of the native form and of the wasm form of the real `mission-control` command in a folder with the example, and invoke `read_resource_view`:

- native form with the permit: the parts of the example;
- native form without the permit: no part, and the problem names the permit;
- wasm form: no part, and the problem says that the program has no host.

These are the scenarios of "Programs that have a host" of the capability `resource/extension-host`. The guest is `tests/extension-guests/team_notes`, a parser of the example format in MoonBit: the first line of a block is the title of a section, the lines after it are one paragraph, and an empty line ends the block.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A user expects rules and scores for a file of a declared format. | CLI-1: the specification, the proposal and the guide state the limit. |
| A request for a file of a declared format loads the module again each time. | Measured loads are 7 ms for a small module and 233 ms for a module with a JavaScript engine. A cache between requests is a later change, after the instance rule of the host change has a decision. |
| An extension gives an outline with correct ranges and wrong kinds or titles. | The product cannot know the format. The outline rules still hold, so no part is outside the text. |
| A text of 2 MiB makes a large request and a slow call. | The limits of the host stop the call. The message names the limit. |

## Open Questions

- Does the owner want a proposal for documents of other media types in a bundle, so that rules and scores use a structure provider of an extension? The answer does not change this change.
