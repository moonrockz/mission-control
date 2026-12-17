# Show each fact once in Home and Review

## Why

Home and Review show the same fact in many places. In Review, the score of the workspace is in the top bar and again in the project header, and the score of the change is in two more places. The title of a change shows three times, and its folder name shows four times. Labels such as `Live OpenSpec` name the program, not the document. The reader must find the document between them. On a narrow screen, the title of a requirement breaks into single letters.

The owner of the product said that these views are busy and cluttered. Pictures of them are also on the front page of the documentation, where a visitor sees them first.

## What Changes

- The reader of Review has one line with the kind of the document, the title and one quiet line of reading controls. The path moves to the `Metadata` tab.
- The list of the packet has the title and one line of facts for each document. It has no second label with the same fact.
- The `Metadata` tab has only the facts that no other part of Review shows.
- Color on a gate or a score means that it needs attention. A passed gate and the score floor are plain text.
- The grade of the workspace is in the top bar only. The project header keeps the workflow and the score floor.
- The landing page of Review shows the changes before the two tools, and a tool without results has no counters.
- Home shows the persona above the question, and `Resume setup` has no row of its own.
- The title of a requirement stays readable on a narrow screen, and the names of the inspector tabs are complete at the default width.
- The top bar shows the complete grade on a phone. At 320 px it was cut off.
- A run with the name of its branch shows this name once. The number of requirements for each pattern shows for two or more requirements, and the reading mode only while a document is open.
- `Discover repository activity` is a quiet button, because few people need it each day.
- The screen `Decision & DRY` has the name `Delivery checks`. The tabs are `Results`, `Repeated code` and `Compare source`. From Review it opens with the results of the change that the reader has open.

No control and no setting goes away. The commands, the configuration and the wire format keep their names. The design lists where each fact goes, and the two facts that go away.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/ui`: each fact has one place in the Review reader, and the reading time is in the document header.
- `app/home`: Today shows the persona, not a path with the name of the open tab.
- `app/comments`: the entry on the landing page of Review has no counters when there are no comments.
- `app/scorecards-and-sdlc`: the name and the tabs of `Delivery checks`, and the change that it opens for.
- `app/workspace-shell`: the complete grade in a narrow top bar, complete names of inspector tabs, and the role of a document in its header.

## Tracking

No tracker issue exists for this change. The owner asked for it on 2026-12-16, about the pictures for the front page of the documentation. The owner added the new name on the same day.

## Impact

- `apps/web/review`, `apps/web/home`, `apps/web/chrome`, `apps/web/state`, `apps/web/theme/styles/page.css` and the script of the web UI.
- The guides for Home, Review and the reuse of source, and their screenshots.
- No change to the server or to a file format. Two comments in `pkgs/contracts` get the new names of the tabs.
