///|
/// A secret of 32 equal bytes.
fn secret_of(byte : Byte) -> @core.Secret {
  @core.Secret::of_bytes(Bytes::make(32, byte)) catch {
    _ => abort("32 bytes are a secret")
  }
}

///|
fn time_of(value : Int64) -> @app.UnixMillis {
  @app.UnixMillis::UnixMillis(value) catch {
    _ => abort("not a time: \{value}")
  }
}

///|
fn port_of(value : Int32) -> @core.Port {
  @core.Port::Port(value) catch {
    _ => abort("not a port: \{value}")
  }
}

///|
fn cookie_of(instance : String, port : Int32) -> @core.CookieName raise {
  @core.CookieName::CookieName(
    @app.InstanceName::InstanceName(instance),
    port_of(port),
  )
}

///|
let browser_grant : @core.Grant = { surface: Browser, project: None, }

///|
/// Checks that the debug text of a value has the placeholder and not the text
/// of the secret.
fn[T : Debug] assert_hides(value : T, secret : @core.Secret) -> Unit raise {
  let shown = @debug.to_string(value)
  assert_true(shown.contains("<secret>"), msg="no placeholder")
  assert_false(shown.contains(secret.to_text()), msg="the text is visible")
}

///|
test "a secret has 32 bytes or more" {
  for length in [0, 31] {
    let refused = try
      @core.Secret::of_bytes(Bytes::make(length, b'\x01'))
    catch {
      error => Some(error)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(TooShort(length)))
  }
  for length in [32, 33, 64] {
    ignore(@core.Secret::of_bytes(Bytes::make(length, b'\x01')))
  }
}

///|
test "the text of a secret is base64url without padding" {
  assert_eq(secret_of(b'\x00').to_text(), "A".repeat(43))
  assert_eq(secret_of(b'\xFF').to_text(), "_".repeat(42) + "8")
  let minus = @core.Secret::of_bytes(
    Bytes::makei(33, i => [b'\xFB', b'\xEF', b'\xBE'][i % 3]),
  )
  assert_eq(minus.to_text(), "-".repeat(44))
}

///|
test "a secret matches its complete text only" {
  let secret = secret_of(b'\x00')
  assert_true(secret.matches("A".repeat(43)))
  for
    text in [
      "",
      "A",
      "A".repeat(42),
      "A".repeat(44),
      "A".repeat(43) + "=",
      "B" + "A".repeat(42),
      "A".repeat(21) + "B" + "A".repeat(21),
      "A".repeat(42) + "B",
      "a".repeat(43),
      // Two differences must not cancel each other.
      "BB" + "A".repeat(41),
      // The low byte of this character is the low byte of `A`.
      "\u{0141}" + "A".repeat(42),
    ] {
    assert_false(secret.matches(text), msg=text)
  }
}

///|
test "secrets are equal when their bytes are equal" {
  assert_eq(secret_of(b'\x01'), secret_of(b'\x01'))
  assert_true(secret_of(b'\x01') != secret_of(b'\x02'))
  assert_true(
    secret_of(b'\x01') != @core.Secret::of_bytes(Bytes::make(33, b'\x01')),
  )
}

///|
test "debug text never shows a secret" {
  let secret = secret_of(b'\x07')
  assert_eq(@debug.to_string(secret), "<secret>")
  assert_hides(
    @core.Links::empty().issue(secret, browser_grant, time_of(0L)),
    secret,
  )
  let other = secret_of(b'\x08')
  let sessions = @core.Sessions::empty().add(cookie=secret, key=other, Browser)
  assert_hides(sessions, secret)
  assert_hides(sessions, other)
  assert_hides(
    @core.ServerRecord::Running(
      port=port_of(3090),
      version=@contracts.Version::Version("0.5.0"),
      secret~,
    ),
    secret,
  )
}

///|
test "a link works for less than 10 minutes" {
  let token = secret_of(b'\x01')
  let grant : @core.Grant = {
    surface: Desktop,
    project: Some(@app.ProjectId::ProjectId("urn:mc:proj:sample-00000003")),
  }
  let links = @core.Links::empty().issue(token, grant, time_of(1_000_000L))
  let text = token.to_text()
  assert_eq(links.redeem(text, time_of(1_000_000L)), Some(grant))
  // The second browser opens the same link.
  assert_eq(links.redeem(text, time_of(1_599_999L)), Some(grant))
  assert_eq(links.redeem(text, time_of(1_599_999L)), Some(grant))
  assert_eq(links.redeem(text, time_of(1_600_000L)), None)
  assert_eq(links.redeem(text, time_of(9_223_372_036_854_775_807L)), None)
}

