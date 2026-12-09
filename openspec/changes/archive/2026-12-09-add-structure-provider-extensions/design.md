# Design

## Context

See [proposal.md](proposal.md) for the motivation. The change `add-extension-contract` gives the outline request, the outline reply and the set of extensions. The change `add-extension-host` gives the declaration of an extension, the permit and the host.

Observed facts that shape the design:

- `StructureProvider` has the methods `media_type`, `extensions` and `outline` (`pkgs/resource/view/registry.mbt:21`). `outline` raises `StructureError`, which is `ParseFailed(media_type~, message~)` or `InvalidOutline(OutlineError)`.
- `ProviderRegistry::with_provider` refuses a second provider for a media type or for a file extension and keeps the first (`registry.mbt:78`).
- `ProviderRegistry::outline_for_workspace_path` gives an outline without parts and no error for a path that no provider has (`registry.mbt:190`). The view of such a file thus has no part and no problem.
- The Markdown provider names the file extensions `md` and `markdown` (`pkgs/okf/markdown/provider.mbt:311`).
- `load_bundle` makes a document only from a Markdown file; each other file is an asset (`pkgs/okf/bundle.mbt:46`). The checks and the scores read documents.
- The pure view function of the server uses `@markdown.default_registry()` (`pkgs/server/core/resource_view.mbt:137`). When the provider raises, the function gives a view without parts and the problem `NoOutline(reason)` (`resource_view.mbt:158`), and it runs no classifier.
- `read_resource_view` reads the text of a file with the rules of `read_document_text`, which include a limit of 2 MiB.
- The server reads the `kb` settings of a workspace only from the committed project configuration files. The command reads each layer of the configuration.
- No screen of the app opens a file that is not Markdown. The Knowledge Base walk skips each file that is not Markdown (`pkgs/server/core/knowledge.mbt:193`), the OpenSpec adapter lists only `.md` files (`pkgs/server/core/openspec_adapter.mbt:572`), and a comment document opens only from the Review reader and the Knowledge reader (`apps/web/state/comments.mbt:365`). The adversarial review of this change found this.
- The open change `add-docx-format-adapter` states that Markdown is the only stored form of a document and that a `.docx` file has no structure provider. The owner confirmed it on 2026-12-07.
- The owner decided on 2026-12-09 that only the policy root registers a structure provider, and that an extension does not replace a built-in provider. The reason is that each classifier gets the same outline, with no origin: a provider of a bundle would change the facts that a rule of the policy root counts.

## Goals / Non-Goals

**Goals:**

- A team gets an outline for a text format of its own with a declaration and a module, and with no MoonBit code, through the command `read_resource_view` of the server.
- The outline of a Markdown file cannot change because of an extension.
- A problem with an extension has the same form in a reply as a Markdown file with an error has today.
- A request for a Markdown document costs no read and no load of an extension, also when a declaration is wrong.
- Two requests for one text give equal views.

**Non-Goals:**

- A screen of the app that opens a file of a declared format. The app has no path to such a file today, and this change adds none.
- Rules and scores for a file that is not Markdown.
- A format that is not text.
- A cache of outlines between requests.

## Decisions

The worked example is the repository `notes`, with this declaration in its `mission-control.toml` and the file `releases/1.4.tnote`:

```toml
[kb.extensions.team-notes]
file = "extensions/team-notes.wasm"
structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
```

A client of the server asks for the resource view of `releases/1.4.tnote`.

#### View of a file of a declared format

```mermaid
sequenceDiagram
    participant Client
    participant Shell as Server shell (reads files)
    participant Plan as Structure plan (pure)
    participant Pure as Pure view function
    participant Provider as Provider of team-notes
    participant Set as Set of extensions (new for the request)
    participant Host
    Client->>Shell: read_resource_view releases/1.4.tnote
    Shell->>Shell: read the text and the committed declarations
    Shell->>Plan: which extension has the path?
    Plan-->>Shell: team-notes, a refusal or nothing
    Shell->>Shell: permit and file checks, read the module bytes
    Shell->>Pure: text, context with the registry
    Pure->>Provider: outline(text)
    Provider->>Set: team-notes?
    Set->>Host: load (first question only)
    Host-->>Set: call port or a reason
    Provider-->>Pure: outline or StructureError
    Pure-->>Shell: view, problems
    Shell-->>Client: reply
```

