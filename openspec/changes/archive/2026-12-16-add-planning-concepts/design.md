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
- A repair of the ledger. The design of the next change must not treat a record of a newer version as damage.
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

The team writes `traceable-intake.md` with the owner, the conditions and the date. A review of a pull request approves the target, and Git keeps each earlier date. This is the same rule as for products and intent ([decision 0010](../../../../kb/mission-control/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md)).

The links and the result are facts with a time and a producer. They go in the ledger, which keeps corrections. No field of the document has progress, so the document and the ledger cannot disagree about it.

One alternative was to keep milestones only in the ledger. The target would then have no review, no conditions in prose and no link from a roadmap in a shared bundle. The other alternative was a status field in the document. A person would then type `80%`, and no evidence would support it.

### DOC-2. A document has its own `id`

The link `milestone:traceable-intake` must stay correct when the team moves the file. The identifier is thus a field and not the path. It follows the rule of an effort identifier: `[A-Za-z0-9][A-Za-z0-9_-]{0,63}`. The document reader, the wire form and the ledger are in packages that do not depend on each other, so each has its own check. One test gives the same valid and invalid texts to the three.

The alternative was the file name when `id` is missing. A new file name would then separate the milestone from its history, and no message would say why. The rule `planning-invalid-id` reports a missing one.

Two documents of one type with the same identifier are ambiguous. The ledger then refuses a new link, and the view shows both documents with no work and with the reason.

An identifier is permanent. If the team archives the milestone `beta` after it was reached, and then writes a different target with the id `beta`, the new target would inherit the result. An archived document thus keeps its identifier and counts as a duplicate. A merge of two branches gives the same report. The ledger makes the same check for each new link and outcome, also when the workspace does not use the profile `planning`, because a warning does not stop a record.

When the first document is removed and not archived, the files show no duplicate. The system then reads the new document as the same milestone, restored. The view shows the date and the producer of the result, so a person can see an old one. The guide tells the team to archive a milestone and not to remove it. The alternative was a generated identifier such as a UUID. It prevents the reuse, but a person cannot write or read it in a link.

### DOC-3. A workstream has a document and is an effort

`Work intake` continues with no planned end. Its document gives the owner and the area of work, which an effort in the ledger does not have. The team also registers it as `effort:workstream:work-intake`, and campaigns contribute to it as to an epic. The identifier joins the two.

The document is optional. A registered workstream without a document shows with its registered title. A document without a registration shows with no work. The alternative was a separate concept beside Effort. The owner decided on 2026-12-15 that a workstream is a kind of effort.

A milestone names its workstream in the document, because the plan says which line of work has the target. The system does not add the work of the workstream to the milestone: a workstream continues after the milestone, so most of its work is for a different target.

### DOC-4. A separate profile named `planning`

A team that uses the profile `product` today must not get new findings because it has a document with the type `Milestone`. The rules are thus in a separate profile. A shared bundle with only roadmaps can use `planning` without the rules for products.

The two profiles share the functions that resolve a path and the definitions of the keys `owner`, `products` and `archived`. A test makes sure that the pair has no conflict.

The text `planning` in `[kb] use` can be the path of a rule pack today, because each name that is not built-in is a path. The built-in name wins from this version, so the pack would stop in silence. The system therefore looks for a file at that path and reports it. The text `./planning` selects the pack.

#### Look-up across bundles

`kb validate` loads only the bundles that the user selects, and the server loads each bundle and mount of the workspace. A link into a mount would then be broken in the command and correct in the server. The planning rules thus get two sets: the bundles to report on, and the bundles of the workspace to look in. The command loads the second set only when the profile `planning` is in use.

A path from a bundle root or from the folder of the document reaches the bundles of the workspace. It cannot reach a mount, because the folder of a mount is different on each machine. A link thus can have the name of the bundle before the path: `shared:streams:/intake.md` is the file `intake.md` of the bundle `streams` in the mount `shared`. This is the name that the product catalog shows. A finding names a file in the same way, so the command and the server give the same text.

The graph of a run gets the link when the run has the bundle of the target. A run for one bundle gives no report of a broken link for a target that the workspace has.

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

The alternative was the entity `Artifact` with the path of the document. Earlier versions can read it, but the ledger could then not refuse a wrong direction, and an effort would count its own milestone as an artifact. Earlier versions cannot read the new entity.

A declared subclass of `Workstream` has the same effect, because the record of a declared kind has its built-in ancestor, and an earlier reader refuses an ancestor that it does not know. These are the first records that close a ledger for an earlier version:

