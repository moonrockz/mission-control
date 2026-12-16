// GitHub approval for sign-in (design AUTH-2). Each approval starts here, for
// one client and one purpose. The registry of link reviews is a different one,
// and no function here takes a token, so a credential of a link, a saved
// credential and the login of the GitHub CLI have no way in.
//
// No client can call these operations yet. Task 3.1 gives a session to the
// client, and the commands and the pages of group 5 use them.

///|
/// The one text for a subject that is not known, not linked, linked only, or
/// changed after the start.
const GITHUB_REFUSED : String = "This GitHub user cannot sign in to this instance."

///|
const GITHUB_ENDED : String = "The GitHub approval ended. Start again."

///|
const GITHUB_BUSY : String = "The server waits for GitHub. Try again."

///|
/// What the approval is for. It cannot change after the start.
priv enum GitHubPurpose {
  /// The records of the start decide which subjects can finish.
  SignIn(@accounts.SignInAttempt)
  /// The owner of a link permits sign-in with it.
  EnableSignIn(@app.GitHubUserId, @accounts.MethodReview)
}

///|
priv enum GitHubSignInPhase {
  Waiting(@device.Grant)
  Review(@app.GitHubIdentity, @device.Credential)
  /// A request to GitHub runs. A second step of the client has to wait.
  Busy
}

///|
priv struct GitHubSignIn {
  handle : @core.Secret
  purpose : GitHubPurpose
  opened : Int64
  mut deadline : Int64
  mut phase : GitHubSignInPhase
}

///|
/// The approvals of this run of the server, one for each client. They are never
/// on the disk.
priv struct GitHubSignIns {
  /// A test replaces it. See `PasswordGate::hasher`.
  mut transport : GitHubTransport
  live : Map[@accounts.ClientId, GitHubSignIn]
  /// Requests to GitHub that run, also for an approval that ended.
  mut in_flight : Int32
}

///|
fn GitHubSignIns::GitHubSignIns() -> GitHubSignIns {
  {
    transport: { now: @async.now, send: send_github_wire, },
    live: Map([]),
    in_flight: 0,
  }
}

///|
/// The next thing that the person does.
#warnings("-unused_constructor")
priv enum GitHubSignInStep {
  /// Open the address and enter the code there.
  Approve(@device.Prompt)
  /// Look at the GitHub user and confirm.
  Confirm(@app.GitHubIdentity)
}

///|
/// End the approval of a client that cancels, signs out or is gone. A late
/// reply of GitHub then finds nothing.
fn GitHubSignIns::forget(
  self : GitHubSignIns,
  client : @accounts.ClientId,
) -> Unit {
  self.live.remove(client)
}

///|
fn GitHubSignIns::is_live(
  self : GitHubSignIns,
  client : @accounts.ClientId,
  attempt : GitHubSignIn,
) -> Bool {
  let now = (self.transport.now)()
  self.live.get(client) is Some(live) &&
  physical_equal(live, attempt) &&
  now >= attempt.opened &&
  now < attempt.deadline
}

///|
/// The approval that a client holds the handle of.
fn GitHubSignIns::held(
  self : GitHubSignIns,
  client : @accounts.ClientId,
  handle : String,
) -> GitHubSignIn raise Refusal {
  guard self.live.get(client) is Some(attempt) && attempt.handle.matches(handle) else {
    raise Refusal(GITHUB_ENDED)
  }
  guard self.is_live(client, attempt) else {
    self.forget(client)
    raise Refusal(GITHUB_ENDED)
  }
  attempt
}

///|
/// Run one request to GitHub for an approval. Each failure, and a reply that
/// comes after the end of the approval, ends it.
async fn[T] GitHubSignIns::ask(
  self : GitHubSignIns,
  client : @accounts.ClientId,
  attempt : GitHubSignIn,
  request : async () -> T,
) -> T {
  guard self.in_flight < github_attempt_limit else {
    raise Refusal("Too many GitHub approvals run now. Try again later.")
  }
  self.in_flight += 1
  defer {
    self.in_flight -= 1
  }
  attempt.phase = Busy
  let done = Ref(false)
  defer (if !done.val &&
    self.live.get(client) is Some(live) &&
    physical_equal(live, attempt) {
    self.forget(client)
  })
  let reply = request()
  guard self.is_live(client, attempt) else { raise Refusal(GITHUB_ENDED) }
  done.val = true
  reply
}