///|
test "a clock that went back does not make a link work without a limit" {
  let token = secret_of(b'\x01')
  let links = @core.Links::empty().issue(
    token,
    browser_grant,
    time_of(1_000_000L),
  )
  let text = token.to_text()
  assert_eq(links.redeem(text, time_of(400_001L)), Some(browser_grant))
  assert_eq(links.redeem(text, time_of(400_000L)), None)
  assert_eq(links.redeem(text, time_of(0L)), None)
}

///|
test "a stopped link can work again until the next issue" {
  let text = secret_of(b'\x01').to_text()
  let links = @core.Links::empty().issue(
    secret_of(b'\x01'),
    browser_grant,
    time_of(0L),
  )
  let stopped = time_of(600_000L)
  let back = time_of(599_999L)
  assert_eq(links.redeem(text, stopped), None)
  assert_eq(links.redeem(text, back), Some(browser_grant))
  let next = links.issue(secret_of(b'\x02'), browser_grant, stopped)
  assert_eq(next.redeem(text, back), None)
}

///|
test "each link has its own token and grant" {
  let now = time_of(0L)
  let desktop_grant : @core.Grant = { surface: Desktop, project: None, }
  let links = @core.Links::empty()
    .issue(secret_of(b'\x01'), browser_grant, now)
    .issue(secret_of(b'\x02'), desktop_grant, now)
  assert_eq(
    links.redeem(secret_of(b'\x01').to_text(), now),
    Some(browser_grant),
  )
  assert_eq(
    links.redeem(secret_of(b'\x02').to_text(), now),
    Some(desktop_grant),
  )
  for text in ["", secret_of(b'\x03').to_text()] {
    assert_eq(links.redeem(text, now), None)
    assert_eq(@core.Links::empty().redeem(text, now), None)
  }
}

///|
test "a new link removes the expired links and changes no earlier value" {
  let first = @core.Links::empty().issue(
    secret_of(b'\x01'),
    browser_grant,
    time_of(0L),
  )
  let later = time_of(600_000L)
  let second = first.issue(secret_of(b'\x02'), browser_grant, later)
  // Equal to a store that never had the first link.
  assert_eq(
    second,
    @core.Links::empty().issue(secret_of(b'\x02'), browser_grant, later),
  )
  assert_eq(
    first.redeem(secret_of(b'\x01').to_text(), time_of(0L)),
    Some(browser_grant),
  )
  // A link that still works stays.
  let soon = time_of(599_999L)
  assert_eq(
    first
    .issue(secret_of(b'\x02'), browser_grant, soon)
    .redeem(secret_of(b'\x01').to_text(), soon),
    Some(browser_grant),
  )
}

///|
test "the session cookie" {
  assert_eq(
    @core.set_cookie(cookie_of("stable", 3090), secret_of(b'\x00')),
    "mc_stable_3090=" + "A".repeat(43) + "; Path=/; HttpOnly; SameSite=Strict",
  )
  assert_eq(
    @core.set_cookie(cookie_of("review-42", 50123), secret_of(b'\x00')),
    "mc_review-42_50123=" +
    "A".repeat(43) +
    "; Path=/; HttpOnly; SameSite=Strict",
  )
}

///|
test "a cookie header with three cookies finds the session" {
  let sessions = @core.Sessions::empty()
    .add(cookie=secret_of(b'\x01'), key=secret_of(b'\x11'), Browser)
    .add(cookie=secret_of(b'\x02'), key=secret_of(b'\x12'), Desktop)
  let one = secret_of(b'\x01').to_text()
  let two = secret_of(b'\x02').to_text()
  let stable = cookie_of("stable", 3090)
  assert_eq(
    sessions.find(stable, Some("theme=dark; mc_stable_3090=\{two}; lang=en")),
    Some(Desktop),
  )
  for
    header in [
      "mc_stable_3090=\{one}",
      "mc_stable_3090=\{one};a=b",
      "a=b;mc_stable_3090=\{one}",
      "a=b;  mc_stable_3090=\{one}  ; c=d",
      // Several cookies of the same name.
      "mc_stable_3090=old; mc_stable_3090=\{one}",
      "mc_stable_3090=\{one}; mc_stable_3090=old",
    ] {
    assert_eq(sessions.find(stable, Some(header)), Some(Browser), msg=header)
  }
}

