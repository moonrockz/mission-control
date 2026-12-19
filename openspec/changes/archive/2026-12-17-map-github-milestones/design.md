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

The profile `planning` checks only the form of the address (`milestone-invalid-mapping`). It does not know the platforms, because the knowledge library has no readers and an unknown platform is not an error. It removes only equal texts. The server then uses the standard form of the platform, so two forms of one address are one counterpart. For an unknown platform, only equal texts are one.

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

A milestone with more items needs more calls with the two cursors, at most 10 in total. The query and its variables are fixed, as in `project_items.mbt`, and `is_work_read` accepts only arguments that the reader makes from a valid owner, name, number and cursor. The call is a `POST` because GraphQL needs it, and the query has no mutation. `gh` changes the type of a value that it gets with `-F`, and reads a file when the value starts with `@`. The reader thus uses `-F` only for the number, which has only digits, and `-f` for the owner, the name and the cursors. A cursor has only characters of base64.

For a repository that does not exist, `gh` ends with exit code 1 and puts the reason in its output. The function `gh_call` drops that output, so this reader looks at it itself.

The limit of time for this read is 30 seconds for one call, because 5 seconds is shorter than a normal call on this computer. Nobody waits for it (SRV-2).

The reader refuses an answer that is not complete: a missing total, an item without an ID, or a title with control characters. The result is then a failure and not a smaller number.

| Answer | Text for the person |
| --- | --- |
| `gh` is not installed | GitHub work is not counted. Install the GitHub command, then refresh |
| `gh` has no login (exit code 4) | GitHub work is not counted. Run `gh auth login`, then refresh |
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

The view does this when it opens, after `Refresh` and after a saved mapping. When it opens, it asks only for facts that are older than one minute. It does nothing on a timer. `planning list` makes the same three calls and prints one time.

A server of an earlier version replies 404 to `refresh_counterparts`. The command then prints the plan and says that this server cannot read counterparts.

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

All refreshes of the server share one limit of 4 reads at one time. Each address has at most one read that runs and one that waits. A new request joins the read that waits, and not the one that runs, because the person possibly made a change in GitHub after it started. The answers of one address thus come in order.

One refresh has at most 50 addresses, the ones first that had no read for the longest time, and 45 seconds. An address that it does not reach keeps its earlier facts with the reason. The command waits at most 60 seconds for a reply (`running.mbt:58`), so the refresh must end before that. A read that started continues after the 45 seconds, up to its own limit, and the next request has its facts. The example project makes no outside reads, as now.

The alternative was one command that waits for GitHub. The plan would then open after 4 seconds or more, and each later reload for a ledger change would wait again.

### APP-1. The contracts get optional fields

| Item | Content |
| --- | --- |
| `PlanningMilestone.counterparts` | The list of counterparts. Not in the JSON when it is empty, so a milestone with no mapping has the same bytes as before |
| A counterpart | The address, the word of the platform if there is one, and one of `Read`, `NotRead`, `NotReadYet`, `NoReader` |
| `Read` | The title, the current address, open or closed, the four totals, the time, and the problem of a later read if there is one |
| `refresh_counterparts` | Reads the counterparts of a workspace |
| `list_counterpart_choices` | The open counterparts that each platform offers for the project, with the word of the platform |
| `preview_milestone_mapping` | The file, its fingerprint, the lines before and after, and the check of each new address |
| `save_milestone_mapping` | Writes the same change when the fingerprint is equal |

The JSONL record `planning.milestone` gets the same optional list and version `0.1.1`. The rule of the schemas permits an optional field with a change of the patch part. The field `work` keeps its meaning, the distinct work that contributes to the milestone, and its description says that the work of the counterparts is in it. The list lets a script see which part is from a platform and if it is complete.

The commands are for the internal connection only, as the other ones of the plan. An agent does not get them as tools. An agent that controls a shell can start `mission-control planning map`, and Mission Control cannot see that. The same is true for each command that writes.

The command stays although the conditions of the milestone do not need it, because each operation is in the command and in the view ([decision 0004](../../../kb/mission-control/decisions/0004-each-operation-is-a-contract-command.md)). Its first run only shows the change and a fingerprint. The second run must have that fingerprint, so a person always sees the change first.

### AUT-1. The save writes one field of one file

The owner permits this one exception to the rule that the view changes no document. Preview and save use the same pure function: text and list of addresses in, new text out. The save has these steps under the lock of the workspace:

1. Check that the user can write in this workspace and that the bundle is in the workspace and not in a mount.
2. Check that the path is in the workspace and that no part of it is a symbolic link.
3. Read the file and compare its fingerprint with the one of the preview. When they are different, write nothing and reply with a new preview.
4. Change `maps_to`, read the result again and check that the other fields are equal.
5. Replace the file in one step.

A hand-written address can have a `/` at the end or a query. The save writes the standard form of the new addresses and keeps the text of the others.

An address that the platform refuses can be saved, because the person can be offline. The preview says that the check failed and why.

There is no `Undo`. The person confirms an exact change of one line, can remove the mapping in the same place, and has the file in Git. An `Undo` that keeps the earlier bytes must also prove that the latest save is the one of this person, and no condition needs it.

The change is in the working copy of the person. The view says that the team sees it after a commit. Mission Control does not commit.

### UI-1. The detail of a milestone has the counterparts

On 2026-12-17 the owner confirmed that the roadmap view moves from Linked Data to the first position in Delivery, before Build and Review. A person can open Delivery across the entire suite without choosing a repository first and narrow the view to one project. A direct link from Home still opens the selected run.

Each roadmap puts its milestones in order and gives each one a confidence level. When two roadmaps include the same milestone, they share its conditions, work, mappings and recorded result. Each change to a mapping still targets the document in its own workspace.

Keep the progress line that connects the milestones of a roadmap. Each marker shows the position of the milestone or a checkmark when a person has recorded that it was reached. The accessible text keeps both the position and the result. Closing all the work items does not change the marker to a checkmark.

Roadmaps expands a milestone in place and shows a short list of its work. Milestones includes independent milestones and shows the full list with separate filters for open work and pull requests. Return to the same roadmap and position. Use the same distinct contributions as the counts. Read issue and pull request titles and states with the existing query. Keep unknown states explicit. Keep each project and workspace identity with its documents, including when names coincide. As on Home, the entire suite includes the registered projects in the activity list. Use the active workspace of the open project and a default workspace for each other project. Report each unavailable project separately. A refresh uses the server limit per workspace.

The web client asks for individual contributions with the optional flag `attached` in `list_planning`. Other clients keep the same data as before. The server uses the same walk as the counts and adds available titles and states from local tracking for private records, and from the platform for mapped work. Only the fixed counterpart queries can read up to 512 KiB of standard output per page. Other reads and diagnostics keep the 32 KiB limit.

The independent review of the revised design at `2bc5ea26` on 2026-12-17 found the two-tab keyboard rule, the missing work details and the scope ambiguity. The shell delta, the attached work projection and the workspace rules above address them.

 The detail has one row for each counterpart below the work: the word of the platform, the title as a link, open or closed, the two totals and the time of the read. With no counterpart, the detail has only the button `Map this milestone`.

The panel to map has the current counterparts, also the closed ones, then the open ones that each platform offers below the word of the platform, a field for an address and the preview with the lines before and after. The button that writes is available only with a preview. The state of a read and each failure is a text, and a screen reader gets a change of it one time. The owner approves a mockup before the code of the view starts.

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

## Adversarial review

One independent review on 2026-12-17 checked commit `cb51eb5f` and said that the change holds with conditions. This design has the corrections. A finding closes when the tests of its task pass.

| Finding | Decision | Task |
| --- | --- | --- |
| 1. A refresh of 90 seconds is longer than the 60 seconds of the command | SRV-2, 45 seconds | 3.2, 5.1 |
| 2. `Undo` can remove the change of a different person | AUT-1, no `Undo` | None |
| 3. A newer command fails with an earlier server | SRV-2 | 5.1 |
| 4. Parallel refreshes have no limit, and the same addresses can always stay unread | SRV-2 | 3.2 |
| 5. The view and the commands have rules only for GitHub | SRC-1, UI-1 | 3.5, 4.1 |
| 6. Validation does not know the key `maps_to` | DOC-1 | 1.3 |
| 7. Two layers compare addresses in different ways | DOC-1 | 1.2, 2.1 |
| 8. The argument types of `gh` are not named | SRC-2 | 2.3 |
| 9. The reason for a missing repository is lost | SRC-2 | 2.2 |
| 10. The meaning of the counts in the JSONL record changes | APP-1 | 5.1 |
| 11. The list has no closed counterpart, so nobody can remove it | UI-1 | 4.1, 6.3 |

The check of the delivery manager on the same day recommended a smaller scope: no `Undo` and no commands that map. The first part is done. The commands stay because of decision 0004.

## Open Questions

- Whether `Today` also shows the counterpart of an item. Decide this after the first use.
