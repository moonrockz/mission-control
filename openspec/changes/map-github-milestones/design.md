# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts are from `main` at commit `1f56ff17` and from read-only calls to GitHub on 2026-12-17.

- The plan is in documents, and the work and the results are in the ledger (DOC-1 of `add-planning-concepts`). The analysis worker reads the documents, and `list_planning` adds the counts of one scope of the ledger.
- `LedgerLinkState::contributing_work` walks from a milestone to its work. It counts each entity one time by its work key. The key of a pull request is its host, repository and number.
- A tracked issue is a work item with the ID `work-<sha256>`. The text of the hash has the workspace and the node ID of the issue (`IssueKey`), so one issue has a different ID in each workspace.
- The server runs `gh` only with exact argument lists that it knows (`tool_refusal`). The output of a read of work has a limit of 32,768 bytes. The time limit of a call is 5 seconds.
- `@edit.set_raw_keys` changes one key of the frontmatter and keeps each other byte. The product forms already write a file with a fingerprint, a lock for the workspace, a check that the path stays in the workspace, and an atomic replacement.

| Check | Result |
| --- | --- |
| ID of issue 43154 of `microsoft/vscode` by REST, by GraphQL and by `gh issue view` | The same text in the three |
| One GraphQL call for a milestone with its totals, 100 issues and 100 pull requests | Works, 6,065 bytes, cost 1 |
| Time of one call on the computer of the owner, under load | 3.9 to 4.2 s for GraphQL, 3.1 to 10.5 s for REST |
| Number of a milestone that does not exist | Exit code 0 and `milestone: null` |
| Repository that does not exist or that the login cannot see | Exit code 1 and `NOT_FOUND` |
| Repository with a new name | GitHub follows the earlier name and gives the current one |
| `Backlog` of `microsoft/vscode` | 5,347 open and 11,623 closed items, so a limit is necessary |

## Goals / Non-Goals

**Goals:**

- A milestone is complete with no outside platform. A mapping adds work to it and takes nothing from it.
- The core knows platforms only through one port. GitHub is its first implementation.
- The plan opens at the same speed with and without a mapping.
- A number on the screen is correct, or the view says what it does not have.

**Non-Goals:**

- Two records that always agree. The team can give the two sides different titles and dates, and Mission Control reports both.
- A copy of GitHub on disk. The facts are in memory, and a restart reads them again.

## Decisions

The worked example is the milestone `self-corrections` of a billing team, with the GitHub milestone `acme/billing` number 7.

#### From GitHub to the view

```mermaid
flowchart LR
  D[Document self-corrections] -->|maps_to| A[Address of the counterpart]
  A --> P{Platform port}
  P -->|GitHub reader| G[gh: one fixed query]
  G --> F[Facts and items in memory]
  L[Workflow ledger] --> W[One walk, each item one time]
  F --> W
  W --> V[Planning data]
  F --> V
  O[Recorded outcome] --> V
```

### DOC-1. The mapping is the field `maps_to` of the document

```yaml
maps_to: [https://github.com/acme/billing/milestone/7]
```

The owner selected the document. The mapping is then in Git, a review sees it, a second clone has it, and the ledger needs no new record. This also keeps the change apart from `repair-ledger-records`.

The value is an address that a person can copy from the browser. It says which platform it is, so the field needs no second key. The value is a list because a target can need work in two repositories, and a GitHub milestone belongs to one repository. A single text is read as a list of one, as for `products`.

The name does not have `github` or `milestone` in it. Jira calls its equivalent a version and Linear calls it a project milestone. The alternative `github_milestones` needs a new field for each platform, and each rule and view must then know each field.

The profile `planning` checks only the form of the address (`milestone-invalid-mapping`). It does not know the platforms, because the knowledge library has no readers and an unknown platform is not an error.

### DOC-2. No mapping is a normal state

The owner said that a milestone lives independently of GitHub and that no connection is acceptable. The rules are:

- No rule, note or view says that a milestone has no counterpart. The detail has one quiet control to add one.
- The server starts no `gh` process for a plan with no counterpart. A test counts the processes.
- A counterpart never changes the title, the conditions, the owner, the date or the status.
- When a person removes the mapping, the milestone keeps its linked work and its result.

### SRC-1. Platforms are behind one open trait

```moonbit
pub(open) trait CounterpartSource {
  /// The word of the platform for its concept, such as "GitHub milestone".
  fn label(Self) -> String
  /// The address in its standard form, when it is an address of this platform.
  fn address(Self, String) -> CounterpartAddress?
  fn read(Self, FolderPath, CounterpartAddress) -> Inquiry[Result[CounterpartReading, CounterpartFailure]]
  fn choices(Self, FolderPath, String?) -> Inquiry[Result[CounterpartChoices, CounterpartFailure]]
  /// The work item of the ledger that a tracked item has in a workspace.
  fn work_item(Self, WorkspaceRef, OutsideItem) -> WorkItemRef?
}
```