///|
test "the first valid cookie of the same name wins" {
  let sessions = @core.Sessions::empty()
    .add(cookie=secret_of(b'\x01'), key=secret_of(b'\x11'), Browser)
    .add(cookie=secret_of(b'\x02'), key=secret_of(b'\x12'), Desktop)
  let one = secret_of(b'\x01').to_text()
  let two = secret_of(b'\x02').to_text()
  let stable = cookie_of("stable", 3090)
  assert_eq(
    sessions.find(stable, Some("mc_stable_3090=\{one}; mc_stable_3090=\{two}")),
    Some(Browser),
  )
  assert_eq(
    sessions.find(stable, Some("mc_stable_3090=\{two}; mc_stable_3090=\{one}")),
    Some(Desktop),
  )
}

///|
test "the cookie of another instance or port gives no session" {
  let token = secret_of(b'\x01')
  let sessions = @core.Sessions::empty().add(
    cookie=token,
    key=secret_of(b'\x11'),
    Browser,
  )
  let stable = cookie_of("stable", 3090)
  for
    name in [
      "mc_nightly_3092", "mc_nightly_3090", "mc_stable_3091", "mc_stable_30900",
      "MC_STABLE_3090", "xmc_stable_3090", "mc_stable", "",
    ] {
    let header = "\{name}=\{token.to_text()}"
    assert_eq(sessions.find(stable, Some(header)), None, msg=header)
  }
  // Two instances in one browser: each server finds its own cookie.
  let nightly_token = secret_of(b'\x02')
  let nightly = cookie_of("nightly", 3092)
  let header = "mc_stable_3090=\{token.to_text()}; mc_nightly_3092=\{nightly_token.to_text()}"
  assert_eq(sessions.find(stable, Some(header)), Some(Browser))
  assert_eq(
    @core.Sessions::empty()
    .add(cookie=nightly_token, key=secret_of(b'\x12'), Browser)
    .find(nightly, Some(header)),
    Some(Browser),
  )
  assert_eq(sessions.find(nightly, Some(header)), None)
}

///|
test "a cookie header without a valid session" {
  let token = secret_of(b'\x01')
  let text = token.to_text()
  let sessions = @core.Sessions::empty().add(
    cookie=token,
    key=secret_of(b'\x11'),
    Browser,
  )
  let stable = cookie_of("stable", 3090)
  assert_eq(sessions.find(stable, None), None)
  for
    header in [
      "",
      ";",
      ";;; ;",
      "=",
      "==;=",
      "mc_stable_3090",
      "mc_stable_3090=",
      "mc_stable_3090;=\{text}",
      "mc_stable_3090==\{text}",
      "mc_stable_3090=\{text}x",
      "mc_stable_3090=\"\{text}\"",
      text,
      "é=😀; \u{0000}",
    ] {
    assert_eq(sessions.find(stable, Some(header)), None, msg=header)
    assert_eq(@core.Sessions::empty().find(stable, Some(header)), None)
  }
  // `add` gives a new value.
  let before = @core.Sessions::empty()
  ignore(before.add(cookie=token, key=secret_of(b'\x11'), Browser))
  assert_eq(before.find(stable, Some("mc_stable_3090=\{text}")), None)
}

///|
/// Two sessions of the server `stable` on port 3090. The browser has the cookie
/// 01 and the key 11, and the desktop view has the cookie 02 and the key 12.
fn two_views() -> @core.Sessions {
  @core.Sessions::empty()
  .add(cookie=secret_of(b'\x01'), key=secret_of(b'\x11'), Browser)
  .add(cookie=secret_of(b'\x02'), key=secret_of(b'\x12'), Desktop)
}

///|
/// The view that `two_views` finds for cookies with these bytes and a key.
fn view_of(cookies : Array[Byte], key : Byte?) -> @app.Surface? raise {
  let header = cookies
    .map(byte => "mc_stable_3090=\{secret_of(byte).to_text()}")
    .join("; ")
  two_views().find_view(
    cookie_of("stable", 3090),
    cookie_header=Some(header),
    key=key.map(byte => secret_of(byte).to_text()),
  )
}

///|
test "a view has the cookie and the key of one session" {
  assert_eq(view_of([b'\x01'], Some(b'\x11')), Some(Browser))
  assert_eq(view_of([b'\x02'], Some(b'\x12')), Some(Desktop))
}

