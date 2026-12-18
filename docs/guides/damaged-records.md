---
title: Repair damaged ledger records
summary: Inspect damaged private workflow ledger files, preview and confirm a safe repair, undo it if needed, or ask a read-only agent what was lost.
order: 15
---
# Repair damaged ledger records

An editor, a full disk, a stopped write, or a sync tool can damage a file in your project's private workflow ledger. When that happens, Mission Control stops before writing more data so that every complete record stays untouched.

This guide shows how to check what broke, repair it in the web UI or terminal, undo a repair, and ask a read-only agent to help reconstruct a record that had to be set aside.

> [!WARNING]
> **Stop any earlier Mission Control server before you repair.** An open server from an earlier version can truncate the last line of a ledger file when it reads or writes. Run `mission-control stop` first, then run your check and repair with the current version.

## When Mission Control repairs automatically

Mission Control checks a project's private ledger when it opens the project and after any failed read. When every fault can be fixed without losing any data, Mission Control repairs it automatically and saves before-copies under `repairs/<repair-id>/`:

| Fault | Automatic repair |
| --- | --- |
| Exact duplicate line | Removes the extra copy while keeping the original record |
| Missing trailing newline on a valid last line | Appends the newline without changing the record |
| Damaged record with a verified shared copy | Restores the exact original record from the shared journal |
| Damaged `publication_receipts.json` or store description | Rebuilds the file from the remaining readable streams |

When an automatic repair runs, **Delivery → Roadmaps** displays a notice naming what was fixed and provides an **Undo** button. If you undo an automatic repair, Mission Control keeps it undone until you choose to repair it again.

## Repair in the web UI

When a damaged record cannot be restored automatically—such as a truncated line that was never published—**Home → Today** and **Delivery → Roadmaps** show a notice with a **Repair records** button.

![Repair records screen showing a damaged link record, its Set it aside choice, the projected result after repair, the agent action, and confirmation controls](/assets/screenshots/repair-records.png)

### Preview and confirm a repair

1. Select **Repair records** from **Today** or **Delivery → Roadmaps**.
2. Inspect each damaged record under **Damaged records** and review the selected choice:
   - **Restore it from the shared records** when an exact published copy matches the damaged position.
   - **Set it aside** when no published copy exists; Mission Control replaces the damaged line with a **set-aside marker** (a private placeholder record that keeps the surrounding stream positions intact so every other record stays readable).
3. Read **After the repair** to verify the projected active links, outcomes, and discoveries, plus any warnings.
4. Review or edit the prefilled reason under **Why** (defaults to `Damaged record`, for example `Truncated link record`) and select **Repair N record(s)**.

Before modifying any file, Mission Control copies the original bytes into `repairs/<repair-id>/`, writes the replacement files atomically, and verifies that the repaired ledger reads cleanly. If any file changed on disk while you were reviewing the preview, Mission Control refuses the confirmation and reloads the preview while preserving your choices.

> [!NOTE]
> A set-aside marker uses version 2 of the stream format. Earlier versions of Mission Control cannot read a ledger containing a marker until you undo the repair or upgrade.

### Undo a repair

After confirming a repair, select **Undo** in the confirmation notice (or run `mission-control ledger repair undo <repair-id>`) to restore the exact original bytes from `repairs/<repair-id>/`. Undo stays available until a new record is written to an affected file.

### When a newer version wrote the records

If a file contains a format version or event name written by a newer release of Mission Control, **Delivery → Roadmaps** shows an informational notice advising you to update Mission Control and hides the **Repair records** button so you do not overwrite newer data.

- Update Mission Control to a newer release and reopen the project.
- If updating did not resolve the notice (for example, a corrupted version field), open **The update did not help** to see the `--choice <file:line>=force-set-aside` terminal command for manual recovery.

### Find what was lost with an agent

When a record had to be set aside, you can ask a read-only agent to inspect the damaged text and suggest replacement records:

1. Select **Find what was lost with an agent** on the **Repair records** screen (before confirming) or on the **Delivery → Roadmaps** confirmation notice (after confirming).
2. The Agents composer opens in the read-only `repair-records` action with the damaged text, neighboring records, and known project work visible in the message box.
3. **Review and redact any sensitive text** directly in the message box before pressing **Enter** or selecting the send arrow. Mission Control never resends unredacted damaged bytes from disk behind your back.
4. Review the agent's suggested records. Mission Control validates every suggestion against known entities and ledger rules, removing invented references and any milestone result (which you must record yourself in the milestone form).
5. Confirm the repair first if you have not already; once the ledger is readable again, select **Add** on any suggestion you accept. Each accepted record is appended as a new record under your name with provenance naming both the damaged record and the agent.

## Repair in the terminal

Every repair action is also available from `mission-control ledger`. All commands support `--format jsonl` for machine-readable output and exit with `2` on invalid flags or arguments.

| Command | What it does | Exit codes / schema |
| --- | --- | --- |
| `mission-control ledger check` | Scans every private ledger file without modifying anything | `0` clean, `1` damaged or possibly newer ([check schema](../../apps/cli/schemas/workflow.ledger_check/0.1.json)) |
| `mission-control ledger repair preview` | Computes a repair plan, projected state, warnings, and SHA-256 confirmation digest | `0` preview ready, `1` refused; changes no files ([preview schema](../../apps/cli/schemas/workflow.ledger_repair_preview/0.1.json)) |
| `mission-control ledger repair confirm --digest <sha256>` | Verifies the digest under lock, saves before-copies, writes atomically, and re-reads | `0` repaired or clean, `1` refused or digest mismatch ([confirm schema](../../apps/cli/schemas/workflow.ledger_repair_confirm/0.1.json)) |
| `mission-control ledger repair undo <repair-id>` | Restores exact original bytes from saved copies | `0` undone, `1` refused if a new record was appended ([undo schema](../../apps/cli/schemas/workflow.ledger_repair_undo/0.1.json)) |

