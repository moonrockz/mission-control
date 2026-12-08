# Design

## Context

See [proposal.md](proposal.md) for the motivation and the scope.

Observed in the code at the time of this design:

- `parse_spec` (`pkgs/okf/openspec/model.mbt:280`) reads a specification line by line. A line that starts with `#` marks is a heading for it, also inside a fenced code block. Three of the 64 main specifications have such a line in the Purpose section (`rego/syntax`, `okf/rego-rules`, `cli/downloads`), and `parse_spec` drops it from the purpose. It also reads a clause line and a `FROM:` or `TO:` line in a code block (lines 434 and 406), and a `#` line with spaces before it is a heading for it (`heading`, line 158). A heading of level 3 that is not a requirement heading does not end a requirement for it: in a probe on 2026-12-07, `### Notes` after the text of the requirement `Save` was in the text of `Save`, and the scenario `Example` after it was a scenario of `Save`.
- The server has a second parser, `extract_requirements` (`pkgs/server/core/openspec_adapter.mbt:249`). It does not call `parse_spec`, it joins the lines of a requirement with a space, and it keeps no position.
- The web UI parses a third time. `split_md_sections` (`apps/web/ui/markdown_view.mbt:425`) splits at `##` headings, `render_md_section_cards` has the word `PURPOSE` in its code (line 788), and `analyze_requirement_text` (`apps/web/review/ears_view.mbt:78`) calls `@ears.parse_block` with the OpenSpec dialect only, so it does not know the project lexicon. `infer_fallback_pattern` (line 36) guesses a pattern for a sentence that does not parse.
- A pack rule selects documents with `Selector::matches`, which gives each key to `@okf.Filter::matches` on `doc.metadata()` (`pkgs/okf/packs/pack.mbt:119`, `pkgs/okf/query.mbt:21`). The metadata has the frontmatter and the fields that a profile derives. `Filter::matches` reads more than the metadata: the key `status` matches the effective status, with the default of the bundle, and the key `bundle` matches the label of the bundle of the document, or its name for a label without a qualifier. It compares text without letter case, and `Selector::matches` selects only concepts. A selector value must be text; a mapping is a parse error.
- A pack rule has one check: `Require`, `OneOf`, `Links`, `Unique`, `Section` or `Rego` (`pkgs/okf/packs/pack.mbt:223`). `RuleSource` has three cases: a profile, a YAML pack and a `.rego` file (`pkgs/okf/packs/layers.mbt:27`).
- Each method of `@okf.Profile` has a default (`pkgs/okf/profile.mbt:26`), so a new method breaks no profile.
- The `openspec` profile derives the types `Specification`, `Change`, `Design`, `Tasks` and `Spec Delta` from the path of a file. `Requirement` and `Scenario` are types of native documents (`pkgs/okf/openspec/types.mbt:226`).
- `moonrockz/mdc` gives a tree with source positions (`Document::source_range`, `Document::body_offset`), and `@mdc.parse` raises a typed error for a frontmatter block that is not valid. A probe on `main` gave these facts. With the default `strict=true`, a table is a paragraph, and with `strict=false` it is a table (`ExtTable`). A heading in a block quote or in a list item is a block of that container: for the text `> preface`, `>`, `> ## Quoted`, `> body`, an empty line and `outside`, the quote has the range 2 to 30, the heading 14 to 23, and the paragraph `outside` 32 to 39. A list item is not a block: the children of a list are the blocks of its items, and the range of a list can end before a later block of an item. A text with only a frontmatter block has no block.
- `moonrockz/ears` gives the source range of each sentence. It gives each role of a sentence as text, with no range. Its errors have a position in the sentence, so the parser knows the offsets. That the parser can also give a range for each role is an assumption; task 3.1 checks it first. For `WHEN a score is below the floor, the gate SHALL fail.`, the library gives the trigger `a score is below the floor` without its keyword, the determiner `the` and the system `gate` as two values, and the response `fail.` with the period. It gives the text of a role with each run of white space as one space, and it gives `negated` apart from the verb `SHALL`. The project lexicon changes the typed result and not the words: with the OpenSpec dialect, `The store SHALL save.` has the subject `Determined(opener="The", system="store")`, and with the lexicon `systems: [The store]` it has `Noun("The store")` (a probe on 2026-12-07). For `It` in `The store SHALL list files. It SHALL sort them by path.`, the library gives the resolved system `store`.
- `moonrockz/okf` does not depend on `moonrockz/resource`. `moonrockz/resource` depends on `moonrockz/rdf`. `scripts/publish.mbtx` publishes `moonrockz/resource` before `moonrockz/okf`.
- The server builds no rule plan. Only `kb validate` does (`apps/cli/command/validate.mbt:530`), with the settings of the CLI. The server does not read `openspec/ears.yaml` at this time. `pkgs/server/core` imports no package for files, and `read_document` (`pkgs/server/comments_documents.mbt:150`) is the bounded read of a file of the workspace: it gives the text, or `NotThere`, `Outside`, `Large` or `Unreadable`. The `openspec` profile already tells a lexicon file that is absent from one that is not valid, and it parses without a lexicon that is not valid (`pkgs/okf/openspec/ears.mbt:40`).
- The rule layers have a fixed order: the policy root, then the bundle layer of the bundle, then the command line. `LayerOrigin` has its cases in this order, "from the broadest to the most specific" (`pkgs/okf/packs/layers.mbt:2`). `RulePlan::merge` adds the built-in rule sets and the sources of the configuration with the layer `PolicyRoot` (lines 501 and 504), and then applies the layers in the order of the caller (line 521). `kb validate` makes one plan for each bundle and gives `[layer, command_line]` (`apps/cli/command/validate.mbt:609`). The stricter-only test is the same for the two lower layers (`layers.mbt:446`, `:468`). A bundle layer has no layer of a parent bundle above it.
- `overridable` has three forms: the key `overridable: true` of a pack rule (`pkgs/okf/packs/pack.mbt:566`, `:697`), the annotation `custom.okf.overridable` of a Rego rule (`pkgs/okf/packs/rego_policy.mbt:322`), and the list `kb.overridable` of the configuration (`apps/cli/settings/settings.mbt:78`), which is a field of `PolicyLayer` and marks a rule by its name, also a rule in profile code (`layers.mbt:43`, `:353`). Only the policy root gives it: the merge ignores the key in a pack of a lower layer (`layers.mbt:400`, `:420`), and a bundle layer with the key gets the finding "is not a setting" (`settings.mbt:146`).
- A rule with `replaces` turns off an active rule of a layer above it, with no test for `overridable` (`layers.mbt:332`).
- `Document::metadata` gives the written metadata of the frontmatter or, for a document without frontmatter, the metadata that a profile derives, and `Document::is_derived` tells which of the two it is (`pkgs/okf/document.mbt:179`, `:189`). The loader derives metadata only for a document without a frontmatter block (`pkgs/okf/bundle.mbt:56`), so one document never has written fields and derived fields together.
- The one `ProfileSource` of the product is the built-in `openspec` profile (`apps/cli/command/validate.mbt:260`).
- `@rdf.Dataset` is a set of quads, and a quad has a graph name (`pkgs/rdf/dataset.mbt:19`). `Dataset::merge` is a set union (line 79).
- Identifiers are URNs of the form `urn:mc:<kind>:<id>`. The base IRI of a file of a workspace is `https://mission-control.local/files/workspace/` (`pkgs/server/core/dictionary_walk.mbt:57`). A comment uses fragments for its parts, such as `<comment>#body`, and no blank node (`pkgs/resource/dataset.mbt:119`).
- Only a comment makes a binding (`pkgs/server/comments.mbt`). `read_document_text` gives the text and the fingerprint of a file in the workspace tree, through `command_document` (`pkgs/server/comments_documents.mbt:186`). A document from a mount outside the workspace tree has no text command and no comments (`MountedDocument`, `apps/web/state/comments.mbt:61`), and `Location` of `moonrockz/resource` has only the case `InWorkspace`.

Observed in the web UI of v0.10.0, after the change `rename-notes-to-comments`:

- Review and the Knowledge Base reader have the modes Structured, Preview and Source. One renderer draws the section cards of the two readers: `render_md_structured` and `render_md_section_cards` (`apps/web/ui/markdown_view.mbt:823`, `:712`). The tag `PURPOSE` thus shows in the two readers, for each document. The requirement cards are only in Review (`render_structured_spec_requirements`, `apps/web/review/ears_view.mbt:423`), from the `requirements` of the document payload. `split_md_sections` makes a card only for a section that has a block (line 439). In Review, `split_spec_narrative_sections` (line 481) removes each requirements section with each line of it, so text between the heading of that section and its first requirement does not show.
- The renderer is a parser of lines. Each block has the span of its lines (`MdLineSpan`), and a section card has the line of its heading (`MdSection.title_line`).
- Each section card and each requirement card has an add-comment control and can hold the inline composer. The model holds the open composer as `CardComposer(document, card id)` (`apps/web/state/comment_drafts.mbt:38`). The card id is text: `<prefix>-card-<index>` for a section card and `requirement-<index>` for a requirement card.
- A thread on a range has a mark in Structured and Preview: a highlight or a pin in the block whose line span holds the line where the range starts, or a pin on the title of the card (`place_block_marks`, `title_marks`, `apps/web/ui/prose_marks.mbt:138`, `:189`). A requirement card and the task list get no mark, and a scenario of `app/comments` requires that.
- The marks show only when the lines that the view draws are equal to the lines of the `read_document_text` reply (`prose_marks_of`, `apps/web/state/comments.mbt:586`). The UI asks for that text when the Source view shows the document, or when a thread of the document is on a range (`ensure_open_document_text`, line 800). It drops the text at each new load of the workspace (`IntentListed`, `KnowledgeListed`) and after a refused write. It keeps the text and not the fingerprint of the reply; `@text.fingerprint` gives the fingerprint of a text.
- The inspector takes a list of panels (`PerspectiveView.inspector : ReadOnlyArray[DockPanel]`), and the comments of the open document are in its `Comments` tab.

The worked example in this design is the spec delta `openspec/changes/add-thing/specs/app/gates/spec.md`, with `LF` line ends:

```markdown
# Spec Delta

## ADDED Requirements

### Requirement: Score floor
WHEN a score is below the floor, the gate SHALL fail.

#### Scenario: Low score
- **WHEN** a score is 80 and the floor is 95
- **THEN** the gate fails
```

Ana opens it in the Structured mode of Review. The design follows the text to the card that she sees. Ben opens `docs/guide.md`, which has a section `Purpose`, in the Knowledge Base reader.

## Goals / Non-Goals

**Goals:**

