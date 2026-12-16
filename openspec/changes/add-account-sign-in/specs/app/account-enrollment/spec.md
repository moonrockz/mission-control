# Spec Delta

## Purpose

Let Sam set up a personal instance offline. Let Lee join a shared instance with an invitation, or register when the administrator enables that option.

## ADDED Requirements

### Requirement: First personal use

WHEN a person starts a new personal instance, the system SHALL establish one local owner Account without requiring a provider, password, network or directory record. It SHALL retain the Account identifier across restart.

#### Scenario: Two clients open first

- **WHEN** the CLI and a browser start setup at the same time with no network
- **THEN** both use the same owner Account and setup can continue without a GitHub link

### Requirement: First shared administrator

WHEN the operator creates a new shared instance, the system SHALL require an explicit local setup action and a verified sign-in method for its first administrator and owner. It SHALL refuse ordinary access until setup commits. It SHALL refuse to initialize an existing personal instance as shared.

#### Scenario: Unfinished setup

- **WHEN** setup stops before the first administrator confirms a method and a visitor opens the instance
- **THEN** the visitor cannot claim ownership or read data and the operator can resume setup locally

#### Scenario: Concurrent initialization

- **WHEN** two initializers confirm different first administrators
- **THEN** at most one becomes the first owner and the other cannot change that choice

#### Scenario: Existing instance

- **WHEN** the operator selects shared initialization on a personal instance with an empty directory
- **THEN** the operation refuses conversion and preserves the personal Account and all data

### Requirement: Registration policy

WHILE a shared instance operates, the system SHALL require an invitation by default. The server SHALL permit only an authorized administrator to change the permitted methods or independently enable local self-registration and creation on provider sign-in. The system SHALL check the current policy before each commit.

#### Scenario: Closed registration

- **WHEN** an unknown GitHub subject completes verification or a visitor submits a local registration without an invitation under the default policy
- **THEN** the visitor receives no Account or instance data and can request an invitation outside the app

#### Scenario: Registration closes during review

- **WHEN** an administrator disables self-registration before an applicant confirms
- **THEN** the server refuses to commit and leaves no usable credential or Account

### Requirement: Invitation lifecycle

WHEN an authorized administrator invites someone, the system SHALL issue a private, expiring, single-use invitation for that instance. The invitation SHALL bind the intended sign-in identifier and any selected Individual. The server SHALL require matching proof from the intended recipient for acceptance. The administrator SHALL be able to withdraw an unused invitation.

#### Scenario: Join a directory record

- **WHEN** Lee presents a valid invitation for a specific GitHub subject, verifies that subject and confirms the named Individual
- **THEN** Lee receives one Account linked to that Individual and keeps existing relationships without inheriting administrative access

#### Scenario: Local invitation

- **WHEN** a recipient presents the private invitation for a reserved local login and establishes a password for that login
- **THEN** the recipient can confirm the offered Account without GitHub or a pre-existing directory entry

#### Scenario: Changed or invalid invitation

- **WHEN** the invitation expires, is withdrawn, belongs to another instance, names another subject or refers to a changed or claimed Individual
- **THEN** acceptance fails without linking a replacement or disclosing directory data to an unverified person

#### Scenario: Concurrent acceptance and restart

- **WHEN** two clients redeem one invitation and a restart follows a write interruption
- **THEN** either the invitation stays usable with no new Account or it is spent with one complete Account and one creation record

### Requirement: Local self-registration

WHERE an administrator permits self-registration, the system SHALL let a user establish a unique local login with a password and confirm a new Account. It SHALL refuse to claim an existing Individual by matching personal details.

#### Scenario: Same display name

- **WHEN** two people use different local logins with the same display name
- **THEN** they receive separate Accounts and neither receives the other's links or roles

### Requirement: Creation on first provider sign-in

WHERE an administrator permits creation on provider sign-in, the system SHALL offer an eligible verified subject a new Account for explicit confirmation. It SHALL resolve an existing subject first and SHALL refuse to attach an unlinked subject to an existing Account by login or email.

#### Scenario: Return with a new login

- **WHEN** an eligible subject confirms creation and later signs in with a changed GitHub login and the same subject ID
- **THEN** the person returns to the same Account and no second Account is created

#### Scenario: Concurrent invitation and first sign-in

- **WHEN** the same subject confirms a new registration and an invitation at the same time
- **THEN** at most one request creates an Account and the other cannot replace its Individual, methods or permissions

### Requirement: Enrollment evidence

WHEN an invitation, registration policy or Account changes, the system SHALL record the actor, instance, action, time, result and applicable Account reference. It SHALL exclude credentials, invitation values, session keys and raw provider replies.

#### Scenario: Private history

- **WHEN** an administrator issues and withdraws an invitation
- **THEN** the history distinguishes both changes without revealing the value needed to redeem the invitation

### Requirement: Invitation vocabulary

WHERE a workspace declares a subtype of Invitation in RDF, the Knowledge view SHALL include its instances in queries for invitations. The account service SHALL accept only invitations issued by the instance.

#### Scenario: A partner invitation

- **WHEN** a workspace describes a partner invitation as an instance of a declared Invitation subtype
- **THEN** an invitation query includes that record and the record alone cannot create an Account
