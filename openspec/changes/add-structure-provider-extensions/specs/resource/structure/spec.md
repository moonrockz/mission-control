# Spec Delta

## MODIFIED Requirements

### Requirement: Same text, same outline
A structure provider of the library SHALL give equal outlines for equal texts. The structure provider of an extension SHALL give the extension equal requests for equal texts, and SHALL give equal outlines for equal replies.

#### Scenario: Two calls
- **WHEN** a caller gives the same text to the Markdown provider two times
- **THEN** the two outlines are equal, with equal keys, kinds, titles and selectors

#### Scenario: Two calls of an extension with one text
- **WHEN** a caller asks the provider of `team-notes` for the outline of the same text two times, and the guest gives the same reply two times
- **THEN** the two requests have equal bytes, and the two outlines are equal, with equal keys, kinds, titles and selectors

#### Scenario: Guest that counts its calls
- **WHEN** the guest of `team-notes` adds the number of its earlier calls to the title of each section, and a caller asks the provider for the outline of the same text two times through one call port
- **THEN** the two requests have equal bytes, the two outlines have different titles, and the provider returns no error

## ADDED Requirements

### Requirement: Structure provider of an extension
The library SHALL give a structure provider for an extension, from the name of the extension, one media type, one or more file extensions and a set of extensions. WHEN a caller asks that provider for the outline of a text, the provider SHALL ask the set for the extension, SHALL call the extension with the outline request of the capability `resource/extensions`, and SHALL give the outline of the reply.

#### Scenario: Outline of a release note
- **WHEN** the extension `team-notes` is loaded, its provider names `text/x-team-notes` and `tnote`, and a caller asks the provider for the outline of the text `Fixes\nNo crash on start.`
- **THEN** the outline has the part `0`, a section with the title `Fixes` and the range 0 to 24, and the part `0.0`, a paragraph with the range 6 to 24

#### Scenario: Provider that no caller asks
- **WHEN** a caller makes the provider of `team-notes` and asks it for no outline
- **THEN** the set of extensions gets no question about `team-notes`

### Requirement: Extension that gives no outline
IF the set of extensions says that the extension of a structure provider is unavailable or that no extension has the name, the call ends with a call error, or the library refuses the reply, THEN the provider SHALL return the typed error of a structure provider that cannot read a text, with the media type and a message that names the extension and the cause, and SHALL give no outline.

#### Scenario: Extension without a permit
- **WHEN** `team-notes` is unavailable because it has no permit, and a caller asks its provider for an outline
- **THEN** the provider returns an error with the media type `text/x-team-notes` and a message that names `team-notes` and the permit

#### Scenario: Error of the guest
- **WHEN** the guest of `team-notes` reports the error `line 3: no heading` for a text
- **THEN** the provider returns an error with a message that names `team-notes` and `line 3: no heading`

#### Scenario: Reply with a range after the end of the text
- **WHEN** the reply of `team-notes` has a part with a range after the end of the text
- **THEN** the provider returns an error with a message that names `team-notes` and the outline rule, and a caller gets no part of that reply

#### Scenario: Call that reaches the time limit
- **WHEN** the call of `team-notes` ends with the cause of the time limit
- **THEN** the provider returns an error with a message that names `team-notes` and the time limit

### Requirement: Provider registry with extensions
The library SHALL make a provider registry from a registry of built-in providers and a list of structure declarations: the built-in providers first, then the provider of each declaration in the order of the extension names. IF a declaration names a media type or a file extension, in ASCII lower case, that an earlier provider names, THEN the library SHALL add no provider for that declaration, and SHALL return a typed problem that names the extension and the media type or the file extension.

#### Scenario: Markdown and one extension
- **WHEN** a caller makes a registry from the default Markdown registry and the declaration of `team-notes` for `text/x-team-notes` and `tnote`
- **THEN** the registry gives the Markdown provider for `docs/guide.md` and the provider of `team-notes` for `releases/1.4.TNOTE`

#### Scenario: Extension that names the extension of Markdown
- **WHEN** the declaration of `team-notes` names the file extension `md`
- **THEN** the registry gives the Markdown provider for `docs/guide.md`, has no provider of `team-notes`, and the caller gets a problem that names `team-notes` and `md`

#### Scenario: Two extensions for one media type
- **WHEN** the declarations of `alpha-notes` and `team-notes` each name the media type `text/x-team-notes`
- **THEN** the registry has the provider of `alpha-notes`, and the caller gets a problem that names `team-notes` and `text/x-team-notes`

### Requirement: Structure declaration of a path
The library SHALL give, for the same built-in providers, the same structure declarations and a path, the extension whose provider the registry has for the file extension of that path, and SHALL ask the set of extensions no question for this. WHEN no provider has that file extension and a refused declaration names it, the library SHALL give the typed problem of that declaration.

#### Scenario: Path of a registered declaration
- **WHEN** the declaration of `team-notes` names `tnote`, and a caller asks for the path `releases/1.4.TNOTE`
- **THEN** the library gives `team-notes`, and the set of extensions gets no question

#### Scenario: Markdown path and a declaration that names the extension of Markdown
- **WHEN** the declaration of `team-notes` names the file extensions `tnote` and `md`, and a caller asks for the path `docs/guide.md`
- **THEN** the library gives no extension and no problem

#### Scenario: Path of a refused declaration
- **WHEN** the declaration of `team-notes` names the file extensions `tnote` and `md`, and a caller asks for the path `releases/1.4.tnote`
- **THEN** the library gives no extension, and gives the problem that names `team-notes` and `md`

#### Scenario: Path that no declaration names
- **WHEN** the declaration of `team-notes` names `tnote`, and a caller asks for the path `data/table.csv`
- **THEN** the library gives no extension and no problem
