///|
/// The user whose own Account a private request is for. `Login::github_client`
/// accepted the login of the request before.
async fn Site::account_user(self : Site, request : Request) -> Actor? noraise {
  let caller : Caller = match header_key(request) {
    None => Program
    Some(key) => {
      guard client_of_key(key) is Some(client) else { return None }
      View(client)
    }
  }
  try {
    let actor = self.app.actor(caller)
    let allowed = self.app.allows(actor, [UseAccount(actor.account)])
    if allowed {
      Some(actor)
    } else {
      None
    }
  } catch {
    _ => None
  }
}

///|
/// Account operations have no entry in the hub or tool registry. The request
/// body and private handle must never pass through general call diagnostics.
async fn Site::github_request(
  self : Site,
  request : Request,
  read : async () -> Result[Bytes, Reply],
) -> Reply {
  guard !self.stop.requested &&
    self.login.github_client(request) is Some(client) else {
    return Reply(Forbidden)
  }
  guard self.account_user(request) is Some(actor) else {
    return Reply(Forbidden)
  }
  let attempts = self.github
  let review_header = (request.header)("X-Mission-Control-Review")
  if review_header is Some(handle) &&
    attempts.current(client, handle) is None &&
    attempts.abandoned_selection(client, handle) is None {
    return Reply(Forbidden)
  }
  self.calls += 1
  defer {
    self.calls -= 1
    if self.calls == 0 {
      self.idle.broadcast()
    }
  }
  let body = match read() {
    Ok(body) => body
    Err(reason) => return Reply(reason.status)
  }
  guard body.length() <= 16_384 else { return Reply(TooLarge) }
  let active = () => {
    !self.stop.requested &&
    self.login.github_client(request) == Some(client) &&
    self.app.is_current(actor)
  }
  guard active() else { return Reply(Forbidden) }
  let text = @utf8.decode(body) catch { _ => return Reply(BadInput) }
  if @app.json_text_exceeds_depth(text, 8) {
    return Reply(TooLarge)
  }
  let json = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return Reply(BadInput)
  }
  guard json is { "operation": String(operation), .. } else {
    return Reply(BadInput)
  }
  if operation == "start" {
    guard review_header is None else { return Reply(BadInput) }
    return attempts.start(client)
  }
  guard review_header is Some(handle) else { return Reply(Forbidden) }
  guard attempts.current(client, handle) is Some(attempt) else {
    if operation == "cancel" &&
      attempts.abandoned_selection(client, handle) is Some(old) {
      attempts.discard(client, old)
      return Reply(NoContent)
    }
    return Reply(Forbidden)
  }
  let transport = attempts.transport
  let status = () => attempt.status((transport.now)())
  let current = () => {
    active() &&
    attempts.current(client, handle) is Some(live) &&
    physical_equal(live, attempt)
  }
  match (operation, attempt.phase) {
    ("status", _) => status()
    ("storage" | "retry_cleanup", Opened) => {
      guard attempts.in_flight < github_attempt_limit else {
        return Reply(Unavailable)
      }
      attempts.in_flight += 1
      attempt.phase = Verifying
      defer {
        attempts.in_flight -= 1
        attempt.phase = Opened
      }
      if operation == "retry_cleanup" {
        ignore(self.app.cleanup_github_store())
      }
      let report = self.app.github_storage_report() catch {
        _ => Reply(Unavailable)
      }
      if current() {
        report
      } else {
        Reply(Forbidden)
      }
    }
    ("cancel", Saving) => Reply(Refused)
    ("cancel", _) => {
      attempts.discard(client, attempt)
      Reply(NoContent)
    }
    ("verify", Opened)
    | ("disconnect", Opened)
    | ("prepare_reads", Opened)
    | ("poll", WaitingForDevice(_, _, _)) => {
      guard attempts.in_flight < github_attempt_limit else {
        return Reply(Unavailable)
      }
      attempts.in_flight += 1
      defer {
        attempts.in_flight -= 1
      }
      let prior = attempt.phase
      attempt.phase = Verifying
      let reply = self.app.open_github_review(
        attempt, prior, operation, json, transport, current,
      ) catch {
        _ => Reply(Refused)
      }
      if !(reply.status is Success) {
        attempts.discard(client, attempt)
      }
      reply
    }
    ("check_reads", ReadReview(review)) => {
      guard json is Object(fields) && fields.length() == 1 else {
        return Reply(BadInput)
      }
      guard attempts.in_flight < github_attempt_limit else {
        return Reply(Unavailable)
      }
      attempts.in_flight += 1
      attempt.phase = Checking
      defer {
        attempts.in_flight -= 1
        attempts.discard(client, attempt)
      }
      self.app.check_github_reads(review, transport, attempt.deadline, current) catch {
        _ => Reply(Refused)
      }
    }
    ("select", Selecting(identity, setup, proof, available)) => {
      let choice : @core.GitHubCredentialChoice = match json {
        { "remember": true, .. } if available => Remember
        { "remember": true, .. } => return Reply(Unavailable)
        { "remember": false, .. } => Temporary
        { "remember": _, .. } => return Reply(BadInput)
        _ => Temporary
      }
      let (person, action) : (@app.Party?, @app.SetupAction) = match json {
        { "person": Null, "existing"? : None, .. } =>
          (None, LinkAccount(identity))
        { "person": person, "existing": False | True as existing, .. } => {
          let person : @app.Party = @json.from_json(person) catch {
            _ => return Reply(BadInput)
          }
          let link : @app.IdentityLink = { person, identity, }
          if existing is True {
            (Some(person), ConfirmExisting(link))
          } else {
            (Some(person), LinkNew(link))
          }
        }
        _ => return Reply(BadInput)
      }
      guard (setup.github_review(
          action,
          Some(identity),
          source=proof.source(choice),
        ) catch {
          _ => None
        })
        is Some(review) else {
        return Reply(Refused)
      }
      let snapshot = GitHubSelectionSnapshot::{ proof, setup, available, }
      attempt.phase = Review(
        review,
        identity,
        person,
        action,
        Some(snapshot),
        choice,
      )
      status()
    }
    ("reselect", Review(_, identity, _, _, Some(snapshot), _)) => {
      // Retire the old handle before the User can change the target. A late
      // confirm of the first review must never apply to the replacement.
      let next = new_secret() catch { _ => return Reply(Unavailable) }
      attempts.live[client] = {
        ..attempt,
        handle: next,
        cancel_only: Some(attempt.handle),
        phase: Selecting(
          identity,
          snapshot.setup,
          snapshot.proof,
          snapshot.available,
        ),
      }
      Reply::json(Success, {
        "handle": Json::string(next.to_text()),
        "selection": selection_reply(
          identity,
          snapshot.setup,
          snapshot.available,
        ),
      })
    }
    ("confirm", Review(review, _, _, action, snapshot, choice)) => {
      // Confirmation cannot silently opt into or out of a reviewed save.
      if choice == Remember {
        guard json is { "remember": true, .. } else { return Reply(Refused) }
      } else if json is { "remember": value, .. } && !(value is False) {
        return Reply(Refused)
      }
      if action is ConfirmExisting(_) && !(json is { "this_is_me": true, .. }) {
        return Reply(Refused)
      }
      guard attempts.in_flight < github_attempt_limit else {
        return Reply(Unavailable)
      }
      attempts.in_flight += 1
      defer {
        attempts.in_flight -= 1
      }
      // Claim before any further I/O. Neither a second confirm nor a new
      // target can reuse this review, including when a provider call fails.
      attempt.phase = Checking
      defer attempts.discard(client, attempt)
      let reply = self.app.commit_github_review(
        attempt,
        review,
        action,
        snapshot.map(s => s.proof),
        choice,
        transport,
        current,
      ) catch {
        _ =>
          Reply::error(
            Refused,
            "The link could not be saved. Review Account again.",
          )
      }
      // A save that started completes, but its result is private. A server that
      // stops still gives it.
      guard self.app.is_current(actor) else { return Reply(Forbidden) }
      reply
    }
    _ => Reply(BadInput)
  }
}