- One place finds the parts of a document, and each other place refers to them.
- A team names the parts of its documents in a rule pack, with no MoonBit code.
- A layer cannot make a rule of a higher layer weaker with a classifier of a rule source, unless the owner of that rule permits it (TRUST-1). A profile of the product is not such a classifier (decision of the owner of 2026-12-08, TRUST-1).
- The answer to "is this sentence EARS, and which words have which role" is made one time for the UI, with the project lexicon, and the UI shows that answer. The projection of OSP-2 parses the same text again with the same dialects, because the facts do not hold the typed EARS model.
- The decisions are in pure code that tests run on four targets without I/O.

**Non-Goals:**

- The proposal lists the scope. This design adds three limits: it keeps no cache and no index of views, it gives no stable identity to a part across two texts, and it does not change what `@okf` means by the type of a document.

## Decisions

### STR-1. One structure provider for each media type owns the parts

A structure provider reads the text of a resource and gives its outline. `moonrockz/resource/view` has the contract and a registry:

```moonbit
/// Finds the parts of the resources of one media type.
pub(open) trait StructureProvider {
  fn media_type(Self) -> MediaType
  fn extensions(Self) -> ReadOnlyArray[String]
  fn outline(Self, @text.DocumentText) -> Outline raise StructureError
}
```

The registry holds at most one provider for a media type and finds the provider of a path by its extension, in ASCII lower case, as the search for moved files does. It also refuses a provider that names an extension, in ASCII lower case, that a provider of the registry already names, with a typed error that names the extension. Without this rule, two media types that both name `md` give two answers for `guide.MD`, and two hosts can choose two different outlines for one path. A resource without a provider gets an outline without parts and no error, because facts about the full resource are still useful and a later change gives a score to each resource.

Classifiers and scorers get the outline and cannot change it. They add facts and findings.

Alternative: each classifier finds its own parts. This is the current state: three parsers and three results. Alternative: a "shape" for each kind of document that lists its parts. The outline and the classifier rules already say this, so a shape is a second place for the same knowledge.

### STR-2. An outline is an ordered tree, and a key is a place in it

```moonbit
/// The parts of one resource, as its provider found them.
pub struct Outline {
  priv text_length : Int             // code points of the text; each range ends at or before it
  priv parts : ReadOnlyArray[Part]
}

/// One part: a section, a paragraph, a list item, a table.
pub struct Part {
  priv key : PartKey        // place in this outline, such as 0.0.0
  priv kind : PartKind      // Section(level~), Heading(level~), Paragraph, List, ListItem, Table, CodeBlock, Quote, Custom(name)
  priv title : String?      // only for a section
  priv selector : Selector
  priv parts : ReadOnlyArray[Part]
}
```

The outline of the worked example:

| Key | Kind | Title | Range |
| --- | --- | --- | --- |
| `0` | section, level 1 | `Spec Delta` | 0 to the end |
| `0.0` | section, level 2 | `ADDED Requirements` | 14 to the end |
| `0.0.0` | section, level 3 | `Requirement: Score floor` | 37 to the end |
| `0.0.0.0` | paragraph | | 66 to 119 |
| `0.0.0.1` | section, level 4 | `Scenario: Low score` | 121 to the end |
| `0.0.0.1.0` | list | | 146 to 216 |
| `0.0.0.1.0.0` | list item | | 148 to 190, the `WHEN` item without its marker |
| `0.0.0.1.0.0.0` | paragraph | | 148 to 190 |
| `0.0.0.1.0.1` | list item | | 193 to 216, the `THEN` item without its marker |
| `0.0.0.1.0.1.0` | paragraph | | 193 to 216 |

The text has 217 code points, so "the end" is 217. These ranges, and each other value of the worked example in this design and in the spec deltas, come from a run of the code of `main` on this text (task 6.4).

A `PartKey` is the index of the part at each level. It has a total order, which is the order of the text. It is not an identity: a new paragraph before `0.0.0.0` moves each key after it. A key is thus valid only together with the fingerprint of the text (VIEW-1). The `Outline` constructor takes the length of the text in code points. It refuses parts whose ranges are not nested and in order, and a range that ends after the end of the text, so each consumer can rely on that. A valid fingerprint and nested ranges do not give the second limit: for the text `x`, one root part at 0 to 2 is nested and in order. The UI makes the outline of a reply with the length of the text of its pair (UI-2).

`outline.digest()` gives an `OutlineDigest`: a fingerprint of the key, the kind, the title and the selector of each part, in the order of the outline. A classification holds the digest of the outline that its part keys are about (FACT-3).

Not each character of a text is in a part. The frontmatter block is in no part, and the white space between two parts is in no part. An outline can have no part: a text with only a frontmatter block, and an empty text, have such an outline.

Alternative: a key from the heading text, such as `added-requirements/score-floor`. Two sections with one title then have one key, and a paragraph has no text for a key.

### STR-3. The selector of a part is an open union

Confirmed by the owner on 2026-12-07.

```moonbit
/// Where a part is in its resource.
pub(all) enum Selector {
  TextSpan(@text.TextRange)              // code points of the text of the resource
  Scheme(SelectorScheme, String)         // a value that only its provider reads
}
```

Markdown uses `TextSpan`, in the same units and the same text as a comment on a range (`document_text`, code points). A format with no text positions keeps its own selector, for example `office.selector/1` with `/docx/body/p[1]`. The library compares and keeps a `Scheme` value and does not read it. The JSON form uses the union encoding rule of `CODING_STANDARDS.md`.

Alternative: only text ranges. Each later format must then convert to text before it can have parts. Alternative: the W3C selector list of a comment, with a quote. A part does not need to find its text again after an edit, because a view belongs to one text.

### STR-4. The Markdown provider reads the `moonrockz/mdc` tree, and no other tree is stored

Confirmed by the owner on 2026-12-07.

The Markdown provider is in `moonrockz/okf`, in a new package, because `moonrockz/okf` already depends on `moonrockz/mdc` and `moonrockz/resource` must stay without it. It parses the text with `@mdc.parse` and the option `strict=false`, so that a table is a table (Context), and makes:

- a section for each heading that is a direct child of the document. The section ends before the next such heading of the same level or of a higher level, or at the end of the text. A section inside a section is its part;
- a part of the kind heading, with no section and no title, for a heading in a block quote or in a list item. It is a part of that quote or list item;
- a part for each paragraph, list, list item, table, code block and block quote. The blocks of a quote and of a list item are its parts;
- a list item for each child of a list in the tree, which is one block or one group of blocks. Its range is from the start of its first block to the end of its last block, so it does not have the list marker;
- no part for each other block: an HTML block, a thematic break, a link reference definition, a math block and a footnote definition. Such a block has no part of its own, and the range of the section that holds it still holds its characters;
- no part for the frontmatter block, but ranges that count its characters, so a range is a range of the text of the file.

The range of a part that has parts is the smallest range that holds its own source range and the ranges of its parts. Without this rule, a list whose source range ends before a later block of an item breaks the rule of the `Outline` constructor (Context).

The owner decided the rule for a heading in a quote or in a list item on 2026-12-07. With a section for each heading, the quote of the Context has a section from 14 to the end of the text. The quote ends at 30, so the section is not in the quote and the quote is not in the section, and no valid outline exists.

The title of a section is the source text of its heading, with its backticks, because the name of an OpenSpec requirement keeps them.

A line with `#` marks in a code block is code. This is different from `parse_spec` (OSP-2).

There is no content model of our own between a format and the outline. The Markdown tree is the neutral tree: a format adapter, such as the one of `add-docx-format-adapter`, converts a document to Markdown, and the Markdown provider reads the result. A format that must keep its own tree writes its own provider with `Scheme` selectors.

Alternative: a stored document model like a Docling document. It needs a schema, a migration for each change of it, and a converter for each format in the two directions, and nothing reads it at this time.

### FACT-1. A fact is a statement about the resource, a part or a range

```moonbit
/// What a fact or a finding is about.
pub(all) enum Target {
  Whole                             // the resource
  Part(PartKey)
  Within(PartKey, @text.TextRange)  // a range inside a part
}
```

A fact has a target, a key and a value. In the worked example:

| Target | Key | Value | From |
| --- | --- | --- | --- |
| `Whole` | `type` | `Spec Delta` | the metadata that the profile derives |
| `Part(0.0)` | `type` | `Delta Section` | a classifier rule |
| `Part(0.0)` | `operation` | `ADDED` | a classifier rule |
| `Part(0.0.0)` | `type` | `Requirement` | a classifier rule |
| `Part(0.0.0)` | `name` | `Score floor` | a classifier rule |
| `Part(0.0.0)` | `ears-pattern` | `event-driven` | the EARS classifier |
| `Within(0.0.0.0, 66 to 119)` | `ears-pattern` | `event-driven` | the EARS classifier |
| `Within(0.0.0.0, 66 to 97)` | `ears-role` | `trigger` | the EARS classifier |
| `Within(0.0.0.0, 99 to 107)` | `ears-role` | `system` | the EARS classifier |
| `Within(0.0.0.0, 108 to 113)` | `ears-role` | `modal` | the EARS classifier |
| `Within(0.0.0.0, 114 to 119)` | `ears-role` | `response` | the EARS classifier |
| `Part(0.0.0.1)` | `type` | `Scenario` | a classifier rule |
| `Part(0.0.0.1.0.0)` | `type` | `Clause` | the clause classifier |
| `Part(0.0.0.1.0.0)` | `keyword` | `WHEN` | the clause classifier |
| `Within(0.0.0.1.0.0, 157 to 190)` | `clause-role` | `text` | the clause classifier |

Each fact of this table has the origin `BuiltIn` (TRUST-1): the profile derives the type of the document, and the other facts are from the classifiers of the profile.

The EARS roles and the text of a clause are applied instances of `Within`, and not special cases in the model. A range of `Within` is in code points of the text of the resource and must be inside the range of its part. A later change uses the same three targets for a finding.

Alternative: facts only about parts, and a part for each sentence. The provider must then know EARS, and STR-1 says that a provider knows only its format.

### FACT-2. The vocabulary is mechanical

Each fact is one RDF statement, with no blank node:

- The IRI of a target is the IRI of the subject (VIEW-2), with `#part=<key>` for a part and `#part=<key>&char=<start>,<end>` for a range. This follows the fragments of a comment.
- A key `k` has the predicate `urn:mc:fact:<k>`, with `k` in percent encoding. The value is a plain literal.
- The key `type` is `rdf:type`, and the object is `urn:mc:type:<name>`, with the name in percent encoding: `urn:mc:type:Spec%20Delta`.

Example: `<urn:mc:res:01jf2k…#part=0.0.0> <urn:mc:fact:name> "Score floor"`.

A pack author writes plain names, as in `select: { type: Decision }` at this time, and never an IRI. Type names stay one flat set, as the types of `@okf` are. The other changes of this campaign refer to these rules as the classification vocabulary of `add-resource-read-model`.

