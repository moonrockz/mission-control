///|
/// The system gave no random bytes.
priv suberror NoRandomBytes

///|
impl Show for NoRandomBytes with fn output(_self, logger) {
  logger.write_string("the system gives no random bytes")
}

///|
/// A new secret from the random source of the system.
fn new_secret() -> @core.Secret raise NoRandomBytes {
  guard @env.rand(32) is Some(bytes) else { raise NoRandomBytes }
  @core.Secret::of_bytes(bytes) catch {
    _ => raise NoRandomBytes
  }
}

///|
/// A new 8-digit access code from the random source of the system.
fn new_access_code() -> @core.AccessCode raise NoRandomBytes {
  guard @env.rand(32) is Some(bytes) else { raise NoRandomBytes }
  @core.AccessCode::of_bytes(bytes) catch {
    _ => raise NoRandomBytes
  }
}

///|
/// Maximum number of `/api/tools/call` invocations permitted for one hosted
/// turn-scoped capability token (`4 rounds × 8 calls`, SEC-1).
let max_hosted_tool_calls_per_turn : Int32 = 32

///|
/// Typed capability grant bound to one active hosted agent turn.
priv struct ToolTokenGrant {
  session_id : @agents_core.SessionId
  turn_id : @agents_core.TurnId
  workspace : @app.WorkspaceRef
  max_effect : @app.ToolEffect
  mut remaining_calls : Int32
}

///|
/// Result of authenticating a `X-Mission-Control-Tool-Token` header.
priv enum ToolTokenAuth {
  Authenticated(@core.ToolCallerSurface)
  CallLimitExceeded(
    session_id~ : @agents_core.SessionId,
    turn_id~ : @agents_core.TurnId,
  )
  InvalidToken
}

///|
/// In-memory table of active turn-scoped hosted tool capability tokens.
priv struct ToolTokens {
  entries : Array[(@core.Secret, ToolTokenGrant)]
}

///|
fn ToolTokens::empty() -> ToolTokens {
  { entries: [], }
}

///|
/// Mints a random 32-byte base64url turn-scoped token bound to one session,
/// turn, workspace, effective tool effect ceiling (`IsolatedWorktree` capped
/// at `ReadOnly`), and call budget (`max_calls = 32`).
fn ToolTokens::issue(
  self : ToolTokens,
  session_id~ : @agents_core.SessionId,
  turn_id~ : @agents_core.TurnId,
  workspace~ : @app.WorkspaceRef,
  mutation_policy~ : @agents_core.MutationPolicy,
  max_calls~ : Int32 = max_hosted_tool_calls_per_turn,
) -> @core.Secret raise NoRandomBytes {
  let max_effect : @app.ToolEffect = match mutation_policy {
    ReadOnly | IsolatedWorktree => ReadOnly
    WorkspaceWrite => WorkspaceMutation
  }
  let token = new_secret()
  self.entries.push(
    (
      token,
      {
        session_id,
        turn_id,
        workspace,
        max_effect,
        remaining_calls: max_calls,
      },
    ),
  )
  token
}

///|
/// Authenticates `raw_token` in constant time via `@core.Secret::matches`.
/// When `consume_call` is true (on `/api/tools/call`), decrements the call
/// budget and returns `CallLimitExceeded` once `remaining_calls == 0`.
fn ToolTokens::authenticate(
  self : ToolTokens,
  raw_token : String,
  consume_call~ : Bool,
) -> ToolTokenAuth {
  for entry in self.entries {
    let (secret, grant) = entry
    if secret.matches(raw_token) {
      if consume_call {
        if grant.remaining_calls <= 0 {
          return CallLimitExceeded(
            session_id=grant.session_id,
            turn_id=grant.turn_id,
          )
        }
        grant.remaining_calls -= 1
      }
      return Authenticated(
        HostedCaller(
          bound_workspace=grant.workspace,
          max_effect=grant.max_effect,
        ),
      )
    }
  }
  InvalidToken
}

///|
/// Revokes one specific turn-scoped capability token immediately.
fn ToolTokens::revoke(self : ToolTokens, token : @core.Secret) -> Unit {
  let raw = token.to_text()
  let kept : Array[(@core.Secret, ToolTokenGrant)] = []
  for entry in self.entries {
    if !entry.0.matches(raw) {
      kept.push(entry)
    }
  }
  self.entries.clear()
  for entry in kept {
    self.entries.push(entry)
  }
}

///|
/// Who can use the server: the programs that know its secret, and the views that
/// opened a link or redeemed an access code.
priv struct Login {
  port : @core.Port
  secret : @core.Secret
  cookie : @core.CookieName
  now : () -> @app.UnixMillis
  mut links : @core.Links
  mut codes : @core.AccessCodes
  mut sessions : @core.Sessions
  tool_tokens : ToolTokens
}

///|
/// A login with no links, no access codes, and no sessions.
fn Login::Login(
  instance : @app.InstanceName,
  port~ : @core.Port,
  secret~ : @core.Secret,
  now~ : () -> @app.UnixMillis,
  tool_tokens~ : ToolTokens = ToolTokens::empty(),
) -> Login {
  {
    port,
    secret,
    cookie: CookieName(instance, port),
    now,
    links: @core.Links::empty(),
    codes: @core.AccessCodes::empty(),
    sessions: @core.Sessions::empty(),
    tool_tokens,
  }
}

///|
/// True when a request comes to the address of the server, and not from a page of
/// another site.
fn Login::is_same_site(self : Login, request : Request) -> Bool {
  @core.site_decision(
    self.port,
    host=(request.header)("Host"),
    origin=(request.header)("Origin"),
  )
  is SameSite
}