///|
test "the kind of view of a key" {
  for
    row in [
      (b'\x11', Some(@app.Surface::Browser)),
      (b'\x12', Some(Desktop)),
      (b'\x13', None),
      // A cookie is not a key.
      (b'\x01', None),
    ] {
    let (byte, surface) = row
    assert_eq(two_views().surface_of(secret_of(byte).to_text()), surface)
  }
  assert_eq(two_views().surface_of(""), None)
}

///|
test "a cookie without its key gives no view" {
  assert_eq(view_of([b'\x01'], None), None)
  // The key of no session.
  assert_eq(view_of([b'\x01'], Some(b'\x13')), None)
  let cookie_header = Some("mc_stable_3090=\{secret_of(b'\x01').to_text()}")
  let key = secret_of(b'\x11').to_text()
  let stable = cookie_of("stable", 3090)
  for text in ["", key + "=", key + "A", " " + key, "\{key},\{key}"] {
    assert_eq(
      two_views().find_view(stable, cookie_header~, key=Some(text)),
      None,
      msg=text,
    )
  }
  // The cookie is sufficient for the static page.
  assert_eq(two_views().find(stable, cookie_header), Some(Browser))
}

///|
test "a key without its cookie gives no view" {
  let stable = cookie_of("stable", 3090)
  let cookie = secret_of(b'\x01').to_text()
  let key = Some(secret_of(b'\x11').to_text())
  for
    cookie_header in [
      None,
      Some(""),
      Some("mc_stable_3090="),
      // The cookie of no session, and the cookie of another server.
      Some("mc_stable_3090=\{secret_of(b'\x03').to_text()}"),
      Some("mc_nightly_3092=\{cookie}"),
    ] {
    assert_eq(
      two_views().find_view(stable, cookie_header~, key~),
      None,
      msg=@debug.to_string(cookie_header),
    )
  }
}

///|
test "the cookie and the key of two sessions give no view" {
  assert_eq(view_of([b'\x01'], Some(b'\x12')), None)
  assert_eq(view_of([b'\x02'], Some(b'\x11')), None)
}

///|
test "each cookie of the name is tried with the key" {
  // One cookie is of no session.
  assert_eq(view_of([b'\x03', b'\x01'], Some(b'\x11')), Some(Browser))
  assert_eq(view_of([b'\x01', b'\x03'], Some(b'\x11')), Some(Browser))
  // Both cookies are valid, and the key selects the session.
  assert_eq(view_of([b'\x01', b'\x02'], Some(b'\x12')), Some(Desktop))
  assert_eq(view_of([b'\x02', b'\x01'], Some(b'\x12')), Some(Desktop))
  assert_eq(view_of([b'\x01', b'\x02'], Some(b'\x13')), None)
}

///|
test "a cookie is not a key and a key is not a cookie" {
  assert_eq(view_of([b'\x01'], Some(b'\x01')), None)
  assert_eq(view_of([b'\x11'], Some(b'\x11')), None)
  assert_eq(view_of([b'\x11'], Some(b'\x01')), None)
  // A key does not open the static page.
  assert_eq(
    two_views().find(
      cookie_of("stable", 3090),
      Some("mc_stable_3090=\{secret_of(b'\x11').to_text()}"),
    ),
    None,
  )
}

///|
test "requests of the server address" {
  let port = port_of(3090)
  let host = Some("127.0.0.1:3090")
  assert_eq(@core.site_decision(port, host~, origin=None), SameSite)
  assert_eq(
    @core.site_decision(port, host~, origin=Some("http://127.0.0.1:3090")),
    SameSite,
  )
}

///|
test "requests with another host" {
  let port = port_of(3090)
  for
    host in [
      None,
      Some(""),
      Some("attacker.example:3090"),
      Some("127.0.0.1:3091"),
      Some("127.0.0.1"),
      Some("localhost:3090"),
      Some("[::1]:3090"),
      Some("127.0.0.1:3090.attacker.example"),
      Some("127.0.0.1:30900"),
      Some("127.0.0.1:03090"),
      Some("127.1:3090"),
      Some(" 127.0.0.1:3090"),
      Some("127.0.0.1:3090, 127.0.0.1:3090"),
    ] {
    assert_eq(
      @core.site_decision(port, host~, origin=None),
      OtherHost,
      msg=@debug.to_string(host),
    )
    // The origin of the server does not repair the host.
    assert_eq(
      @core.site_decision(port, host~, origin=Some("http://127.0.0.1:3090")),
      OtherHost,
    )
  }
}

