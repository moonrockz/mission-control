# Tasks

## 1. Keep each complete record

Tracker: moonbase-7c8. Done in #273.

- [x] 1.1 Let the ledger decide what the library can cut, and remove only a line without a line ending or an unfinished group. Verify with a damaged last line, a last line with a newer format number and a damaged last line of a group of four that the file has the same bytes and the read gives an error. Verify that a valid last record without a line ending stays (finding 8).
- [x] 1.2 Save a copy of an unfinished write before its removal. Verify a stopped write of one record and of a group, that a copy that cannot be saved stops the removal, and that a second process that writes at the same time loses nothing.
- [x] 1.3 Open an issue for `eventing-jsonl` with the test from the proposal. Verify that the issue has the steps and the two cases. The issue is moonrockz/eventing#42.

## 2. Check

- [x] 2.1 Separate an unknown name from a wrong value in the decoders of the ledger. Verify each name that the decoders know, with a fixed JSON text for an unknown one and for a damaged one, and verify the message of the view and of the commands.
- [x] 2.2 Add the check of all files as a pure function over the bytes. Verify on all four targets: two damaged records, invalid UTF-8, an equal line two times, two different records with one position, a gap, a repeated technical identifier in two files, an unfinished group in the middle, damaged receipts, and a damaged and a missing description (finding 9). Add a law in `tests/workflow-ledger-laws/`: a check of good records finds nothing, and each changed byte that the ledger cannot read is found.
- [x] 2.3 Add `mission-control ledger check` with text and JSON. Verify the exit codes and the message of `ledger links` in `tests/workflow-ledger-acceptance/`, and document the command.

## 3. Repair

- [x] 3.0 Add the term `Set-aside marker` to the project dictionary. Verify that `dictionary show` gives it.
- [x] 3.1 Add the marker to the three kinds of streams, the reports and the planning data. Verify that the positions and bytes of the other records stay, that a publication has no marker, and that the released v0.18.0 program says that a newer version wrote the record. Verify a new record after a marker at the end of each kind of stream (finding 6), a marker at each index of a group (finding 1), and a report that was read before the repair (finding 4).
- [x] 3.2 Add the plan of a repair as a pure function: restore, set aside, a discovery as one unit, receipts and description. Verify each scenario of `app/ledger-repair`, that a similar title gives no restore, and the four limits of RPR-2 with two records for one position, a fact at a different position, a readable part that disagrees and a handoff (finding 7).
- [x] 3.3 Add the confirmation with the digest, the locks, the copies and the read after the change. Verify a changed file, changed shared records, a full disk, a stop after each step, two processes at the same time, a different record that stays unreadable (finding 3), and an open server of this version that reads the repaired records. Verify that a command refuses while a server of an earlier version runs (finding 2).
- [x] 3.4 Add the undo. Verify equal bytes after it, the refusal after a new record, and the undo of a repair that stopped after each file (finding 10).
- [x] 3.5 Refuse each action that needs a missing record (RPR-3, finding 5). Verify each row of its table: the refusal, the message that names the necessary record, and the same action after that record.
- [x] 3.6 Add `ledger repair preview`, `confirm` and `undo`, with their documentation. Verify the full way from a damaged file to a good one in `tests/workflow-ledger-acceptance/`.

- [x] 3.7 Run the check when the server opens a project and after a failed read, and make the repairs of AUTO-1. Verify each row of its table, mixed faults, an undone repair that stays undone, a shared record that arrives later, and that a check of 10,000 records does not stop a different request.

## 4. Repair screen

- [x] 4.1 Make a mockup of the screen with the states damaged, newer, repaired and refused. Verify that the owner approves it before task 4.2.
- [x] 4.2 Add the requests of the server and the screen that opens from `Today` and from the view `Roadmap`. Verify in the browser tests: the note after an automatic repair, a repair with the suggested choices, a changed file, the undo, a narrow window, and the keyboard.

## 5. Agent

- [x] 5.1 Add the read-only action `repair-records` with the damaged text, the records around it and the list of work. Verify the refused write policy, the refused start with no damage, and that the text is visible before `Send`.
- [x] 5.2 Check the suggestions with the rules of the ledger and add an accepted one as a new record. Verify an invented reference, a result of a milestone, an answer before the repair, and the rationale of the new record.
- [x] 5.3 Add the guide for damaged records, with the commands, one example and the instruction to stop an earlier server. Verify that the example runs as written.
