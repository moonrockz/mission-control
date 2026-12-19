# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts are from `main` at commit `df8dfd39`.

- The private ledger of a project is a folder outside Git. It has one JSONL file for each discovery, one for the links and one for the archived runs, a description of the store (`manifest.json`) and the receipts of the publication.
- The library `eventing-jsonl` 0.6.0 reads the files. Damage in the middle of a file is an error with the number of the line, and the library stops at the first one.
- The ledger opens the library with the policy `RepairTornTail`. The library then cuts each last line that it cannot read, also a complete line with a line ending and a line with a newer format number. It cuts the full group when one change wrote more than one record. A test on 2026-12-16 confirmed the first two cases: the read gave no error and the file was shorter.
- The positions of the records in a file must have no gap. The receipts, the reports and the summaries of archived runs refer to a position.
- A published record has the fact identifier, the producer, the times and the content of the private one. Only the workspace of a handoff is not in it. The receipts connect a private position with the published record.
- One change can write a group of records. Each line then has its index and the size of the group, and the library refuses a group with a missing index.
- The index of the reports compares only the last position of each file.
- The decoder gives the same error for a name that it does not know and for a value that is wrong.

## Goals / Non-Goals

**Goals:**

- A fault that has one certain repair needs no person.
- In each other case the readable records are available again after one confirmation.
- A repair that is wrong is not final.
- The ledger never says something that nobody recorded.

**Non-Goals:**

- A guess about the content of a record. Mission Control does not complete a damaged text.
- A general editor for records.
- A new file format.

## Decisions

The worked example is the milestone `traceable-intake`. The links of the project have 40 records. Record 12 was a link from issue 153 to the milestone, and half of its line is gone. The project published records 1 to 10.

#### From the fault to a good ledger

```mermaid
stateDiagram-v2
  [*] --> Good
  Good --> Damaged: a complete line is not readable
  Good --> Newer: a line has a newer version or an unknown name
  Newer --> Good: the user updates Mission Control
  Damaged --> Good: the server repairs what is certain
  Damaged --> Previewed: the user selects a choice for each record
  Previewed --> Damaged: a file changed
  Previewed --> Repaired: the user confirms
  Repaired --> Damaged: the user undoes the repair
  Repaired --> Good: the user adds the missing link again, or nothing is missing
```

### KEEP-1. Only an unfinished write is removed without a question

The write of a record ends with the line ending. A line without it usually is a write that never succeeded, so the caller got an error and nobody expects the record. The same is true for a group without its last line. The ledger removes this part as today, because a stopped process must not need a person. It saves the bytes in the folder of the copies first, and it does both under the exclusive lock of the store. Without that lock it could cut a write that is in progress.

An editor can also remove the last line ending. If the last line is a valid record with the next position, the ledger adds the line ending and keeps the record.

A complete line is a record that somebody saved. The ledger now reports it in each position of the file. It thus gives the library its own file access. When the library asks to cut a file, the ledger reads the end of the file itself, with the public decoder of the library, and cuts only an unfinished write.

The alternative was a correction only in the library. That is also good and gets its own issue there, but the ledger must keep a copy, and the library does not know the folder for it.

### FND-1. The check reads each line alone

The library stops at the first damaged line. The check uses the decoder of the library for one line and the decoder of the ledger for its content, and it continues after a fault. It then applies the rules of the library across all files: the next position in each file, one technical identifier and one global position for each record, and complete groups. The check also reports a folder that has records and no description, which looks like an empty project today.

| Finding | Example | Choice |
| --- | --- | --- |
| Damaged | No valid JSON, no valid UTF-8, a missing field, a wrong value | Restore or set aside |
| Missing position | 11 is followed by 13 | A marker at 12 |
| Equal line two times | 11, 12, 12, 13 | Remove the second line. A marker would have no free position |
| Two different records with one position | Two lines with 12 | The user selects the one that stays |
| Possibly newer | A higher format number, or an unknown name in a valid record | Update. The user can say that it is damaged |
| Good record with a wrong line | The line is not between its neighbors, has the technical identifier of a different record, or does not agree with its group | Correct the line. The record stays |
| Unfinished write | No line ending, or an unfinished last group | None. KEEP-1 removes it, and the check lists the copy |

