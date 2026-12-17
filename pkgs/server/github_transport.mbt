///|
/// Public identifier of github.com/apps/moonrockz-mission-control. Device
/// authorization needs no application secret, private key or repository scope.
let github_device_client = "Iv23liDElK3P9G8dl1Ju"

///|
/// Final HTTP encoding only. Neither the destination nor the request headers
/// can be selected by a local client or by a provider reply.
priv enum GitHubWire {
  Challenge
  Exchange(String)
  AuthenticatedUser(String)
  ReadList(String, @app.WireRepositorySlug, @app.GitHubList)
}

///|
fn GitHubWire::origin(self : GitHubWire) -> String {
  match self {
    Challenge | Exchange(_) => "https://github.com"
    AuthenticatedUser(_) | ReadList(_, _, _) => "https://api.github.com"
  }
}

///|
fn GitHubWire::path(self : GitHubWire) -> String {
  match self {
    Challenge => "/login/device/code"
    Exchange(_) => "/login/oauth/access_token"
    AuthenticatedUser(_) => "/user"
    ReadList(_, _, _) => "/graphql"
  }
}

///|
fn GitHubWire::form(self : GitHubWire) -> String? {
  let client = "client_id=" + github_device_client
  match self {
    Challenge => Some(client)
    Exchange(code) =>
      Some(
        client +
        "&grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code&device_code=" +
        @percent.encode(code),
      )
    AuthenticatedUser(_) => None
    ReadList(_, repo, list) => Some(@core.github_query(repo, list).stringify())
  }
}

///|
fn GitHubWire::headers(self : GitHubWire) -> @http.Headers {
  let headers : @http.Headers = {
    "User-Agent": "moonrockz-mission-control",
    "Accept": "application/json",
  }
  match self {
    Challenge | Exchange(_) =>
      headers["Content-Type"] = "application/x-www-form-urlencoded"
    ReadList(token, _, _) => {
      headers["Content-Type"] = "application/json"
      headers["Authorization"] = "Bearer " + token
    }
    AuthenticatedUser(token) => headers["Authorization"] = "Bearer " + token
  }
  headers
}

///|
/// A single HTTPS request. Do not follow redirects, log the request or
/// copy the response body of an unsuccessful exchange.
async fn send_github_wire(request : GitHubWire) -> (Int32, Bytes) {
  let client = @http.Client(request.origin())
  defer client.close()
  let headers = request.headers()
  let response = match request.form() {
    None => client.get(request.path(), extra_headers=headers)
    Some(form) => {
      let body = @utf8.encode(form)
      headers["Content-Length"] = body.length().to_string()
      client.post(request.path(), body, extra_headers=headers)
    }
  }
  let status = github_http_status(response.code, response.headers)
  guard status == 200 else { return (status, b"") }
  let buffer = FixedArray::make(github_response_limit + 1, b'\x00')
  let mut offset = 0
  while offset <= github_response_limit {
    let count = client.read(buffer, offset~, max_len=buffer.length() - offset)
    if count == 0 {
      return (response.code, Bytes::makei(offset, i => buffer[i]))
    }
    offset += count
  }
  raise Refusal("GitHub returned too much data.")
}

///|
fn github_http_status(code : Int32, headers : @http.Headers) -> Int32 {
  if code == 403 &&
    (
      headers.get("X-RateLimit-Remaining") == Some("0") ||
      headers.contains("Retry-After")
    ) {
    429
  } else {
    code
  }
}

///|
let github_response_limit = 65_536

///|
/// The clock is shared with the review and grant. The deadline covers the
/// entire exchange, including a delayed response body and transport cleanup.
priv struct GitHubTransport {
  now : () -> Int64
  send : async (GitHubWire) -> (Int32, Bytes)
}

///|
async fn GitHubTransport::request(
  self : GitHubTransport,
  request : GitHubWire,
  deadline : Int64,
) -> String raise Refusal {
  let start = (self.now)()
  guard start >= 0L && deadline > start else {
    raise Refusal("GitHub verification expired.")
  }
  let budget = @cmp.minimum(10_000L, deadline - start).to_int()
  let (status, body) = @async.with_timeout(budget, () => (self.send)(request)) catch {
    _ => raise Refusal("GitHub verification is unavailable.")
  }
  let finish = (self.now)()
  guard finish >= start &&
    finish < deadline &&
    finish - start < budget.to_int64() &&
    status == 200 &&
    body.length() <= github_response_limit else {
    raise Refusal("GitHub verification failed or expired.")
  }
  let text = @utf8.decode(body) catch {
    _ => raise Refusal("GitHub did not return a user or device reply.")
  }
  guard !@app.json_text_exceeds_depth(text, 16) else {
    raise Refusal("GitHub did not return a user or device reply.")
  }
  text
}
