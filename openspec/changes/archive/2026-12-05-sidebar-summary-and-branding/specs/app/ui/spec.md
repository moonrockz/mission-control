# Spec Delta

## MODIFIED Requirements

### Requirement: Light and dark
The UI SHALL default to the light or dark setting of the operating system and the `Moonrockz` color scheme. The UI SHALL let the user choose a color scheme (`Moonrockz`, `Minimal`, or `Warm Editorial`) and an appearance (`System`, `Light`, or `Dark`) in Settings or via a quick appearance control in the top bar, kept for the next page of the same browser.

#### Scenario: Dark setting
- **WHEN** the operating system uses the dark setting and no appearance override is stored
- **THEN** the UI has a dark background

#### Scenario: Switch color scheme and appearance
- **WHEN** a user selects `Warm Editorial` and `Light` in Settings and reloads the page
- **THEN** the UI loads with the `Warm Editorial` color scheme and a light background

#### Scenario: Quick appearance cycle from top bar
- **WHEN** a user activates the top-bar appearance toggle control
- **THEN** the UI cycles `System`, `Light`, and `Dark` appearance immediately and persists the new choice in browser storage

#### Scenario: Stored value that the UI does not know
- **WHEN** browser storage holds an unknown color scheme or appearance value
- **THEN** the UI falls back to `Moonrockz` and `System`

## ADDED Requirements

### Requirement: Configurable brand identity
The UI SHALL display the Mission Control brand emblem and title in the primary sidebar header and mobile top bar, defaulting to the Moonrockz icon and `Mission Control`. The UI SHALL let the user customize the brand mark (`Moonrockz`, `Monogram`, `Emoji`, or uploaded `Custom Image`) and display title in Settings, keeping the choice in browser storage and falling back to defaults on invalid stored data.

#### Scenario: Customize brand mark and display title
- **WHEN** a user opens `Appearance & Branding` in Settings, chooses `Monogram` with `AC` and sets the display title to `Acme Control`, and reloads the page
- **THEN** the sidebar header displays the `AC` monogram badge and `Acme Control` title across reloads

#### Scenario: Open branding settings from the brand emblem
- **WHEN** a user selects the brand emblem in the primary sidebar header
- **THEN** the UI opens Settings directly on the `Appearance & Branding` section

#### Scenario: Reject invalid custom brand image data
- **WHEN** browser storage contains an untrusted or non-image brand URL
- **THEN** the UI ignores the invalid URL and falls back to the default Moonrockz brand icon