A reading has neutral facts: the title, the address, open or closed, the totals, and the items. An item is a work item with the ID of the platform, or a pull request with its host, repository and number. The server has a list of sources and asks each one for `address`. The counts, the store, the contracts, the view and the commands use only this trait.

An acceptance test adds a second source with the word `Test version` and addresses of `https://tracker.example/`. It maps a milestone to it, counts the work and saves the mapping. The test fails when a part of the core has a rule only for GitHub.

A class in RDF is not sufficient for a new platform, because RDF cannot say how to read it. RDF extends the other side: a declared subtype of Milestone has the full behavior. In the project dictionary, `GitHub milestone` is a term with `skos:closeMatch` to Milestone, as the terms of BMAD have. An extension that brings a reader is possible later, and the trait is the place for it.

The existing `WorkSource` of `Today` was considered. It gives the open items of one person from the settings of a workspace, with no closed items and no node ID. An extension of it would change `Today`.

### SRC-2. The GitHub reader uses one GraphQL query

The query gives the title, the state, the totals, 100 issues and 100 pull requests. Most milestones need one call. REST needs one call for the milestone and one for each 100 items, and each call is a new process of 3 to 10 seconds here.

A milestone with more items needs more calls with the two cursors, at most 10 in total. The query and its variables are fixed, as in `project_items.mbt`, and `is_work_read` accepts only arguments that the reader makes from a valid owner, name, number and cursor. The call is a `POST` because GraphQL needs it, and the query has no mutation.

The limit of time for this read is 30 seconds for one call, because 5 seconds is shorter than a normal call on this computer. Nobody waits for it (SRV-2).

The reader refuses an answer that is not complete: a missing total, an item without an ID, or a title with control characters. The result is then a failure and not a smaller number.

| Answer | Text for the person |
| --- | --- |
| `gh` is not installed | GitHub work is not counted. Install the GitHub command, then refresh |
| `gh` has no login | GitHub work is not counted. Run `gh auth login`, then refresh |
| `milestone: null` or `NOT_FOUND` | GitHub has no milestone at this address, or your login cannot see it |
| Time limit or other failure | GitHub did not answer. Refresh to try again |

### SRV-1. One walk counts the ledger and the counterparts

The counterpart adds entities to the walk, as if each one had a link to the milestone. The walk then finds the work for a mapped issue also, and a pull request of a campaign and of the GitHub milestone counts one time. Two separate totals with a sum would count it two times.

An issue has one work item ID for each workspace of the project. The server makes the ID for each registered workspace of the project and treats them as one item. It does not write one of them, so a mapped issue does not become a tracked issue.

A pull request is merged when GitHub or the ledger says so, because a merge is final.

When the ledger cannot be read, the work stays unknown. A total with only the GitHub part would look complete. The counterpart still shows its own facts.

The mapped work is the same for the private and the shared scope, because it comes from the document and from the platform and not from a scope.

### SRV-2. The plan shows the latest read, and a refresh reads again

`list_planning` does not call a platform. It adds the facts that the server has in memory. A new command `refresh_counterparts` reads the counterparts of a workspace and replies when it is complete.

#### Open the view

```mermaid
sequenceDiagram
  participant V as View
  participant S as Server
  participant G as GitHub
  V->>S: list_planning
  S-->>V: plan, ledger, latest known facts
  alt a milestone has a counterpart
    V->>S: refresh_counterparts
    S->>G: at most 4 reads at one time
    G-->>S: facts, or a failure
    S-->>V: done
    V->>S: list_planning
    S-->>V: plan with the new facts
  end
```

The view does this when it opens, after `Refresh` and after a saved mapping. It does nothing on a timer. `planning list` makes the same three calls and prints one time.

#### Facts of one counterpart

```mermaid
stateDiagram-v2
  [*] --> NotReadYet
  [*] --> NoReader: unknown platform
  NotReadYet --> Read: answer
  NotReadYet --> NotRead: failure
  NotRead --> Read: answer
  Read --> Read: newer answer
  Read --> ReadWithProblem: later failure
  ReadWithProblem --> Read: answer
```

Only `Read` and `ReadWithProblem` add work to the counts. In each other state, the view and the command say that the counts do not have the work of the counterpart.

Each read has a number from the server. An answer with a smaller number than the stored one is ignored, so a slow first read cannot replace a newer one. One refresh has at most 50 addresses and 90 seconds. An address that it does not reach keeps its earlier facts with the reason. The example project makes no outside reads, as now.

