# Spec Delta

## ADDED Requirements

### Requirement: Front page keeps the way to each part
The front page SHALL have a link to the documentation, to the API reference, to the guide of each library that the site publishes, and to the guides of the web UI, the desktop app, the project commands, the knowledge checks and the OpenSpec tools. Each link to a page of the site SHALL stay in the version that the visitor reads.

#### Scenario: Find a library from the front page
- **WHEN** a visitor opens the front page of a version of the site
- **THEN** the page has a link to the guide of each package in the site configuration, and each link opens a page of the same version

#### Scenario: A link to a tool is missing
- **WHEN** a contributor removes the link to the guide of the knowledge checks
- **THEN** the browser test of the site fails and names the guide

#### Scenario: A new library has no link
- **WHEN** a contributor adds a package to the site configuration and adds no link to the front page
- **THEN** the browser test of the site fails and names the package

### Requirement: Front page uses the names of the product lifecycle
The steps of the story on the front page SHALL be the stages of the built-in workflow `product-lifecycle-v1` in their order, with the labels of the workflow. WHERE the workflow has a gate between two stages, the story SHALL have a step with the name of the gate between their steps. Each step SHALL have the part "What is checked here". WHERE a stage has no check of its own, that part SHALL say that the stage has no gate.

#### Scenario: Read the checks of a stage
- **WHEN** a visitor reads the step Refine
- **THEN** the step says that the form of each requirement, the score of each document and the plan are checked before anyone writes code

#### Scenario: A stage without a gate
- **WHEN** a visitor reads the step Intake
- **THEN** the part "What is checked here" says that the stage has no gate

#### Scenario: The workflow gets another name
- **WHEN** a contributor changes the label of a stage in `product-lifecycle-v1` and does not change the front page
- **THEN** the browser test of the site fails and shows the names of both

### Requirement: Front page marks a feature that the version does not have
Each step of the story on the front page SHALL have a link to a guide of the same version that describes its feature. IF the version has no such guide, or the guide has the status `proposed`, THEN the front page SHALL show the text "Not released yet" beside the name of the step and SHALL have no link to the guide.

#### Scenario: Describe a planned feature
- **WHEN** the story has a step for a feature, and the version has no guide for it
- **THEN** the name of the step has the mark "Not released yet"

#### Scenario: The feature arrives
- **WHEN** the version has a guide for the feature, and the guide is not proposed
- **THEN** the step has a link to that guide and no mark

#### Scenario: The mark stays too long
- **WHEN** a step has the mark, and the guide that the mark waits for is there and not proposed
- **THEN** the browser test of the site fails and names the step

#### Scenario: A step has neither
- **WHEN** a step has no link to a guide and no mark
- **THEN** the browser test of the site fails and names the step

### Requirement: Front page is open to each visitor
The front page SHALL show all its text and links without JavaScript, SHALL give each link a visible focus by keyboard, SHALL show text with a contrast of at least 4.5:1 in the light theme and the dark theme, and SHALL fit a width of 390 CSS pixels without a horizontal scroll. WHERE a visitor prefers reduced motion, the front page SHALL not animate.

#### Scenario: Read without a script
- **WHEN** a visitor opens the front page with JavaScript off
- **THEN** each step of the story, each picture for the active theme and each link is available

#### Scenario: Use only the keyboard
- **WHEN** a visitor moves through the page with the Tab key
- **THEN** the focus goes to each link in reading order, and each focused link has a visible outline

#### Scenario: Prefer reduced motion
- **WHEN** the system of the visitor asks for reduced motion and the visitor scrolls the page
- **THEN** no part of the page moves or fades

#### Scenario: Read on a phone
- **WHEN** the page is 390 CSS pixels wide
- **THEN** the page has no horizontal scroll, and the record of each step is below the text of that step

#### Scenario: Read with large text
- **WHEN** a visitor makes the text twice as large on a page that is 320, 390 or 1024 CSS pixels wide
- **THEN** the page has no horizontal scroll