Alternative: IRIs below `https://mission-control.local/`. That base is for things in a workspace (files and local dictionary concepts). The vocabulary is the same in each workspace, and the `urn:mc:` family already names the things that Mission Control defines. Alternative: a namespace for each pack. Two packs then cannot refer to one type, and a selector must know the pack of each name.

### FACT-3. A classification is a wrapper, and its merge is a set union

```moonbit
/// The facts about one text of one resource. The dataset inside can change later.
pub struct Classification {
  priv subject : Subject
  priv fingerprint : @text.Fingerprint  // the text that the part keys and the ranges are about
  priv outline : OutlineDigest          // the outline that the part keys are about
  priv statements : @rdf.Dataset
  priv asserted : @rdf.Dataset          // the statements about the full resource that are not from the metadata
}
```

`Classification::empty(subject, fingerprint, outline)` and `merge` make a commutative, idempotent monoid for one subject, one fingerprint and one outline digest. A merge of two subjects, of two fingerprints or of two outline digests is a typed error, and the laws apply to one fingerprint and one outline. The wrapper keeps the dataset private, so a later change can add an index without a change for the callers.

The fingerprint is necessary because a part key is a place in one text (STR-2). Without it, the fact `type: Note` about the part `0.0` of a text is, after a new paragraph before that part, a fact about the new paragraph, and a merge accepts it. The constructor of a view also refuses a classification of a different subject or fingerprint (VIEW-1).

The outline digest is necessary for the same reason. Two registries can each have a different Markdown provider. For the text `A`, an empty line and `B`, one provider can give the key `0` to `A`, and a second provider can give it to `B`. The two outlines are valid, so a fact about `Part(0)` from the first view fits the second view and shows on the wrong paragraph. With the digest, the merge and the constructor of a view refuse it. Cost: a classification that has only facts about the full resource, which need no outline, is also refused for a different outline. No caller of this change merges classifications of two outlines.

#### Facts from the metadata and asserted facts

A selector must tell the facts from the metadata of a document from the facts about the full resource that a classifier or a caller asserts (RULE-1). The dataset cannot always do that. A profile can derive the field `bundle: design` for a document, with the origin `BuiltIn`, and a caller can give the fact `bundle: design` about the full resource, also with the origin `BuiltIn`. The two are one quad, and the set union keeps one.

The classification thus also holds the set of asserted statements: each statement about the full resource that a classifier or a caller gave, in the graph of its origin. Each asserted statement is also in `statements`, so the queries and `origins_of` do not change. A statement from the metadata is only in `statements`. The view builder takes the facts from the metadata apart from the other facts of the caller. `merge` makes the union of each of the two sets, and `trusted_by` filters the two sets with one rule, so the laws do not change. `view.asserted_values(key)` gives the values of a key in the asserted facts about the full resource. In the example, the asserted set has the fact of the caller. A document with only the derived field has an empty asserted set.

Each statement is in the named graph of its origin (TRUST-1), and no statement is in the default graph. The merge is still the set union of the quads, so the laws do not change.

### VIEW-1. The resource view is the one read model

```moonbit
/// The one read model: parts and facts, for one text of the resource.
pub struct ResourceView {
  priv subject : Subject
  priv fingerprint : @text.Fingerprint  // the text it was made from
  priv outline : Outline
  priv classification : Classification
}
```

The identity of a view is the subject and the fingerprint. `view.is_current(fingerprint)` tells a caller that has a text if the view is about that text. The constructor refuses a fact about a part that the outline does not have, a range outside its part, and a classification whose subject, fingerprint or outline digest is not that of the view (FACT-3).

The identity says which text of which resource a view is about. It does not say that two views have the same facts. The facts of a view depend on the text and on its context: the metadata, which a profile can derive from the path of the document, the facts of the caller, and the classifiers with their origins. Two callers with a different context, such as `kb validate` with the packs of a team and the server of this change, give two views with one identity and different facts. "Equal inputs give equal views" thus means an equal subject, an equal text and an equal context.

The helpers are the read path for each consumer: `view.parts_with(type_="Requirement")`, `view.value_of(target, key)`, `view.ranges_in(part_key, key="ears-role")`. A consumer does not read the dataset. A query gives a fact one time, also when the fact has two origins. `view.origins_of(target, key, value)` gives the origins of a fact, and `view.trusted_by(origin)` gives the view that a layer trusts, with only the origins that the layer trusts (TRUST-1). A rule and a classifier read only such a view.

The view keeps no copy of the text. A consumer that needs the words of a part gives the text, as `SpecModel::of_view(view, text, dialects?)` does (OSP-2).

A view is made for each read and is not stored. The cost is one parse of the document for each request. A document is at most 2 MiB (SRV-1).

#### From text to view

```mermaid
flowchart LR
  T[Text of the document] --> P[Structure provider]
  P --> O[Outline]
  M[Frontmatter and derived metadata] --> W[Facts about the full resource]
  O --> C1[Classifier rules of packs]
  W --> C1
  C1 --> C2[Classifiers in code]
  C2 --> V[Resource view]
  O --> V
  T --> F[Fingerprint]
  F --> V
```

### VIEW-2. The subject of a view is bound or unbound

```moonbit
/// What a view is about.
pub(all) enum Subject {
  Bound(id~ : ResourceId, at~ : Location)  // has a binding; stable across a move
  Unbound(at~ : Location)                  // named by where it is now
}
```

A read never makes a binding (ID-4 of the archived change `add-resource-notes`, and the requirement `Read-only binding resolution and deferred repair writes` of `resource/identity`). A document without a comment thus has an unbound subject. Its IRI is `https://mission-control.local/files/workspace/<path>`, the base that the dictionary already uses for a file of a workspace. A bound subject has the IRI of its `ResourceId`.

Only a bound subject can enter a store. This change has no store of facts, so the rule is a limit for a later change: a function that writes a view takes `view.resource_id()`, which is `None` for an unbound subject.

Cost: the IRIs of the facts of a document change when the document gets its first comment. Nothing keeps them, so nothing breaks.

A subject has a `Location`, and a `Location` is a file of the workspace tree. A document of a mount thus has no subject and no view in this change (UI-5).

Alternative: make a binding for each document that is read. A user who only opens a workspace then gets a changed working tree.

### CLS-1. Three tiers of classifiers, in a fixed order

```moonbit
/// Adds facts about a resource and its parts.
pub(open) trait Classifier {
  fn name(Self) -> String
  fn classify(Self, ClassifierInput) -> ReadOnlyArray[Fact]
}
```

`ClassifierInput` has the subject, the text, the outline and the facts so far that the origin of the classifier trusts (TRUST-1). It is a concrete struct with readers, and it has one operation that makes a copy:

```moonbit
/// A copy with the same subject, text and outline, and each fact except the facts of `key`.
/// The input does not change.
pub fn ClassifierInput::without_key(self : ClassifierInput, key : FactKey) -> ClassifierInput
```

`input.asserted_values(key)` gives the values of a key in the asserted facts about the full resource so far (FACT-3), with only the facts that the origin of the classifier trusts. The key `in` of a classifier rule reads it (RULE-1), so a classifier rule tells a derived field from an equal fact that an earlier classifier asserts, before the view is complete. `without_key` also removes the key from this lookup.

A wrapper in a different package can thus remove the facts of a reserved key and give the copy to a classifier that it does not change. `add-rego-classifier-tier` hides the `classifier-problem` facts from each classifier in this way. A `Fact` is a target, a key and a value, with no origin. The tiers are the three cases of `RuleSource`: a classifier rule in a YAML pack, a Rego policy, and MoonBit code. This change has the first and the third. `add-rego-classifier-tier` adds the second.

The view builder runs the classifiers in one pass, in the order of the rule layers and, in a source, in the order of the source. The caller gives one origin for each classifier. The view builder gives that origin to each fact of the classifier, and it gives the classifier only those facts of the caller and of the classifiers before it that the origin trusts. A classifier of the policy root thus does not see a fact of a bundle layer, and a classifier of that bundle layer sees the facts of the policy root. There is no second pass, so the result does not depend on a fixed point, and the same subject, text and context give the same view (VIEW-1).

`@okf.Profile` gets a method `classifiers` with the default "none". A classifier rule of a bundle layer applies only to the documents of that bundle, as a rule of a bundle layer does. Its facts count only for the rules of that bundle layer and of the command line (TRUST-1).

### CLS-2. A classifier rule in a pack is a pattern and its facts

```yaml
classify:
  - name: openspec-requirement
    in: { type: Spec Delta }
    match: { kind: section, level: 3, title: "Requirement:{name}" }
    assert: { type: Requirement, name: "{name}" }
```

- `match` has `kind`, `level`, `title` (a template for the title of a section), `text` (a template for the source text of a part) and `inside` (facts of an ancestor part).
- A template is literal text with captures in braces. A capture has no white space at its start and its end, and the shortest match wins. `ignore-case: true` compares without letter case.
- `where` gives the allowed values of a capture. `in` is a selector for documents.
- `assert` gives the facts. An empty capture gives no fact for its key, so `### Requirement:` has a type and no name.

In the worked example, `Requirement:{name}` reads the title `Requirement: Score floor`, and the part `0.0.0` gets `type: Requirement` and `name: Score floor`.

A classifier rule in a pack gives facts about parts only. The type of a full document stays with the frontmatter and with `derive_metadata`, because `@okf` uses that type for registers, indexes and the meaning of "concept".

Alternative: regular expressions. The repository has a regular expression engine only in the builtins of `moonrockz/rego` (`pkgs/rego/builtins/regex.mbt`). A template with named captures says what the OpenSpec headings need, and a pack author can read it. A rule that needs a regular expression uses the Rego tier of `add-rego-classifier-tier`.

### CLS-3. The EARS classifier is code, and it puts the roles on the source text

The EARS classifier is in `moonrockz/okf`. A profile gives it the ranges of requirement text and the dialects. For each sentence it gives a `Within` fact with `ears-pattern` or `ears-problem`, and for each role of a sentence that parses a `Within` fact with `ears-role`. It gives the part one `ears-pattern` fact for the badge: `complex` when a sentence is complex, else the first pattern that is not ubiquitous, else `ubiquitous`. This is the rule that `analyze_requirement_text` of the web UI has at this time.

Two things make this more than a call to `@ears.parse_block`:

- `moonrockz/ears` must give the range of each role. This change adds that to the parsed requirement (`ears/parsing`). The range of a precondition, of the trigger and of the feature starts at the keyword of its clause, and the range of the system starts at its determiner, because these are the words that the UI highlights as one clause. The range of the response has its final period, as the text of the response has (Context). For a pronoun as the system, such as `It` in `The store SHALL list files. It SHALL sort them by path.`, the range of the system is the written pronoun, and the library gives the resolved system `store` apart from it.
- `parse_spec` removes list markers and `**` marks before it parses (`ears_line`). The classifier does the same, and it keeps a map from each character of the cleaned text to its place in the text of the document. A role range is then a range of the source text, and the UI can highlight the words in the document.