///|
async fn App::open_github_review(
  self : App,
  attempt : GitHubAttempt,
  prior : GitHubPhase,
  operation : String,
  json : Json,
  transport : GitHubTransport,
  current : () -> Bool,
) -> Reply {
  let setup = match prior {
    WaitingForDevice(_, setup, _) => setup
    Opened => read_stored_setup(self.folder.file("setup.json"))
    _ => return Reply(BadInput)
  }
  guard current() else { return Reply(Forbidden) }
  if operation == "disconnect" {
    guard json is { "id": String(id), .. } &&
      setup.data.account is Some(owner) &&
      owner.identities.iter().find_first(user => user.id == id)
      is Some(identity) else {
      return Reply(Refused)
    }
    let action = @app.SetupAction::Unlink(identity)
    guard setup.github_review(action, None) is Some(review) else {
      return Reply(Refused)
    }
    attempt.phase = Review(
      review,
      identity,
      owner.person,
      action,
      None,
      Temporary,
    )
    return attempt.status((transport.now)())
  }
  let plan = match prior {
    WaitingForDevice(_, _, target) => target
    _ if operation == "prepare_reads" => {
      guard json is { "plan": target, .. } else { return Reply(BadInput) }
      let p = @app.GitHubReadPlan::parse(target)
      guard json is Object(fields) &&
        fields.length() == (if p.credential is Pat { 3 } else { 2 }) else {
        return Reply(BadInput)
      }
      guard setup.data.account is Some(owner) &&
        owner.identities.iter().any(i => i.id == p.subject.to_string()) else {
        return Reply(Refused)
      }
      Some(p)
    }
    _ => None
  }
  let verification : Json = match plan {
    None => json
    Some(p) =>
      match p.credential {
        Pat => {
          guard json is { "token": String(token), .. } else {
            return Reply(BadInput)
          }
          { "method": "pat", "token": Json::string(token) }
        }
        Device => { "method": "device" }
        Saved =>
          { "method": "saved", "id": Json::string(p.subject.to_string()) }
      }
  }
  let proof : GitHubProof = match prior {
    WaitingForDevice(grant, _, _) => {
      if plan is Some(target) &&
        !self.github_read_current(setup, target, None, current) {
        return Reply(Refused)
      }
      let result = transport.poll(grant, attempt.deadline)
      guard current() else { return Reply(Forbidden) }
      if plan is Some(target) &&
        !self.github_read_current(setup, target, None, current) {
        return Reply(Refused)
      }
      match result {
        Waiting(next) => {
          attempt.phase = WaitingForDevice(next, setup, plan)
          return attempt.status((transport.now)())
        }
        Approved(token) => DeviceApproval(token)
      }
    }
    Opened =>
      match verification {
        { "method": "gh", .. } => Cli
        { "method": "saved", "id": String(id), .. } => {
          guard setup.account_id() is Some(account) &&
            setup.entries
            .iter()
            .find_first(e => e.subject.to_string() == id && e.phase == Active)
            is Some(entry) else {
            return Reply(Refused)
          }
          Saved(account, entry)
        }
        { "method": "pat", "token": String(token), .. } =>
          PersonalToken(@device.Credential::parse(token))
        { "method": "device", .. } => {
          let grant = transport.challenge(attempt.deadline)
          guard current() else { return Reply(Forbidden) }
          attempt.deadline = @cmp.minimum(
            grant.prompt().expires_at.to_millis(),
            attempt.opened + 900_000L,
          )
          attempt.phase = WaitingForDevice(grant, setup, plan)
          return attempt.status((transport.now)())
        }
        _ => return Reply(Unavailable)
      }
    _ => return Reply(BadInput)
  }
  let (identity, token) = self.verified_github_identity(
    proof,
    transport,
    attempt.deadline,
    current,
  )
  guard current() else { return Reply(Forbidden) }
  // The verification may have used most of the grant lifetime. Give the
  // user a fresh, bounded review window. Polls never extend that window.
  let available = plan is None &&
    token is Some(_) &&
    self.github_vault.available()
  guard current() else { return Reply(Forbidden) }
  let now = (transport.now)()
  guard now <= 9223372036854775807L - 300_000L else { return Reply(Refused) }
  attempt.opened = now
  attempt.deadline = now + 300_000L
  if plan is Some(target) {
    guard identity.id == target.subject.to_string() &&
      token is Some(value) &&
      self.github_read_current(setup, target, Some(proof), current) else {
      return Reply(Refused)
    }
    attempt.phase = ReadReview({
      identity,
      setup,
      proof,
      plan: target,
      fingerprint: @runs.sha256_hex(@utf8.encode(value.expose())),
    })
  } else {
    attempt.phase = Selecting(identity, setup, proof, available)
  }
  attempt.status(now)
}