The [View of a file of a declared format](#view-of-a-file-of-a-declared-format) diagram shows the two steps that the host change needs: the shell reads the bytes, because a read is asynchronous, and the pure function causes the load through the set, because the load and the call are synchronous. The shell learns from the structure plan, and not from the set, if a request needs a module.

### DECL-1. The key `structure` is in the declaration of the extension

One table has the module and what it is for. `pkgs/okf/packs/settings.mbt` reads the key into the declaration, with a `MediaType` and a list of file extensions in ASCII lower case. A declaration with a wrong `structure` key is not used at all, as each declaration with a problem.

The bundle scope cannot have the key, because it cannot have the table.

Alternative: a top-level table `kb.structure.<media type>` that names an extension. A media type has a slash, which is hard to write as a key, and two tables can then disagree.

### DECL-2. Only a project file makes an extension a structure provider

The only caller of a structure provider of an extension is the server, and the server reads only the committed project configuration files. A `structure` key in the system file, in the user file or in the local override file can thus have no effect. The command reports such a key as a finding and makes no provider from it, and it compares only the declarations of the project files when it looks for a taken media type or file extension. The command and the server then agree on the provider of each file extension.

Without this rule a user file with `alpha-notes` for `tnote` makes the command report that `team-notes` of the project lost `tnote`, while the server gives `tnote` to `team-notes`. The adversarial review found this.

Cost: a user cannot try a structure provider with a private file. The user can try it in a branch.

### REG-1. A structure plan: built-in providers first, then extensions in the order of their names

`moonrockz/resource/extension` gets a pure value, proposed here:

```mbt nocheck
pub struct StructurePlan {
  // the declarations that get a provider, in the order of the extension names,
  // and the problem of each refused declaration
}

pub fn StructurePlan::StructurePlan(
  built_in : @view.ProviderRegistry,
  declarations : ReadOnlyArray[StructureDeclaration],
) -> StructurePlan

pub fn StructurePlan::problems(Self) -> ReadOnlyArray[StructureProblem]

pub fn StructurePlan::extension_for(Self, @resource.WorkspacePath) -> ExtensionName?

pub fn StructurePlan::refusal_for(Self, @resource.WorkspacePath) -> StructureProblem?

pub fn StructurePlan::registry(Self, ExtensionSet, ReplyLimits) -> @view.ProviderRegistry
```

The constructor takes the declarations in the order of the extension names and refuses a declaration that names a media type or a file extension of an earlier provider. It uses the lookups of the built-in registry, and it needs no set of extensions. The existing rule of the registry, that the first provider wins, gives the two rules of the owner: an extension cannot take `md`, `markdown` or `text/markdown`, and the result does not depend on the order of the tables in a file.

`extension_for` gives the extension of a path only for a declaration that the plan did not refuse. A declaration that names `tnote` and `md` is refused as a whole, so a request for `docs/guide.md` gives no extension and reads no module. An earlier form of this design compared the path with the declarations before the registry was made, and that form read the module for each Markdown file. The adversarial review found this.

`refusal_for` gives the problem of a refused declaration for a path that no provider has. The server uses it to tell the client why `releases/1.4.tnote` has no part.

`registry` makes the `ProviderRegistry` with `with_provider`. A law checks that `registry` gives the provider of an extension for a path exactly when `extension_for` gives that extension.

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

A provider that asks at the first outline, and not when the registry is made, keeps the load out of a request that calls no provider.

### PROV-2. Each failure is `ParseFailed` with a message

| Cause | Message names |
| --- | --- |
| The set says unavailable | the extension and the reason, for example the permit `extensions.project` |
| The set has no such name | the extension |
| A call error | the extension and the cause: the export, the message of the guest, the limit, the stop of the call port |
| A refused reply | the extension and the rule of the contract or of the outline |

`ParseFailed` is the error that each caller of a provider already handles. The server gives the problem `NoOutline(reason)` for it. A new alternative of `StructureError` would force a change of each caller for no gain to the user, who reads the message.

A refused reply that breaks an outline rule is `ParseFailed` and not `InvalidOutline`. `InvalidOutline` means an error in a provider of the product. A reply of a guest is input.

### SRV-1. The context of the pure view function gets the registry

`ViewContext` gets a provider registry, with the default Markdown registry as its default. `resource_view_of` uses it in place of `@markdown.default_registry()`. The function stays pure in the meaning of its requirement: it reads no file.

The shell of the server does these steps for a request:

1. It reads the structure declarations from the committed project configuration files, with the bounded reads that the rule plan already uses.
2. It makes the structure plan and asks `extension_for` for the path of the request.
3. Only when the plan gives an extension, the shell does the permit check, the file checks and the bounded read of the module. This request is the use of the extension that the capability `app/rule-views` asks a requirement to state.
4. It makes a new set of extensions for the request and the registry of the plan with that set.
5. When the plan gives no extension and `refusal_for` gives a problem, the shell adds the problem `NoOutline` with the extension and the reason to the reply, and the view has no part.

The view of a file with a failed provider has no fact from a classifier, as today. A classifier that runs on a view without parts would give facts that a later, correct outline does not have.

A `ViewContext` with a registry of this plan holds a set of extensions, and a set keeps the answer of its first question. This is a value with state, which the coding standards do not allow in a value graph. The set is the one exception that the contract change makes (SET-1), a context lives for one request, and the code review of this change checks that no context is kept between two requests.

### SRV-2. A new call port for each request

The server makes a new set of extensions, and thus a new call port, for each request for a view. The guest of the second request starts with the memory of a new instance, so a guest that keeps state gives the same reply for the same text.

Cost: each request for a file of a declared format loads the module. The measured loads are 7 ms for a small module and 233 ms for a module with a JavaScript engine. A cache of compiled modules is follow-up work in `moonrockz/extism`, which issue #106 records.

Alternative: one call port for a workspace. It is faster, and the view of a text then depends on the requests before it. The requirement "Same text, same outline" of `resource/structure` would not hold.

### CLI-1. The command checks the declaration and never calls the provider

Each document of `kb validate` is a Markdown file of a bundle, so no document has the file extension of an extension. The command reads the declaration and reports its problems, and it reads no module for it. A structure declaration is not a use of the extension in the command. The specification states this, because a user who declares a provider for `tnote` can else expect findings for `releases/1.4.tnote`.

The author found this limit after the owner approved the wave plan, and issue #106 has it. A structure provider of an extension is useful in this campaign only for the resource view command of the server. Rules and scores for other formats need a proposal for documents of other media types.

### DET-1. Equal outlines for equal texts

`resource/structure` has the requirement that a provider gives equal outlines for equal texts. The provider of an extension gives equal requests for equal texts, and the host gives a fixed clock and fixed random bytes. SRV-2 gives each request a new instance. Two requests for one text can then differ only when a call reaches the time limit in one of them. That request has a problem and no outline, and it does not have a different outline.

A caller of the library that uses one set for many outlines does not have this guarantee. The requirement "Same text, same outline" thus changes: it keeps its rule for each provider of the library, and for the provider of an extension it states what the provider itself promises, which is equal requests for equal texts and equal outlines for equal replies. A scenario shows a guest that counts its calls and gives two different outlines through one call port. The scenario "Same text and same context" of the pure view function gets the condition that each provider of the context gives equal outlines for equal texts. The first form of this design stated the limit and changed no requirement, and the adversarial review found that one kind of provider then broke a requirement that the change did not touch.

### TEST-1. The launch scenarios run the real command in its two forms

`tests/launch-acceptance/` gets scenarios that start the server of the native form and of the wasm form of the real `mission-control` command in a folder with the example, and invoke `read_resource_view`:

- native form with the permit: the parts of the example;
- native form without the permit: no part, and the problem names the permit;
- wasm form: no part, and the problem says that the program has no host.

These are the scenarios of "Programs that have a host" of the capability `resource/extension-host`. The guest is `tests/extension-guests/team_notes`, a parser of the example format in MoonBit: the first line of a block is the title of a section, the lines after it are one paragraph, and an empty line ends the block.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The change gives a server command and no screen: a user of the app sees no effect. | The proposal and the guide state it. The open question asks the owner for the next step. |
| A user expects rules and scores for a file of a declared format. | CLI-1: the specification, the proposal and the guide state the limit. |
| A request for a file of a declared format loads the module again each time. | SRV-2 states the cost and the measured loads. A cache of compiled modules is follow-up work. |
| An extension gives an outline with correct ranges and wrong kinds or titles. | The product cannot know the format. The outline rules still hold, so no part is outside the text. |
| A text of 2 MiB makes a large request and a slow call. | The limits of the host stop the call. The message names the limit. |
| A context with a set of extensions is kept between requests and gives a later request the state of an earlier one. | SRV-1: the shell makes the set for one request, a test with a guest that counts its calls fails when a context is kept, and the code review checks it. |

## Open Questions

- The app has no path to a file of a declared format. Which next step does the owner want: the Knowledge Base lists the files of each declared structure provider, a bundle accepts documents of other media types, or this change moves out of wave A until one of them has a proposal? This change keeps its place in wave A, as the owner approved it, and gives the server command.
- Does the owner want a proposal for documents of other media types in a bundle, so that rules and scores use a structure provider of an extension? The answer does not change this change.
