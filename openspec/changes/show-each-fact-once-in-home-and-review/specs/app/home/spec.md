## MODIFIED Requirements

### Requirement: Home opens on Today

WHEN the page opens with no route or with the route `#/home`, the UI SHALL select Home and show Today with the setup checklist on first use and the saved persona question on return. The UI SHALL offer a way to resume setup even when no project exists.

#### Scenario: First page

- **WHEN** a returning user opens Mission Control with no route
- **THEN** the strip marks Home and the main area shows Today and My reviews tabs, the current persona and the current question as the main heading
- **AND** the name `Today` shows only on its tab

#### Scenario: Setup stays within reach

- **WHEN** a returning user opens Home after each setup step has an answer or was skipped
- **THEN** Home shows `Resume setup` on the line of the persona, at each width from 320 px to 1440 px

#### Scenario: Action items without a sentence about the persona

- **WHEN** Today shows action items that do not come from a source of assigned work
- **THEN** the list has its title and its number, and no sentence that describes the persona
- **AND** the list of an engineer with a source of assigned work still says `Assigned to you`
