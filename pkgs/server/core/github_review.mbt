///|
/// A GitHub CLI credential stays under the control of the CLI.
#derive(Eq, Debug)
pub(all) enum GitHubCredentialChoice {
  Temporary
  Remember
}

///|
/// The server selects a source of evidence when it opens the review.
#derive(Eq, Debug)
pub(all) enum GitHubLinkMethod {
  Device(GitHubCredentialChoice)
  PersonalToken(GitHubCredentialChoice)
  GitHubCli
}

///|
/// Disconnect only changes local state and needs no provider call.
pub(all) enum GitHubLinkEvidence {
  Verified(GitHubLinkMethod, @app.GitHubIdentity)
  Disconnect
}

///|
/// The last committed change to a single subject. Absence after removal has
/// a different revision from absence before the first link.
#derive(Eq, Debug)
struct GitHubLinkRevision {
  subject : @app.GitHubUserId
  position : Int32
}

///|
/// Position zero is the baseline, including links imported from version 2.
pub fn GitHubLinkRevision::GitHubLinkRevision(
  subject : @app.GitHubUserId,
  position : Int32,
) -> GitHubLinkRevision raise SetupError {
  guard position >= 0 else { raise InvalidSetup("Invalid link revision.") }
  { subject, position, }
}

///|
/// A server-only snapshot. It contains no token and has no wire decoder.
struct GitHubReview {
  account : @app.AccountId?
  revision : GitHubLinkRevision
  previous : @app.GitHubIdentity?
  owner : @app.Party?
  /// The Individual of the link. An Account without one links only itself.
  target : @app.Party?
  relationships : ReadOnlyArray[@app.PartyLink]
  action : @app.SetupAction
  source : GitHubLinkMethod?
}

///|
fn linked_identity(
  data : @app.SetupData,
  id : @app.GitHubUserId,
) -> @app.GitHubIdentity? {
  guard data.account is Some(account) else { return None }
  account.identities.iter().find_first(i => i.id == id.to_string())
}

///|
fn records_of(
  data : @app.SetupData,
  person : @app.Party?,
) -> ReadOnlyArray[@app.PartyLink] {
  data.records.filter(r => person is Some(p) && r.touches(p))
}

///|
/// Capture the exact target, choice and relationships from the server's
/// directory. Refuse an invalid request before it can become a review.
pub fn GitHubReview::prepare(
  data : @app.SetupData,
  account : @app.AccountId?,
  revision : GitHubLinkRevision,
  action : @app.SetupAction,
  evidence : GitHubLinkEvidence,
) -> GitHubReview raise SetupError {
  let (target, source) = match (action, evidence) {
    (LinkNew(link) | ConfirmExisting(link), Verified(source, identity)) => {
      guard party_of(link.person) == link.person &&
        link.identity.id == identity.id &&
        GitHubSubject(identity).id == revision.subject else {
        raise InvalidSetup("Review the verified GitHub user.")
      }
      ignore(link_personal_identity(data, action, identity))
      (Some(party_of(link.person)), Some(source))
    }
    (LinkAccount(_), Verified(source, identity)) => {
      guard GitHubSubject(identity).id == revision.subject else {
        raise InvalidSetup("Review the verified GitHub user.")
      }
      ignore(link_personal_identity(data, action, identity))
      (None, Some(source))
    }
    (Unlink(identity), Disconnect) => {
      guard data.account is Some(owner) &&
        GitHubSubject(identity).id == revision.subject &&
        owner.identities.contains(identity) else {
        raise InvalidSetup("Refresh Account before removing this identity.")
      }
      (owner.person, None)
    }
    _ => raise InvalidSetup("Choose a GitHub link or disconnect.")
  }
  {
    account,
    revision,
    previous: linked_identity(data, revision.subject),
    owner: data.person(),
    target,
    relationships: records_of(data, target),
    action,
    source,
  }
}

///|
/// Use this exact subject to read the current revision under the write lock.
pub fn GitHubReview::subject(self : GitHubReview) -> @app.GitHubUserId {
  self.revision.subject
}

///|
/// Return only the reviewed Individual's saved relationships.
pub fn GitHubReview::relationships(
  self : GitHubReview,
) -> ReadOnlyArray[@app.PartyLink] {
  self.relationships.filter(r => r.relation is Some(_))
}

///|
/// Recheck against the locked, latest setup. Only the selected subject and
/// Individual are compared. Preserve edits to other records and preferences.
pub fn GitHubReview::confirm(
  self : GitHubReview,
  data : @app.SetupData,
  account : @app.AccountId?,
  revision : GitHubLinkRevision,
  evidence : GitHubLinkEvidence,
) -> @app.SetupData raise SetupError {
  guard self.account == account &&
    self.revision == revision &&
    self.previous == linked_identity(data, revision.subject) &&
    self.owner == data.person() &&
    same_directory(self.relationships, records_of(data, self.target)) else {
    raise InvalidSetup(
      "The GitHub link or Individual changed. Review it again.",
    )
  }
  match (self.source, evidence) {
    (Some(expected), Verified(source, identity)) if expected == source =>
      link_personal_identity(data, self.action, identity)
    (None, Disconnect) => apply_setup(data, self.action)
    _ => raise InvalidSetup("The verification source changed. Review it again.")
  }
}
