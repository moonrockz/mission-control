# Spec Delta

## ADDED Requirements

### Requirement: Review repository reads

WHEN a user chooses a linked GitHub identity in Account or native setup, the client SHALL offer an optional repository check with a known or exact owner/name and any nonempty selection of Issues, Discussions and Pull requests. The server SHALL use only the explicitly chosen protected token, device approval or saved credential after checking the current link and matching numeric subject. It SHALL request only confirmed lists, with at most one discarded node identifier each.

#### Scenario: Product review

- **WHEN** Sam starts from selected work and confirms Issues and Discussions
- **THEN** the review shows the login, ID, repository and both lists, no pull requests are queried and Sam can return to the same selection

#### Scenario: Changed authority

- **WHEN** the subject differs or the link is disconnected during review
- **THEN** the check stops without a fallback credential, further list requests or usable results

### Requirement: Independent repository evidence

WHEN a check finishes, the client SHALL show the subject, repository, time and separate results for readable lists including empty lists, public reads, confirmed disabled features, unconfirmed access, operational failures and omitted lists. The check SHALL leave links, grants, storage and tracked work unchanged.

#### Scenario: Mixed access

- **WHEN** issues are readable, discussions are disabled and pull requests return partial data with an error
- **THEN** only issues are readable and each unsuccessful row offers its own next step without exposing provider details

#### Scenario: Retry

- **WHEN** the user cancels, changes the selection or retries
- **THEN** the client discards prior results and late replies and requires fresh review before another check