The alternative was one command that waits for GitHub. The plan would then open after 4 seconds or more, and each later reload for a ledger change would wait again.

### APP-1. The contracts get optional fields

| Item | Content |
| --- | --- |
| `PlanningMilestone.counterparts` | The list of counterparts. Not in the JSON when it is empty, so a milestone with no mapping has the same bytes as before |
| A counterpart | The address, the word of the platform if there is one, and one of `Read`, `NotRead`, `NotReadYet`, `NoReader` |
| `Read` | The title, the current address, open or closed, the four totals, the time, and the problem of a later read if there is one |
| `refresh_counterparts` | Reads the counterparts of a workspace |
| `list_counterpart_choices` | The open milestones of a repository |
| `preview_milestone_mapping` | The file, its fingerprint, the lines before and after, and the check of each new address |
| `save_milestone_mapping` | Writes the same change when the fingerprint is equal |
| `undo_milestone_mapping` | Puts back the bytes before the latest save |

The JSONL record `planning.milestone` gets the same optional list and version `0.1.1`. The rule of the schemas permits an optional field with a change of the patch part.

The commands are for the internal connection only, as the other ones of the plan. An agent does not get them as tools. A person can start the command with `--yes` from a shell that an agent controls, and Mission Control cannot see that. The same is true for each command that writes.

### AUT-1. The save writes one field of one file

The owner permits this one exception to the rule that the view changes no document. Preview and save use the same pure function: text and list of addresses in, new text out. The save has these steps under the lock of the workspace:

1. Check that the user can write in this workspace and that the bundle is in the workspace and not in a mount.
2. Check that the path is in the workspace and that no part of it is a symbolic link.
3. Read the file and compare its fingerprint with the one of the preview. When they are different, write nothing and reply with a new preview.
4. Change `maps_to`, read the result again and check that the other fields are equal.
5. Replace the file in one step.

A hand-written address can have a `/` at the end or a query. The save writes the standard form of the new addresses and keeps the text of the others.

An address that the platform refuses can be saved, because the person can be offline. The preview says that the check failed and why.

`Undo` puts back the earlier bytes and not a new list, because the earlier `maps_to` can be a block list with comments. The server keeps the bytes of the latest save of each document in memory, and it writes them only when the file still has the fingerprint of that save. After a restart there is no `Undo`, and the person can remove the mapping.

The change is in the working copy of the person. The view says that the team sees it after a commit. Mission Control does not commit.

### UI-1. The detail of a milestone has the counterparts

The list of milestones shows the counts as now. A row says only when its counts are not complete. The detail has one row for each counterpart below the work: the word of the platform, the title as a link, open or closed, the two totals and the time of the read. With no counterpart, the detail has only the button `Map a GitHub milestone`.

The panel to map has the list of open milestones, a field for an address and the preview with the lines before and after. The button that writes is available only with a preview. The state of a read and each failure is a text, and a screen reader gets a change of it one time. The owner approves a mockup before the code of the view starts.

### CRE-1. What the next change uses

The next change creates a GitHub milestone from a milestone of the plan. It needs a second trait for a platform that can create, with its own permission and confirmation. It then saves the address of the new record with AUT-1. The field, the reads, the counts and the view of this change do not change for it. This change has no code for it.

### SEC-1. What a document can start

A shared bundle can have an address that somebody else wrote. When a user opens the plan, Mission Control then reads that address with the login of the user. The risk is small because the host is fixed, the query only reads, the owner, name and number have strict forms, and the answer goes only to that user. Nothing from the answer goes into the ledger, a document or the shared journal. A title from a platform shows as plain text.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| GitHub changes the form of the node IDs. A tracked issue then has a different ID than the same issue in a milestone and counts two times | The three kinds of read give the same form now. A tracked issue already depends on this ID |
| An issue was tracked in a workspace that the project does not have now | It counts two times when a link is still active. The guide says to remove the link |
| A pull request is in the ledger with an earlier name of the repository | It counts two times. The ledger has this limit today for its own links |
| Somebody moves an issue while the reader is between two pages | One item can be missing until the next refresh. One call for 100 items makes this rare |
| The query does not name the items that the login cannot see | The totals of GitHub have the same limit, so they agree. The view says that the facts are for the login of the user |
| The person forgets to commit the document | The view says that the change is in the working copy |
| `gh` is slow, and many milestones have counterparts | Four reads at one time, and the plan is there before the first one ends |

## Migration Plan

No data changes. A document with `maps_to` opens in an earlier version, which keeps the field and does not count the work. To go back, remove the field or use the earlier version.

## Open Questions

- Whether `Today` also shows the counterpart of an item. Decide this after the first use.