An unknown name can also be a damaged letter. The system cannot know this, so it selects the safe reading. The user can disagree for one record, and the preview then says what an update could do.

### AUTO-1. The server repairs what is certain

The owner decided on 2026-12-16 that checks and repairs of data are automatic by default. The server thus starts the check itself, when it opens a project and when a read fails. It repairs a fault alone only when nothing is lost and nothing is a choice:

| Fault | Automatic | Why |
| --- | --- | --- |
| Damaged record with one certain shared record | Yes | The shared record has the same content (RPR-2) |
| Published handoff | No | The shared record has no workspace |
| Equal line two times | Yes | Both lines say the same |
| Valid last record with no line ending | Yes | Only the line ending is missing |
| Receipts or the description of the store | Yes | Both come from the records (RPR-4) |
| Damaged record that nobody published | No | A marker loses the record, and RPR-3 applies |
| Two different records with one position | No | It is a choice |
| Possibly newer record | No | An update reads it |

If records 7 and 12 are damaged, the server restores record 7, and only record 12 waits for the user. `Today` shows it, because a person opens `Today` more often than the view `Roadmap`.

An automatic repair uses the same path as a confirmed one: the locks, the copy, the check of the new bytes and the undo. Its producer is `mission-control` and not a person. The server does not repeat a repair that a user undid, because the next read would otherwise remove the decision of that user.

The server uses only the shared records that the machine has. It starts no network request for a repair. When a later synchronization brings the shared record, the next check can restore it.

The alternative was an automatic marker too. The view would then always be readable, but a lost withdrawal could count as a decision that nobody made.

### RPR-1. A marker keeps the position

Record 12 becomes a marker with the same position, the time, the person, the reason and the identifier of the repair. Lines 1 to 11 and 13 to 40 keep their bytes.

The panel can link four issues in one change, so record 12 can be a part of the group 11 to 14. The marker then has the index and the size of the old line, which the readable lines of the group give. When no line of a group is readable, each marker is a single record. The preview says that a part of one change is missing.

Each reader of the records moves to the next position when it finds a marker. Otherwise, a marker at the end would make the ledger expect position 40 again, and it would refuse each new record.

The alternative was to delete the line and give the later records new positions. The receipts and the archived runs would then refer to wrong records, and 28 good records would change because of one bad one. The history would also not show that something is missing.

The marker has the version number 2, and all other records keep 1. An earlier version thus says that a newer version wrote the record, and not that the ledger is damaged. This is the rule from FND-1, and each later new kind of record uses it.

The marker does not have the damaged text, because that text can have a private path and the marker stays in each report. The text is in the copy.

### RPR-2. Restore only when the identity is certain

If record 7 were damaged, its receipt gives the published record with the fact identifier. The server offers it only when this is the one record that claims position 7, when the fact is at no other position, and when no readable part of the damaged line disagrees. The second record can exist: an earlier version could delete a published record at the end and give its position to a new one. The repair writes it back to position 7 with its first producer and times. The line gets a new technical event identifier and the free global position between its neighbors, because the shared records do not have them. No report uses these two values. The line keeps its index in a group, as a marker does. A restored handoff has no workspace, and the preview says so.

The server does not search for a similar title or a similar time. A wrong restored record would look like a fact that a person recorded. When the receipts are also damaged, only a readable fact identifier in the damaged line connects the two.

Record 12 was never published, so the only choice is to set it aside.

### RPR-3. A missing record gives no permission

