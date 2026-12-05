# Spec Delta

## ADDED Requirements

### Requirement: Accessible theme contrast
The UI SHALL maintain a contrast ratio of at least 4.5:1 between text and background on status badges, grade badges, and primary action buttons across every color scheme (`Moonrockz`, `Minimal`, and `Warm Editorial`) and both `Light` and `Dark` appearances.

#### Scenario: Badge and primary button contrast across themes
- **WHEN** the UI renders success badges, warning badges, grade badges, and primary buttons in `Moonrockz`, `Minimal`, and `Warm Editorial` under both `Light` and `Dark` appearances
- **THEN** every foreground-to-background text pairing achieves at least a 4.5:1 WCAG AA contrast ratio