///|
/// Start an approval and replace the earlier one of the client.
async fn GitHubSignIns::start(
  self : GitHubSignIns,
  client : @accounts.ClientId,
  purpose : GitHubPurpose,
) -> (@core.Secret, @device.Prompt) {
  let now = (self.transport.now)()
  for key, attempt in self.live.copy() {
    if !self.is_live(key, attempt) {
      self.forget(key)
    }
  }
  self.forget(client)
  guard self.live.length() < github_attempt_limit &&
    self.in_flight < github_attempt_limit else {
    raise Refusal("Too many GitHub approvals run now. Try again later.")
  }
  let attempt : GitHubSignIn = {
    handle: new_secret(),
    purpose,
    opened: now,
    deadline: now + 300_000L,
    phase: Busy,
  }
  self.live[client] = attempt
  let grant = self.ask(client, attempt, () => {
    self.transport.challenge(attempt.deadline)
  })
  let prompt = grant.prompt()
  attempt.deadline = @cmp.minimum(prompt.expires_at.to_millis(), now + 900_000L)
  attempt.phase = Waiting(grant)
  (attempt.handle, prompt)
}

///|
/// The GitHub user of a fresh token. The stable ID identifies the user, because
/// a login can change.
async fn GitHubSignIns::user(
  self : GitHubSignIns,
  attempt : GitHubSignIn,
  token : @device.Credential,
) -> @app.GitHubIdentity {
  @core.github_rest_user(
    self.transport.request(AuthenticatedUser(token.expose()), attempt.deadline),
  )
}

///|
/// Take the review of an approval for its one confirmation, and ask GitHub
/// again who the user is.
async fn GitHubSignIns::confirmed(
  self : GitHubSignIns,
  client : @accounts.ClientId,
  attempt : GitHubSignIn,
) -> @app.GitHubUserId {
  let (identity, token) = match attempt.phase {
    Review(identity, token) => (identity, token)
    Waiting(_) => raise Refusal("Approve the request on GitHub first.")
    Busy => raise Refusal(GITHUB_BUSY)
  }
  let current = self.ask(client, attempt, () => self.user(attempt, token))
  guard current.id == identity.id else {
    self.forget(client)
    raise Refusal("The GitHub user changed. Start again.")
  }
  @app.GitHubUserId(current.id)
}

///|
/// Start a sign-in with GitHub. The reply does not depend on the Accounts.
#warnings("-unused_value")
async fn App::start_github_sign_in(
  self : App,
  client : @accounts.ClientId,
) -> (@core.Secret, @device.Prompt) {
  let stored = read_stored_setup(self.folder.file("setup.json"))
  guard stored.owner is Recorded({ instance, .. }) &&
    !(instance.access() is (PersonalSignIn(PasswordOnly) | Shared(PasswordOnly))) else {
    raise Refusal("GitHub sign-in is not available. Use a different method.")
  }
  self.github_sign_ins.start(client, SignIn(instance.begin_sign_in(client)))
}

///|
/// Start the approval that permits sign-in with a linked GitHub user. A link
/// alone never permits it. `account` is the Account of the client, which the
/// trusted local launch or a session identifies.
///
/// A file of an older version has no account records to review. It gets them
/// here, because the owner asks for a change.
#warnings("-unused_value")
async fn App::start_github_enable(
  self : App,
  client : @accounts.ClientId,
  account : @app.AccountId,
  subject : @app.GitHubUserId,
) -> (@core.Secret, @device.Prompt) {
  let instance = {
    self.config_write_lock.acquire()
    defer self.config_write_lock.release()
    let stored = read_stored_setup(self.folder.file("setup.json"))
    let upgraded = self.upgrade_setup(stored)
    guard upgraded.owner is Recorded({ instance, .. }) else {
      raise Refusal("Missing Account ID.")
    }
    if !(stored.owner is Recorded(_)) && stored.account_id() == Some(account) {
      self.write_stored_setup(upgraded)
    }
    instance
  }
  let review = instance.review_method(
    account,
    GitHub(subject),
    EnableSignIn,
    now=(self.now)(),
  ) catch {
    _ => raise Refusal("Review the GitHub users of your Account again.")
  }
  self.github_sign_ins.start(client, EnableSignIn(subject, review))
}

