## MODIFIED Requirements

### Requirement: Home opens on Today

WHEN the page opens with no route or with the route `#/home`, the UI SHALL select Home and show Today with the setup checklist on first use and the saved persona question on return. The UI SHALL offer a way to resume setup even when no project exists.

#### Scenario: First page

- **WHEN** a returning user opens Mission Control with no route
- **THEN** the strip marks Home and the main area shows Today and My reviews tabs, the current persona and the current question as the main heading
- **AND** the name `Today` shows only on its tab

#### Scenario: Setup stays within reach

- **WHEN** a returning user opens Home after each setup step has an answer or was skipped
- **THEN** Home shows `Resume setup` on the line of the persona, after `Track issue` when that button is there
- **AND** each button stays complete from 320 px to 1440 px, and goes to the next line when the line has no room for it

#### Scenario: Action items without a sentence about the persona

- **WHEN** Today shows action items that do not come from a source of assigned work
- **THEN** the list has its title and its number, and no sentence that describes the persona
- **AND** the list of an engineer with a source of assigned work still says `Assigned to you`

### Requirement: Work in flight table
The Today view SHALL show a table `Work in flight` with one row for each active run: the run name, its branch when it differs from the name, its ticked and all tasks in the column `Tasks`, its size against the budget, its idle time and its health. The UI SHALL show the rows of all projects in the order of runs of the contracts. WHERE a project has parked runs, the table SHALL end with the folder of parked runs (requirement "Folder of parked runs").

#### Scenario: Order of rows
- **WHEN** one run is `On plan` and one run is `Off plan`
- **THEN** the `Off plan` row is first

#### Scenario: Size against the budget
- **WHEN** a run has 2,400 requirement lines and 3 commits after its last delivery commit
- **THEN** its row shows both numbers and a bar that is full and has the alert color

#### Scenario: Health has text
- **WHEN** a row shows a health
- **THEN** the row shows the health as text next to its color

#### Scenario: Run with the name of its branch
- **WHEN** the run `billing-fee` is on the branch `billing-fee`
- **THEN** its row shows `billing-fee` one time
