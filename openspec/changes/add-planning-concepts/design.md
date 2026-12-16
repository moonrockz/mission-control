# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts are from `main` at commit `125b1c12`.

- The type index of #256 finds the nearest built-in ancestor of a declared class. It takes its built-in classes from the intrinsic vocabulary, so a class that this change adds there can have subtypes at once.
- The product profile is opt-in with `[kb] use = ["product"]`. The catalog shows product documents also without it.
- Two profiles conflict only when they give different allowed values for one key. Both can thus define `owner` and `products`.
- The ledger decoder refuses an entity that it does not know (`decode_entity_ref_json` in `links_codec.mbt`). It keeps an effort kind that it does not know since #256.
- The ledger already has the relation `contributes-to`, outcomes with the status `Achieved`, and one walk that counts each entity of an effort one time.
- An effort in the ledger has an identifier, a kind, a title and a rationale. It has no owner.

## Goals / Non-Goals

**Goals:**

- One place for each fact: the plan is in the documents, and what happened is in the ledger.
- The same path for a built-in type and a declared type.
- A workspace with no planning document gets the same results as before.

**Non-Goals:**

- A schedule. The system does not calculate a date and does not move one.
- A second store. The change adds no database and no file format.

## Decisions

The worked example is the intake work of this repository. The team wants outside work to be traceable to delivery by 2027-01-31.

#### From the plan to the view

```mermaid
flowchart LR
  subgraph Documents in Git
    R[Roadmap Q1 2027] -->|order and confidence| M[Milestone traceable-intake]
    M -->|belongs to| W[Workstream work-intake]
  end
  subgraph Workflow ledger
    C[Campaign github-intake] -->|contributes-to| ME[milestone:traceable-intake]
    P[Pull request 247] -->|contributes-to| C
    O[Outcome Achieved] -->|about| ME
  end
  M -. same identifier .- ME
  M --> V[Planning data]
  ME --> V
```

### DOC-1. The plan is a document, and what happened is in the ledger

The team writes `traceable-intake.md` with the owner, the conditions and the date. A review of a pull request approves the target, and Git keeps each earlier date. This is the same rule as for products and intent ([decision 0010](../../../kb/mission-control/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md)).

The links and the result are facts with a time and a producer. They go in the ledger, which keeps corrections. No field of the document has progress, so the document and the ledger cannot disagree about it.

One alternative was to keep milestones only in the ledger. The target would then have no review, no conditions in prose and no link from a roadmap in a shared bundle. The other alternative was a status field in the document. A person would then type `80%`, and no evidence would support it.

### DOC-2. A document has its own `id`

The link `milestone:traceable-intake` must stay correct when the team moves the file. The identifier is thus a field and not the path. It follows the rule of an effort identifier: 1 to 64 letters, digits, `-` or `_`.

The alternative was the file name when `id` is missing. A new file name would then separate the milestone from its history, and no message would say why. The rule `planning-invalid-id` reports a missing one.

Two active documents of one type with the same identifier are ambiguous. The ledger then refuses a new link, and the view shows both documents with no work and with the reason.

### DOC-3. A workstream has a document and is an effort

`Work intake` continues with no planned end. Its document gives the owner and the area of work, which an effort in the ledger does not have. The team also registers it as `effort:workstream:work-intake`, and campaigns contribute to it as to an epic. The identifier joins the two.

The document is optional. A registered workstream without a document shows with its registered title. A document without a registration shows with no work. The alternative was a separate concept beside Effort. The owner decided on 2026-12-15 that a workstream is a kind of effort.

A milestone names its workstream in the document, because the plan says which line of work has the target. The system does not add the work of the workstream to the milestone: a workstream continues after the milestone, so most of its work is for a different target.

### DOC-4. A separate profile named `planning`

A team that uses the profile `product` today must not get new findings because it has a document with the type `Milestone`. The rules are thus in a separate profile. A shared bundle with only roadmaps can use `planning` without the rules for products.

The two profiles share the functions that resolve a path and the definitions of the keys `owner`, `products` and `archived`. A test makes sure that the pair has no conflict.

### RDM-1. The roadmap gives the order, and the confidence is an open value

```yaml
type: Roadmap
title: First quarter of 2027
owner: Product team
milestones:
  - milestone: /milestones/traceable-intake.md
    confidence: high
  - milestone: /milestones/github-milestones.md
    confidence: medium
```

The order of the list is the plan. The system does not sort by date, because a team can expect a milestone with no date before one with a date. The confidence is on the entry and not on the milestone, because two roadmaps can have different opinions about one milestone.

`high`, `medium` and `low` get a style in the view. A different word stays as it is, as for the availability of a capability.

### LED-1. A milestone is an entity of the ledger

The campaign gets the link `contributes-to` with the target `milestone:traceable-intake`. The ledger needs the new entity `Milestone` with the project and the identifier.