> [!CAUTION]
> Never delete a damaged line from a `.jsonl` ledger file by hand. Removing a line shifts every following stream position and prevents Mission Control from reading the rest of the file.

### Useful flags on `ledger repair preview` and `confirm`

- `--choice <target>=<action>` selects a specific action for a finding, where `<target>` is `<file>:<line>`, `<file>@<pos>` (missing position), or `<file>` (whole file), and `<action>` is `restore`, `set-aside`, `set-discovery-aside`, `keep:<line>`, `remove-line`, `correct-line`, `rebuild`, `leave`, `force-restore`, `force-set-aside`, or `force-set-discovery-aside`.
- Use `force-restore`, `force-set-aside`, or `force-set-discovery-aside` to treat a possibly newer finding as damaged when updating Mission Control did not resolve it.
- `--producer <id>` sets the producer identity recorded in the repair log (for example `pm:alex`).
- `--reason <text>` records why the repair was made.

## Worked example

This walkthrough stops any running server, checks a `billing` project whose second link record was truncated mid-write, previews the repair, confirms it with its SHA-256 digest, verifies the surviving active link, and demonstrates undo.

### 1. Stop any running server and check the ledger

```shell
mission-control stop
mission-control ledger check
```

Expected output (exit code `1`):

```text
The private ledger of billing has 1 problem. 1 record is readable.

Links, record 2: damaged
  Where: line 2 of g_links--64a0e6cccd0f6004.jsonl
  Cause: the line stops in the middle of the record
  Text: {"v":1,"global_position":2,"stream_id":"g_links","st
  Choices: restore the record, if the project published it
           set the record aside, so that the other records stay readable
```

### 2. Preview the repair plan

```shell
mission-control ledger repair preview \
  --producer pm:alex \
  --reason "Truncated link record"
```

Expected output:

```text
Repair preview for billing
Digest: sha256:20e38febf74186bfcd82b20fbc67beeef6ea7007fe8b3c630565c6012ed24b4b
Summary: restored=0  set-aside=1  files=1
Files changed: streams/g_links--64a0e6cccd0f6004.jsonl

Planned choices:
  Links, record 2 (g_links--64a0e6cccd0f6004.jsonl:2): damaged
    Selected: set aside (Truncated link record)
    Text: {"v":1,"global_position":2,"stream_id":"g_links","st
    Options: g_links--64a0e6cccd0f6004.jsonl:2=set-aside

Result after repair:
  Active links: 1  Outcomes: 0  Discoveries: 0
  Link l-1: work:bead-101 --ContributesTo--> milestone:self-corrections

Warnings:
  - A record in the project links stream was set aside. Links or outcomes it may have withdrawn or corrected can count again; review the active links and outcomes below.
  - This repair writes a version-2 set-aside marker. Earlier versions of Mission Control cannot read a ledger with a marker until you undo the repair.

Confirm this repair:
  mission-control ledger repair confirm --digest sha256:20e38febf74186bfcd82b20fbc67beeef6ea7007fe8b3c630565c6012ed24b4b --producer pm:alex --reason 'Truncated link record'
```

### 3. Confirm the repair and verify readable links

Run the exact confirmation command printed by the preview (using the digest from your preview):

```shell
mission-control ledger repair confirm \
  --digest sha256:20e38febf74186bfcd82b20fbc67beeef6ea7007fe8b3c630565c6012ed24b4b \
  --producer pm:alex \
  --reason "Truncated link record"
```

Expected output:

```text
Repaired private ledger of billing.
Repair ID: rep-1797621307165-1-853011f2
Producer: pm:alex  Recorded at: 2026-12-18T19:15:07.165Z
Restored: 0  Set aside: 1  Set-aside discoveries: 0
Saved copies: repairs/rep-1797621307165-1-853011f2
Undo this repair:
  mission-control ledger repair undo rep-1797621307165-1-853011f2
```

Confirm that the surviving link reads cleanly:

```shell
mission-control ledger links
```

Expected output:

```text
Project: urn:mc:proj:billing-1bcf57a8
Freshness: seq=2  publication=LocalOnly  journal=disabled  verified_at=2026-12-18T19:15:07.546Z

Links:
  - l-1 [active] work:bead-101 --ContributesTo--> milestone:self-corrections
```

### 4. Undo the repair if needed

Before any new record is written, you can restore the exact pre-repair bytes using the repair ID from step 3 (or from `mission-control ledger check`):

```shell
mission-control ledger repair undo rep-1797621307165-1-853011f2 --producer pm:alex
```

Expected output (exit code `0`):

```text
Undid repair rep-1797621307165-1-853011f2 for billing.
Producer: pm:alex  Undone at: 2026-12-18T19:15:07.672Z
Original bytes restored from saved copies.
```

## Next steps

- [Trace an idea in the workflow ledger](workflow-ledger.md) covers recording discoveries, revisions, links, and publishing selected facts to a shared Git journal.
- [Roadmaps and milestones](planning.md) explains how links and milestone results appear in **Delivery → Roadmaps**.
- [Web UI and projects](web-ui.md) shows how to navigate **Home**, **Delivery**, and **Agents**.
- [Record and audit domain terms](domain-terms.md) shows how to inspect project terms like `Workflow ledger` and `Set-aside marker` with `mission-control dictionary show`.
