# Spec Delta

## ADDED Requirements

### Requirement: Desktop app version
The version script SHALL require the root version for the module `apps/desktop-host` and its sibling imports, and SHALL set that version with the workspace version, although the module is not a workspace member.

#### Scenario: Desktop app has an old version
- **WHEN** the root `moon.mod` is 0.5.0 and `apps/desktop-host/moon.mod` is 0.4.0
- **THEN** `mise run validate:versions` fails and names `apps/desktop-host/moon.mod`

### Requirement: UI bundle check
The validation task SHALL build the web UI and SHALL fail when the bundle in the server package is not equal to the new build. WHEN the release script sets a version, the script SHALL write the bundle again.

#### Scenario: Old bundle
- **WHEN** a change to `apps/web` does not include a new bundle
- **THEN** `mise run validate` fails and names `mise run web:bundle`
