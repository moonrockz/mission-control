## MODIFIED Requirements

### Requirement: Light and dark
The UI SHALL default to the light or dark setting of the operating system and the `Moonrockz` color scheme. The UI SHALL let the user choose a color scheme (`Moonrockz`, `Minimal`, `Warm Editorial`, or `Cobalt`) and an appearance (`System`, `Light`, or `Dark`) in Settings or via a quick appearance control in the top bar, kept for the next page of the same browser.

#### Scenario: Dark setting
- **WHEN** the operating system uses the dark setting and no appearance override is stored
- **THEN** the UI has a dark background

#### Scenario: Switch color scheme and appearance
- **WHEN** a user selects `Cobalt` and `Light` in Settings and reloads the page
- **THEN** the UI loads with the `Cobalt` color scheme and a light background

#### Scenario: Quick appearance cycle from top bar
- **WHEN** a user activates the top-bar appearance toggle control
- **THEN** the UI cycles `System`, `Light`, and `Dark` appearance immediately and persists the new choice in browser storage

#### Scenario: Stored value that the UI does not know
- **WHEN** browser storage holds an unknown color scheme or appearance value
- **THEN** the UI falls back to `Moonrockz` and `System`

### Requirement: Accessible theme contrast
The UI SHALL maintain a contrast ratio of at least 4.5:1 between text and background on status badges, grade badges, and primary action buttons across every color scheme (`Moonrockz`, `Minimal`, `Warm Editorial`, and `Cobalt`) and both `Light` and `Dark` appearances.

#### Scenario: Badge and primary button contrast across themes
- **WHEN** the UI renders success badges, warning badges, grade badges, and primary buttons in `Moonrockz`, `Minimal`, `Warm Editorial`, and `Cobalt` under both `Light` and `Dark` appearances
- **THEN** every foreground-to-background text pairing achieves at least a 4.5:1 WCAG AA contrast ratio
