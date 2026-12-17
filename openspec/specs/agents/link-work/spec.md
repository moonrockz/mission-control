# agents/link-work Specification

## Purpose

Helps a person find the work that moves a milestone. An agent reads the plan and the known work and suggests links, and the person accepts each one.

## Requirements

### Requirement: Session that links work to a milestone
WHEN a user starts the action `link-work` for a milestone, the server SHALL start a read-only session with the document, the roadmaps and the links of the milestone and with the list of work that the project knows. The server SHALL refuse a write policy, an unknown milestone and a milestone that shares its identifier.

#### Scenario: First turn
- **WHEN** a user starts the action for a milestone with no work
- **THEN** the agent gets the conditions of the milestone and the list of work before its first answer

#### Scenario: Next turn after a new link
- **WHEN** a user links a suggestion and then sends a reply
- **THEN** the agent gets the list of work with the new link

#### Scenario: Write policy
- **WHEN** a caller starts the action with permission to write in the workspace
- **THEN** the server refuses and starts no agent

### Requirement: Suggestions from the list of work
WHEN an answer has suggestions, the server SHALL give each one with its title, its reason and its sources, and SHALL remove each reference that is not in the list of work of that turn or is already linked. The server SHALL NOT record a link from an answer.

#### Scenario: Invented reference
- **WHEN** an answer suggests a work item that is not in the list
- **THEN** the reply does not have it and says that one suggestion was removed

#### Scenario: Answer with only a question
- **WHEN** an answer has a question and no suggestion
- **THEN** the reply has the question and no error

#### Scenario: Person accepts
- **WHEN** a user selects `Link` for a suggestion
- **THEN** the ledger has one link with the name of the person, and its rationale has the reason and says that an agent suggested it