A marker can make an earlier fact valid again. If record 12 withdrew a link, the link counts again. If it corrected the result `Achieved`, the milestone is reached again. The system cannot know this. The preview thus shows the readable part of the text, and the active links, the results and the state of each discovery after the repair, so the user can compare them.

To show it is sufficient for a report. It is not sufficient when the ledger permits an action. One rule applies there: a person must record the missing decision again, after the marker.

| Lost record | What it would permit | What the ledger needs first |
| --- | --- | --- |
| Withdrawal, deferral or handoff of a discovery | A handoff of a withdrawn idea, or the same handoff again | A new revision of that discovery |
| Last revision of a discovery | A new revision with the number of the lost one, so that old links show different content | The new number goes past the last readable one by one more for each marker after it |
| Dispute or withdrawal of a fact | A handoff with evidence that somebody disputed | A new record of that fact |
| Hold of an archived run | The removal of its local data | A new disposition or hold for that run |

The alternative was one confirmation for all of this in the preview. A user who wants the plan back would accept it without a look at each handoff.

**First record of a discovery.** The title is in it, and no later record is useful without it. The repair moves the full file of that discovery to the copies. The preview gives the number of good records that go with it. No marker stays in the folder, so the reports count these discoveries from the plans of the repairs.

### RPR-4. Receipts and the description of the store

The ledger can already build a lost receipt from the shared records. The repair moves the damaged file to the copies and uses that function. A publication does not need the receipts to find a record that is already shared, but a later restore does, and the status of a publication also uses them.

`manifest.json` has only a format number and the layout. The repair writes it again only when each line has a format number that this version knows.

### SAFE-1. Copies, locks and the digest

#### One repair

```mermaid
sequenceDiagram
  participant U as User
  participant S as Server
  participant F as Files of the project
  U->>S: preview with a choice for each record
  S->>F: read all files under the lock
  S-->>U: changes, result and digest
  U->>S: confirm the digest and the same choices
  S->>F: take the lock and read again
  alt the files have the same digest
    S->>F: save the copies and the plan with the old and the new digest of each file
    S->>F: replace each file in one step, receipts last
    S->>F: check the new bytes, still under the lock
    S-->>U: repaired, with the identifier for the undo
  else a file changed
    S-->>U: refused, with a new preview
  end
```

The digest covers the bytes of the files before and after the repair and the choices. It thus also changes when new shared records give a different restore. The preview saves nothing, so the confirmation has the same choices again and the server compares the result.

The server takes the lock of the project and then the exclusive lock of the store, so a second process waits. Each file is replaced in one step. If the process stops between two files, each one is complete, and the next check shows what remains.

After the change the server uses the pure check on the new bytes. It does not open the store for this, because the library would wait for the lock that the server has. The repair is good when its positions have no fault and no new fault exists. A different record can still be possibly newer, so the server does not expect that the full ledger is readable. If the check fails, the server puts the copies back and gives the reason.

The server closes its own open store before it releases the lock, so the next read starts from the first byte. The identifier of the last repair or undo goes into the comparison of the report index. Without it, a report from before the repair would stay, because the last position is the same.

A server of an earlier version that has the project open is a danger. It continues from an old position in the file and has the policy that cuts. A review test changed one line to a longer one, and the next read of the old server removed the last record. Mission Control cannot correct a released version. An instance has only one server, and the private ledger is in the folder of the instance. A repair by the server itself thus has no earlier server beside it. A command reads the version in `server.json` and refuses when an earlier server runs.

The copies are in `repairs/<identifier>/` of the project folder, which is outside Git and only for the user. Mission Control never deletes them. They are small, and they are the only place that has the damaged text.

The undo compares each file with the two digests in the plan. It accepts the state before and the state after the repair, so it also works after a repair that stopped. It refuses each different state, because a new record would disappear in silence.

### AGT-1. The agent suggests a new record, not the old one

