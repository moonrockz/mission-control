///|
/// Separate the CLI process or browser tab from its shared login. Keep only a
/// digest of the initiating client nonce and the verified view key.
#derive(Eq, Hash)
priv struct GitHubClient {
  digest : String
  /// The client that signs out with its reviews. A program has none.
  view : @accounts.ClientId?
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
  let (binding, view) = if (request.header)("X-Mission-Control-Secret")
    is Some(_) {
    guard (request.header)("Authorization") is None &&
      (request.header)("Origin") is None &&
      self.is_program(request) else {
      return None
    }
    ("program/" + client, None)
  } else {
    guard header_key(request) is Some(key) && self.is_view(request, Some(key)) else {
      return None
    }
    ("view/" + key + "/" + client, client_of_key(key))
  }
  Some({ digest: @runs.sha256_hex(@utf8.encode(binding)), view, })
}

///|
priv enum GitHubPhase {
  Opened
  Verifying
  WaitingForDevice(@device.Grant, StoredSetup, @app.GitHubReadPlan?)
  ReadReview(GitHubReadReview)
  Selecting(@app.GitHubIdentity, StoredSetup, GitHubProof, Bool)
  Review(
    @core.GitHubReview,
    @app.GitHubIdentity,
    @app.Party?,
    @app.SetupAction,
    GitHubSelectionSnapshot?,
    @core.GitHubCredentialChoice,
  )
  Checking
  Saving
}

///|
/// The original, verified selection is reusable only within this attempt.
priv struct GitHubSelectionSnapshot {
  proof : GitHubProof
  setup : StoredSetup
  available : Bool
}

///|
priv struct GitHubAttempt {
  handle : @core.Secret
  cancel_only : @core.Secret?
  mut opened : Int64
  mut deadline : Int64
  mut phase : GitHubPhase
}

///|
/// One registry for one running instance. It is never written to disk.
priv struct GitHubAttempts {
  live : Map[GitHubClient, GitHubAttempt]
  transport : GitHubTransport
  // Cancelled or replaced attempts may still be waiting for a provider.
  mut in_flight : Int32
}

///|
let github_attempt_limit = 16

///|
fn GitHubAttempts::GitHubAttempts(
  now~ : () -> Int64 = @async.now,
  send~ : async (GitHubWire) -> (Int32, Bytes) = send_github_wire,
) -> GitHubAttempts {
  { live: Map([]), transport: { now, send, }, in_flight: 0, }
}

///|
fn GitHubAttempt::expired(self : GitHubAttempt, now : Int64) -> Bool {
  now < self.opened || now >= self.deadline
}

///|
fn GitHubAttempts::expire(self : GitHubAttempts) -> Unit {
  let now = (self.transport.now)()
  for key in self.live.keys().to_array() {
    let attempt = self.live[key]
    if !(attempt.phase is Saving) && attempt.expired(now) {
      self.discard(key, attempt)
    }
  }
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
/// End the reviews of each tab of a client that signs out. A late reply of
/// GitHub then finds nothing. A save that started completes.
fn GitHubAttempts::forget(
  self : GitHubAttempts,
  view : @accounts.ClientId,
) -> Unit {
  for client in self.live.keys().to_array() {
    if client.view == Some(view) {
      self.live.remove(client)
    }
  }
}

///|
fn GitHubAttempts::start(
  self : GitHubAttempts,
  client : GitHubClient,
) -> Reply raise {
  self.expire()
  let now = (self.transport.now)()
  guard now >= 0L && now <= 9223372036854775807L - 900_000L else {
    return Reply(Unavailable)
  }
  if self.live.get(client) is Some(prior) {
    guard !(prior.phase is Saving) else { return Reply(Refused) }
    self.discard(client, prior)
  }
  guard self.live.length() < github_attempt_limit else {
    return Reply(Unavailable)
  }
  let handle = new_secret()
  self.live[client] = {
    handle,
    cancel_only: None,
    opened: now,
    deadline: now + 300_000L,
    phase: Opened,
  }
  Reply::json(Success, { "handle": Json::string(handle.to_text()) })
}

///|
/// A lost Back reply leaves the client with the retired handle. Until it
/// selects again, that handle can only discard the outstanding proof.
fn GitHubAttempts::abandoned_selection(
  self : GitHubAttempts,
  client : GitHubClient,
  handle : String,
) -> GitHubAttempt? {
  guard self.live.get(client) is Some(attempt) &&
    attempt.phase is Selecting(_, _, _, _) &&
    attempt.cancel_only is Some(old) &&
    old.matches(handle) else {
    return None
  }
  Some(attempt)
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
  if !(attempt.phase is Saving) && attempt.expired((self.transport.now)()) {
    self.discard(client, attempt)
    return None
  }
  Some(attempt)
}

///|
fn GitHubAttempt::status(self : GitHubAttempt, now : Int64) -> Reply {
  match self.phase {
    Opened => Reply::json(Success, { "state": "opened" })
    Verifying => Reply::json(Success, { "state": "verifying" })
    ReadReview({ identity, plan, .. }) =>
      Reply::json(Success, {
        "state": "read_review",
        "identity": ToJson::to_json(identity),
        "plan": ToJson::to_json(plan),
      })
    WaitingForDevice(grant, _, _) => {
      let prompt = grant.prompt()
      Reply::json(Success, {
        "state": "pending",
        "verification_uri": Json::string(prompt.address.display()),
        "user_code": Json::string(prompt.user_code.display()),
        "remaining_ms": ToJson::to_json((self.deadline - now).to_int()),
      })
    }
    Selecting(identity, setup, _, available) =>
      Reply::json(Success, selection_reply(identity, setup, available))
    Review(review, identity, person, action, _, choice) =>
      Reply::json(Success, {
        "state": "review",
        "remember": ToJson::to_json(choice == Remember),
        "identity": ToJson::to_json(identity),
        "person": person.map(p => ToJson::to_json(p)).unwrap_or(Json::null()),
        "relationships": ToJson::to_json(review.relationships()),
        "existing": ToJson::to_json(action is ConfirmExisting(_)),
        "disconnect": ToJson::to_json(action is Unlink(_)),
      })
    Checking => Reply::json(Success, { "state": "checking" })
    Saving => Reply::json(Success, { "state": "saving" })
  }
}

///|
fn selection_reply(
  identity : @app.GitHubIdentity,
  setup : StoredSetup,
  available : Bool,
) -> Json {
  {
    "state": "select",
    "can_remember": ToJson::to_json(available),
    "needs_individual": ToJson::to_json(setup.needs_individual()),
    "identity": ToJson::to_json(identity),
    "directory": ToJson::to_json(setup.offered_people()),
    "account": ToJson::to_json(setup.data.account),
  }
}

///|
/// False for a person who joined a shared instance without a directory entry.
/// Nothing but an invitation can give them an Individual, so their links have
/// none. The owner of a personal instance chooses their Individual first.
fn StoredSetup::needs_individual(self : StoredSetup) -> Bool {
  guard self.owner is Recorded(state) else { return true }
  !(state.instance.access() is Shared(_)) || state.person() is Some(_)
}

///|
/// The directory records that a person can choose from for a link. A shared
/// instance offers only the records of the own Individual.
fn StoredSetup::offered_people(
  self : StoredSetup,
) -> ReadOnlyArray[@app.PartyLink] {
  guard self.owner is Recorded(state) else { return self.data.records }
  guard state.instance.access() is Shared(_) else { return self.data.records }
  self.data.records.filter(r => state.can_link(r.party))
}