///|
async fn App::commit_github_review(
  self : App,
  attempt : GitHubAttempt,
  review : @core.GitHubReview,
  action : @app.SetupAction,
  proof : GitHubProof?,
  choice : @core.GitHubCredentialChoice,
  transport : GitHubTransport,
  current : () -> Bool,
) -> Reply {
  let (evidence, token) : (@core.GitHubLinkEvidence, @device.Credential?) = match
    (action, proof) {
    (Unlink(_), None) => (Disconnect, None)
    (LinkNew(_) | ConfirmExisting(_) | LinkAccount(_), Some(proof)) => {
      let (identity, token) = self.verified_github_identity(
        proof,
        transport,
        attempt.deadline,
        current,
      )
      (Verified(proof.source(choice), identity), token)
    }
    _ => return Reply(Refused)
  }
  guard current() else { return Reply(Forbidden) }
  let remember : GitHubStoreMethod? = match evidence {
    Verified(Device(Remember), _) => Some(Device)
    Verified(PersonalToken(Remember), _) => Some(Pat)
    _ => None
  }
  guard self.commit_github_link(attempt, review, evidence, remember, current)
    is Some(saved) else {
    return Reply(Forbidden)
  }
  let storage = match (remember, token, saved.account_id()) {
    (Some(_), Some(value), Some(id)) => {
      let entry = saved.entries[saved.entries.length() - 1]
      let key = entry.key(self.folder, id)
      if self.finish_github_save(id, entry, key, value) {
        "saved"
      } else {
        "failed"
      }
    }
    _ => if action is Unlink(_) { "disconnected" } else { "temporary" }
  }
  let result = if !saved.entries.is_empty() {
    ignore(self.cleanup_github_store())
    let latest = read_stored_setup(self.folder.file("setup.json")) catch {
      _ =>
        return Reply::json(Success, {
          "state": "saved",
          "storage": "unknown",
          "cleanup_pending": true,
        })
    }
    if latest.account_id() != saved.account_id() ||
      latest.revision(review.subject()) != saved.revision(review.subject()) {
      return Reply::json(Success, {
        "state": "superseded",
        "cleanup_pending": ToJson::to_json(self.github_cleanup_pending(latest)),
        "account": ToJson::to_json(latest.data.account),
      })
    }
    latest
  } else {
    saved
  }
  Reply::json(Success, {
    "state": "saved",
    "storage": Json::string(storage),
    "cleanup_pending": ToJson::to_json(self.github_cleanup_pending(result)),
    "account": ToJson::to_json(result.data.account),
  })
}

///|
async fn App::commit_github_link(
  self : App,
  attempt : GitHubAttempt,
  review : @core.GitHubReview,
  evidence : @core.GitHubLinkEvidence,
  remember : GitHubStoreMethod?,
  current : () -> Bool,
) -> StoredSetup? {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let stored = read_stored_setup(self.folder.file("setup.json"))
  guard current() else { return None }
  let data = review.confirm(
    stored.data,
    stored.account_id(),
    stored.revision(review.subject()),
    evidence,
  )
  // No suspension between the final caller check and claiming the write.
  attempt.phase = Saving
  let saved = self.save_setup(
    stored,
    { ..data, version: 2, },
    Some(review),
    remember?,
  )
  if remember is Some(_) && saved.account_id() is Some(id) {
    let entry = saved.entries[saved.entries.length() - 1]
    self.github_vault.writing[entry.key(self.folder, id)] = true
  }
  Some(saved)
}
