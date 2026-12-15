# Design

## Context

The [proposal](proposal.md) follows a maintainer who wants quiet hours for
calendar reminders. The [issue journey](../../../../docs/guides/track-github-issues.md)
already connects a work item to the ledger, OpenSpec and the factory.
At `cf649b2c`, the command inputs use URLs and item IDs. The reply, private
record and promotion reservation each require an issue snapshot.

## Goals / Non-Goals

**Goals**

Add a second source to the same commands. Let an existing installation
keep its work and resume interrupted writes. Keep the [acceptance
scenarios](specs/app/work-intake/spec.md) runnable without GitHub access.

**Non-Goals**

Keep the workflow gate, factory evidence rules and Today queue unchanged.
Use two explicit source types. Defer a provider registry until a source
requires it.

## Decisions

### GH-1. Inspect one Discussion

In the [quiet hours journey](#quiet-hours-journey), Maya checks the answer
on GitHub. Muting the device would silence other apps too. She wants to
save the request without importing the conversation. Scores illustrate her
experience. They have no effect on the workflow.

#### Quiet hours journey

```mermaid
journey
    title From an accepted workaround to quiet hours
    section Understand
      Try the workaround: 2: Maintainer
      Inspect the Discussion: 4: Maintainer
      Track the request: 5: Maintainer
    section Decide
      Draft quiet hours: 4: Maintainer
      Review the scope: 4: Maintainer, Engineer
    section Deliver
      Publish the Ready revision: 4: Engineer
      Check the merged fix: 5: Maintainer
```

```shell
url=https://github.com/example/calendar/discussions/73
mission-control work inspect "$url"
mission-control work track "$url" --expect DISCUSSION_NODE_ID
mission-control work list
mission-control work show WORK_ID
```

Add a Discussion reader beside `IssueSource` in the server core. Implement
it on the GitHub CLI adapter. Accept only the exact HTTPS path above with
variable owner, repository and positive decimal number. Reuse the issue
component and length limits. Exclude the reserved `orgs` owner regardless
of case, leading zeros, numbers above 2147483647, extra components, query
strings and fragments. Leave the issue reader and its pull request check
intact.

Use the [repository Discussion query](https://docs.github.com/en/graphql/guides/using-the-graphql-api-for-discussions#repositorydiscussion)
for one number. Listing threads would fetch unrelated data.

```graphql
query IntakeDiscussion($owner: String!, $repo: String!, $number: Int!) {
  repository(owner: $owner, name: $repo) {
    discussion(number: $number) { id number url title isAnswered }
  }
}
```

Use [gh api](https://cli.github.com/manual/gh_api) with the literal argument
order `api --hostname github.com --method POST graphql -f query=QUERY
-f owner=OWNER -f repo=REPO -F number=NUMBER`. Each assignment is one
argument. POST carries only this fixed query. Pass owner and repo as
strings even for a name like `true`. Only the validated number is typed.
Build the vector from a typed locator. At the machine boundary reconstruct
it and compare every argument. Require empty stdin and text output. Route
this case through the issue reader's bounded process path in
`pkgs/server/machine.mbt` with a 32768 byte limit on each pipe. Discard
diagnostics. Allow no caller-supplied query, options or GitHub mutation.

Require success, valid UTF-8 and one JSON response without GraphQL errors.
Refuse null or missing data, invalid node IDs, unsafe or empty titles,
a missing Boolean or mismatched numbers. Parse the returned URL under
the same rules and require the same owner and repository ignoring case.
For a rename ask for the new URL. A new inspection at that URL can confirm
the same node. Do a fresh read on track and compare the exact opaque ID.
Never save on failure. Only inspect and track need GitHub.

### WRK-1. Keep a single work identity per source

Copy the GitHub ID from inspect into `--expect`. Copy the returned local
ID into `WORK_ID`. Repeating track refreshes the observation. Offline
list and show use the last saved observation time in Unix milliseconds.

Represent an observation as either the existing issue snapshot or a
Discussion snapshot with URL, node ID, title and answer flag. Store it
with the item ID, workspace, time and optional promotion and publication.
Use one internal model for the lifecycle and separate storage codecs.

- Keep the schema 1 issue path, ID formula, JSON fields and reservation
  format. Decode old records into the common model. Write them in their
  original format. A read alone never rewrites a file.
- For Discussions use schema 2 with an explicit source tag. Use
  `discussions-` plus the existing workspace hash and a trailing hyphen
  as the file prefix. Append the SHA-256 of the item ID and `.json`.
  Form the ID from `work-discussion-` plus the SHA-256 of the prefix,
  `github.com/discussion/` and the exact node ID concatenated in UTF-8.
  This keeps a rename stable and lets older servers skip these records.
- Route by ID prefix and validate the full derived ID, file name,
  workspace, kind, reservation and publication on read. Refuse corrupt
  records. Keep the instance store outside checkouts. Preserve workspace
  access checks and the project lock in `pkgs/server/intake.mbt`. Re-read
  under that lock and update only the observation on refresh. Never hold
  the lock during a GitHub call or while acquiring a ledger lock.

A single issue-shaped file would lose the answer flag or force an invented
issue state. Different paths alone would leave the reply ambiguous.

### CLI-1. Keep issue clients working

Keep `query_intake` and `change_intake` restricted to issues, including
lookup by ID. Add `query_work` and `change_work` with the existing request
types and a reply that tags each source. Use the same server operations
behind both pairs. Enforce the issue restriction before any legacy write.
After publication, replace the call to `query_intake` in
`pkgs/server/intake_delivery.mbt` with the shared lookup. Adapt the reply
only at the RPC boundary. Otherwise a successful Discussion publication
could return an unknown item.

The new CLI uses the new pair. In `RunningServer::call_json` handle a 404
with a command error envelope for these two commands before
`ControlAnswer::success` converts it to a generic error. Return a typed
refusal with server upgrade instructions. Keep timeouts and malformed
replies distinct from this refusal. Do not match diagnostic text or replay
a write against another endpoint.

In text identify both kinds and show the Discussion answer flag. In
JSONL preserve `work.item` 0.1 for issues. Add `work.discussion` 0.1
with `item.discussion` and the same outer ID, observation time, promotion
and delivery fields. Register its schema, encoder and decoder together.
List both workspace prefixes in sorted file order. A separate record type
keeps every required field in the issue schema meaningful.

### INT-1. Review quiet hours before delivery

Maya can stop after tracking. To proceed she previews a clearer title.

```shell
mission-control work promote WORK_ID --bundle kb/calendar \
  --slug quiet-hours --producer pm:maya --title "Quiet hours for reminders" \
  --rationale "Silence calendar reminders at night and keep alarms audible"
```

Reuse the promotion planner. Use the canonical URL for the discovery source
and Draft link. Derive the discovery ID with `discussion-` and the first
32 hexadecimal characters of the item ID hash. Validate the title against
the existing 160 character limit and quote it as data. Keep the issue
digest inputs unchanged. Bind approval to the proposed discovery, document,
destination and item with the existing digest. An answer flag alone cannot
change those bytes.

Repeat the preview arguments with `--apply --plan-digest DIGEST`. Check
the current plan and observation before the first reservation under lock.
Save the typed observation with that reservation. On retry rebuild the
reserved plan from that observation even if the live title changed.
Refuse conflicts and preserve edits. Reuse the discovery and Draft after
a lost reply. Creating an issue first would add a second GitHub record.

Bind [D73](specs/app/work-intake/spec.md#scenario-d73-an-answer-does-not-authorize-delivery)
to this [example](#answered-discussion) with MoonSpec in
`tests/work-intake-acceptance/`. A test that accepts an answered Draft
for publication must make the example fail.

#### Answered Discussion

```gherkin
Feature: Follow a Discussion through review

  @discussion-delivery.review @D73
  Scenario: An answer does not authorize delivery
    Given I tracked answered Discussion 73 from "example/calendar"
    And I promoted it to a Draft for quiet hours
    And I recorded the Draft as the current ledger revision 1
    When I materialize revision 1 for "quiet-hours" with capability "calendar/reminders" and required check "test"
    Then the command requires a Ready revision and its verified handoff
    And no change files or publication link exist
    And the work item has no verified delivery
```

After the refusal, record the refinement as revision 2 in the ledger.
After review, record Ready revision 3 and hand it off with gate evidence. Run
`mission-control work materialize WORK_ID --revision 3 --slug quiet-hours
--capability calendar/reminders --require-check test`. Reuse the publication
reservation, document checks and stream reader. Record the passing check
at the full merge commit before closing the reserved stream as merged.
Run `work show WORK_ID` from a clean checkout at that commit. An open
stream or a dirty checkout leaves verification unknown. Revision 4 and a
later answer change cannot replace the original handoff. GitHub has no authority over verification.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A GitHub response contains errors and usable data together | Reject the entire observation and keep the prior copy. |
| Two readers diverge after an upgrade | Replay pre-upgrade issue fixtures and compare output, digests and work counts. |
| A script assumes all list entries are issues | Document the mixed stream and test dispatch by record type. |

## Migration Plan

1. Land and archive the issue intake requirements first. Append the new
   requirements to the same capability when this change is archived.
2. Upgrade server and CLI together. Leave existing records in place.
3. To roll back, stop the new processes and restore the issue release.
   Discussion records remain private and hidden until upgrade. Keep
   existing ledger entries, product documents and published changes.
