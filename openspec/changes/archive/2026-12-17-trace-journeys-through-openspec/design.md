# Design

## Context

Both shared schemas already ask for a narrative design. The [proposal](proposal.md)
carries the same example through the other artifacts. Today the dictionary
uses `Step` for work inside a workflow stage. A **journey step** describes an
action someone takes toward a goal. A retry may repeat that action without
changing the workflow stage.

## Goals / Non-Goals

Help a reviewer find the behavior that protects a maintainer from duplicate
work. Keep the existing file set and allow prose alone. Leave automatic
trace collection, new commands and workflow changes for a later trial.

## Decisions

### PATH-1. Follow one action through the four artifacts

Give the journey a short reference when several documents share it.
Use `issue-delivery.track` for the worked example. A label can change and
two tasks can share a name. Reference the stable key instead of matching
labels or positions. For a small change, a single example in prose suffices.

| Artifact | What a reviewer should find |
| --- | --- |
| Proposal | The maintainer wants one place to follow a fix after a lost reply. |
| Design | The save succeeds. The reply is lost. A retry finds the same workspace and source identity. |
| Specification | R1 states what the retry returns. The scenario checks the identity and count. |
| Tasks | Bind the example, repeat the save after a lost reply and record the observed result and revision. |

Offer a Mermaid journey when the actors and their experience matter.
Use prose if scores are unknown. Keep workflow branches and approvals in
the workflow definition. A score cannot grant an approval.

### TEST-1. Keep the example useful before a test exists

This example describes proposed behavior. It does not assert that Mission
Control already tracks issues. In a specification, keep the EARS sentence
in its requirement and the required OpenSpec scenario under its heading.
Link a Gherkin example by tag when one exists. Avoid maintaining a second
copy of an existing feature in a design.

**R1**

> When a maintainer tracks an issue already tracked in the same workspace, the system SHALL return the existing work item and leave the number of work items tracking that issue unchanged.

```gherkin
Feature: Track a GitHub issue

  @issue-delivery.track @R1
  Scenario: Retry after the first reply is lost
    Given I tracked issue 42 from "example/calendar" in this workspace
    And the reply was lost after the work item was saved
    When I track the same issue again
    Then I receive the original work item
    And exactly one work item tracks that issue in this workspace
```

A reviewer can now ask what happens to issue 42 in another repository.
A later check should distinguish those two issues. The tag supplies a
reference. A MoonSpec binding supplies executable steps. A test run supplies
evidence only for the revision it ran against. The author can also link R1
directly to a property test. Check both the returned identity and the count.
If a retry inserts a duplicate and returns the original, the identity still
matches. Both verification paths must reject the duplicate on the count.
Requiring a generated scenario for each rule
would add copies and exclude that direct path.

### PKG-1. Test the installed guidance in both formats

Update the Markdown source in `openspec/schemas/moonrockz-design/` and the
HTML source in `apps/openspec-ext/bundle.mbt`. Keep guidance in the existing
instructions and templates. Use comments for prompts where the template
supports them. Preserve offline HTML. A new managed file would require
consumer migration and would separate the example from the author's work.

Exercise both installed bundles against the
[acceptance scenarios](specs/openspec-extensions/spec.md). Check the purpose
of each prompt and the optional paths. Comparing only snapshots can miss
an omission repeated in the snapshot.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An example gets mistaken for proof. | Mark the missing test in tasks. Pair results with their revisions. |
| The two schemas diverge. | Run the same guidance checks against both installed formats. |
| A small change acquires extra paperwork. | Keep diagrams, identifiers and Gherkin optional. Check a prose-only example. |

## Migration Plan

Regenerate embedded Markdown and install both fixtures with the repository
tasks. Consumers receive the guidance on their next selected bundle update.
Keep old changes intact. To roll back, restore both sources and regenerate
the bundles and fixtures together.
