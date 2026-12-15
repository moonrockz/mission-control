# Design

## Context

The [proposal](proposal.md) extends the [issue journey](../../../../docs/guides/track-github-issues.md).
At `fd504106`, `IssueKey` identifies work by workspace and GitHub issue node
ID. The server stores approval and publication data with that issue.
A GitHub Project item describes one board's view of it. A Mission Control
project still selects local workspaces. The dictionary's Work item and
Stage keep their meanings.

## Goals / Non-Goals

Give Maya a way to answer "Which board says the fix is done?" after she
goes offline. Keep the [work intake rules](specs/app/work-intake/spec.md)
independent of board names and of GitHub access during delivery.
Do not translate a Status label into a workflow transition.

## Decisions

### CLI-1. Select from the saved issue

Maya opens calendar issue 42 in Mission Control. In the
[release review](#release-review), the two boards disagree. She can keep
both observations and return to the original work item to check the fix.
The scores describe her experience only.

#### Release review

```mermaid
journey
    title Check the missing reminder fix
    section Compare boards
      Read two conflicting updates: 2: Maintainer
      Inspect projects for issue 42: 4: Maintainer
      Confirm each project separately: 4: Maintainer
    section Check delivery offline
      Find one issue with two observations: 5: Maintainer
      See that merge evidence is missing: 4: Maintainer
```

Proposed commands use the existing workspace selector. Maya copies the
reference printed beside each preview. She can use the second reference
after confirming the first.

```shell
mission-control work project inspect "$work"
mission-control work project link "$work" --expect "$release"
mission-control work project link "$work" --expect "$support"
mission-control work project list "$work"
mission-control work show "$work"
```

Starting from the issue avoids a board scan, a new URL parser and a
requirement to find a GitHub node ID by hand. The cost is one prior
`work track` for an unknown issue.

Use separate typed query and change RPCs for these commands. An old
server's unsupported-command response calls for an upgrade. Never fall
back to tracking or retry a write automatically. Keep `work.item` and
`work.discussion` unchanged. In text and `work.project` JSONL 0.1.0,
identify the work item, issue node, project node, title and URL, item
node, optional Status and observation time. Only previews carry a
confirmation reference. Mark saved results as last observed. Sort by
project node ID. An empty list prints a text explanation or zero JSONL
records. Use the existing error record for refusals.

### GH-1. Ask only about this issue

Resolve the workspace and check read access first. Require write access
for link. Check the private store and load the tracked issue before any
network call. Derive the GitHub ID from that record. Use a fixed query
through the existing server inquiry and machine, once for inspection
and once per confirmation. Listing stays local.

```graphql
query WorkProjects($issue: ID!) {
  node(id: $issue) {
    __typename
    ... on Issue {
      id
      projectItems(first: 20, includeArchived: false) {
        pageInfo { hasNextPage }
        nodes {
          id isArchived
          content { __typename ... on Issue { id } }
          project { id url title }
          status: fieldValueByName(name: "Status") {
            __typename
            ... on ProjectV2ItemFieldSingleSelectValue { name }
          }
        }
      }
    }
  }
}
```

The [GitHub schema](https://raw.githubusercontent.com/octokit/graphql-schema/master/schema.graphql)
supports issue membership and the first field value named Status.
The query passed static validation with graphql-core 3.2.6 against schema
SHA-256 `50f341397d0141b476032a7d33f932a20f51cb65bdd3524e0f5b775a9d5b2bc7`.
A misspelled connection failed. This check covers query shape only.

Match the full `gh api --hostname github.com --method POST graphql` argument
list with literal `-f` query and issue values, empty input and text output.
Retain the machine timeout and 32 KiB limit per pipe. Request no bodies,
comments or unrelated field values. Suppress raw output in errors.

Refuse invalid UTF-8, duplicate keys, GraphQL errors, null or partial
results, more pages, over 20 rows, repeated project or item IDs and any
archived or non-issue row. Check both issue IDs against the stored node.
Validate node IDs with the issue rules. Require a canonical HTTPS
github.com project URL for an organization or user, a nonblank project
title and safe single-line display values. A null Status, a null option
name or another known field type means unavailable. A missing response
key, invalid value type or unsafe option name fails.
Do not infer an absence of hidden projects from an empty result.

### WRK-1. Save one observation at a time

Use one private file per workspace, work ID and project node ID. Hash
each part for the filename under a distinct `project-links-` prefix.
Use the instance folder and existing outside-Git checks. Store schema 1,
scope, work and issue IDs, project and item IDs, URL, title, optional
Status, observation time and the last accepted reference. Validate the
file type, bounds, schema, fields, scope and derived filename on read.
Refuse damaged or duplicate records. A separate prefix keeps a rollback
or issue refresh from stripping links during an issue record rewrite.

For each preview, hash a versioned, ordered encoding of the scope, work
and issue IDs, selected project ID, URL, title, item ID, Status and that
link's previous reference (or null). Exclude time, row order and other
projects. Show when a fresh selection would replace a previous item ID
on the same board. A digest detects changes. It grants no permissions.

On confirmation, read GitHub outside the lock. Under the same intake lock
as `App::update_work`, recheck access, scope and the current issue. Read
the current links. Match exactly one fresh row to the supplied reference.

1. If the last accepted reference matches and the row still matches all
   saved display and identity fields, return that save without a write.
2. Otherwise require the recomputed preview reference using the current
   prior reference. Refuse a mismatch and request inspection.
3. Write only that link with `write_private`. Return the saved observation.
   A new inspection can refresh the time even if the fields are unchanged.

With a complete valid response, a save for another project cannot
invalidate the selection. A newer local save for the same project
invalidates a stale writer even if Status changes back. Without a local
save, only differences visible at the two reads can be detected.
A lost reply can be retried. Missing upstream data never deletes a link.

#### P42. Two boards disagree

Bind this example to MoonSpec. Check both link counts and work counts.
A test that checks only the ID could miss a duplicate.

```gherkin
Feature: Link a GitHub Project to tracked work

@P42
Scenario: Two boards disagree about one reminder fix
  Given calendar issue 42 is open and tracked once with no verified merge
  And its release board says "Done" and support says "In progress"
  When I inspect its GitHub Projects and confirm each selection
  And I restart Mission Control without GitHub access
  Then the same work item has exactly two saved project links
  And release says "Done" and support says "In progress"
  And the work list still has one open issue and delivery is unverified
```

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An issue has too many memberships for one read | Refuse the entire preview and explain the limit. Defer pagination. |
| A private board becomes inaccessible | Label each saved observation with its time. Explain local retention before confirmation. Store only selected metadata. |
| A project changes after the read | Report the observation time. A fresh inspection and confirmation replace that observation. |
| A board label looks like approval | Keep these files outside promotion, handoff and merge verification inputs. |

## Migration Plan

Install matching server and CLI builds. No conversion runs at startup.
Test older clients and a rollback to `fd504106` with links present.
Refresh an issue on that build, upgrade again and check that links,
approvals and delivery survive. Keep the two earlier spec changes ahead
of this one when integrating the deltas.
