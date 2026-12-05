# Spec Delta

## ADDED Requirements

### Requirement: Reusable vector icon catalog
The UI SHALL render navigation, workspace, and status icons from one shared vector asset catalog that inherits theme foreground colors and exposes decorative or labeled accessibility semantics.

#### Scenario: Decorative icon inside a labeled control
- **WHEN** the UI renders a button or badge that pairs a vector icon with text or an accessible label
- **THEN** the vector icon sets `aria-hidden="true"`, inherits `currentColor`, and comes from the shared vector asset catalog without raw path strings in the view

#### Scenario: Standalone icon requires an accessible label
- **WHEN** a view renders a standalone vector icon without adjacent visible text
- **THEN** the asset constructor requires a non-empty accessible label and emits `role="img"` with `aria-label`

### Requirement: Vector brand emblem fallback
WHEN the page provides no raster icon link for the default Moonrockz brand mark, the UI SHALL render a built-in Moonrockz vector emblem instead of plain text initials.

#### Scenario: Default brand mark without a page favicon link
- **WHEN** the UI mounts with the default Moonrockz brand mark and the page provides no icon link
- **THEN** the sidebar header and mobile bar display the built-in Moonrockz vector SVG emblem instead of plain text initials

#### Scenario: Default brand mark with a page favicon link
- **WHEN** the server page provides a raster icon link and the user keeps the default Moonrockz brand mark
- **THEN** the shell reads the icon URL once at startup and passes it as explicit data to the brand emblem component

### Requirement: Pure UI sub-package boundary
The web UI module SHALL keep pure domain, theme, asset, diagram, component, and view sub-packages free of browser JavaScript FFI and network transport imports, and SHALL isolate browser and server transport I/O in dedicated boundary sub-packages.

#### Scenario: Pure view and state sub-packages contain no browser FFI
- **WHEN** a contributor inspects the pure domain, theme, asset, diagram, component, and perspective view sub-packages
- **THEN** none of them declare JavaScript FFI bindings or import SignalR, HTTP, or direct DOM storage APIs

#### Scenario: Bundled server script parity
- **WHEN** a contributor builds the modularized web UI and runs the web bundle task
- **THEN** the build produces one browser script in the server UI bundle and passes unit, bundle-validation, and browser checks