The names of the problems are the cases of `@ears.ParseError` in kebab case. With the OpenSpec dialect, `Score floors are good.` gives `expected-system`, and `The gate is ready.` gives `missing-shall`.

### RULE-1. A rule keeps its document keys, and it can select parts by facts

The owner decided the document part of a selector on 2026-12-07. The keys that select documents (`type`, `status`, `tag`, `bundle`, and each other key as a field) keep the behavior of `Filter::matches`: the effective status with the default of the bundle, the name of a bundle without its qualifier, text without letter case, and concepts only (Context). The code path for these keys does not change.

A document also matches such a key when a fact about the full resource, which the rule counts (TRUST-1) and which is not from the metadata of the document, has that key and value. `Filter::matches` already reads the metadata, so a fact from the metadata adds no match. A frontmatter field with the name `bundle` or `tag` thus does not put a document into a bundle or give it a tag. `moonrockz/okf` makes the facts from the metadata in one function and gives them to the view builder apart from the other facts, so the fact path reads only the asserted facts of the view (`view.asserted_values`, FACT-3). A derived field and an equal fact of a caller thus stay two things.

The law: with no fact about a full resource other than the facts from the metadata, the documents of a selector are the documents of `Filter::matches`. This is the state of each pack of `main`, and of this change: a classifier rule in a pack gives facts about parts only (CLS-2), and no built-in classifier gives a fact about a full resource. The fact path is for a classifier in code, for a fact of the caller, and for the Rego tier.

The key `in` of a classifier rule is a selector for documents. It follows the same two rules, with the facts that the origin of the classifier rule trusts. Its fact path reads `input.asserted_values`, because the view is not complete when the classifier runs (CLS-1). It gets the same document and bundle as the selector of a rule, so its key `status` matches the effective status with the status default of the bundle, and its key `bundle` matches the label of the bundle.

An earlier version of this design selected documents only by the facts from the metadata. Those facts do not have the effective status and the label of the bundle, so a concept without a written status in a bundle with the default `stable` lost the match of `status: stable`.

A new key, `part`, with a mapping of facts, selects parts:

```yaml
- name: requirement-needs-scenario
  select: { type: Spec Delta, part: { type: Requirement } }
  parts: { of: { type: Scenario } }
```

The new check `parts` counts the parts inside a target that have the given facts, with `min` and `max` as the `links` check has them. It works for a document and for a part. A rule with a part selector and a check that cannot read a part is a parse error. In this change only `parts` can read a part.

A finding for a part has the key of the part and, for a part with a text range, the line where the part starts. A part with a selector in a named scheme has no line, because the library does not read that selector (STR-3), and its key still names the target. Two selected parts can start on one line, such as a list and its first item, so a reader of findings, such as the score of `score-resources-from-facts`, uses the key and not the line. `Finding` and `Issue` of `moonrockz/okf` get the field `part : PartKey?`. The output of `kb validate` prints the line as now.

The other inputs of a check do not change. The check `links` reads the link graph of the bundle, finds each destination document and matches `links.to` with `Filter::matches` on that document, its effective status and its bundle, as on `main`. In this change `links.to` reads no fact, so no view of a destination document is necessary. A later change that lets `links.to` read facts says which view of the destination gives them.

The part selector and the checks of a rule read the facts that the rule counts (TRUST-1). The rule of the example is in a pack of the policy root, so it counts the `Requirement` and `Scenario` facts of the `openspec` profile, and it does not count a `Scenario` fact from a classifier rule of a bundle.

`part` with a text value stays a frontmatter field, so no current pack changes.

Alternative: a flat selector, `select: { type: Requirement }`, for documents and parts. `Requirement` is also the type of a native document, so one rule then gets two kinds of targets, and the pack parser cannot tell which checks are valid for it. The record of the design conversation has an example in this flat form, with the remark that the pack form was not designed.

### TRUST-1. A fact has the layer of its origin, and a rule trusts its own layer and the layers above it

Decided by the owner on 2026-12-07.

The owner decided earlier that a bundle can make a rule stricter, and can make it weaker only when the configuration permits it (`Stricter-only layers` of `cli/configuration`). A classifier rule in a bundle layer is a way around that decision.

Example. A pack of the policy root has this rule, and the `openspec` profile gives the `Requirement` parts:

```yaml
rules:
  - name: requirement-needs-scenario
    severity: error
    select: { part: { type: Requirement } }
    parts: { of: { type: Scenario }, min: 1 }
```

The bundle `team-x` uses a pack with this classifier rule:

```yaml
classify:
  - name: each-list-is-a-scenario
    match: { kind: list, inside: { type: Requirement } }
    assert: { type: Scenario }
```

If each rule counts each fact, each requirement of `team-x` that has a list passes the rule of the policy root with no scenario. The configuration did not permit that: the same bundle gets a `rule-override-refused` finding when it sets `disable` for the rule.

#### The origin of a fact

```moonbit
/// Who states a fact.
pub(all) enum FactOrigin {
  OfResource               // the content of the resource: its frontmatter
  BuiltIn                  // code of the program
  PolicyRoot               // a rule source of the configuration
  BundleLayer(LayerLabel)  // a rule source of the bundle layer of one bundle
  CommandLine              // a rule source of the options of one command
}
```

The type is in `moonrockz/resource/view`. `moonrockz/resource` does not depend on `moonrockz/okf`, so the bundle case holds a `LayerLabel` and not an `@okf.BundleLabel`. A `LayerLabel` is a validated text of the `view` package: not empty, and with no line break. `moonrockz/okf/packs` has the one conversion, `LayerOrigin::fact_origin`, with one case for each case of `LayerOrigin`.

| Fact | Origin |
| --- | --- |
| A fact from the frontmatter of a document | `OfResource` |
| A fact from a field that a profile derives for a document without frontmatter | `BuiltIn` |
| A fact of a classifier that a profile gives, also a classifier rule of the pack that the code of the profile holds | `BuiltIn` |
| A fact that the server or a different caller gives to the view builder from its own code, such as the base `Purpose` rule of the server | `BuiltIn` |
| A fact of a classifier of a rule source that a layer names: a classifier rule of a pack file and, later, a Rego classifier | The origin of that layer |

A profile is code that the program links, and a layer decides only if the profile runs (Context). Its classifiers are thus `BuiltIn` for each layer that uses the profile. The owner decided this rule on 2026-12-08: a profile of the product, which is a built-in profile that `kb.use` or `--use` names, is product code for each layer, also when only a bundle turns it on. Its facts keep the origin `BuiltIn`, and the policy root trusts them. Cost: a bundle can change the result of a rule of the policy root, and a score, when it names a profile of the product for its documents. For example, a profile that only the bundle names gives the type `Step` to a section, and a rule of the policy root that needs a `Step` part then passes. Only the vocabulary that a rule pack defines is filtered by trust. `Document::is_derived` tells written metadata from derived metadata (Context), so the first two rows are not a guess. A structure provider is also built-in code. It gives parts and no fact, and no classifier can change a part (STR-1), so a part has no origin.

#### The order of the layers

The order is the order of `LayerOrigin` and of `RulePlan::merge` (Context):

1. The policy root: the configuration and its sources. The built-in rule sets also have this layer.
2. The bundle layer of the bundle.
3. The command line. It is the last layer and the most specific one, and it is below each bundle layer.

`origin.trusts(other)` is true when a rule or a classifier of `origin` counts a fact of `other`:

| A rule or a classifier of | Counts a fact of |
| --- | --- |
| `PolicyRoot` | `OfResource`, `BuiltIn`, `PolicyRoot` |
| `BundleLayer(b)` | `OfResource`, `BuiltIn`, `PolicyRoot`, `BundleLayer(b)` |
| `CommandLine` | Each origin |
| `BuiltIn` or `OfResource` | `OfResource`, `BuiltIn` |

The relation is reflexive and transitive. Two bundle layers do not trust each other. The last row is for a classifier in code: it reads no fact of a layer, because each layer trusts its result.

#### One filter for a rule and for a classifier

`view.trusted_by(origin)` gives a view with the same subject, fingerprint and outline. It filters each origin statement, and not each fact: a fact stays when `origin` trusts at least one of its origins, and it keeps only those origins. A fact with the origins `PolicyRoot` and `BundleLayer(team-x)`, read by the policy root, has only the origin `PolicyRoot`. With a filter of full facts, `origins_of` on the trusted view tells a rule of the policy root that a classifier of `team-x` ran.

- A planned rule has one effective trust: the trust of the layer that defines it (`PlannedRule.defined_in`), or each fact when the rule has the permit (below). `PlannedRule::counted_facts(view)` gives the view with that trust, and its facts are the facts that the rule counts. The fact path of the document selector (RULE-1), the part selector and each check of the rule, `parts` included, read each fact only from that view. `moonrockz/okf/packs` has no other read path for a fact in the decision of a rule. The other inputs of a check stay: the document, its bundle with its status default, and the link graph (RULE-1). A later reader of facts for a rule, such as the scored parts of `score-resources-from-facts`, uses the same function, so validation and a score do not select different parts for one rule.
- The view builder gives a classifier the facts so far through the same filter, with the origin that the caller gave for the classifier (CLS-1). Without this, a classifier rule of the policy root with `inside: { type: Scenario }` can make a fact of the policy root from a fact of `team-x`.
- A classifier returns facts with no origin, and the view builder adds the origin (CLS-1). A classifier thus cannot state the origin of a different layer.

In the example, the rule of the policy root reads `view.trusted_by(PolicyRoot)`. That view has the `Requirement` parts, which are `BuiltIn`, and no `Scenario` fact of `team-x`, so the rule reports the requirement. A rule in the pack of `team-x` reads `view.trusted_by(BundleLayer(team-x))` and counts the lists.

This gives the law that proves the decision: for each origin `o` and each classifier whose origin `o` does not trust, `view.trusted_by(o)` is the same with and without that classifier, with the origins of each fact. It follows from the filter of each origin statement, from the filter on the input and from the transitive relation.

The law for a rule follows from it: for a rule with no permit, a classifier of a rule source of a layer below the layer of the rule changes no target that the rule selects, no pass or fail result and no severity. `score-resources-from-facts` adds the scored parts and the points to this law. The note of a finding is not in the law. A classifier of a profile of the product is not a classifier of a layer, so the law does not cover it.

When the check `parts` reports a target, and more parts of the target match with the facts that the rule does not count, the finding names the number of those parts and the origins of those facts, such as "1 more part has these facts from the bundle team-x, which this rule does not trust". Without this note, the author of the classifier rule sees a finding that the document seems to contradict.

