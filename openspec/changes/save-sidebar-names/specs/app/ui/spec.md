## MODIFIED Requirements

### Requirement: Configurable brand identity
The UI SHALL display the Mission Control brand emblem and title in the primary sidebar header and mobile top bar, defaulting to the Moonrockz icon and `Mission Control`. The UI SHALL let the user customize the brand mark (`Moonrockz`, `Monogram`, `Emoji`, or uploaded `Custom Image`) and display title in Settings, keeping the choice in browser storage and falling back to defaults on invalid stored data.

#### Scenario: Customize brand mark and display title
- **WHEN** a user opens `Appearance & Layout` in Settings, chooses `Monogram` with `AC` and sets the display title to `Acme Control`, and reloads the page
- **THEN** the sidebar header displays the `AC` monogram badge and `Acme Control` title across reloads

#### Scenario: Open branding settings from the brand emblem
- **WHEN** a user selects the brand emblem in the primary sidebar header
- **THEN** the UI opens Settings directly on the `Appearance & Layout` section

#### Scenario: Reject invalid custom brand image data
- **WHEN** browser storage contains an untrusted or non-image brand URL
- **THEN** the UI ignores the invalid URL and falls back to the default Moonrockz brand icon
