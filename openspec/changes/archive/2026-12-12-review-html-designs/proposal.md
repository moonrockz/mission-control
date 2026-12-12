# Proposal

## Why

A reviewer can read this proposal in Mission Control but cannot try its [interactive example](mockups/index.html) there. The current reader also skips a standalone `design.html`. A reviewer who opens another window loses the link between the example, the selected revision and the review.

## What Changes

- Show one Design document in the reading packet. Support a standalone HTML design and links from Markdown to local HTML pages and images.
- Open an HTML page in Review with a static Preview and a Source view. Let the reviewer start interaction only when the host can isolate the page. Keep the real review controls outside the page.
- Show the available captures and a reason if the page cannot run. Bind comments to the reviewed revision. Return to the same location and keyboard focus in the referring document.

### Try the example

Open **My reviews**, select **ADR-08**, compare the revisions and approve the sample. Check that only the example changes. Return to this paragraph. The review of this proposal must still have its original status.

![Review queue with the architecture decision awaiting a response](mockups/reviews.png)

![Approval of the sample architecture decision inside the prototype](mockups/approval.png)

The same example shows [Today](mockups/today.png), a [capability](mockups/capability.png), a [duplication finding](mockups/finding.png), a [source comparison](mockups/compare.png) and the [scoring rules](mockups/rules.png). The people, assignments and scores are examples.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/openspec-adapter` selects the Design document and resolves local files at the reviewed revision.
- `app/workspace-shell` displays the page, keeps interaction separate from review actions and restores the reader's place.
- `app/comments` preserves the selected revision and local dependencies with a preview comment.
- `app/scorecards-and-sdlc` uses the same selected design for the packet, membership and stage facts.

## Tracking

This is wave 1 of [issue #184](https://github.com/moonrockz/mission-control/issues/184#campaign-with-landing-waves). The [design](design.md) and [tasks](tasks.md) cover the HTML review work in campaign tasks 9.1–9.5.

## Impact

The affected published modules are `moonrockz/okf`, `moonrockz/resource`, `moonrockz/intent`, `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server` and `moonrockz/mission-control-web`. Verify the reader in the browser and the separate desktop host.

This change keeps Markdown as the design format of this repository. It excludes HTML authoring, remote page hosting and changes to scoring rules, policy or approval authority. The screens inside the example do not add those features to Mission Control.
