///|
/// A single local CLI review. No serialization, display or tool invocation.
pub struct GitHubClientSession {
  priv server : RunningServer
  priv client : String
  priv mut review : String
}

///|
async fn RunningServer::account_post(
  self : RunningServer,
  client : String,
  review : String?,
  body : Json,
) -> Json {
  @async.with_timeout(30000, () => {
    let headers : @http.Headers = {
      "X-Mission-Control-Secret": self.secret.to_text(),
      "X-Mission-Control-Client": client,
    }
    if review is Some(key) {
      headers["X-Mission-Control-Review"] = key
    }
    let http = @http.Client(self.address(), headers~)
    defer http.close()
    let bytes = @utf8.encode(body.stringify())
    let response = http.post("/api/account/github", bytes, extra_headers={
      "Content-Type": "application/json",
      "Content-Length": bytes.length().to_string(),
      "Connection": "close",
    })
    if response.code == 204 {
      return Json::null()
    }
    guard response.code == 200 else {
      raise Refusal("GitHub review unavailable.")
    }
    @json.parse(
      @utf8.decode(http.read_all().binary()),
      reject_duplicate_keys=true,
    )
  })
}

///|
/// Start a private review bound to this server and a fresh CLI client.
pub async fn RunningServer::github_review(
  self : RunningServer,
) -> GitHubClientSession {
  guard @env.rand(32) is Some(bytes) else { raise NoRandomBytes }
  let client = @runs.sha256_hex(bytes)
  guard self.account_post(client, None, { "operation": "start" })
    is { "handle": String(review), .. } &&
    review.length() == 43 &&
    review
    .iter()
    .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_')) else {
    raise Refusal("Cannot start a private Account review.")
  }
  { server: self, client, review, }
}

///|
/// Send one review step. Supply the protected token only for the Token step.
pub async fn GitHubClientSession::send(
  self : GitHubClientSession,
  action : @app.GitHubIntent,
  token? : String,
) -> @app.GitHubAnswer {
  let body = action.body()
  if action is Token {
    guard token is Some(value) && body is Object(fields) else {
      raise Refusal("Protected input required.")
    }
    fields["token"] = Json::string(value)
  }
  let reply = self.server.account_post(self.client, Some(self.review), body)
  if action is Cancel {
    return Cancelled
  }
  if action is Reselect {
    let (handle, selection) = @app.GitHubAnswer::reselection(reply, self.review)
    self.review = handle
    return selection
  }
  @app.GitHubAnswer::parse(reply)
}