The note is not a part of the decision of the rule. The check decides from the facts that the rule counts. After the check decides to report a target, the formatter of the finding reads the full view one time and counts the parts that the rule did not count. The note thus changes when a lower layer adds a classifier, and the result of the rule does not. The note has its own test, apart from the test of the law.

#### The permit

The configuration can permit the facts of lower layers for a rule, as `overridable` permits a lower severity. The forms follow the forms of `overridable` (Context):

| Rule | How its owner gives the permit |
| --- | --- |
| A rule of a pack | The key `trust-lower-facts: true` of the rule, beside `overridable` |
| Each rule, by its name. This is the one form for a rule in profile code and for a rule of a standalone Rego policy | The list `kb.trust_lower_facts` of the configuration, beside `kb.overridable`. It is a field of `PolicyLayer` |

The code of a profile cannot give the permit to its own rule. The owner confirmed this on 2026-12-07.

A rule with the permit counts each fact, as a rule of the command line does. This is the second case of the effective trust, so the selector, the checks and each later reader of that rule count the same facts. A finding of such a rule has no note. `PlannedRule` gets the field `trusts_lower_facts`, and the result of a merge gives it.

One thing is different from `overridable`. `overridable` lets a lower layer change a rule, so only the policy root gives it, and the merge ignores the key in a pack of a lower layer. The permit lets the owner of a rule open that one rule to the layers below the owner, so the merge reads the key in a pack of each layer. A pack of `team-x` can thus open its own rule to the classifiers of the command line, and to no other facts, because that rule already counts the facts of `team-x`. It cannot open a rule of the policy root: the key is in the rule that it opens, and the bundle layer has no list (`x-mission-control.trust_lower_facts` gets the finding "is not a setting", as `x-mission-control.overridable` does).

The configuration key is `trust_lower_facts` and the pack key is `trust-lower-facts`, because the keys of the configuration use `_` (`proxy_login`) and the keys of a pack use `-` (`one-of`).

Not in this change: an annotation for the permit in a Rego policy, because no Rego rule reads the facts of a view in this change. `add-rego-classifier-tier` can add `custom.okf.trust-lower-facts` beside `custom.okf.overridable`. Also not in this change: a permit for a classifier, and the permit in the output of `kb rules`. No rule in profile code reads the facts of a part in this change. A later change that gives such a rule a view gives it the facts that the rule counts.

#### The origin in the classification, and the merge

The origin of a statement is its named graph:

| Origin | Graph |
| --- | --- |
| `OfResource` | `urn:mc:origin:resource` |
| `BuiltIn` | `urn:mc:origin:built-in` |
| `PolicyRoot` | `urn:mc:origin:policy-root` |
| `BundleLayer(b)` | `urn:mc:origin:bundle:<b>`, with the label in percent encoding |
| `CommandLine` | `urn:mc:origin:command-line` |

`merge` stays the set union of the quads, with the same laws (FACT-3). When two origins give the same statement, the dataset has two quads, and the fact has the two origins. A query gives the fact one time. A rule counts the fact when it trusts at least one of the origins, and it then sees only the origins that it trusts. `trusted_by` and `merge` can run in each order: the trusted facts of a merge are the merge of the trusted facts.

In the example, if a pack of the policy root also names a list a `Scenario`, that fact has the origins `PolicyRoot` and `BundleLayer(team-x)`, and the rule of the policy root counts it. In the view of that rule, the fact has the origin `PolicyRoot` only.

#### The wire and the UI

The view keeps each fact, with each origin. `read_resource_view` gives each fact one time, with each origin that the view has for it (SRV-1). This is the rule of the reply for each classifier that a server runs. The web UI shows a tag for each `type` fact of a part, whatever its origin: the view says what the classifiers found, and only a rule has a layer.

The UI does not show the origin in this change. The server of this change runs only built-in classifiers, so each fact of its replies is `OfResource` or `BuiltIn` (SRV-1), and an origin on the screen tells a user nothing. That is a result of this change, and not a rule of the reply. `score-resources-from-facts` gives the server the classifier rules of a workspace, and it decides how a tag shows a fact that not each rule counts.

#### What does not change

`select: { type: Decision }` keeps the code path of `Filter::matches`, which reads no origin (RULE-1). The facts from the metadata have the origins `OfResource` and `BuiltIn`, which each layer trusts. A pack without the key `classify` gives the same findings as before. A pack that has its classifier rules and its rules in one layer, such as `team-runbooks`, needs no permit.

TRUST-1 is about facts. It does not change `replaces`: a rule of a bundle layer can replace a rule of the policy root on `main`, and the new rule then counts the facts of its own layer (Open Questions).

Alternative: accept the risk, and let each rule count each fact. The key `classify` in a bundle pack is then `disable` with a different name for each rule that selects or counts parts, with no `rule-override-refused` finding. `score-resources-from-facts` builds scores on the same facts, so a bundle can then also raise its own score.

Alternative: no classifier rules in a bundle layer and on the command line. The parser refuses the key `classify` there, and no origin is necessary. A team that owns a bundle and not the configuration then cannot name the parts of its own documents for its own rules, which is the purpose of the pack tier. The Rego tier needs the same ban. A fact that a caller gives, such as the member fact of `score-resources-from-facts`, still needs a difference between the frontmatter and the code, which is an origin.

Alternative: each fact gets the lowest origin of the facts that its classifier read. A classifier of the policy root can then build on a fact of a bundle, and its result stays a fact of the bundle. Each classifier must then report which facts it read. The filter on the input gives the same safety with no report.

### OSP-1. The OpenSpec profile gives its classifiers as a pack and as code

| Part | Facts | Tier |
| --- | --- | --- |
| Section `Purpose`, level 2, without letter case | `type: Purpose` | pack |
| Section `<operation> Requirements`, level 2, without letter case | `type: Delta Section`, `operation` | pack |
| Section `Requirement:<name>`, level 3 | `type: Requirement`, `name` | pack |
| Section `Scenario:<name>`, level 4 | `type: Scenario`, `name` | pack |
| List item `**<keyword>** <text>` in a scenario | `type: Clause`, `keyword`, and `clause-role: text` for the range of the text | code |
| Sentences and roles of the text of a requirement | `ears-pattern`, `ears-problem`, `ears-role` | code |

The pack is text in the `openspec` package, and the pack parser reads it. This proves the pattern tier with the format that Mission Control knows best. The clause is code because its marks have more than one form (`- **WHEN**:`, `* **WHEN**`). The classifier gives the range of the text after the keyword, so that a consumer such as the scenario card of the UI does not look for the marks (UI-3). The server gives this text now as `when_text` and `then_text` of its own parser (`extract_requirements`).

The requirement text for the EARS classifier is the text from the end of the heading of a requirement to the start of its first scenario, as in `parse_spec`.

### OSP-2. A comparison with `parse_spec` proves the view

`SpecModel::of_view(view, text, dialects?)` is a projection of the view to the type that `parse_spec` returns, with the same optional dialects as `parse_spec`. `parse_spec` is the reference. The test makes the two values for each specification and each spec delta below `openspec/` and in the fixtures, and requires that they are equal.

The facts do not hold the typed EARS model. `The store SHALL save.` has two different subjects with and without the lexicon `systems: [The store]` (Context), and the two views have the same facts: the same pattern, and the same ranges for the system, the modal verb and the response. The requirement `EARS sentences in the view` of `okf/openspec` requires the typed result. The projection thus parses the requirement text that the view marks with `@ears.parse_block` and the dialects of its caller, as `add-rego-classifier-tier` also says. A caller gives the dialects that the EARS classifier of the view had: the OpenSpec dialect and the project lexicon. Cost: the EARS parser runs two times for a requirement when a caller makes the view and then the projection. A fixture parses `The store SHALL save.` with the two lexicons, and the two projections are equal to `parse_spec` with the same dialects.

The two are equal only for a text that meets four conditions:

- Each line that `parse_spec` reads as a heading is a Markdown heading that is a direct child of the document, and each such Markdown heading is such a line. `parse_spec` reads as a heading each line that has, after its spaces, one to six `#` marks and then a space or the end of the line (Context).
- Each line that `parse_spec` reads as a clause of a scenario is the first line of a list item.
- Each other heading that `parse_spec` reads in a requirement has a level of 4 or more, and of 5 or more in a scenario. `parse_spec` keeps such a heading in the text of the requirement or of the scenario (Context), and in Markdown a heading of the same level or of a smaller level ends the section.
- No heading of level 1 comes after the first heading of level 2. For `parse_spec`, a heading of level 1 ends a requirement and does not end the Purpose section or a delta section (`pkgs/okf/openspec/model.mbt:400`). In Markdown it ends the section of level 2.

For a different text the view is correct and `parse_spec` is not, as for the three Purpose sections in the Context. Each intended difference has a name and a fixture:

| Name | Text | `parse_spec` | The view |
| --- | --- | --- | --- |
| `heading-in-code` | A `#` line in a code block | A heading | Code |
| `clause-in-code` | The line `- **THEN** this is example code` in a fenced code block below the clauses of a scenario | A clause of the scenario | Code, and no clause |
| `heading-in-list-item` | The line `## Notes`, after two spaces, in a list item of a requirement | A heading of level 2, which ends the requirement and its delta section | A part of the kind heading in the list item, and no section (STR-4) |
| `underlined-heading` | The line `Purpose` with a line of `-` marks below it | Not a heading | A section of level 2 |
| `sibling-heading` | The line `### Notes` after the text of the requirement `Save`, then the line `Keep this.` and the scenario `Example` | The text of `Save` has `### Notes` and `Keep this.`, and `Example` is a scenario of `Save` | The section `Notes` ends `Save`, and `Example` is a part of `Notes`. In Review, `Notes` and `Example` show in the section card of the delta section (UI-3) |
| `level-one-heading` | The line `# Appendix` after `## ADDED Requirements` and before `### Requirement: Save`, or after `## Purpose` and `Goals.` and before `Unrelated.` | `Save` is a requirement of the delta section `ADDED`, or the purpose has `Goals.` and `Unrelated.` | The section `Appendix` ends the delta section or the Purpose section: `Save` is in no delta section, and the purpose has only `Goals.` |

The test finds the texts that do not meet the conditions from the Markdown tree and from the line rules of `parse_spec`. It prints each of them with the name of its difference, and the count, so a reader sees how much the comparison covers. A text that meets the conditions and gives two different values fails the test. A text that does not meet them and has no name in the table also fails. A new difference thus needs a decision, a row and a fixture.

A named difference does not remove a full text from the comparison. The test changes the model of `parse_spec` at the place of each named difference by the rule of that difference, with each change of owner that it causes, such as a scenario that moves to a different section. Then it requires that the full models are equal: the purpose, each delta section with its operation, its requirements, its complete and incomplete renames, each scenario, and the lines of each requirement heading without a name. Two fixtures have a `heading-in-code` difference in the Purpose section: one with an ordinary requirement later in the file, and one with a complete rename. The test fails when the projection drops that requirement or that rename.