///|
test "requests with another origin" {
  let port = port_of(3090)
  for
    origin in [
      "https://example.com", "null", "", "https://127.0.0.1:3090", "http://127.0.0.1:3091",
      "http://localhost:3090", "http://127.0.0.1", "http://127.0.0.1:3090/", "http://127.0.0.1:3090.example.com",
      "127.0.0.1:3090",
    ] {
    assert_eq(
      @core.site_decision(
        port,
        host=Some("127.0.0.1:3090"),
        origin=Some(origin),
      ),
      OtherOrigin,
      msg=origin,
    )
  }
}

///|
test "port 80 has no special case" {
  let port = port_of(80)
  assert_eq(
    @core.site_decision(
      port,
      host=Some("127.0.0.1:80"),
      origin=Some("http://127.0.0.1:80"),
    ),
    SameSite,
  )
  assert_eq(
    @core.site_decision(port, host=Some("127.0.0.1"), origin=None),
    OtherHost,
  )
}

///|
/// Checks the exact text of a record, and that the text gives the record again.
fn assert_record(record : @core.ServerRecord, text : String) -> Unit raise {
  assert_eq(record.to_text(), text)
  assert_eq(@core.ServerRecord::of_text(text), record)
}

///|
/// The error that a text gives, or `None` for a record.
fn record_error(text : String) -> @core.ServerRecordError? {
  try @core.ServerRecord::of_text(text) catch {
    error => Some(error)
  } noraise {
    _ => None
  }
}

///|
test "the text of each server record" {
  assert_record(
    Running(
      port=port_of(3090),
      version=@contracts.Version::Version("0.5.0"),
      secret=secret_of(b'\x00'),
    ),
    "{\"format\":2,\"record\":{\"Running\":{\"port\":3090,\"version\":\"0.5.0\",\"secret\":\"\{"A".repeat(43)}\"}}}",
  )
  let at = time_of(1764720000000L)
  assert_record(
    Failed(at~, failure=PortInUse(port_of(3090))),
    "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"1764720000000\",\"failure\":{\"PortInUse\":3090}}}}",
  )
  assert_record(
    Failed(
      at~,
      failure=BadProjectFile(
        path="C:\\é\\projects.toml",
        message="line 2: \"x\"\n",
      ),
    ),
    (
      #|{"format":2,"record":{"Failed":{"at":"1764720000000","failure":{"BadProjectFile":{"path":"C:\\é\\projects.toml","message":"line 2: \"x\"\n"}}}}}
    ),
  )
  assert_record(
    Failed(at~, failure=Other("")),
    "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"1764720000000\",\"failure\":{\"Other\":\"\"}}}}",
  )
}

///|
test "a secret with the characters of base64url makes the round trip" {
  for
    item in [
      (
        Bytes::makei(33, i => [b'\xFB', b'\xEF', b'\xBE'][i % 3]),
        "-".repeat(44),
      ),
      (Bytes::make(32, b'\xFF'), "_".repeat(42) + "8"),
    ] {
    let (bytes, text) = item
    assert_record(
      Running(
        port=port_of(3090),
        version=@contracts.Version::Version("0.5.0"),
        secret=@core.Secret::of_bytes(bytes),
      ),
      "{\"format\":2,\"record\":{\"Running\":{\"port\":3090,\"version\":\"0.5.0\",\"secret\":\"\{text}\"}}}",
    )
  }
}

///|
test "a record of format 2 can have unknown fields" {
  assert_eq(
    @core.ServerRecord::of_text(
      "{\"pid\":7,\"format\":2,\"record\":{\"Failed\":{\"extra\":true,\"at\":\"0\",\"failure\":{\"Other\":\"x\"}}}}",
    ),
    Failed(at=time_of(0L), failure=Other("x")),
  )
}

