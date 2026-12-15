# tooling/stewardship-reviews Specification

## Purpose

A tidy diagram can still hide the way back to the selected work. Reviewers need separate evidence for readability and continuity.

## Requirements

### Requirement: Two independent disciplines

The factory SHALL give UI and UX and product stewardship separate audit and review pairs with a shared evidence rubric for each pair.

#### Scenario: An author changes the workflow entry point

- **WHEN** an author changes the workflow entry point
- **THEN** a fresh read-only UI reviewer compares rendered states with the reference and a separate fresh read-only product reviewer tests discovery, continuity and return. Neither author reviews their own work.

### Requirement: Proportionate stewardship

The factory SHALL keep audits read-only unless improvements have explicit scope and preserve owner control of priority and scope from discovery through return checks.

#### Scenario: A reviewer cannot test Mando

- **WHEN** a reviewer cannot test Mando
- **THEN** the report names the untested path, records observable impact and a remedy with a recheck, permits a clean verdict and applies no automatic score gate.