///|
/// Ask GitHub if the person approved the request. A client that asks too often
/// gets the same step without a request to GitHub.
#warnings("-unused_value")
async fn App::github_approval(
  self : App,
  client : @accounts.ClientId,
  handle : String,
) -> GitHubSignInStep {
  let gate = self.github_sign_ins
  let attempt = gate.held(client, handle)
  let grant = match attempt.phase {
    Waiting(grant) => grant
    Review(identity, _) => return Confirm(identity)
    Busy => raise Refusal(GITHUB_BUSY)
  }
  match
    gate.ask(client, attempt, () => {
      match gate.transport.poll(grant, attempt.deadline) {
        Waiting(next) => Err(next)
        Approved(token) => Ok((gate.user(attempt, token), token))
      }
    }) {
    Err(next) => {
      attempt.phase = Waiting(next)
      Approve(next.prompt())
    }
    Ok((identity, token)) => {
      if attempt.purpose is EnableSignIn(subject, _) &&
        subject.to_string() != identity.id {
        gate.forget(client)
        raise Refusal(
          "A different GitHub user approved the request. Start again.",
        )
      }
      // The person gets a new, bounded time to look at the user.
      attempt.deadline = (gate.transport.now)() + 300_000L
      attempt.phase = Review(identity, token)
      Confirm(identity)
    }
  }
}

///|
#warnings("-unused_value")
fn App::cancel_github_approval(
  self : App,
  client : @accounts.ClientId,
  handle : String,
) -> Unit raise Refusal {
  ignore(self.github_sign_ins.held(client, handle))
  self.github_sign_ins.forget(client)
}

///|
/// Finish a sign-in, and give a session to the Account of the GitHub user.
#warnings("-unused_value")
async fn App::confirm_github_sign_in(
  self : App,
  client : @accounts.ClientId,
  handle : String,
  server~ : @accounts.ServerRunId,
) -> @accounts.UserSession {
  let gate = self.github_sign_ins
  let attempt = gate.held(client, handle)
  guard attempt.purpose is SignIn(started) else { raise Refusal(GITHUB_ENDED) }
  let subject = gate.confirmed(client, attempt)
  let stored = read_stored_setup(self.folder.file("setup.json"))
  // There is no pause from here to the result, so the records stay current.
  guard gate.is_live(client, attempt) else { raise Refusal(GITHUB_ENDED) }
  gate.forget(client)
  let id = @accounts.UserSessionId(self.new_private_id()) catch {
    Refusal(_) as err => raise err
    _ => raise Refusal("Cannot start a session.")
  }
  guard stored.owner is Recorded({ instance, .. }) else {
    raise Refusal(GITHUB_REFUSED)
  }
  instance.sign_in(started, GitHub(subject), id, server~) catch {
    SignInRefused => raise Refusal(GITHUB_REFUSED)
  }
}

///|
/// Permit sign-in with the GitHub user of the review. `account` is the Account
/// of the client now.
#warnings("-unused_value")
async fn App::confirm_github_enable(
  self : App,
  client : @accounts.ClientId,
  handle : String,
  account : @app.AccountId,
) -> Unit {
  let gate = self.github_sign_ins
  let attempt = gate.held(client, handle)
  guard attempt.purpose is EnableSignIn(_, review) else {
    raise Refusal(GITHUB_ENDED)
  }
  ignore(gate.confirmed(client, attempt))
  self.change_instance(instance => {
    guard gate.is_live(client, attempt) else { raise Refusal(GITHUB_ENDED) }
    gate.forget(client)
    instance.commit_method(review, caller=account, now=(self.now)()) catch {
      _ => raise Refusal("Your sign-in methods changed. Review them again.")
    }
  })
}

///|
/// Keep a link, but refuse sign-in with it. This ends its sessions and each
/// approval that waits.
#warnings("-unused_value")
async fn App::disable_github_sign_in(
  self : App,
  account : @app.AccountId,
  subject : @app.GitHubUserId,
) -> Unit {
  let now = (self.now)()
  self.change_instance(instance => {
    let review = instance.review_method(
      account,
      GitHub(subject),
      DisableSignIn,
      now~,
    )
    instance.commit_method(review, caller=account, now~)
  }) catch {
    @accounts.LastMethod =>
      raise Refusal(
        "Add a different way to sign in before you remove this one.",
      )
    Refusal(_) as err => raise err
    _ => raise Refusal("Your sign-in methods changed. Review them again.")
  }
}

///|
/// Change only the account records, in one replacement of the file.
async fn App::change_instance(
  self : App,
  change : (@accounts.Instance) -> @accounts.Instance raise,
) -> Unit {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let stored = read_stored_setup(self.folder.file("setup.json"))
  guard stored.owner is Recorded(state) else {
    raise Refusal("Missing Account ID.")
  }
  self.write_stored_setup({
    ..stored,
    owner: Recorded({ ..state, instance: change(state.instance), }),
  })
}