///|
/// An older version wrote format 1. This version reads it, so
/// that it can find and stop that server after an upgrade.
test "a record of format 1 from an older version" {
  let at = time_of(1764720000000L)
  for
    item in [
      (
        "{\"format\":1,\"state\":\"running\",\"port\":3090,\"version\":\"0.5.0\",\"secret\":\"\{"A".repeat(43)}\"}",
        @core.ServerRecord::Running(
          port=port_of(3090),
          version=@contracts.Version::Version("0.5.0"),
          secret=secret_of(b'\x00'),
        ),
      ),
      (
        "{\"format\":1,\"state\":\"failed\",\"at\":\"1764720000000\",\"failure\":\"port_in_use\",\"port\":3090}",
        Failed(at~, failure=PortInUse(port_of(3090))),
      ),
      (
        (
          #|{"format":1,"state":"failed","at":"1764720000000","failure":"bad_project_file","path":"C:\\é\\projects.toml","message":"line 2: \"x\"\n"}
        ),
        Failed(
          at~,
          failure=BadProjectFile(
            path="C:\\é\\projects.toml",
            message="line 2: \"x\"\n",
          ),
        ),
      ),
      (
        "{\"format\":1,\"state\":\"failed\",\"at\":\"1764720000000\",\"failure\":\"other\",\"message\":\"\"}",
        Failed(at~, failure=Other("")),
      ),
      (
        "{\"pid\":7,\"message\":\"x\",\"failure\":\"other\",\"at\":\"0\",\"state\":\"failed\",\"format\":1}",
        Failed(at=time_of(0L), failure=Other("x")),
      ),
    ] {
    let (text, record) = item
    assert_eq(@core.ServerRecord::of_text(text), record, msg=text)
  }
}

///|
test "a damaged record of format 1" {
  let secret = "A".repeat(43)
  let version = "\"version\":\"0.5.0\""
  for
    item in [
      ("{\"format\":1}", "state"),
      ("{\"format\":1,\"state\":\"paused\"}", "state"),
      // Format 1 does not read the wrapper of format 2.
      (
        "{\"format\":1,\"record\":{\"Running\":{\"port\":1,\{version},\"secret\":\"\{secret}\"}}}",
        "state",
      ),
      ("{\"format\":1,\"state\":\"running\"}", "port"),
      ("{\"format\":1,\"state\":\"running\",\"port\":0}", "port"),
      ("{\"format\":1,\"state\":\"running\",\"port\":65536}", "port"),
      ("{\"format\":1,\"state\":\"running\",\"port\":\"3090\"}", "port"),
      ("{\"format\":1,\"state\":\"running\",\"port\":1}", "version"),
      (
        "{\"format\":1,\"state\":\"running\",\"port\":1,\"version\":\"1\"}", "version",
      ),
      ("{\"format\":1,\"state\":\"running\",\"port\":1,\{version}}", "secret"),
      (
        "{\"format\":1,\"state\":\"running\",\"port\":1,\{version},\"secret\":1}",
        "secret",
      ),
      ("{\"format\":1,\"state\":\"failed\"}", "at"),
      ("{\"format\":1,\"state\":\"failed\",\"at\":\"-1\"}", "at"),
      ("{\"format\":1,\"state\":\"failed\",\"at\":\"0\"}", "failure"),
      (
        "{\"format\":1,\"state\":\"failed\",\"at\":\"0\",\"failure\":\"x\"}", "failure",
      ),
      (
        "{\"format\":1,\"state\":\"failed\",\"at\":\"0\",\"failure\":\"port_in_use\"}",
        "port",
      ),
      (
        "{\"format\":1,\"state\":\"failed\",\"at\":\"0\",\"failure\":\"bad_project_file\",\"message\":\"\"}",
        "path",
      ),
      (
        "{\"format\":1,\"state\":\"failed\",\"at\":\"0\",\"failure\":\"bad_project_file\",\"path\":\"\"}",
        "message",
      ),
      (
        "{\"format\":1,\"state\":\"failed\",\"at\":\"0\",\"failure\":\"other\"}",
        "message",
      ),
    ] {
    let (text, field) = item
    assert_eq(record_error(text), Some(Damaged(BadField(field))), msg=text)
  }
}

///|
test "a record of a newer format" {
  for
    item in [
      ("{\"format\":3}", 3),
      ("{\"format\":3,\"record\":{\"Paused\":{\"port\":\"x\"}}}", 3),
      ("{\"format\":2147483646}", 2147483646),
    ] {
    let (text, format) = item
    assert_eq(record_error(text), Some(NewerFormat(format)), msg=text)
  }
}

