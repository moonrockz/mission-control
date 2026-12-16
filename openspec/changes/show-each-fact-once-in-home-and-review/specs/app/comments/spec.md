## MODIFIED Requirements

### Requirement: Comments surface entry and listing in Review
The UI SHALL provide a `Comments` surface in Review needing no open document and a Review landing page entry showing total threads, open threads, and detached resources, including with no OpenSpec changes or specifications and when loading changes fails. WHERE the loaded comments have no thread and no detached resource, the entry SHALL say that there are no comments yet in place of the three counts. WHILE the `Comments` surface is open, the UI SHALL list workspace documents with comments, detached resources (with last path or unknown-path notice, candidates, and threads), and server problems.

#### Scenario: Review landing page entry shows three counts
- **WHEN** a workspace has 3 threads, 1 open thread, and 1 detached resource and the user opens the Review landing page
- **THEN** the `Comments` entry on the Review landing page displays 3 threads, 1 open thread, and 1 detached resource and opens the `Comments` surface when activated

#### Scenario: Entry of a workspace with no comments
- **WHEN** the comments of a workspace loaded with no thread and no detached resource, and a user opens the Review landing page
- **THEN** the `Comments` entry says that there are no comments yet, shows no counter, and opens the `Comments` surface when activated

#### Scenario: Review landing page entry and Comments surface remain available with no changes or specifications
- **WHEN** a workspace has no active OpenSpec changes and no main specifications (such as after archiving its only change) and the user opens Review
- **THEN** the Review landing page still displays the `Comments` entry and opens the `Comments` surface showing the workspace's threads

#### Scenario: Review landing page entry and Comments surface remain available when loading changes fails
- **WHEN** loading OpenSpec changes fails for a workspace and workspace comments load successfully
- **THEN** the Review landing page still displays the `Comments` entry and lets the user open the `Comments` surface

#### Scenario: Detached resource without last path shows unknown-path notice and problems stay visible
- **WHEN** the server returns a detached resource with no last path and a log read problem, and a user opens the `Comments` surface of Review
- **THEN** the surface displays words stating that the resource's path is not known and displays the server problem
