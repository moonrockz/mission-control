# Spec Delta

## MODIFIED Requirements

### Requirement: Status bar
The UI SHALL show the state of the connection, the kind of the view (`Browser` or `Desktop`), and the version of the server. WHILE workspace preview surfaces run on local mockup data, the UI SHALL also show a `Mockup` indicator chip in the status bar.

#### Scenario: Connected browser
- **WHEN** a browser is connected to a 0.5.0 server
- **THEN** the bar shows `Connected`, `Browser`, and `0.5.0`

#### Scenario: Mockup preview indicator
- **WHEN** a user opens the UI while workspace surfaces use local mockup data
- **THEN** the status bar shows a `Mockup` indicator chip that identifies the preview surfaces

### Requirement: Light and dark
The UI SHALL default to the light or dark setting of the operating system and the `Moonrockz` color scheme. The UI SHALL let the user choose a color scheme (`Moonrockz`, `Minimal`, or `Warm Editorial`) and an appearance (`System`, `Light`, or `Dark`) kept for the next page of the same browser.

#### Scenario: Dark setting
- **WHEN** the operating system uses the dark setting and no appearance override is stored
- **THEN** the UI has a dark background

#### Scenario: Switch color scheme and appearance
- **WHEN** a user selects `Warm Editorial` and `Light` in Settings and reloads the page
- **THEN** the UI loads with the `Warm Editorial` color scheme and a light background

#### Scenario: Stored value that the UI does not know
- **WHEN** browser storage holds an unknown color scheme or appearance value
- **THEN** the UI falls back to `Moonrockz` and `System`
