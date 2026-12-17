# Proposal

## Why

One damaged line in the private records of a project stops each ledger command of that project. The view `Roadmap` then says that the work and the results are unknown until somebody repairs the records, and nothing can repair them.

There is also a loss that nobody sees. When the damaged line is the last one of its file, Mission Control deletes it and reports no fault. A test on `main` on 2026-12-16 wrote three efforts and damaged the third line. The next read gave two efforts and no error, and the line was gone from the file.

An example: a person links four issues to the milestone `traceable-intake`. A full disk or an editor then damages record 12 of the 40 records. The person must see which record is damaged, get the other 39 back and find out what record 12 said.

## What Changes

- Mission Control deletes no complete record. It reports a damaged last line as it reports each other damaged line. It still removes what a stopped write did not finish, and it keeps a copy of that part first.
- The server checks the private records with no request, when it opens a project and after a failed read. The check lists all damaged records at one time, with the text that is still readable.
- The server repairs a fault with no request when the repair loses nothing and guesses nothing. It keeps a copy, says what it did, and a person can undo it.
- For each other fault, a person decides. `Today` shows that a decision is necessary. The person repairs the records from the view `Roadmap` or with `mission-control ledger repair`. Each repair has a preview and needs a confirmation.
- The repair offers two results for each damaged record. **Restore** puts back the record from the shared records, when the project published it. **Set aside** puts a marker at the position of the record. The other records do not change.
- Before a repair changes a file, it keeps a copy. A person can undo the repair while nobody added a new record.
- A missing record gives no new permission. After a marker, a handoff, a piece of evidence and the removal of local data need a new record from a person.
- An agent can read the damaged text and suggest which links or efforts to add again. A person accepts each one, and it becomes a new record with the name of the person.
- A record that a newer version wrote is not damage. The check says so and offers no repair for it.

### Concepts

The marker of a record that was set aside is a new term, so this change adds `Set-aside marker` to the project dictionary. The considered terms are the correction of a fact and the withdrawal of a link. Both refer to a record that the ledger can read, and a marker stands for a record that it cannot read. The marker is not a type of document, so a workspace has no class to extend. The record that a person adds after a repair is an effort, a link or a withdrawal. It accepts the kinds that the workspace declares in RDF, as each other record does.

### Out of scope

- The stores for attestations, feature flags and releases. Their records have signatures, so they need different rules.
- The files of archived runs. The repair covers the records about them.
- A repair of the shared journal. Git keeps its history.
- An automatic repair that loses a record or selects between two records.
- A suggestion of the agent that a milestone is reached. Only a person records a result.

## Capabilities

### New Capabilities

- `app/ledger-repair`: The automatic check and repair, the preview, the copies and the view for the private records of a project.
- `cli/ledger-repair`: The commands that check, repair and undo.
- `agents/repair-records`: The agent action that suggests what to add again.

### Modified Capabilities

- `app/workflow-ledger`: The ledger keeps each complete record, separates damage from a newer version, and reads the marker of a record that a person set aside.

## Tracking

The change `add-planning-concepts` (#268) put this repair out of its scope and names it as the next change. The owner decided on 2026-12-16 that v0.19.0 does not wait for it. The deletion of the last record was found after that decision. Its correction is task group 1, and the owner decided on the same day that it goes first, in its own pull request and in v0.19.0. The owner also approved the plan, with the goal that checks and repairs of data are automatic by default. The tracker item is `moonbase-7c8`.

## Impact

| Module | Change |
| --- | --- |
| `moonrockz/mission-control-server` | The check, the plan of a repair, the marker, the copies and the agent action |
| `moonrockz/mission-control-contracts` | The requests and replies for the repair, the commands, and the marker in the reports |
| `moonrockz/mission-control-cli` | `ledger check` and `ledger repair` |
| `moonrockz/mission-control-web` | The repair screen, which opens from the view `Roadmap` |

| Part | Effect |
| --- | --- |
| Stored records | An automatic repair puts back only what is certain, and it keeps a copy. Each other change needs a confirmation |
| Earlier versions | They cannot read a private ledger that has a marker. They say that a newer version wrote the record. A repair with only restored records stays readable for each version that could read the record before |
| A running server of an earlier version | A command refuses a repair or an undo until it stops, because it can cut the repaired file |
| Damaged last line | It was deleted in silence. It is now an error until a person repairs it |
| MoonBit source | New cases in public enums. The proposal gets the list for callers from the generated interfaces before the release |