A line scan of the 256 `spec.md` files below `openspec/` on 2026-12-07 found six texts with the difference `heading-in-code` and no text with `clause-in-code`, `heading-in-list-item` or `underlined-heading`. A second scan of the 261 `spec.md` files on the same day found no text with `sibling-heading`. The scans follow only fenced code blocks, so they are an estimate. For the other five, the fixtures are the only test.

The projection reads only the facts that the built-in origin trusts: the facts of built-in code and of the resource itself (TRUST-1). A classifier rule of a pack does not change the structured content, in each layer. If it did, a bundle could add a requirement or a scenario to the model that the OpenSpec checks read, and the trust rule would have no effect for those checks.

The pairs of a `RENAMED Requirements` section are not facts in this change. The projection reads the `FROM:` and `TO:` lines from the text of the delta section with the operation `RENAMED`, with the rule of `parse_spec`, so the comparison covers renames. A `FROM:` or `TO:` line in a code block is thus not a difference in this change. `add-rego-classifier-tier` replaces this code with facts from a Rego classifier, and it owns the differences that its classifier adds.

The test reads the real `openspec/` folder. It is in `tests/okf-openspec-acceptance`, which `mise run validate:openspec` runs, so it also runs for a change of only requirements.

`parse_spec` and `extract_requirements` stay in this change. They go when this comparison has passed on `main`.

### SRV-1. One read command, one pure function for a view, and the built-in classifiers

`read_resource_view` takes a workspace and a path. It reads the document with `command_document`, the function of `read_document_text`, so it has the same containment, spelling and size checks, the same text and the same fingerprint. Its message for a file over 2 MiB does not name comments. It writes nothing, so it also runs while a v0.9.0 `notes.jsonl` stops the commands that write.

The subject comes from the read-only binding resolution that `list_workspace_comments` uses, so a document that moved keeps its identifier. The subject is `Bound` when the resolution gives a resource for the file, with the smallest identifier when the file has more than one, as a new comment selects it. It is `Unbound` when the file has none. When the server cannot read the binding log (the path-kind rules and the 16 MiB limit of `app/comments`), the subject is `Unbound` and the reply has a problem that names the log. The view then has the full outline and each fact, and the UI keeps it (UI-5).

#### A pure function makes the view

The work has a core and a shell, as the coding standards require.

The core is one pure function in `pkgs/server/core`, which imports no package for files (Context):

```moonbit
/// The view of one text snapshot, with the problems of its provider. It reads no file.
pub fn resource_view_of(text : @text.DocumentText, context : ViewContext) -> ViewOutcome
```

| `ViewContext` has | In this change |
| --- | --- |
| The subject, with the path of the document | From the binding resolution |
| The classifiers, each with its origin | The built-in classifiers of the table below |
| The project lexicon, or none | From `openspec/ears.yaml`, for a file in the `openspec/` tree |
| The facts of the caller, each with its origin | None |

The function finds the provider for the path, makes the facts from the metadata, runs the view builder, and gives the view with its problems (`ViewOutcome`). It makes the fingerprint from the text that it gets. For an equal text and an equal context it gives an equal view (VIEW-1).

`read_resource_view` calls this function. An operation of the server that already holds the text of a document calls the function with that text, and does not call the command. `add-rego-classifier-tier` does this for the document payload, so the payload and the view are about one text snapshot.

The shell is in `pkgs/server`. It reads each file that a view needs, and each read is a bounded read inside the workspace:

| File | Read |
| --- | --- |
| The document | `command_document` |
| The project lexicon `openspec/ears.yaml` | `read_document`, which is the read of `command_document`: the spelling of the path, a real path in the workspace root, a regular file, and at most 2 MiB |
| The binding log | The read-only binding resolution, with the path-kind rules and the 16 MiB limit of `app/comments` |

This change has no rule plan in the server. `score-resources-from-facts` adds the read of the plan, with the same rule for each file.

`command_document` checks only the path of the document, so the lexicon has its own cases:

| The lexicon file | The view | The reply |
| --- | --- | --- |
| Is absent, or is not a regular file (`NotThere`) | With the OpenSpec dialect only | No problem. The file is optional |
| Cannot be read (`Unreadable`) | With the OpenSpec dialect only | A problem that names the file and the reason |
| Is refused: its real path is outside the workspace (`Outside`), or it is larger than 2 MiB (`Large`) | With the OpenSpec dialect only | A problem that names the file and the reason |
| Is not a valid lexicon | With the OpenSpec dialect only | A problem that names the file and the error |
| Is valid | With the lexicon | No problem |

The `openspec` profile already parses without a lexicon that is not valid, and reports it (Context). The view without the lexicon has the full outline and each fact that the classifiers give with the OpenSpec dialect only. Only the EARS facts can be different: a sentence whose system is only in the lexicon, such as `Mission Control SHALL publish one version.`, has the fact `ears-problem: expected-system` and no role fact. The UI keeps this view and shows a notice that names the file (UI-5).

#### The problems of a reply

A problem of a reply has a kind (`ViewProblem`):

| Kind | When | The reply |
| --- | --- | --- |
| `NoOutline`, with a reason | The structure provider returned an error, for example for frontmatter that is not valid | Has no outline: it has no part |
| `InputNotUsed`, with the path of a file and a reason | The server did not use a file that the view needs: the project lexicon or the binding log | Has the outline and the facts that the server made without that file |

`{"NoOutline":{"reason":"..."}}` and `{"InputNotUsed":{"path":"openspec/ears.yaml","reason":"..."}}` are the JSON forms. A reply has no outline only when it has a `NoOutline` problem. An outline without parts and with no such problem is a correct outline, for example of a document with only frontmatter (STR-2). The UI needs the kind, because it keeps a view that has an outline and a problem (UI-5). A later change that adds a problem to the reply, such as a problem of the rule plan, gives it a kind that is not `NoOutline`.

The pure function gives the `NoOutline` problem, because the provider runs in it. The shell gives each `InputNotUsed` problem, because the shell reads the files.

#### The reply

The reply for the worked example, in part:

```json
{"subject":{"Unbound":{"at":{"InWorkspace":{"path":"openspec/changes/add-thing/specs/app/gates/spec.md"}}}},
 "fingerprint":"fnv1a64:4e1809f53124bf07",
 "parts":[{"key":"0.0.0","kind":{"Section":{"level":3}},"title":"Requirement: Score floor","selector":{"TextSpan":{"start":37,"end":217}}}],
 "facts":[{"target":{"Part":{"key":"0.0.0"}},"key":"name","value":"Score floor","origins":["BuiltIn"]},
          {"target":{"Within":{"key":"0.0.0.0","start":66,"end":97}},"key":"ears-role","value":"trigger","origins":["BuiltIn"]}],
 "problems":[]}
```

The fingerprint and the ranges of this example are the values that the code of `main` gives for the text of the worked example (task 6.4), so the check of UI-2 accepts the pair.

The reply gives each fact one time, with each origin that the view has for it, in the order of the cases of `FactOrigin` (TRUST-1). The server adds no origin and removes none. A fact of a bundle layer has the origin `{"BundleLayer":{"label":"team-x"}}`. A fact with no origin fails on decode.

A fact about the full resource also has the list `asserted`: the origins under which a classifier or a caller asserted it (FACT-3). For a fact from the metadata only, the list is empty. For a derived field `bundle: design` and an equal fact of a caller, the fact has `"origins":["BuiltIn"]` and `"asserted":["BuiltIn"]`. The UI can thus make the same `ResourceView` as the server. A list `asserted` with an origin that is not in `origins`, or on a fact that is not about the full resource, fails on decode.

The wire types are DTOs in `moonrockz/mission-control-contracts`, with plain keys and values. The web UI converts a reply to a `ResourceView` with the constructor of `moonrockz/resource/view`, so a reply that breaks a rule of the view is refused in one place.

#### The classifiers of the server

The server uses the Markdown provider, the facts from the metadata, and its built-in classifiers:

| Document | Classifiers |
| --- | --- |
| Each Markdown document | One base classifier rule: a section of level 2 with the title `Purpose`, without letter case, gets `type: Purpose` |
| A file in the `openspec/` tree | Also the classifiers of the `openspec` profile, with the lexicon `openspec/ears.yaml` |

The base rule is necessary because the renderer of `main` gives the tag `PURPOSE` to each document in the two readers (Context), and not only to an OpenSpec file. It is the text of a rule pack in `pkgs/server/core`, which the pack parser reads.

The server runs no classifier of a layer in this change, so each fact of a reply has the origin `OfResource`, for the frontmatter, or `BuiltIn`. This is a result of the classifiers of this change, and not a rule of the reply. `score-resources-from-facts` gives the server the classifiers of a rule plan. A fact of a pack of a team then has the origin of its layer in the reply, with no change to the rule of the reply. A file in the `openspec/` tree gets the fact `type: Purpose` from the two sources, and the merge keeps it one time (FACT-3).

The server does not read the rule packs of the workspace, because it has no rule plan (Context). Cost: a tag from a pack of a team is not in the web UI after this change. `kb validate` uses those packs. The server gets the rule plan when a later change needs it for scores.

When the provider returns an error, the reply has no part and one problem of the kind `NoOutline`.

The command does not read a document of a mount outside the workspace tree: `command_document` refuses a path that leaves the workspace root (UI-5).

### UI-1. Structured mode reads the view, in Review and in the Knowledge Base reader

One renderer draws Structured mode in the two readers (Context), so the view is the source for the two. For a document in the workspace tree:

| Reader | From the view |
| --- | --- |
| Review and the Knowledge Base reader | The section cards, and on each section card one tag for each `type` fact of its part, whatever the origin of the fact, with the type name as the text |
| Review, for a document that has a requirement of the structured content | One requirement card for each such requirement, with the operation of its delta section, its scenarios and their clauses; the EARS badge from the `ears-pattern` fact of the requirement, a highlight for each `ears-role` range and a mark for each `ears-problem` range; the pattern breakdown of the Reading Companion |

The requirement cards and the scenario cards are the requirements and the scenarios of the structured content (OSP-2), and not each part of the type `Requirement`. The UI reads the facts that the built-in origin trusts (`view.trusted_by(BuiltIn)`), as the projection does:

- A requirement card is a part that has the type `Requirement` and a `name` among those facts. A part with the type `Requirement` and no name has no card, as `parse_spec` has no requirement for a heading without a name.
- A scenario card is a part in that part that has the type `Scenario` among those facts, and a row is a part that has the type `Clause`.
- A part that only a pack of a team names a `Requirement` has no requirement card. Its tag stays on its section card (below), so the reader still sees what the pack found.