The alternative was the entity `Artifact` with the path of the document. Earlier versions can read it, but the ledger could then not refuse a wrong direction, and an effort would count its own milestone as an artifact. Earlier versions cannot read the new entity, so the release notes give the same warning as for a declared kind. The warning is about the first link, not about the upgrade.

A link needs a document at the time of the record, so a spelling mistake does not become a milestone. After that, the ledger does not need the document.

#### Record a link to a milestone

```mermaid
sequenceDiagram
  participant U as User
  participant S as Server
  participant D as Planning documents
  participant L as Ledger
  U->>S: link campaign to milestone:traceable-intake
  S->>D: active milestones with this id
  alt one document
    S->>L: record the link
    L-->>U: recorded
  else none or more than one
    S-->>U: refused, with the identifiers or the files
  end
```

### LED-2. The work of a milestone uses the walk of an effort

The ledger already starts at an effort and follows `contributes-to` and `executes-for` back. It also follows `produces-artifact` forward, and it visits each entity one time. The milestone is a new start of the same walk. One pull request through two campaigns thus counts one time, and a circle ends.

The view shows counts and not a percentage. The ledger knows the pull requests that somebody linked, and not the work that nobody wrote down. `3 of 4` would look like an exact progress.

### LED-3. Only a recorded outcome reaches a milestone

The conditions are prose, so a person must say that they are true. The ledger has the observation `outcome` with the status `Achieved`. The milestone becomes a possible subject of it, and a correction works as for each other fact. The ledger uses the last outcome that is not retracted, superseded or disputed. Thus, when a person retracts the last one, the outcome before it counts again.

The owner is free text in the document and the producer is free text in the ledger, so the system cannot prove that they are one person. It shows both names. A rule that only the owner can record the outcome needs a producer that the ledger can verify, and no change has that today.

#### Result that the view shows

```mermaid
stateDiagram-v2
  [*] --> Open
  Open --> Overdue: the target date is in the past
  Overdue --> Open: the document gets a later date
  Open --> Reached: outcome Achieved
  Overdue --> Reached: outcome Achieved
  Reached --> Open: no valid outcome is Achieved
```

`PartiallyAchieved` and `NotAchieved` show as text beside Open or Overdue.

### LED-4. A feature push accepts no new effort

The owner agreed that a feature is a result. The kind `feature-push` mixes the two. The ledger refuses a new effort of this kind and names `epic` and `campaign`.

Records of v0.18.0 have the kind, so the enum case, the class and the label stay. A registration that repeats the same data as the record succeeds, as it does for each kind today, because scripts repeat commands. A class that a team declared below `mc:FeaturePush` also stays valid, because a team made that decision in its own vocabulary.

The alternative was a warning for one release. The project is before 1.0 and a warning in a script is easily missed.

### VOC-1. The new names are built-in names

`Milestone`, `Roadmap` and `Workstream` go to the vocabulary and to the reserved names. A workspace that declared its own `Workstream` with #256 gets the warning `declared-type-invalid`. Its efforts in the ledger have the IRI of its class, so they keep their kind. The guide gives two solutions: use the built-in class, or change the label.

`.mission-control/dictionary/local.ttl` has the same three terms as glossary entries. They are concepts and not classes, so they do not conflict. This change adds a `skos:exactMatch` from each entry to its class.

### UI-1. The view is in Products

The roadmap answers when a product gets its next result, so it is a third view beside `Catalog` and `Capabilities`. The strip has no room for one more item: [decision 0020](../../../kb/mission-control/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md) says that two items must merge first.

The alternative was Intent, which holds one idea until it is ready. A roadmap spans many ideas and also the delivery.

The view only reads. The documents open in the reader, where a person can edit them as each other document.

### SRV-1. One reader for the server and the command

The worker that reads the product catalog has the bundles, the mounts and the type index. The planning reader uses the same loaded workspace and gives typed records. The server adds the ledger data. The view and `planning list` show that one reply, so they cannot disagree.

When the ledger cannot be read, the reply has the documents and the reason. A count is then absent and not zero.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Earlier versions cannot read a ledger with a milestone | The release notes and the guide say it. No record changes before a person adds the first link |
| A team writes a plan and nobody links the work | The view shows a milestone with no work clearly, and gives the command that adds a link |
| A person declares a milestone as reached too early | The view shows who recorded it and lists the conditions beside the result. A correction removes it |
| A document with the type `Milestone` has a different meaning today | The rules are opt-in. The view shows the document, and `archived: true` removes it |
| A large workspace makes the view slow | The reader uses the cache of the product catalog. A test measures no time, and a benchmark records it |

## Migration Plan

1. No file changes. A team starts with one milestone document and the profile `planning`.
2. A script that registers a `feature-push` must use a different kind, such as `epic`.
3. To go back, remove the documents and the profile. Records in the ledger for a milestone stay and need this version or a later one.

## Open Questions

- The view can also show a milestone on Home when it is near its date. Decide this after the first use.
