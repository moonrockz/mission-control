# Proposal

## Why

Mission Control knows the structure of only one kind of document, an OpenSpec specification, and it knows that structure in code. Two parsers in two modules read the same file and do not agree, the web UI parses the text a third time, and three places give three answers to the question "is this sentence EARS?". A team cannot tell Mission Control about the parts of its own documents, so the Structured mode of Review and of the Knowledge Base reader shows a tag only where the code has the word `PURPOSE`.

Example: Ana opens the spec delta of the change `add-thing` in Structured mode. The requirement `Score floor` has the badge `Event-driven`, because the web UI parsed the sentence again. The server, which reads the same file with a different parser, joined the lines of the sentence with a space and has no position for it. Ben then opens a runbook of his team. Its sections `Symptoms` and `Rollback` are plain cards, and no setting can give them a tag.

This change gives each resource one read model: the parts that a structure provider finds, and facts about the resource and its parts that classifiers add. Comments already use the resource identity of `resource/identity`, and the view uses it for its subject. Scores (`score-resources-from-facts`) and the Rego tier (`add-rego-classifier-tier`) build on this model.

## What Changes

- `moonrockz/resource` gets a `view` package. A structure provider gives the outline of a resource: an ordered tree of parts, each with a key, a kind and a selector. One provider owns the parts of one media type. Classifiers and, later, scorers add facts and findings. They add no part.
- A fact is an RDF statement about a target: the full resource, one part, or a range of text in one part. A `Classification` holds the facts about one text of a resource. A `ResourceView` holds the subject, the fingerprint of the text, the outline and the facts, and it is the one read model. Its identity is the subject and the fingerprint.
- The subject of a view is bound or unbound. A bound subject has a resource identifier from the binding log. An unbound subject has only its location. A read makes no binding.
- `moonrockz/okf` gets the Markdown structure provider, on the tree and the source positions of `moonrockz/mdc`. A heading that is a direct child of the document starts a section. A heading in a block quote or in a list item is a part and starts no section. `moonrockz/okf` gets a new dependency on `moonrockz/resource`.
- A YAML rule pack can have classifier rules below the key `classify`. A classifier rule matches parts with a pattern and gives them facts, such as `type: Requirement` and `name: Score floor`. A profile can also give classifiers in code.
- A pack rule can select parts with `select: { part: { ... } }`, and a new check, `parts`, counts the parts in a target. The keys of a selector that select documents keep their behavior, with the effective status and the bundle of a document, so each current pack keeps its result. A document also matches a key when a classifier or the caller gives a fact about the full resource with that key and value.
- Each fact has an origin: the resource itself, built-in code, or the rule layer of the classifier that gave it. A rule and a classifier count only the facts of their own layer, of a higher layer, of the resource itself and of built-in code. A classifier rule of a bundle thus names parts for the rules of that bundle, and it cannot make a rule of the configuration pass. The owner of a rule can permit the facts of lower layers, with `trust-lower-facts: true` in a pack or with the list `kb.trust_lower_facts` of the configuration, as `overridable` permits a lower severity.
- The `openspec` profile gives built-in classifiers: classifier rules in an embedded pack for the Purpose section, the delta sections, the requirements and the scenarios, and classifiers in code for the scenario clauses and for the EARS sentences and their roles. A comparison test proves that a projection of the view is equal to the result of `parse_spec`, and it names each kind of text for which the two are different by design.
- `moonrockz/ears` gives the range of each role of a parsed sentence, so that a classifier can put the role on the text.
- The server has a read command, `read_resource_view`, for a document in the workspace tree. It uses its built-in classifiers: one base rule that gives the type `Purpose` to a section `Purpose` of each Markdown document, and the classifiers of the `openspec` profile for a file in the `openspec/` tree. The server makes each view with one pure function, from a text and a prepared context, and it reads the project lexicon with the bounded read of a document. The reply gives each fact with each origin that the view has for it.
- In the Structured mode of Review and of the Knowledge Base reader, the web UI makes the section cards of a document in the workspace tree from the parts of its view, and shows one tag on a card for each type fact of its part. Review makes the requirement cards from the requirements that built-in code names, each with a name, and the EARS highlights from the facts. The UI draws the cards from the text of `read_document_text` with the fingerprint of the view, so the rule of `app/comments` for marks stays.
- The cards keep the add-comment controls, the inline composers, the marks and the pins of `app/comments`. The key of its part identifies a card.
- The web UI no longer parses a sentence with the EARS grammar, the word `PURPOSE` is no longer in its code, and its dependency on `moonrockz/ears` goes.

Out of scope:

- Scores, weights, points and the rubric (`score-resources-from-facts`).
- Classifier rules in Rego, the pairs of a `RENAMED Requirements` section as facts, and the removal of `parse_spec` and of the OpenSpec parser of the server (`add-rego-classifier-tier`).
- Word documents and other formats (`add-docx-format-adapter`). This change has one provider, for Markdown.
- A store of facts. The server makes a view for each request.
- A classifier rule in a pack that gives a type to a full document. The type of a document comes from its frontmatter or from a profile, as it does now.
- Classifier rules from the rule packs of a workspace in the server. The server uses the built-in classifiers. The library and `kb validate` use the classifier rules of each pack.
- Containment between resources, such as a change and its documents.
- The tasks of a `tasks.md` as parts with facts. The server and the UI read them as they do now.
- A view of a document from a mount outside the workspace tree. The server has no text command for such a document. The Knowledge Base reader shows it with the section cards of its lines, as now, and with no tag.
- A comment on a part, and a mark or a pin on a requirement card. A comment from a card stays a comment on the full document, and a requirement card has no mark, as `app/comments` requires.
- A tag on a part that has no card of its own, such as a section of level 3 or a code block.
- A command of the CLI that prints a view.

## Capabilities

### New Capabilities

- `resource/structure`: Structure providers, the outline of a resource, parts with keys, kinds and selectors, and the Markdown provider.
- `resource/classification`: Facts about a resource, a part or a range, the vocabulary of facts, the origin of each fact and the facts that a layer trusts, the subject of a view, and the resource view as the one read model.
- `okf/classifiers`: Classifier rules in rule packs, classifiers from profiles, their order, and the EARS classifier.
- `app/resource-views`: The resource view of a workspace document in the server, and cards, tags and highlights from the view in the Structured mode of Review and of the Knowledge Base reader.

### Modified Capabilities

- `okf/rule-packs`: A rule can select parts by facts, a document can match a key of a selector by a fact about the full resource, a new check counts the parts in a target, and a rule counts only the facts that its layer trusts, unless its owner gives the permit.
- `cli/configuration`: The configuration can give a rule the permit to count the facts of lower layers.
- `okf/openspec`: The `openspec` profile gives classifiers, and the structured content is a projection of the resource view.
- `ears/parsing`: A parsed sentence gives the range of each of its roles.
- `contracts/commands`: A command and wire types for the resource view.
- `app/workspace-shell`: The Structured reader of specifications shows EARS badges and highlights from facts and does not parse.

## Tracking

- Change: `moonbase-1g5.2`, in the campaign epic `moonbase-1g5`.
- The task groups get their own issues when the tasks are approved.

## Impact

- `moonrockz/resource`: a new package, `moonrockz/resource/view`, pure, on four targets. No new dependency of the module.
- `moonrockz/okf`: a new dependency on `moonrockz/resource`. New packages for the Markdown provider and the classifiers. `moonrockz/okf/packs` reads the key `classify`, the selector key `part`, the check `parts` and the rule key `trust-lower-facts`, `PolicyLayer` and `PlannedRule` get a field for the permit, and `Finding` and `Issue` get the key of a part. `moonrockz/okf/openspec` gets the built-in classifiers and the projection `SpecModel::of_view`. `parse_spec` stays.
- `moonrockz/ears`: a parsed requirement gives the ranges of its roles. No current function changes.
- `moonrockz/mission-control-contracts`: the command `read_resource_view` and its wire types.
- `moonrockz/mission-control-server`: the operation for the command, a pure function in `pkgs/server/core` that makes a view from a text and a context, and the base classifier rule. The OpenSpec parser of the server stays.
- `moonrockz/mission-control-web`: the Structured mode of Review and of the Knowledge Base reader reads the view. The dependency on `moonrockz/ears` goes. `apps/web/theme/styles/page.css`, its generated file and `pkgs/server/ui/bundle.mbt` change with it.
- `moonrockz/mission-control-cli`: `kb validate` runs packs with classifier rules and part selectors through the library. The `kb` section of the configuration gets the key `trust_lower_facts`. No new command and no new option.
- `moonrockz/mission-control-tests`: laws for the outline, the facts and the view, and the comparison with `parse_spec`. The comparison reads the real `openspec/` folder, so it is in `tests/okf-openspec-acceptance`, which `mise run validate:openspec` runs.
- `moonrockz/mdc` and `moonrockz/rdf`: used, with no change to their API.
- The publish order needs no change: `moonrockz/resource` is before `moonrockz/okf` in `scripts/publish.mbtx`.
- No file in a workspace changes its format. No breaking change: each current rule pack parses and gives the same findings. No requirement of `app/comments` or `app/knowledge-base` changes.
