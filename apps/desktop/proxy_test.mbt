///|
/// The address of the proxy for a host, with the login when there is one.
fn proxy_text(
  rules : @desktop.ProxyRules,
  host~ : String = "github.com",
) -> String raise {
  match rules.proxy_for(@desktop.HostName(host)) {
    None => "direct"
    Some({ address, login: None, }) => address.to_string()
    Some({ address, login: Some(login), }) =>
      "\{login.expose()} \{address.to_string()}"
  }
}

///|
test "the setting selects the proxy" {
  let env_vars = Map([("HTTPS_PROXY", "http://shell:1")])
  for
    item in [
      ("http://proxy.example.com:8080", "http://proxy.example.com:8080"),
      ("none", "direct"),
    ] {
    let choice = @desktop.ProxyChoice::parse(item.0)
    assert_eq(proxy_text(@desktop.ProxyRules(choice, env_vars)), item.1)
  }
}

///|
test "the variables of the shell give the proxy without a setting" {
  let cases = [
    ([], "direct"),
    ([("HTTPS_PROXY", "")], "direct"),
    ([("https_proxy", "http://127.0.0.1:8080")], "http://127.0.0.1:8080"),
    ([("ALL_PROXY", "http://all:1")], "http://all:1"),
    (
      [("ALL_PROXY", "http://all:1"), ("https_proxy", "http://https:1")],
      "http://https:1",
    ),
    // Only for addresses with http://, which the command does not use.
    ([("HTTP_PROXY", "http://http:1")], "direct"),
    ([("HTTPS_PROXY", "http://ana:se%40cret@p:1")], "ana:se@cret http://p:1"),
    ([("HTTPS_PROXY", "http://ana@p:1")], "ana: http://p:1"),
  ]
  for item in cases {
    let (variables, expected) = item
    assert_eq(
      proxy_text(@desktop.ProxyRules(FromVariables, Map(variables))),
      expected,
    )
  }
}

///|
test "a wrong variable says its name and no login" {
  let error = try
    @desktop.ProxyRules(
      FromVariables,
      Map([("ALL_PROXY", "socks5://ana:secret@127.0.0.1:1080")]),
    )
  catch {
    error => error.message()
  } noraise {
    _ => fail("no error")
  }
  assert_eq(
    error, "The environment variable ALL_PROXY has a wrong proxy. socks5://127.0.0.1:1080 is not an HTTP proxy. The address of a proxy starts with http:// or https://.",
  )
}

///|
test "the login of the setting wins" {
  let login = @desktop.ProxyLogin::parse("ben:word")
  let env_vars = Map([("HTTPS_PROXY", "http://ana:secret@p:1")])
  assert_eq(
    proxy_text(@desktop.ProxyRules(FromVariables, env_vars, login~)),
    "ben:word http://p:1",
  )
  let choice = @desktop.ProxyChoice::parse("http://q:1")
  assert_eq(
    proxy_text(@desktop.ProxyRules(choice, env_vars, login~)),
    "ben:word http://q:1",
  )
  // The login of the shell is for the proxy of the shell.
  assert_eq(proxy_text(@desktop.ProxyRules(choice, env_vars)), "http://q:1")
}

///|
test "some hosts get no proxy" {
  let env_vars = Map([
    ("HTTPS_PROXY", "http://p:1"),
    ("NO_PROXY", "10.0.0.0/8, example.com,,.example.org a.net"),
  ])
  let rules = @desktop.ProxyRules(FromVariables, env_vars)
  for
    item in [
      ("mirror.example.com", "direct"),
      ("www.example.org", "direct"),
      ("a.net", "direct"),
      ("notexample.com", "http://p:1"),
      ("10.0.0.1", "http://p:1"),
    ] {
    assert_eq(proxy_text(rules, host=item.0), item.1, msg=item.0)
  }
  // A proxy has another loopback address.
  for host in ["localhost", "127.0.0.1", "[::1]"] {
    assert_eq(proxy_text(rules, host~), "direct")
  }
  // The setting wins, also when it has no host.
  let empty = @desktop.ProxyRules(FromVariables, env_vars, direct=[])
  assert_eq(proxy_text(empty, host="example.com"), "http://p:1")
  let all = @desktop.ProxyRules(FromVariables, env_vars, direct=[AnyHost])
  assert_eq(proxy_text(all), "direct")
}