The readable half of record 12 has `work-153` and `contributes-to`. An agent can see that the target was possibly `traceable-intake`, because records 11 and 13 have it. It suggests that link with the reason. The user selects `Add`, and the ledger gets record 41: a usual link with the name of the user, the current time and a rationale that names record 12 and the agent.

The alternative was that the agent writes the text of record 12 again. The history would then have a record with the old date and the old producer that an agent wrote. Nobody could see the difference later.

The action is read-only and continues for more than one turn, as `link-work` does. It starts from the repair screen. The server accepts a suggestion only when the ledger would accept the record. A result of a milestone is never a suggestion (LED-3 of `add-planning-concepts`).

The damaged text goes to the provider of the agent. The composer shows it first, and the user can remove a part before `Send`.

### UI-1. The screen opens from the fault

The item in `Today` and the note in the view `Roadmap` say that a decision is necessary. Both open the same screen with `Repair records`, so there is no new place in the navigation. After an automatic repair the view `Roadmap` shows only a short note with `Undo`.

The screen has three steps on one page: the damaged records with the choice for each one, the result after the repair, and the confirmation. The choice that loses the least is already selected, so the usual repair needs two selections. The command is below it for a person who prefers the terminal. After the repair, the view shows a short note with `Undo` and `Find what was lost with an agent`.

The owner approves a mockup before the code of the screen, as for the view `Roadmap`.

### CLI-1. The same plan in the terminal

`ledger check` and `ledger repair preview`, `confirm` and `undo` use the same functions as the server. The names follow `ledger publish preview` and `confirm`. `mission-control doctor` checks the setup of a repository and not the data of a project, so it does not repair records.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A user sees an error where the ledger worked before, because the last line is now reported | The message names the record and the repair. Before, the record was lost |
| A user cannot hand off a discovery after a repair and does not know why | The refusal names the marker and the record that is necessary |
| An earlier version cannot read a ledger with a marker | The preview says it before the confirmation. A repair with only restored records has no marker |
| A server of an earlier version has the project open during a repair or an undo | It can cut the last record (SAFE-1). The command refuses until it stops |
| An automatic repair is wrong | It restores only a record that one receipt or one fact identifier proves. The note gives `Undo`, and the copy stays |
| A user sets aside a record that an update could read | The check separates the two cases, the preview warns, and the copy stays |
| A withdrawn link or a corrected result counts again | RPR-3 shows the links and results before the confirmation |
| The copies have private text | They are in the private folder of the project. The publication and the reports do not read it |

## Migration Plan

1. Deliver task group 1 alone. It changes no file format and stops the loss.
2. Deliver the other groups in their order. The first start after the update checks each project that the user opens, and it can repair what is certain.
3. To go back to an earlier version after a repair with a marker, undo the repair. If the ledger has new records after the repair, keep the new version.

## Adversarial review

One independent review on 2026-12-16 checked the first draft and said that it does not hold. This design has the corrections. A finding closes when the tests of its task pass.

| Finding | Decision | Task |
| --- | --- | --- |
| 1. A marker in a group of records makes the file unreadable | RPR-1 | 3.1, 3.2 |
| 2. An open server of an earlier version can cut the repaired file | SAFE-1 | 3.3, 5.3 |
| 3. The read after the repair waits for its own lock, and it fails when a different record is newer | SAFE-1 | 3.3 |
| 4. Reports keep the data from before the repair | SAFE-1 | 3.1 |
| 5. A lost record can permit a second handoff or disputed evidence | RPR-3 | 3.5 |
| 6. A marker at the end stops each new record, and a discovery that is set aside leaves no marker | RPR-1, RPR-3 | 3.1 |
| 7. A receipt does not always prove the identity, and a published handoff has no workspace | RPR-2 | 3.2 |
| 8. A valid last record without a line ending was removed | KEEP-1 | 1.1 |
| 9. The check did not find each fault that stops the library | FND-1 | 2.2 |
| 10. The digest did not cover the shared records, and the undo did not work after a stop | SAFE-1 | 3.3, 3.4 |
