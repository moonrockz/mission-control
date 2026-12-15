///|
/// Separate the CLI process or browser tab from its shared login. Keep only a
/// digest of the initiating client nonce and the verified view key.
#derive(Eq, Hash)
priv struct GitHubClient {
  digest : String
}

///|
fn Login::github_client(self : Login, request : Request) -> GitHubClient? {
  guard request.method_ is Post &&
    request.path == "/api/account/github" &&
    self.is_same_site(request) &&
    (request.header)("X-Mission-Control-Tool-Token") is None &&
    (request.header)("X-Mission-Control-Client") is Some(client) &&
    client.length() == 64 &&
    client.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    return None
  }
  let binding = if (request.header)("X-Mission-Control-Secret") is Some(_) {
    guard (request.header)("Authorization") is None &&
      (request.header)("Origin") is None &&
      self.is_program(request) else {
      return None
    }
    "program/" + client
  } else {
    guard header_key(request) is Some(key) && self.is_view(request, Some(key)) else {
      return None
    }
    "view/" + key + "/" + client
  }
  Some({ digest: @runs.sha256_hex(@utf8.encode(binding)), })
}

///|
priv enum GitHubPhase {
  Opened
  Verifying
  Selecting(@app.GitHubIdentity, StoredSetup)
  Review(@core.GitHubReview, @app.IdentityLink, @app.SetupAction)
  Checking
  Saving
}

///|
priv struct GitHubAttempt {
  handle : @core.Secret
  opened : Int64
  mut phase : GitHubPhase
}

///|
/// One registry for one running instance. It is never written to disk.
priv struct GitHubAttempts {
  live : Map[GitHubClient, GitHubAttempt]
  now : () -> Int64
}

///|
fn GitHubAttempts::GitHubAttempts(
  now~ : () -> Int64 = @async.now,
) -> GitHubAttempts {
  { live: Map([]), now, }
}

///|
fn GitHubAttempt::expired(self : GitHubAttempt, now : Int64) -> Bool {
  now < self.opened || now - self.opened >= 300_000L
}

///|
fn GitHubAttempts::discard(
  self : GitHubAttempts,
  client : GitHubClient,
  attempt : GitHubAttempt,
) -> Unit {
  if self.live.get(client) is Some(current) && physical_equal(current, attempt) {
    self.live.remove(client)
  }
}

///|
fn GitHubAttempts::start(
  self : GitHubAttempts,
  client : GitHubClient,
) -> Reply raise {
  let now = (self.now)()
  for key in self.live.keys().to_array() {
    let prior = self.live[key]
    if prior.phase is Saving {
      if key == client {
        return Reply(Refused)
      }
    } else if prior.expired(now) || key == client {
      self.live.remove(key)
    }
  }
  guard self.live.length() < 16 else { return Reply(Unavailable) }
  let handle = new_secret()
  self.live[client] = { handle, opened: now, phase: Opened, }
  Reply::json(Success, { "handle": Json::string(handle.to_text()) })
}

///|
fn GitHubAttempts::current(
  self : GitHubAttempts,
  client : GitHubClient,
  handle : String,
) -> GitHubAttempt? {
  guard self.live.get(client) is Some(attempt) && attempt.handle.matches(handle) else {
    return None
  }
  if !(attempt.phase is Saving) && attempt.expired((self.now)()) {
    self.discard(client, attempt)
    return None
  }
  Some(attempt)
}

///|
fn GitHubAttempt::status(self : GitHubAttempt) -> Reply {
  match self.phase {
    Opened => Reply::json(Success, { "state": "opened" })
    Verifying => Reply::json(Success, { "state": "verifying" })
    Selecting(identity, setup) =>
      Reply::json(Success, {
        "state": "select",
        "identity": ToJson::to_json(identity),
        "directory": ToJson::to_json(setup.data.records),
        "account": ToJson::to_json(setup.data.account),
      })
    Review(review, link, action) =>
      Reply::json(Success, {
        "state": "review",
        "link": ToJson::to_json(link),
        "relationships": ToJson::to_json(review.relationships()),
        "existing": ToJson::to_json(action is ConfirmExisting(_)),
        "disconnect": ToJson::to_json(action is Unlink(_)),
      })
    Checking => Reply::json(Success, { "state": "checking" })
    Saving => Reply::json(Success, { "state": "saving" })
  }
}