///|
/// True when a request has the secret of the server.
fn Login::is_program(self : Login, request : Request) -> Bool {
  (request.header)("X-Mission-Control-Secret") is Some(text) &&
  self.secret.matches(text)
}

///|
/// The kind of the view that asks for the page or its script. The cookie is enough
/// for these two only, because another local server can read it.
fn Login::page_view(self : Login, request : Request) -> @app.Surface? {
  self.sessions.find(self.cookie, (request.header)("Cookie"))
}

///|
/// True when a request has the cookie of a session, and `key` is the view key of
/// the same session.
fn Login::is_view(self : Login, request : Request, key : String?) -> Bool {
  self.sessions.find_view(
    self.cookie,
    cookie_header=(request.header)("Cookie"),
    key~,
  )
  is Some(_)
}

///|
/// The kind of the view with this key. `is_view` accepted its request before.
fn Login::surface_of(self : Login, key : String) -> @app.Surface? {
  self.sessions.surface_of(key)
}

///|
/// The client with a view key. Each opened link gives its own key, so each view
/// is its own client. The identifier cannot give the key back.
fn client_of_key(key : String) -> @accounts.ClientId? {
  Some(@accounts.ClientId(@runs.sha256_hex(@utf8.encode("client/" + key)))) catch {
    _ => None
  }
}

///|
/// The view key in the header `Authorization: Bearer`. A header with another
/// scheme gives the empty text, which is no key.
fn header_key(request : Request) -> String? {
  guard (request.header)("Authorization") is Some(text) else { return None }
  match text.split_once(" ") {
    Some((scheme, key)) if scheme.to_owned().to_lower() == "bearer" =>
      Some(key.to_owned())
    _ => Some("")
  }
}

///|
/// The view key of a request for the hub. A browser cannot add a header to a
/// WebSocket, so there the key is in the query. Two different keys are no key.
fn hub_key(request : Request) -> String? {
  match (header_key(request), (request.query)("access_token")) {
    // The client sent both texts, so this comparison tells it nothing.
    (Some(header), Some(query)) if header != query => None
    (Some(key), _) | (None, Some(key)) => Some(key)
    (None, None) => None
  }
}

///|
/// The address of a new link.
fn Login::issue(
  self : Login,
  grant : @core.Grant,
) -> String raise NoRandomBytes {
  let token = new_secret()
  self.links = self.links.issue(token, grant, (self.now)())
  "\{self.port.address().to_string()}/?access_token=\{token.to_text()}"
}

///|
/// What a view gets for a link.
priv struct Entrance {
  /// The value of the header `Set-Cookie`.
  cookie : String
  key : @core.Secret
  project : @app.ProjectId?
}

///|
/// Issues a short-lived single-use 8-digit access code for reconnecting a view.
fn Login::issue_code(
  self : Login,
  grant : @core.Grant,
) -> @core.AccessCode raise NoRandomBytes {
  let code = new_access_code()
  self.codes = self.codes.issue(code, grant, (self.now)())
  code
}

///|
/// Result of redeeming a short access code or a full link token via `/session/redeem`.
priv enum RedeemResult {
  SessionReady(Entrance)
  InvalidToken
  LockedOut
}

///|
/// Creates a fresh cookie + view key session for an authorized grant. `cookies`
/// is the header of the request: a browser that has a session signs out of both
/// together.
fn Login::open_session(
  self : Login,
  grant : @core.Grant,
  cookies? : String,
) -> Entrance raise NoRandomBytes {
  // Two different secrets, because another local server can read the cookie.
  let cookie = new_secret()
  let key = new_secret()
  let browser = self.sessions.browser_of(self.cookie, cookies)
  self.sessions = self.sessions.add(cookie~, key~, grant.surface, browser?)
  {
    cookie: @core.set_cookie(self.cookie, cookie),
    key,
    project: grant.project,
  }
}

///|
/// Makes a session for the token of a link, or gives `None` when no link with the
/// token works.
fn Login::redeem(
  self : Login,
  token : String,
  cookies~ : String?,
) -> Entrance? raise NoRandomBytes {
  guard self.links.redeem(token, (self.now)()) is Some(grant) else {
    return None
  }
  Some(self.open_session(grant, cookies?))
}

///|
/// Ends each session of the browser that asks, and each link of the server. A link
/// works many times, so the next person could open it from the history. Gives the clients that ended, and none when the request does not have the
/// cookie and the view key of one browser.
fn Login::end_session(
  self : Login,
  request : Request,
) -> Array[@accounts.ClientId] {
  guard self.sessions.end(
      self.cookie,
      cookie_header=(request.header)("Cookie"),
      key=header_key(request),
    )
    is Some((kept, ended)) else {
    return []
  }
  self.sessions = kept
  self.links = @core.Links::empty()
  ended.filter_map(key => client_of_key(key.to_text()))
}

///|
/// Redeems either a short 8-digit access code (`XXXX-XXXX` / `XXXXXXXX`) or a
/// full link `access_token`, returning a fresh session entrance.
fn Login::redeem_any(
  self : Login,
  raw : String,
  cookies~ : String?,
) -> RedeemResult raise NoRandomBytes {
  let trimmed = raw.trim().to_owned()
  let parsed_code : @core.AccessCode? = Some(@core.AccessCode(trimmed)) catch {
    _ => None
  }
  match parsed_code {
    Some(code) =>
      match self.codes.redeem(code, (self.now)()) {
        Redeemed(grant, next) => {
          self.codes = next
          SessionReady(self.open_session(grant, cookies?))
        }
        Rejected(next) => {
          self.codes = next
          InvalidToken
        }
        LockedOut(next) => {
          self.codes = next
          LockedOut
        }
      }
    None =>
      match self.redeem(trimmed, cookies~) {
        Some(entrance) => SessionReady(entrance)
        None => InvalidToken
      }
  }
}