///|
test "a record format that is too large for the error is newer" {
  for
    format in [
      "2147483647",
      "2147483648",
      "4294967296",
      "1e300",
      "1e400",
      "9".repeat(400),
    ] {
    assert_eq(
      record_error("{\"format\":\{format}}"),
      Some(NewerFormat(2147483647)),
      msg=format,
    )
  }
}

///|
test "a damaged record" {
  for text in ["", " ", "{", "{\"format\":1", "x", "{\"format\":1}}"] {
    assert_eq(record_error(text), Some(Damaged(NotJson)), msg=text)
  }
  for text in ["[]", "null", "1", "\"x\""] {
    assert_eq(record_error(text), Some(Damaged(NotObject)), msg=text)
  }
  let secret = "A".repeat(43)
  let version = "\"version\":\"0.5.0\""
  for
    item in [
      ("{}", "format"),
      ("{\"format\":0}", "format"),
      ("{\"format\":-1}", "format"),
      ("{\"format\":1.5}", "format"),
      ("{\"format\":2147483648.5}", "format"),
      ("{\"format\":-1e400}", "format"),
      ("{\"format\":\"2\"}", "format"),
      // The JSON decoder of `Double` reads these texts as numbers.
      ("{\"format\":\"Infinity\"}", "format"),
      ("{\"format\":\"-Infinity\"}", "format"),
      ("{\"format\":\"NaN\"}", "format"),
      ("{\"format\":true}", "format"),
      ("{\"format\":[2]}", "format"),
      ("{\"format\":null}", "format"),
      ("{\"format\":2}", "record"),
      ("{\"format\":2,\"record\":{}}", "record"),
      ("{\"format\":2,\"record\":{\"Paused\":{}}}", "record"),
      (
        "{\"format\":2,\"record\":{\"Running\":{\"port\":1,\{version},\"secret\":\"\{secret}\"},\"Extra\":1}}",
        "record",
      ),
      // Format 2 does not read the flat fields of format 1.
      (
        "{\"format\":2,\"state\":\"running\",\"port\":3090,\{version},\"secret\":\"\{secret}\"}",
        "record",
      ),
      (
        "{\"format\":2,\"state\":\"failed\",\"at\":\"0\",\"failure\":\"other\",\"message\":\"x\"}",
        "record",
      ),
      ("{\"format\":2,\"record\":{\"Running\":{}}}", "port"),
      ("{\"format\":2,\"record\":{\"Running\":{\"port\":0}}}", "port"),
      ("{\"format\":2,\"record\":{\"Running\":{\"port\":65536}}}", "port"),
      ("{\"format\":2,\"record\":{\"Running\":{\"port\":\"3090\"}}}", "port"),
      ("{\"format\":2,\"record\":{\"Running\":{\"port\":1}}}", "version"),
      (
        "{\"format\":2,\"record\":{\"Running\":{\"port\":1,\"version\":\"1\"}}}",
        "version",
      ),
      (
        "{\"format\":2,\"record\":{\"Running\":{\"port\":1,\{version}}}}",
        "secret",
      ),
      (
        "{\"format\":2,\"record\":{\"Running\":{\"port\":1,\{version},\"secret\":1}}}",
        "secret",
      ),
      ("{\"format\":2,\"record\":{\"Failed\":{}}}", "at"),
      ("{\"format\":2,\"record\":{\"Failed\":{\"at\":\"-1\"}}}", "at"),
      ("{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\"}}}", "failure"),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":\"other\"}}}",
        "failure",
      ),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":{\"Other\":\"x\",\"Extra\":1}}}}",
        "failure",
      ),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":{\"Unknown\":1}}}}",
        "failure",
      ),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":{\"PortInUse\":0}}}}",
        "port",
      ),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":{\"PortInUse\":\"3090\"}}}}",
        "port",
      ),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":{\"BadProjectFile\":{\"message\":\"\"}}}}}",
        "path",
      ),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":{\"BadProjectFile\":{\"path\":\"\"}}}}}",
        "message",
      ),
      (
        "{\"format\":2,\"record\":{\"Failed\":{\"at\":\"0\",\"failure\":{\"Other\":1}}}}",
        "failure",
      ),
    ] {
    let (text, field) = item
    assert_eq(record_error(text), Some(Damaged(BadField(field))), msg=text)
  }
  // Each text breaks a rule of the secret: too short, with padding, with a
  // character or a last character that base64url does not have.
  for
    text in [
      "",
      "A".repeat(42),
      secret + "=",
      "+" + "A".repeat(42),
      "A".repeat(42) + "B",
    ] {
    assert_eq(
      record_error(
        "{\"format\":2,\"record\":{\"Running\":{\"port\":1,\{version},\"secret\":\"\{text}\"}}}",
      ),
      Some(Damaged(BadField("secret"))),
      msg=text,
    )
  }
}