| First record | v0.18.0 | A version with #256 and without this change |
| --- | --- | --- |
| Effort of the kind `Workstream` | Cannot read | Reads it as an unknown kind |
| Effort of a declared subclass of `Workstream` | Cannot read | Cannot read |
| Link or outcome for a milestone | Cannot read | Cannot read |

"Cannot read" is for the private records of a project: an earlier version then refuses each ledger command of that project. In the shared journal, an earlier version reads the other records and reports that the coverage is incomplete. Each row was checked on 2026-12-16 with the released program v0.18.0 and with a build of `125b1c12`, in a private ledger and in a second clone of the journal.

When this change is in the same release as #256, only v0.18.0 and earlier have this limit. The upgrade alone changes no record.

A link needs a document at the time of the record, so a spelling mistake does not become a milestone. After that, the ledger does not need the document.

#### Record a link to a milestone

```mermaid
sequenceDiagram
  participant U as User
  participant S as Server
  participant D as Planning documents
  participant L as Ledger
  U->>S: link campaign to milestone:traceable-intake
  S->>D: active and archived milestones with this id
  alt one document, and it is active
    S->>L: record the link
    L-->>U: recorded
  else none, more than one or archived
    S-->>U: refused, with the identifiers or the files
  end
```

### LED-2. The work of a milestone uses the walk of an effort

The ledger already starts at an effort and follows `contributes-to` and `executes-for` back. It also follows `produces-artifact` forward, and it visits each entity one time. The milestone is a new start of the same walk. One pull request through two campaigns thus counts one time, and a circle ends.

The view shows counts and not a percentage. The ledger knows the pull requests that somebody linked, and not the work that nobody wrote down. `3 of 4` would look like an exact progress.

The ledger has two scopes that do not mix: the private records of the clone, and the shared journal. The planning data uses one of them, as the ledger reports do, with private as the default. A sum of both would count a published fact two times or bring back a link that a person retracted and did not publish. A clone with no private record would show only zeros, so the view then names the shared scope.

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

The current date is the date of the server in UTC, as for the date of an archived document. The reply has this date, so a person in a different time zone can see why a milestone is overdue. When the ledger cannot give the result, the state is `unknown` and not Open.

### LED-4. A feature push accepts no new effort

The owner agreed that a feature is a result. The kind `feature-push` mixes the two. The ledger refuses a new effort of this kind and names `epic` and `campaign`.

The refusal is also for a link or an outcome. The ledger accepts a link to an effort that nobody registered, so a refusal only at the registration would let a script start a new feature push with a link. An effort is known when a registration or an earlier link or outcome of the project names it.

Records of v0.18.0 have the kind, so the enum case, the class and the label stay. A registration that repeats the same data as the record succeeds, as it does for each kind today, because scripts repeat commands. A class that a team declared below `mc:FeaturePush` also stays valid, because a team made that decision in its own vocabulary.

The alternative was a warning for one release. The project is before 1.0 and a warning in a script is easily missed.

### VOC-1. The new names are built-in names

`Milestone`, `Roadmap` and `Workstream` go to the vocabulary and to the reserved names. A workspace that declared its own `Workstream` with #256 gets the warning `declared-type-invalid`. Its efforts in the ledger have the IRI of its class, so they keep their kind. The guide gives two solutions: use the built-in class, or change the label.

A class with no built-in ancestor gives no report, also when it has the label `Milestone`. This is the rule of #256 for each built-in name: an ontology that has nothing to do with Mission Control gives no new warnings.

`.mission-control/dictionary/local.ttl` has the same three terms as glossary entries. They are concepts and not classes, so they do not conflict. This change adds a `skos:exactMatch` from each entry to its class.

### UI-1. The view is in Products

The roadmap answers when a product gets its next result, so it is a third view beside `Catalog` and `Capabilities`. The strip has no room for one more item: [decision 0020](../../../../kb/mission-control/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md) says that two items must merge first.

The alternative was Intent, which holds one idea until it is ready. A roadmap spans many ideas and also the delivery.

The documents open in the reader, where a person can edit them as each other document. The view writes only to the ledger (UI-2).

The item of the strip has the name `Config DB` today. The panel `Your setup` of the catalog is about the instance and not about the plan, so the view `Roadmap` does not show it.

### UI-2. The view corrects what it shows

The owner decided on 2026-12-16 that a command to copy is not sufficient when a milestone has no work. The view gives two ways: a panel, and an agent that has the context. The command stays as the third way. The same rule applies to the result of a milestone, but there no agent takes part, because only a person reaches a milestone (LED-3).

The panel shows the efforts, the work items and the pull requests that the project knows, and a person selects the ones that move the milestone. One change adds and removes links together. The server makes the change in one step under the lock of the project, so a refusal leaves no part of it. The reply has the new links, so the person can undo it.

