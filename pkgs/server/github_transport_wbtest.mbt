///|
test "GitHub HTTP destinations are fixed and the device endpoints never receive a bearer" {
  let challenge = GitHubWire::Challenge
  assert_eq(challenge.origin(), "https://github.com")
  assert_eq(challenge.path(), "/login/device/code")
  assert_eq(challenge.form(), Some("client_id=Iv23liDElK3P9G8dl1Ju"))
  assert_true(challenge.headers().get("Authorization") is None)
  let exchange = GitHubWire::Exchange("a&b+c=d")
  assert_eq(exchange.origin(), "https://github.com")
  assert_eq(exchange.path(), "/login/oauth/access_token")
  assert_true(exchange.headers().get("Authorization") is None)
  let form = exchange.form().unwrap()
  assert_true(
    form.contains(
      "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code",
    ),
  )
  assert_true(form.has_suffix("&device_code=a%26b%2Bc%3Dd"))
  let user = GitHubWire::AuthenticatedUser("synthetic")
  assert_eq(user.origin(), "https://api.github.com")
  assert_eq(user.path(), "/user")
  assert_true(user.form() is None)
  assert_true(user.headers().get("Authorization") == Some("Bearer synthetic"))
}

///|
async test "GitHub HTTP refuses redirects, oversized or malformed replies and expired requests" {
  let now = Ref(10L)
  let calls = Ref(0)
  let reply = Ref((200, b"{}"))
  let finish = Ref(10L)
  let provider = GitHubTransport::{
    now: () => now.val,
    send: _ => {
      calls.val += 1
      now.val = finish.val
      reply.val
    },
  }
  let request = async fn() -> String? {
    Some(provider.request(Challenge, 20_000L)) catch {
      _ => None
    }
  }
  assert_eq(request(), Some("{}"))
  for status in [301, 302, 307, 308, 401, 403, 429, 500] {
    reply.val = (status, b"synthetic-error")
    assert_true(request() is None)
  }
  assert_eq(calls.val, 9)
  for
    body in [
      b"\xff",
      @utf8.encode("x".repeat(65_537)),
      @utf8.encode("[".repeat(22)),
    ] {
    reply.val = (200, body)
    assert_true(request() is None)
  }
  reply.val = (200, b"{}")
  finish.val = 10_010L
  assert_true(request() is None)
  finish.val = 20_000L
  assert_true(request() is None)
  let before = calls.val
  assert_true(request() is None)
  assert_eq(calls.val, before)
  now.val = 10L
  finish.val = 9L
  assert_true(request() is None)
}

///|
async test "GitHub transport never forwards a diagnostic from the provider" {
  let provider = GitHubTransport::{
    now: () => 0L,
    send: _ => raise Refusal("synthetic-diagnostic"),
  }
  let message = provider.request(Challenge, 100L) catch {
    Refusal(message) => message
  }
  assert_eq(message, "GitHub verification is unavailable.")
}