///|
test "the error of a damaged record does not show the secret" {
  let secret = "1234567890".repeat(5)
  for
    text in [
      "{\"format\":2,\"record\":{\"Running\":{\"port\":1,\"version\":\"1.0.0\",\"secret\":\"\{secret}+\"}}}",
      "{\"format\":2,\"record\":{\"Running\":{\"port\":1,\"version\":\"1.0.0\",\"secret\":\{secret}x}}}",
      "{\"format\":1,\"state\":\"running\",\"port\":1,\"version\":\"1.0.0\",\"secret\":\"\{secret}+\"}",
    ] {
    let error = record_error(text)
    assert_true(error is Some(_))
    assert_false(@debug.to_string(error).contains("1234567890"))
  }
}

///|
test "a session ends only for a request with its cookie and its key" {
  let stable = cookie_of("stable", 3090)
  let sessions = two_views().add(
    cookie=secret_of(b'\x03'),
    key=secret_of(b'\x13'),
    Browser,
  )
  let header = byte => "mc_stable_3090=\{secret_of(byte).to_text()}"
  let end = (cookie, key : Byte?) => {
    sessions.end(
      stable,
      cookie_header=cookie,
      key=key.map(byte => secret_of(byte).to_text()),
    )
  }
  assert_true(end(Some(header(b'\x01')), None) is None)
  assert_true(end(None, Some(b'\x11')) is None)
  assert_true(end(Some(header(b'\x01')), Some(b'\x12')) is None)
  guard end(Some(header(b'\x01')), Some(b'\x11')) is Some((kept, [key])) else {
    fail("the first session did not end")
  }
  assert_eq(key, secret_of(b'\x11'))
  // The page needs only the cookie, and that also ends.
  assert_eq(kept.find(stable, Some(header(b'\x01'))), None)
  assert_eq(kept.find(stable, Some(header(b'\x02'))), Some(Desktop))
  assert_eq(kept.find(stable, Some(header(b'\x03'))), Some(Browser))
  let both = "\{header(b'\x02')}; \{header(b'\x03')}"
  guard end(Some(both), Some(b'\x13')) is Some((kept, [key])) else {
    fail("the last session did not end")
  }
  assert_eq(key, secret_of(b'\x13'))
  assert_eq(kept, two_views())
}

///|
test "the sessions of one browser end together" {
  let stable = cookie_of("stable", 3090)
  let header = byte => "mc_stable_3090=\{secret_of(byte).to_text()}"
  let before = two_views()
  assert_eq(before.browser_of(stable, None), None)
  assert_eq(before.browser_of(stable, Some(header(b'\x77'))), None)
  // The browser of the first session opens two more links, one after the other.
  let mut sessions = before
  for item in [(b'\x01', b'\x03', b'\x13'), (b'\x03', b'\x04', b'\x14')] {
    let (last, cookie, key) = item
    guard sessions.browser_of(stable, Some(header(last))) is Some(browser) else {
      fail("no browser")
    }
    sessions = sessions.add(
      cookie=secret_of(cookie),
      key=secret_of(key),
      Browser,
      browser~,
    )
  }
  let end = (cookie, key) => {
    sessions.end(
      stable,
      cookie_header=Some(header(cookie)),
      key=Some(secret_of(key).to_text()),
    )
  }
  // An open page can have the key of an earlier link of the same browser.
  for pair in [(b'\x04', b'\x14'), (b'\x04', b'\x11'), (b'\x01', b'\x13')] {
    guard end(pair.0, pair.1) is Some((kept, ended)) else {
      fail("the sessions did not end")
    }
    assert_eq(ended, [
      secret_of(b'\x11'),
      secret_of(b'\x13'),
      secret_of(b'\x14'),
    ])
    for gone in [b'\x01', b'\x03', b'\x04'] {
      assert_eq(kept.find(stable, Some(header(gone))), None)
    }
    assert_eq(kept.find(stable, Some(header(b'\x02'))), Some(Desktop))
  }
  // The other view has another browser.
  assert_true(end(b'\x04', b'\x12') is None)
  assert_true(end(b'\x02', b'\x14') is None)
}