#### Where the work in the panel comes from

| Work | Source | Reference in the ledger |
| --- | --- | --- |
| Effort | The efforts that the ledger has | `effort:<kind>:<id>` |
| Tracked GitHub issue, Discussion or failed attempt | The private list of `mission-control work` | `work:work-<hash>`, the identifier that it already has |
| Pull request | The sources of `Today`, and the ledger | `pr:<host>/<repository>#<number>` |
| Other work item | The sources of `Today`, and the ledger | `work:<id>`, when the identifier is valid in the ledger |

An open GitHub issue that nobody tracks has no stable identifier in the ledger, so the panel does not show it. It says how to track one.

The server writes the name of the person as it does for a comment: the address of the Git configuration. The panel shows this name before the person saves. A name that the browser sends would be a claim that nobody checks.

### AGT-1. The agent suggests a link, and a person makes it

The agent action `link-work` starts with the document of the milestone, its roadmap, its links and the same list of work as the panel. The session continues for more than one turn, because the agent can ask a question. It is read-only.

#### From a suggestion to a link

```mermaid
sequenceDiagram
  participant U as Person
  participant W as View
  participant S as Server
  participant A as Agent
  U->>W: Find work with an agent
  W->>S: start link-work for the milestone
  S->>A: milestone, links and list of work
  A-->>S: text, and references with a reason
  S->>S: keep only references from the list
  S-->>W: text and suggestions
  U->>W: Link
  W->>S: change the links of the milestone
```

The agent can only select from the list, so it cannot invent an issue. The server removes a reference that is not in the list and says how many it removed. The rationale of the link has the reason from the agent and says that an agent suggested it. The producer is the person.

One alternative was `assist-form`, which permits one turn and no question. The other was an agent with a tool that writes links. A text in an issue could then make the agent write to the ledger.

### SRV-1. One reader for the server and the command

The worker that reads the product catalog has the bundles, the mounts and the type index. The planning reader uses the same loaded workspace and gives typed records. The server adds the ledger data. The view and `planning list` show that one reply, so they cannot disagree.

When the ledger cannot be read, the reply has the documents and the reason. A count is then absent and not zero.

`--type milestone` gives also the declared subtypes, because the type index knows the built-in ancestor of each one. `--type "Release Gate"` gives only that exact type. The index does not keep the steps between two declared types, and no other part needs them.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Earlier versions cannot read a ledger with a milestone | The release notes and the guide say it. No record changes before a person adds the first link |
| A team writes a plan and nobody links the work | The view shows a milestone with no work clearly, and gives the command that adds a link |
| A person declares a milestone as reached too early | The view shows who recorded it and lists the conditions beside the result. A correction removes it |
| A document with the type `Milestone` has a different meaning today | The rules are opt-in. The view shows the document, and `archived: true` removes it |
| A withdrawal that is published before its link is lost in the shared journal today | This is a fault of the ledger and not of this change. It has its own tracker item, and task 2.7 depends on it |
| A large workspace makes the view slow | The reader uses the cache of the product catalog. A test measures no time, and a benchmark records it |

## Migration Plan

1. No file changes. A team starts with one milestone document and the profile `planning`.
2. A script that registers a `feature-push`, or links work to a new one, must use a different kind, such as `epic`.
3. A workspace with a rule pack at the path `planning` writes `./planning` in `[kb] use`.
4. To go back, remove the documents and the profile. The records of LED-1 stay in the ledger and need this version or a later one.

## Adversarial review

One independent review on 2026-12-16 checked the proposal at commit `89ddfab8` and said that it does not hold. This design has the corrections. A finding closes when the tests of its task pass.

| Finding | Decision | Task |
| --- | --- | --- |
| 1. A declared workstream also closes the ledger for earlier versions | LED-1 | 2.1, 2.5 |
| 2. A new milestone can inherit the result of an old one with the same identifier | DOC-2 | 1.3, 2.3 |
| 3. The type index cannot list the subtypes of a declared type | SRV-1 | 3.3 |
| 4. A withdrawal that is published first is lost | Risks, a separate tracker item | 2.7 |
| 5. The plan does not say which scope of the ledger it uses | LED-2 | 3.1 |
| 6. The command and the server look in different bundles | DOC-4 | 1.4 |
| 7. The profile name hides a rule pack with the same path | DOC-4 | 1.4 |
| 8. A link can start a new feature push | LED-4 | 2.6 |
| 9. An unrelated class with a reserved label gives no report | VOC-1 | 1.1 |
| 10. The rule for the first character of an identifier is missing | DOC-2 | 1.2 |

## Open Questions

- The view can also show a milestone on Home when it is near its date. Decide this after the first use.
