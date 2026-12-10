# Spec Delta

## ADDED Requirements

### Requirement: Intrinsic symbol visibility in palette
WHILE `[ui.dictionary] show_intrinsic` is `false`, the Command Palette `@` symbol search SHALL exclude concepts whose graph origin is `Intrinsic`. WHILE `show_intrinsic` is `true`, the Command Palette `@` symbol search SHALL include `Intrinsic` concepts alongside workspace concepts.

#### Scenario: Intrinsic symbols hidden in palette by default
- **WHEN** `show_intrinsic` is `false` and a user opens the Command Palette and types `@Product`
- **THEN** the palette does not list `urn:mc:vocab#Product` from the intrinsic graph

#### Scenario: Intrinsic symbols shown in palette when enabled
- **WHEN** `show_intrinsic` is `true` and a user opens the Command Palette and types `@Product`
- **THEN** the palette lists `Product` (`Class`) so pressing Enter opens `urn:mc:vocab#Product` in Knowledge → Data Dictionary