The number of the requirement cards is thus the number of the requirements that the projection gives. `apps/web` does not link `moonrockz/okf`, so the UI cannot call the projection. It has the same rule as queries of the view. The fixtures of OSP-2, with the expected names of the requirements and the scenarios, are in the test of the projection and in the test of the cards.

In the worked example, Ana sees the card `Score floor` with the badge `ADDED` and the badge `Event-driven`, and the words `WHEN a score is below the floor` have the highlight of a trigger. Ben sees the card `Purpose` of `docs/guide.md` with the tag `Purpose`.

The Knowledge Base reader shows no requirement card, as on `main`: the requirement sheet stays private to `apps/web/review`. A specification that a user opens there has section cards, and the card `ADDED Requirements` has the tag `Delta Section`. Review draws the task list of a `tasks.md` from the document payload, as now.

A `type` fact on a part that has no card of its own, such as a section of level 3 in a card or a code block, shows no tag in this change. The built-in classifiers give such a fact only to the parts of a requirement, and the requirement card draws those. The change that gives the server the rule packs of a workspace decides the decoration of these parts.

What this change replaces and what stays:

| Code | This change | `add-rego-classifier-tier` |
| --- | --- | --- |
| The word `PURPOSE` and the card class `purpose` in `render_md_section_cards` | Removed. The tag is a fact, and its text is the type name `Purpose` | |
| `analyze_requirement_text`, `infer_fallback_pattern`, the lexical highlights of `ears_view.mbt`, and the dependency of `apps/web` on `moonrockz/ears` | Removed | |
| `split_spec_narrative_sections`, `is_requirements_section_heading` | Removed. A section of level 2 that has a requirement card is a requirements section (UI-3) | |
| `split_md_sections` | Stays, for a document without a view (UI-5) | Decides |
| `requirements` and `tasks` of the document payload | Stay. The popover, the counts, the task list and the scorers read them. The requirement cards do not | Stay. `add-rego-classifier-tier` fills them from the projection of the view when it removes the parser of the server |
| `extract_requirements`, `extract_tasks`, `parse_spec` | Stay | Removed |

A sentence that does not parse has no guessed badge after this change. It has the problem that the classifier found.

### UI-2. One text decides: the cards, the view and the marks use the text of `read_document_text`

On `main`, the reply of `read_document_text` is the one text of a document that has positions: Source mode draws it, and the marks of Structured and Preview show only when the drawn lines are its lines (Context). The view joins this rule and adds no second rule.

- In Structured mode, the UI asks for the text and for the view of a document in the workspace tree. `ensure_open_document_text` gets this third reason for a load, after the Source view and a thread on a range.
- The UI keeps a decoded reply, and makes its `ResourceView` only when it has a text of the same fingerprint. It gives the outline the length of that text, so a reply with a range after the end of the text makes no view (UI-5). The UI makes a pair of a text and a view only when `view.is_current(@text.fingerprint(text))` is true. It draws the cards from the lines of the text of the pair, and not from the lines of the document payload. A range of a part is thus a range of the text on the screen.
- The lines that Structured mode draws are then the lines of a `read_document_text` reply. The condition of `app/comments` for marks (the rendered lines are equal to the lines of that text) is true with no change to `prose_marks_of`. In the Knowledge Base reader, the frontmatter offset of a pair is 0, because the UI draws lines of the full text, and the outline has no part for the frontmatter block.
- When the two replies have different fingerprints, the UI draws nothing from that view and asks for the two again, one time. If they are different again, it waits for the next load of the workspace.
- The UI drops the text at each new load of the workspace and after a refused write (Context). It then asks for the text and the view again, and it keeps the last pair on the screen until the new pair comes. Without this rule, each new load draws the cards of UI-5 for a moment, and a composer in a card loses its place. While the new text loads, the marks hide, as on `main`.
- The pair goes when a different document opens, when a reply is a refusal, when the reply has no outline, or when the UI cannot decode the reply (UI-5). A reply that has an outline and a problem makes a pair, and the UI shows a notice that names the problem.
- Preview and Source do not read the view.

#### Load of a Structured document

```mermaid
sequenceDiagram
  participant UI as Web UI
  participant S as Server
  UI->>S: read_document_text(path)
  S-->>UI: text
  UI->>S: read_resource_view(path)
  S-->>UI: parts, facts, fingerprint B
  UI->>UI: A = fingerprint of the text
  alt A equals B
    UI->>UI: pair of the text and the view
    UI->>UI: cards, tags, highlights and marks from the lines of the text
  else A is not B
    UI->>S: read_document_text and read_resource_view again, one time
  end
```

### UI-3. A card is a part, and the renderer draws the lines of the part

The key of the part identifies a card. The card of the part `0.1` has the id `part-0.1` in the two readers, and `CardComposer` holds that text. A key is a place in one text (STR-2), so the id is valid for one pair. The id of `main` is an index, which is also a place. When a new pair has a different text, an open composer stays with the card at the same place. Its draft does not depend on the card, because a comment from a card is a comment on the full document.

A part and a block of the renderer meet in the lines of the text:

- A part with a `TextSpan` selector has a line span: from the line of its first code point to the line of its last code point (`DocumentText::line_column_of`). A range with no code point, such as 5 to 5, has one line: the line that holds its start. A part with a `Scheme` selector has no line span and no card.
- The renderer parses the lines of the text one time, as now. Each block has its `MdLineSpan` in the same lines.
- A block is in the requirement card whose line span holds the first line of the block. When no requirement card holds that line, the block is in the section card whose line span holds it. When no card of a part holds that line, the block is in the `Overview` card of its run. The line of the heading of the part is the title line of the card, and the body does not draw it.

The cards, in the order of the text:

| Card | Part | Title |
| --- | --- | --- |
| Section card | A section of level 2 that has a line with text, below its heading, that is in no requirement card | The title of the part |
| Section card | Each run of consecutive rendered blocks that are in no section card of level 2 and in no requirement card. The run does not have the frontmatter block, or a heading that is the title of a card or of the document. Empty lines between two blocks do not end a run. A run can have no part of its own: a thematic break has no part (STR-4), and two paragraphs are two parts with no common parent. The id of the card is `overview-<n>`, with `n` the index of the run in the text, so it is not the id of a part. Its composer has that id, and a comment from it is a comment on the full document. A heading of level 1 at the start of the text is the title of the document and is not drawn | `Overview` |
| Requirement card, in Review | A requirement of the structured content (UI-1) | The `name` fact |

The first row has two results:

- A section of level 2 with no line of text below its heading has no card, as on `main` (`split_md_sections`).
- In Review, a section of level 2 that has only requirement cards has no section card. When it also has text in no requirement card, such as a paragraph before its first requirement or a `### Requirement:` heading with no name and the text below it, it has a section card with that text. The section card is before the requirement cards of the section. On `main`, Review does not show that text (Context). A reviewer must be able to read each line of a specification in Structured mode, so this change shows it. The owner decided this on 2026-12-07.

For a text with at most one heading of level 1, no requirement card, and only headings that the two parsers read in the same way (headings with `#` marks that are direct children of the document, and no `#` line in a code block), these are the section cards that `split_md_sections` makes on `main`. A test compares the two for the fixtures. The fixtures include the one line `***`, and two paragraphs with no heading: each gives one `Overview` card with the add-comment control, as on `main`, and the add-comment control of the two-paragraph card opens one composer. For the line `Purpose` with a line of `-` marks below it and then a paragraph, `main` gives one `Overview` card and this change gives the card `Purpose` (`underlined-heading`, OSP-2).

In a requirement card, the UI draws the source text of each sentence range and of each role range with the inline renderer, so `**WHEN**` in the source shows as bold text. A scenario card has one row for each part of the type `Clause`: the `keyword` fact is the chip, and the range with the fact `clause-role: text` is the text (OSP-1). The UI does not look for the keyword in the text.

The renderer of the UI and `@mdc` are two parsers of Markdown. The parts decide which cards a document has, their titles and their tags. The renderer decides only how the lines of a card look. When the two do not agree about a line, for example a heading with a line of `=` marks below it, each block is still in one card.

### UI-4. The cards keep the comment controls, the marks and the pins

`render_md_section_cards` draws a card from a part, with the id, the title, the line span and the tags from the part. The behavior of `app/comments` thus stays:

- Each section card and each requirement card of a document in the workspace tree has the add-comment control and can hold the inline composer (`card_comment_button`, `card_composer`). A comment from a card is a comment on the full document.
- A thread on a range gets its highlight or its pin in the block whose line span holds the line where the range starts (`place_block_marks`). It gets a pin on the title of the card when that line is the heading line of the part (`title_marks`).
- A requirement card and the task list get no mark and no pin, as on `main`. The scenario `Range in a card that is not rendered Markdown has no mark` of `app/comments` requires this.

A requirement part has a range. The UI can thus put a pin on the requirement card whose part holds the start of a thread, and a highlight at the exact range. This change does not do it. It changes a scenario of `app/comments` that `main` got one release before, and no change of the campaign needs it. A later change can add it with one `MODIFIED` block for the requirement `Thread marks in Structured and Preview modes`, and the view already gives the ranges that it needs. Cost: a reader of a specification finds a thread on a requirement only in the `Comments` tab, as now. For the same reason, a comment from a card does not get the range of the part as its target.

When the cards of a document change between the cards of a pair and the cards of UI-5, an open card composer closes and its draft stays, as for a change of the reading mode on `main` (`with_composer_closed`).

### UI-5. A document without a view keeps the cards of `main`, without tags, and a view with a problem stays

| Case | What Structured mode shows |
| --- | --- |
| The first text and the first view of the document are not there yet | The section cards from the lines of the document payload, as on `main`, with no tag |
| The server refuses one of the two commands, for example for a removed file | The same cards, and a notice with the message of the server |
| The reply has no outline: it has a `NoOutline` problem, for example for frontmatter that is not valid | The same cards, and a notice with the problem |
| The UI cannot decode the reply | The same cards, and a notice that says to load the page again. The owner decided this for each reply that the UI cannot decode on 2026-12-07 |
| The reply breaks a rule of the view, for example a range after the end of the text | The same cards, and a notice that the classification is not available |
| The reply has an outline and a problem, for example for a lexicon file that is not valid or for a binding log that the server cannot read | The cards, the tags and the highlights of the view (UI-1), and a notice that names each problem |
| The document is from a mount outside the workspace tree | The same cards as in the first row, with no notice. The UI sends no command |

In the cases without a view, the marks follow the rule of `main`: the lines of the payload against the lines of the text.

The owner decided the cases of a reply with a problem on 2026-12-07: the UI keeps the view when the reply has a problem and an outline, and it drops the view only when the reply has no outline or when the UI cannot decode the reply. This decision replaces the state that the owner confirmed earlier on 2026-12-07, in which each reply with a problem made the UI drop the view. With that state, one lexicon file that is not valid removed the tags and the requirement cards of each OpenSpec document. The owner confirmed the other cases on 2026-12-07.

