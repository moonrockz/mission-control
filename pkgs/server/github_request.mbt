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
  let attempts = self.github
  let review_header = (request.header)("X-Mission-Control-Review")
  if review_header is Some(handle) && attempts.current(client, handle) is None {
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
    !self.stop.requested && self.login.github_client(request) == Some(client)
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
  guard review_header is Some(handle) &&
    attempts.current(client, handle) is Some(attempt) else {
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
    ("cancel", Saving) => Reply(Refused)
    ("cancel", _) => {
      attempts.discard(client, attempt)
      Reply(NoContent)
    }
    ("verify", Opened)
    | ("disconnect", Opened)
    | ("poll", WaitingForDevice(_, _)) => {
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
    ("select", Selecting(identity, setup, proof)) => {
      guard json is { "person": person, "existing": false | true, .. } else {
        return Reply(BadInput)
      }
      let person : @app.Party = @json.from_json(person) catch {
        _ => return Reply(BadInput)
      }
      let link : @app.IdentityLink = { person, identity, }
      let action : @app.SetupAction = if json is { "existing": true, .. } {
        ConfirmExisting(link)
      } else {
        LinkNew(link)
      }
      guard (setup.github_review(action, Some(identity), source=proof.source()) catch {
          _ => None
        })
        is Some(review) else {
        return Reply(Refused)
      }
      attempt.phase = Review(review, link, action, Some(proof))
      status()
    }
    ("confirm", Review(review, _, action, proof)) => {
      // Reuse needs a separate, explicit storage decision.
      if json is { "remember": value, .. } && !(value is False) {
        return Reply(Unavailable)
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
      self.app.commit_github_review(
        attempt, review, action, proof, transport, current,
      ) catch {
        _ =>
          Reply::error(
            Refused,
            "The link could not be saved. Review Account again.",
          )
      }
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
    WaitingForDevice(_, setup) => setup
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
      { person: owner.person, identity, },
      action,
      None,
    )
    return attempt.status((transport.now)())
  }
  let proof : GitHubProof = match prior {
    WaitingForDevice(grant, _) => {
      let result = transport.poll(grant, attempt.deadline)
      guard current() else { return Reply(Forbidden) }
      match result {
        Waiting(next) => {
          attempt.phase = WaitingForDevice(next, setup)
          return attempt.status((transport.now)())
        }
        Approved(token) => DeviceApproval(token)
      }
    }
    Opened =>
      match json {
        { "method": "gh", .. } => Cli
        { "method": "pat", "token": String(token), .. } =>
          PersonalToken(@device.Credential::parse(token))
        { "method": "device", .. } => {
          let grant = transport.challenge(attempt.deadline)
          guard current() else { return Reply(Forbidden) }
          attempt.deadline = @cmp.minimum(
            grant.prompt().expires_at.to_millis(),
            attempt.opened + 900_000L,
          )
          attempt.phase = WaitingForDevice(grant, setup)
          return attempt.status((transport.now)())
        }
        _ => return Reply(Unavailable)
      }
    _ => return Reply(BadInput)
  }
  let identity = self.verified_github_identity(
    proof,
    transport,
    attempt.deadline,
  )
  guard current() else { return Reply(Forbidden) }
  // The verification may have used most of the grant lifetime. Give the
  // user a fresh, bounded review window. Polls never extend that window.
  let now = (transport.now)()
  guard now <= 9223372036854775807L - 300_000L else { return Reply(Refused) }
  attempt.opened = now
  attempt.deadline = now + 300_000L
  attempt.phase = Selecting(identity, setup, proof)
  attempt.status(now)
}

///|
async fn App::commit_github_review(
  self : App,
  attempt : GitHubAttempt,
  review : @core.GitHubReview,
  action : @app.SetupAction,
  proof : GitHubProof?,
  transport : GitHubTransport,
  current : () -> Bool,
) -> Reply {
  let evidence : @core.GitHubLinkEvidence = match (action, proof) {
    (Unlink(_), None) => Disconnect
    (LinkNew(_) | ConfirmExisting(_), Some(proof)) =>
      Verified(
        proof.source(),
        self.verified_github_identity(proof, transport, attempt.deadline),
      )
    _ => return Reply(Refused)
  }
  guard current() else { return Reply(Forbidden) }
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let stored = read_stored_setup(self.folder.file("setup.json"))
  guard current() else { return Reply(Forbidden) }
  let data = review.confirm(
    stored.data,
    stored.account_id,
    stored.revision(review.subject()),
    evidence,
  )
  // No suspension between the final caller check and claiming the write.
  attempt.phase = Saving
  self.save_setup(stored, { ..data, version: 2, }, Some(review))
  Reply::json(Success, {
    "state": "saved",
    "account": ToJson::to_json(data.account),
  })
}
