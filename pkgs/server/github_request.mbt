///|
/// Account operations have no entry in the hub or tool registry. The request
/// body and private handle must never pass through general call diagnostics.
async fn Site::github_request(
  self : Site,
  attempts : GitHubAttempts,
  request : Request,
  read : async () -> Result[Bytes, Reply],
) -> Reply {
  guard !self.stop.requested &&
    self.login.github_client(request) is Some(client) else {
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
    return attempts.start(client)
  }
  guard (request.header)("X-Mission-Control-Review") is Some(handle) &&
    attempts.current(client, handle) is Some(attempt) else {
    return Reply(Forbidden)
  }
  let current = () => {
    active() &&
    attempts.current(client, handle) is Some(live) &&
    physical_equal(live, attempt)
  }
  match (operation, attempt.phase) {
    ("status", _) => attempt.status()
    ("cancel", Saving) => Reply(Refused)
    ("cancel", _) => {
      attempts.discard(client, attempt)
      Reply(NoContent)
    }
    ("verify", Opened) | ("disconnect", Opened) => {
      attempt.phase = Verifying
      let reply = self.app.open_github_review(attempt, operation, json, current) catch {
        _ => Reply(Refused)
      }
      if !(reply.status is Success) {
        attempts.discard(client, attempt)
      }
      reply
    }
    ("select", Selecting(identity, setup)) => {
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
      guard (setup.github_review(action, Some(identity)) catch { _ => None })
        is Some(review) else {
        return Reply(Refused)
      }
      attempt.phase = Review(review, link, action)
      attempt.status()
    }
    ("confirm", Review(review, _, action)) => {
      if action is ConfirmExisting(_) && !(json is { "this_is_me": true, .. }) {
        return Reply(Refused)
      }
      // Claim before any further I/O. Neither a second confirm nor a new
      // target can reuse this review, including when a provider call fails.
      attempt.phase = Checking
      defer attempts.discard(client, attempt)
      self.app.commit_github_review(attempt, review, action, current) catch {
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
  operation : String,
  json : Json,
  current : () -> Bool,
) -> Reply {
  let setup = read_stored_setup(self.folder.file("setup.json"))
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
    attempt.phase = Review(review, { person: owner.person, identity, }, action)
  } else {
    // Other providers stay unavailable until the published adapters are installed.
    guard json is { "method": "gh", .. } else { return Reply(Unavailable) }
    let identity = self.verify_github()
    guard current() else { return Reply(Forbidden) }
    attempt.phase = Selecting(identity, setup)
  }
  attempt.status()
}

///|
async fn App::commit_github_review(
  self : App,
  attempt : GitHubAttempt,
  review : @core.GitHubReview,
  action : @app.SetupAction,
  current : () -> Bool,
) -> Reply {
  let evidence : @core.GitHubLinkEvidence = match action {
    Unlink(_) => Disconnect
    LinkNew(_) | ConfirmExisting(_) => Verified(GitHubCli, self.verify_github())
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