With a lexicon file that is not valid, the UI thus shows each card, each tag and each requirement card of an OpenSpec document. The EARS badges and highlights come from the facts of the OpenSpec dialect only (SRV-1), and the notice names `openspec/ears.yaml` and the error.

A document from a mount has no text command and no comments, and a subject is a file of the workspace tree (Context, VIEW-2). A view of it needs a location for a file of a mount and a read command for that file, which is a change to a security boundary. This change does not add them. Cost: a section `Purpose` of a mounted document has the tag `PURPOSE` on `main` and no tag after this change. The owner decided on 2026-12-07 that a view of a mounted document is a later change. The issue `moonbase-4in` tracks it, with the score and the comments of a mounted document.

In Review, a specification without a view shows its requirements as Markdown text in section cards, because the requirement cards come only from parts. At the first load of a document, a user can see these cards for a moment before the requirement cards.

### TEST-1. Laws for the model, and the worked example as acceptance

- `tests/resource-laws`: nested and ordered ranges of an outline; the order of part keys; the monoid laws of `merge` for one subject, one fingerprint and one outline digest, with facts of more than one origin; a merge and a view refuse a classification of a different subject, fingerprint or outline digest; the outline refuses a range after the end of the text; the view refuses a fact outside the outline; the asserted set of a merge is the union of the asserted sets, and a fact from the metadata and an equal fact of a caller give one fact and one asserted fact; `input.without_key(k)` has each fact of the input except the facts of `k`, with the same subject, text and outline, and the input does not change; an equal subject, an equal text and an equal context give equal views. For TRUST-1: the trust relation is reflexive and transitive, each origin trusts `OfResource` and `BuiltIn`, and `CommandLine` trusts each origin; `view.trusted_by(o)` has only origins that `o` trusts; the trusted facts of a merge are the merge of the trusted facts; and `view.trusted_by(o)` is the same, with the origins of each fact, with and without a classifier whose origin `o` does not trust.
- `tests/ears-laws`: each role range is inside the range of its requirement, and the role ranges of one requirement are in the order of the text and do not overlap. The text of a role range, with each run of white space as one space, has the text that the library gives for the role: the range of the response is equal to it, the range of the modal verb starts with it, and the range of each other role ends with it. The one exception is a pronoun as the system: its range is the written pronoun, and the test checks the resolved system apart from the range.
- `tests/okf-laws`: for a generated Markdown text, with headings in block quotes and in list items and with tables, the ranges of the parts are nested, and the text of a section starts with its heading. With no fact about a full resource other than the facts from the metadata, a selector selects the documents of `Filter::matches`, for a rule of each layer, with generated bundles that have a status default and a label with a qualifier. For a rule without the permit, the selected targets, the pass or fail results and the severities are the same with and without the classifiers of a lower layer. The role ranges of the EARS classifier are ranges of the source text.
- `tests/okf-acceptance`, on JS and native, which are the targets of that package: the pack `team-runbooks` of the `okf/classifiers` capability, with a fixture, and the rule `requirement-needs-scenario`. The example of TRUST-1, with the bundle `team-x`: the rule of the policy root reports the requirement, a rule of the bundle counts the lists, and the rule of the policy root counts them with the permit in the pack and with the permit in the configuration. One scenario is only about the note of a finding: the note is there with the classifier rule of `team-x` and is not there without it, and the result and the severity are the same.
- `tests/cli-acceptance`: `kb validate` with `kb.trust_lower_facts` in the configuration, and with the same key in a bundle layer.
- `tests/okf-openspec-acceptance`: the comparison of OSP-2, with one fixture for each named difference, the fixtures with a named difference and an ordinary requirement or a complete rename, the fixture with two lexicons, and the worked example. The test of the worked example checks each value of the example that this design and the spec deltas give: the ranges of the outline, the fingerprint, the role ranges and the names of the EARS problems.
- `pkgs/server`: the pure function with a text and a context and no workspace folder; the command with each case of the lexicon file, with the facts of the view without the lexicon; the kind of each problem; and the origins of the view in the reply.
- `apps/web` and `tests/web-laws`: the cards from parts against the cards of `split_md_sections` for the fixtures, which include the one line `***` and two paragraphs with no heading; the card `Purpose` for a heading with a line of `-` marks below it; a section without text; a requirements section with a paragraph before its first requirement; a requirement heading without a name; a part that only a bundle layer names a `Requirement`; the names of the requirement cards against the expected names of the fixtures of OSP-2; tags and highlights from a view; the add-comment control, the composer, the marks and the pins on cards from parts, with a document that has frontmatter; the pair of a text and a view, with replies of different fingerprints and with a new load of the workspace; and each case of UI-5, with a view that stays for a lexicon file that is not valid and for a binding log that the server cannot read, and a view that goes for a reply with no outline, for a reply that the UI cannot decode and for a reply with a range after the end of the text.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The comparison covers less than all texts, because `parse_spec` reads a line in a code block or in a list item as a heading or as a clause | The test prints each text that it does not compare, with the name of its difference, and their count (OSP-2). A different result for a text with no named difference fails the test. A line scan on 2026-12-07 found three of the 64 main specifications and three spec deltas of archived changes, each with a `#` line in a fenced code block |
| `moonrockz/ears` cannot give role ranges without a large change | Task 3.1 is first in its group. If it fails, the classifier gives sentence facts only, and the UI keeps the highlight of the roles for a later change. The owner decides before the group continues |
| The map from the cleaned text to the source text is wrong for a mark that `ears_line` does not know | A law in `tests/okf-laws` requires that the text of each role range, without marks and with each run of white space as one space, has the text of the role (TEST-1) |
| The projection parses the EARS text of a requirement a second time, after the EARS classifier of the view | The typed EARS model is not in the facts (OSP-2). The parse is of the requirement text only, and the same dialects give the same result |
| A view for each request parses a document of up to 2 MiB two times, with the text command | The two commands are for one open document. A later change can add a cache. Its key needs the subject, the fingerprint and the context of the view, because the identity of VIEW-1 does not say that the facts are equal |
| Two commands give a text and a view of two different file contents | The fingerprints show it, and the UI loads again (UI-2) |
| The renderer of the UI and `@mdc` split an unusual text in different ways | The parts decide the cards, the titles and the tags, and a block is in one card by its first line (UI-3). A test compares the cards from parts with the cards of `split_md_sections` for the fixtures |
| A specification shows its requirements as plain section cards for a moment at the first load | The server is local, and the UI keeps the last pair during each later load (UI-2) |
| A section `Purpose` of a mounted document loses its tag | Stated as a cost in UI-5, and accepted by the owner on 2026-12-07. A view of a mounted document is a later change (`moonbase-4in`) |
| The subject needs the binding resolution of the workspace for each view | It is the read-only resolution that `list_workspace_comments` runs, with the same limits |
| A template is too weak for a format of a team | The code tier and, later, the Rego tier take those cases. The parse error names the key that the template cannot say |
| A team sees that its classifier rule names a part, and a rule of the configuration reports that the part is missing | The finding of `parts` names the parts that the rule did not count and the origin of their facts (TRUST-1). The guide for rule packs has the example of `team-x` and the permit |
| A caller gives a classifier the origin of a layer that did not name it | A classifier returns facts with no origin, and only the caller gives one. `moonrockz/okf/packs` takes the origin from the layer of the rule source in one function, and a test covers each case of `LayerOrigin` |
| A consumer that reads the dataset sees a statement two times, one time in each graph | Each consumer reads through the queries of the view, which give a fact one time (VIEW-1) |
| Two changes have a `MODIFIED` block for the requirement `Knowledge settings` of `cli/configuration`. This change adds the key `trust_lower_facts` and the scenario `Permit key is a known key`. `score-resources-from-facts` has a second block in wave B. An archive stops when a block does not have each scenario that the requirement has at that time | The block of `score-resources-from-facts` is a superset: it has the scenario of this change, word for word. Task 9.3 archives the five changes of the campaign in their order in a copy of the repository and verifies that each archive passes |
| The server does not show the tags of a pack of a team | Stated as a cost in SRV-1 and in the proposal. The library and the CLI have the full behavior |
| `moonrockz/okf` gets a dependency on `moonrockz/resource`, and through it on `moonrockz/rdf` | Both are pure and build on four targets. The publish order is already correct |
| A requirement card and a count from the old payload do not agree for an unusual text | The cards and the projection use the same facts and the same rule for a name (UI-1), so they agree. In this change the payload still comes from the parser of the server, so the cards and the counts can be different for a text with a named difference of OSP-2. `add-rego-classifier-tier` fills the payload from the projection of the view, so the two then agree |
| The UI and the projection have the rule for a requirement in two places, because `apps/web` does not link `moonrockz/okf` | The same fixtures, with the expected names of the requirements and the scenarios, are in the test of the projection and in the test of the cards (UI-1) |
| A lexicon file that is not valid changes the EARS facts of each OpenSpec document | The UI keeps the view and shows a notice that names the file and the error (UI-5, decided by the owner on 2026-12-07), and `kb validate` reports the same file |
| With `strict=false`, the Markdown parser reads a math block and a footnote definition as blocks of their own | They get no part (STR-4). The text of a section and the lines of a card do not change, because they come from the range of the section |
| A classification from an earlier text gets into a view of a later text | A classification has the fingerprint of its text, and the merge and the view refuse a different fingerprint with a typed error (FACT-3, VIEW-1) |

## Migration Plan

No file in a workspace changes. The order in the code:

1. The model and its laws in `moonrockz/resource/view`, with no consumer.
2. The role ranges of `moonrockz/ears`.
3. The Markdown provider, the classifier rules, the fact path of the selector and the part selector in `moonrockz/okf`. Each current pack fixture must give the same findings.
4. The OpenSpec classifiers and the comparison. The comparison must pass before step 5.
5. The command and the web UI.

Rollback: the web UI and the server can go back to the earlier code, because `parse_spec`, the parser of the server and the document payload stay in this change.

## Open Questions

- A command of the CLI that prints the view of a file would help the author of a pack. It can come later, with no change to this design.
- TRUST-1 closes the way around `Stricter-only layers` through a classifier. A second way is on `main`: a rule of a bundle layer with `replaces` turns off a rule of the policy root that is not overridable. The owner decided on 2026-12-07 that a replacement needs the overridable mark. The change `score-resources-from-facts` does this in wave B (its RULE-4), so the fault stays until that wave lands.
- The ranges of the parts make a pin, and an exact highlight, on a requirement card possible (UI-4). It needs a `MODIFIED` block for `Thread marks in Structured and Preview modes` of `app/comments`. The owner decided on 2026-12-07 that this is a small change after the wave of this change lands.
