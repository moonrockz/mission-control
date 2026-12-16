///|
/// Private storage only. No login, review handle or credential is recorded.
#derive(ToJson, FromJson)
priv struct GitHubLinkEvent {
  actor : String
  account_id : String
  provider : String
  subject : String
  action : String
  at : @app.UnixMillis
  outcome : String
}

///|
fn has_github_link(data : @app.SetupData, id : @app.GitHubUserId) -> Bool {
  data.account is Some(owner) &&
  owner.identities.iter().any(identity => identity.id == id.to_string())
}

///|
/// The link and this event go into one atomic replacement of the private file.
fn link_event(
  account : @app.AccountId,
  subject : @app.GitHubUserId,
  before : @app.SetupData,
  after : @app.SetupData,
  at : @app.UnixMillis,
) -> GitHubLinkEvent raise Refusal {
  let action = match
    (has_github_link(before, subject), has_github_link(after, subject)) {
    (false, true) => "link"
    (true, true) => "update"
    (true, false) => "disconnect"
    (false, false) =>
      raise Refusal("The GitHub link is missing. Review it again.")
  }
  {
    actor: "local",
    account_id: account.to_string(),
    provider: "github.com",
    subject: subject.to_string(),
    action,
    at,
    outcome: "saved",
  }
}

///|
/// An imported link may start with update or disconnect. After its first
/// change, every transition must agree with its predecessor and final state.
fn check_github_history(
  account : @app.AccountId,
  data : @app.SetupData,
  events : ArrayView[GitHubLinkEvent],
) -> Unit raise {
  let linked : Map[@app.GitHubUserId, Bool] = Map([])
  for event in events {
    let id = @app.GitHubUserId(event.subject)
    guard event.actor == "local" &&
      event.provider == "github.com" &&
      event.account_id == account.to_string() &&
      event.outcome == "saved" else {
      raise Refusal("Invalid GitHub history in setup.json.")
    }
    let prior = linked.get(id)
    linked[id] = match (prior, event.action) {
      (None | Some(false), "link") => true
      (None | Some(true), "update") => true
      (None | Some(true), "disconnect") => false
      _ => raise Refusal("Invalid GitHub change in setup.json.")
    }
  }
  for id, active in linked {
    guard active == has_github_link(data, id) else {
      raise Refusal("GitHub links and history disagree in setup.json.")
    }
  }
}

///|
/// Each subject uses its latest one-based position in the append-only history.
/// Disconnect leaves that position in the file, even for the last identity.
fn StoredSetup::revision(
  self : StoredSetup,
  id : @app.GitHubUserId,
) -> @core.GitHubLinkRevision raise @core.SetupError {
  for i = self.history.length(); i > 0; i = i - 1 {
    if self.history[i - 1].subject == id.to_string() {
      return @core.GitHubLinkRevision(id, i)
    }
  }
  @core.GitHubLinkRevision(id, 0)
}

///|
/// Use the directory captured before the provider call and only evidence from
/// that call. The request contains an expectation, never provider evidence.
fn StoredSetup::github_review(
  self : StoredSetup,
  action : @app.SetupAction,
  verified : @app.GitHubIdentity?,
  source~ : @core.GitHubLinkMethod = GitHubCli,
) -> @core.GitHubReview? raise Refusal {
  let (identity, evidence) : (@app.GitHubIdentity, @core.GitHubLinkEvidence) = match
    (action, verified) {
    (LinkNew(_) | ConfirmExisting(_) | LinkAccount(_), Some(user)) =>
      (user, Verified(source, user))
    (Unlink(identity), None) => (identity, Disconnect)
    (LinkNew(_) | ConfirmExisting(_) | LinkAccount(_) | Unlink(_), _) =>
      raise Refusal("Verify the GitHub user again.")
    _ => return None
  }
  let id = @app.GitHubUserId(identity.id) catch {
    _ => raise Refusal("Invalid GitHub user ID.")
  }
  if action is (LinkNew(link) | ConfirmExisting(link)) &&
    self.owner is Recorded(state) &&
    !state.can_link(link.person) {
    raise Refusal("Link only to your own Individual.")
  }
  if action is LinkAccount(_) && self.needs_individual() {
    raise Refusal("Choose your own Individual for this link.")
  }
  Some(
    @core.GitHubReview::prepare(
      self.data,
      self.account_id(),
      self.revision(id),
      action,
      evidence,
    ),
  ) catch {
    err => raise Refusal(err.message())
  }
}
