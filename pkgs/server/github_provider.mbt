///|
/// Keep the proof in the initiating server attempt. None of these values is
/// part of the directory, the link history or a client response.
priv enum GitHubProof {
  Cli
  DeviceApproval(@device.Credential)
  PersonalToken(@device.Credential)
  Saved(@app.AccountId, GitHubEntry)
}

///|
fn GitHubProof::source(
  self : GitHubProof,
  choice : @core.GitHubCredentialChoice,
) -> @core.GitHubLinkMethod {
  match self {
    Cli => GitHubCli
    DeviceApproval(_) | Saved(_, { origin: Device, .. }) => Device(choice)
    PersonalToken(_) | Saved(_, { origin: Pat, .. }) => PersonalToken(choice)
  }
}

///|
async fn App::verified_github_identity(
  self : App,
  proof : GitHubProof,
  transport : GitHubTransport,
  deadline : Int64,
  live : () -> Bool,
  fingerprint? : String,
) -> (@app.GitHubIdentity, @device.Credential?) {
  match proof {
    Cli => {
      let now = (transport.now)()
      guard now >= 0L && now < deadline else {
        raise Refusal("Verification expired.")
      }
      let user = @async.with_timeout(
        @cmp.minimum(10_000L, deadline - now).to_int(),
        () => self.verify_github(),
      )
      (user, None)
    }
    DeviceApproval(token) | PersonalToken(token) => {
      let text = transport.request(AuthenticatedUser(token.expose()), deadline)
      (@core.github_rest_user(text), Some(token))
    }
    Saved(account, entry) => {
      let token = self.read_github_credential(account, entry)
      guard live() else { raise Refusal("Verification ended.") }
      if fingerprint is Some(expected) &&
        @runs.sha256_hex(@utf8.encode(token.expose())) != expected {
        raise Refusal("The saved GitHub credential changed.")
      }
      let text = transport.request(AuthenticatedUser(token.expose()), deadline)
      let user = @core.github_rest_user(text)
      let current = read_stored_setup(self.folder.file("setup.json"))
      guard user.id == entry.subject.to_string() &&
        current.account_id() == Some(account) &&
        current.entries.contains(entry) else {
        raise Refusal("Verify the GitHub user again.")
      }
      (user, Some(token))
    }
  }
}

///|
/// Read provider seconds exactly. Missing interval means five seconds. A
/// malformed interval must never turn into a shorter, default interval.
fn github_seconds(value : Json) -> Int32 raise Refusal {
  guard value is Number(_, repr=Some(text)) &&
    text.iter().all(c => c is ('0'..<='9')) else {
    raise Refusal("Invalid GitHub timing.")
  }
  @string.parse_int(text) catch {
    _ => raise Refusal("Invalid GitHub timing.")
  }
}

///|
async fn GitHubTransport::challenge(
  self : GitHubTransport,
  deadline : Int64,
) -> @device.Grant {
  let text = self.request(Challenge, deadline)
  let json = @json.parse(
    text,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  )
  guard json
    is {
      "verification_uri": String(address),
      "user_code": String(user),
      "device_code": String(device),
      "expires_in": expires,
      ..
    } &&
    json is Object(fields) &&
    !fields.contains("error") else {
    raise Refusal("GitHub did not issue a device code.")
  }
  let interval = match fields.get("interval") {
    Some(v) => github_seconds(v)
    None => 5
  }
  @device.Grant::start(
    trusted_address="https://github.com/login/device",
    verification_uri=address,
    user_code=user,
    device_code=device,
    expires_in=github_seconds(expires),
    interval~,
    now_ms=(self.now)(),
  )
}

///|
/// Only the access token from a successful reply enters the grant. Discard
/// any refresh token, provider error description and unrecognized fields.
fn github_poll_reply(text : String) -> @device.Reply raise {
  let json = @json.parse(text, reject_duplicate_keys=true)
  guard json is Object(fields) else { return Refused }
  match (fields.get("error"), fields.get("access_token")) {
    (Some(String("authorization_pending")), None) => Pending
    (Some(String("slow_down")), None) => SlowDown
    (None, Some(String(token))) if fields.get("token_type")
      is Some(String("bearer" | "Bearer")) =>
      Approved(@device.Credential::parse(token))
    _ => Refused
  }
}

///|
priv enum GitHubPollResult {
  Waiting(@device.Grant)
  Approved(@device.Credential)
}

///|
/// The caller claims the attempt before this function suspends. Even if the
/// view asks again immediately, the grant controls admission and backoff.
async fn GitHubTransport::poll(
  self : GitHubTransport,
  grant : @device.Grant,
  deadline : Int64,
) -> GitHubPollResult {
  let (state, ticket) = @device.State::Active(grant).poll(now_ms=(self.now)())
  guard ticket is Some(ticket) else {
    guard state is Active(next) else {
      raise Refusal("Device approval expired.")
    }
    return Waiting(next)
  }
  let text = self.request(Exchange(ticket.device_code().expose()), deadline)
  let (next, credential) = state.receive(
    ticket,
    github_poll_reply(text),
    now_ms=(self.now)(),
  )
  match (next, credential) {
    (Active(next), None) => Waiting(next)
    (Ended(Completed), Some(value)) => Approved(value)
    _ => raise Refusal("Device approval ended.")
  }
}
