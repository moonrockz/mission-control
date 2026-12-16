///|
fn login(text : String) -> @accounts.LocalLogin raise {
  @accounts.LocalLogin(text)
}

///|
fn client(digit : String) -> @accounts.ClientId raise {
  @accounts.ClientId(digit.repeat(64))
}

///|
fn at(ms : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis(ms)
}

///|
fn broken(text : String, name~ : String = "sam") -> String raise {
  let login = login(name)
  try @passwords.NewPassword(text, login~) catch {
    InvalidPassword(rule) => @debug.to_string(rule)
  } noraise {
    _ => "good"
  }
}

///|
/// A fast function for the tests that do not need the real one. It answers the
/// probe with the known result.
struct Quick {
  calls : Ref[Int32]
  mut available : Bool
}

///|
impl @passwords.PasswordHasher for Quick with fn hash_password(
  self,
  password,
  salt~,
  cost~,
) {
  self.calls.val += 1
  guard self.available else { return None }
  if password == b"a synthetic probe password" {
    return @passwords.PasswordHasher::hash_password(
      @passwords.Argon2id::{ },
      password,
      salt~,
      cost~,
    )
  }
  Some(
    Bytes::makei(32, i => {
      password[i % password.length()] ^ salt[i % salt.length()]
    }),
  )
}

///|
/// A function that always gives a result, but not the right one.
struct Wrong {}

///|
impl @passwords.PasswordHasher for Wrong with fn hash_password(
  _,
  _,
  salt~,
  cost~,
) {
  ignore((salt, cost))
  Some(Bytes::make(32, b'\x01'))
}

///|
let good : String = "seven green lamps"

///|
test "a new password has a length rule and no rule about kinds of characters" {
  assert_eq(broken("a".repeat(14)), "TooShort")
  assert_eq(broken("blue lamp seat"), "TooShort")
  assert_eq(broken("blue lamp seats"), "good")
  assert_eq(broken("синяя лампа у двери"), "good")
  // 64 characters of four bytes each are permitted.
  let faces = ["😀", "😎", "🚀", "🌍", "🎈", "🍋", "🔑", "🎲"]
  let emoji = StringBuilder()
  for i in 0..<64 {
    emoji.write_string(faces[i * i * 3 % 8])
    if i % 5 == 0 {
      emoji.write_string(faces[i % 7])
    }
  }
  assert_eq(broken(emoji.to_string()), "good")
  // 14 characters outside the basic plane are 28 units of a string.
  assert_eq(
    broken("😀😎🚀🌍🎈🍋🔑🎲😀🚀😎🌍🍋🎈"),
    "TooShort",
  )
  assert_eq(broken("seven green\tlamps"), "Character")
  assert_eq(broken("seven green\u{85}lamps"), "Character")
  assert_eq(broken("ab cd".repeat(300)), "TooLong")
  assert_eq(broken("д щ".repeat(220)), "TooLong")
}

///|
test "a common password, a repeat, a count and the login are refused" {
  for
    text in [
      "passwordpassword", "PasswordPassword", "1234567890123456", "abcdefghijklmnop",
      "zyxwvutsrqponmlk", "aaaaaaaaaaaaaaaaaaaa", "lamplamplamplampla", "1qaz2wsx3edc4rfv",
      "1QAZ2wsx3edc4rfv",
      // Wide letters, and a repeat with capitals of a different alphabet.
       "１ｑａｚ２ｗｓｘ３ｅｄｃ４ｒｆｖ", "ЯЯЯЯЯЯЯЯяяяяяяяя",
    ] {
    assert_eq(broken(text), "Common")
  }
  assert_eq(broken("lee-orbit-lee-orbit1", name="lee-orbit"), "Login")
  assert_eq(broken("Lee-Orbit-2026!!", name="lee-orbit"), "good")
  assert_eq(broken("long-login-name-x", name="long-login-name"), "Login")
}

///|
test "one password has one form on each keyboard" {
  let ready = @passwords.ReadyHasher::probe(Quick::{
    calls: Ref(0),
    available: true,
  })
  let composed = "caf\u{e9} at the corner"
  let combined = "cafe\u{301} at the corner"
  assert_true(composed != combined)
  let stored = ready.enroll(
    @passwords.NewPassword(composed, login=login("sam")),
    Bytes::makei(16, i => i.to_byte()),
  )
  for text in [composed, combined] {
    guard @passwords.TypedPassword::read(text) is Some(typed) else {
      fail("expected a password")
    }
    assert_true(ready.agrees(Some(stored), typed))
  }
  guard @passwords.TypedPassword::read("cafe at the corner") is Some(other) else {
    fail("expected a password")
  }
  assert_false(ready.agrees(Some(stored), other))
}

///|
test "sign-in reads a password that a later rule would refuse" {
  assert_true(@passwords.TypedPassword::read("short") is Some(_))
  assert_true(@passwords.TypedPassword::read("") is None)
  assert_true(@passwords.TypedPassword::read("a".repeat(1024)) is Some(_))
  assert_true(@passwords.TypedPassword::read("a".repeat(1025)) is None)
  assert_true(@passwords.TypedPassword::read("щ".repeat(600)) is None)
}

///|
test "Argon2id enrolls and checks a password, and the stored text keeps it" {
  let ready = @passwords.ReadyHasher::probe(@passwords.Argon2id::{ })
  let salt = Bytes::makei(16, i => (i * 7).to_byte())
  let verifier = ready.enroll(
    @passwords.NewPassword(good, login=login("sam")),
    salt,
  )
  let text = verifier.to_stored()
  // OpenSSL 3 gives this result for the same input.
  assert_eq(text, openssl_stored)
  let stored = @passwords.PasswordVerifier::of_stored(text)
  assert_true(stored == verifier)
  guard (
      @passwords.TypedPassword::read(good),
      @passwords.TypedPassword::read(good + " "),
    )
    is (Some(right), Some(wrong)) else {
    fail("expected passwords")
  }
  assert_true(ready.agrees(Some(stored), right))
  assert_false(ready.agrees(Some(stored), wrong))
}

///|
test "a stored verifier has one form and a known cost" {
  let parts = openssl_stored.split("$").map(p => p.to_owned()).to_array()
  for
    change in [
      (1, "argon2i"),
      (2, "v=16"),
      (3, "m=8,t=1,p=1"),
      (3, "m=2097152,t=2,p=1"),
      (4, ""),
      (4, "00"),
      (4, parts[4].to_upper() + "AA"),
      (5, parts[5][:62].to_owned()),
      (5, parts[5] + "00"),
      (5, "g" + parts[5][1:].to_owned()),
    ] {
    let (at, value) = change
    let damaged = parts.copy()
    damaged[at] = value
    let text = damaged.join("$")
    assert_true(
      (Some(@passwords.PasswordVerifier::of_stored(text)) catch { _ => None })
      is None,
      msg=text,
    )
  }
}

///|
test "an unknown login does the same work and never agrees" {
  let quick = Quick::{ calls: Ref(0), available: true, }
  let ready = @passwords.ReadyHasher::probe(quick)
  guard (
      @passwords.TypedPassword::read(good),
      @passwords.TypedPassword::read("a synthetic probe password"),
    )
    is (Some(typed), Some(probe)) else {
    fail("expected passwords")
  }
  let stored = ready.enroll(
    @passwords.NewPassword(good, login=login("sam")),
    Bytes::make(16, b'\x02'),
  )
  quick.calls.val = 0
  ignore(ready.agrees(Some(stored), typed))
  assert_eq(quick.calls.val, 1)
  assert_false(ready.agrees(None, typed))
  assert_eq(quick.calls.val, 2)
  // Not even the password of the probe opens a login that does not exist.
  assert_false(ready.agrees(None, probe))
}

///|
test "a missing or wrong hash function never sets or checks a password" {
  let refused = (hasher : &@passwords.PasswordHasher) => {
    (Some(@passwords.ReadyHasher::probe(hasher)) catch { _ => None }) is None
  }
  let quick = Quick::{ calls: Ref(0), available: false, }
  assert_true(refused(quick))
  assert_true(refused(Wrong::{ }))
  quick.available = true
  let ready = @passwords.ReadyHasher::probe(quick)
  let password = @passwords.NewPassword(good, login=login("sam"))
  let salt = Bytes::make(16, b'\x02')
  let stored = ready.enroll(password, salt)
  guard @passwords.TypedPassword::read(good) is Some(typed) else {
    fail("expected a password")
  }
  assert_true(
    (Some(ready.enroll(password, b"short")) catch { _ => None }) is None,
  )
  quick.available = false
  assert_true((Some(ready.enroll(password, salt)) catch { _ => None }) is None)
  assert_true(
    (Some(ready.agrees(Some(stored), typed)) catch { _ => None }) is None,
  )
}

///|
test "diagnostics do not show a password or its verifier" {
  let ready = @passwords.ReadyHasher::probe(Quick::{
    calls: Ref(0),
    available: true,
  })
  let password = @passwords.NewPassword(good, login=login("sam"))
  assert_eq(@debug.to_string(password), "<new password>")
  assert_eq(
    @debug.to_string(@passwords.TypedPassword::read(good)),
    "Some(<password>)",
  )
  assert_eq(
    @debug.to_string(ready.enroll(password, Bytes::make(16, b'\x02'))),
    "<password verifier>",
  )
}

///|
fn wait(
  limits : @passwords.AttemptLimits,
  name : String,
  from : String,
  now : Int64,
) -> Int64 raise {
  let (login, client, now) = (login(name), client(from), at(now))
  try limits.begin(login, client, now~) catch {
    RetryAfter(ms) => ms
  } noraise {
    _ => 0L
  }
}

///|
test "each wrong password after the fifth makes the delay longer, up to a minute" {
  let mut limits = @passwords.AttemptLimits()
  for _ in 0..<5 {
    limits = limits.begin(login("lee"), client("1"), now=at(0L))
  }
  let mut now = 0L
  for delay in [1000L, 2000L, 4000L, 8000L, 16000L, 32000L, 60000L, 60000L] {
    assert_eq(wait(limits, "lee", "1", now), delay)
    assert_eq(wait(limits, "lee", "1", now + delay - 1L), 1L)
    now += delay
    limits = limits.begin(login("lee"), client("1"), now=at(now))
  }
  // The login waits for each client, and the client waits for each login.
  assert_eq(wait(limits, "lee", "2", now), 60000L)
  assert_eq(wait(limits, "nobody", "1", now), 60000L)
  // A different person on a different client does not wait.
  assert_eq(wait(limits, "sam", "2", now), 0L)
  // A correct password ends the delay, and a clock that moved back does too.
  let after = limits.succeed(login("lee"), client("1"))
  assert_eq(wait(after, "lee", "1", now), 0L)
  assert_eq(wait(limits, "lee", "1", now - 1L), 0L)
}

///|
test "the instance has a limit for all logins and clients together" {
  let digits = "123456789abcdef"
  let mut limits = @passwords.AttemptLimits()
  for i in 0..<60 {
    limits = limits.begin(
      login("user\{i}"),
      client(digits[i % 15:i % 15 + 1].to_owned()),
      now=at(1000L + i.to_int64() % 15L),
    )
  }
  assert_eq(wait(limits, "new", "0", 2000L), 59000L)
  assert_eq(wait(limits, "new", "0", 61000L), 0L)
}

///|
test "wrong passwords of one person do not keep out a client that signed in" {
  let mut limits = @passwords.AttemptLimits().succeed(login("lee"), client("2"))
  let mut now = 0L
  // One client tries the login each time that it can, for more than an hour.
  for _ in 0..<80 {
    now += 60000L
    limits = limits.begin(login("lee"), client("1"), now=at(now))
  }
  assert_eq(wait(limits, "lee", "3", now), 60000L)
  assert_eq(wait(limits, "lee", "2", now), 0L)
  // The client is known for that login only.
  limits = limits.begin(login("sam"), client("1"), now=at(now + 60000L))
  for _ in 0..<4 {
    limits = limits.begin(login("sam"), client("4"), now=at(now + 120000L))
  }
  assert_eq(wait(limits, "sam", "2", now + 120000L), 1000L)
  // Many new clients use the minute of the instance.
  now += 600000L
  for i in 0..<60 {
    limits = limits.begin(
      login("user\{i}"),
      @accounts.ClientId((1000 + i).to_string().repeat(16)),
      now=at(now),
    )
  }
  assert_eq(wait(limits, "lee", "3", now), 60000L)
  assert_eq(wait(limits, "lee", "2", now), 0L)
  // Its own wrong attempts still make it wait.
  for _ in 0..<5 {
    limits = limits.begin(login("lee"), client("2"), now=at(now))
  }
  assert_eq(wait(limits, "lee", "2", now), 1000L)
}

///|
test "the limits remember a fixed number of known clients" {
  let mut limits = @passwords.AttemptLimits().succeed(login("lee"), client("2"))
  fn known(limits : @passwords.AttemptLimits) -> Bool raise {
    let mut limits = limits
    for _ in 0..<5 {
      limits = limits.begin(login("lee"), client("1"), now=at(0L))
    }
    wait(limits, "lee", "2", 0L) == 0L
  }

  for i in 0..<1023 {
    limits = limits.succeed(login("user\{i}"), client("3"))
  }
  assert_true(known(limits))
  assert_false(known(limits.succeed(login("last"), client("3"))))
  // A new sign-in keeps the record for longer.
  let limits = limits.succeed(login("lee"), client("2"))
  assert_true(known(limits.succeed(login("last"), client("3"))))
}

///|
let openssl_stored : String = "$argon2id$v=19$m=19456,t=2,p=1$00070e151c232a31383f464d545b6269$3a6e04fc2b6e529c73ee7e30a6c104f2b94e15c54d1dda81f70b2db8334f530b"

///|
test "the limits forget the oldest login when there are too many" {
  let mut limits = @passwords.AttemptLimits()
  let mut now = 0L
  fn attempt(name : String, from : String) -> Unit raise {
    now += 60000L
    limits = limits.begin(login(name), client(from), now=at(now))
  }

  for _ in 0..<12 {
    attempt("lee", "1")
  }
  for i in 0..<1000 {
    attempt("user\{i}", "2")
  }
  attempt("lee", "3")
  assert_eq(wait(limits, "lee", "4", now), 60000L)
  for i in 0..<1024 {
    attempt("other\{i}", "2")
  }
  attempt("lee", "3")
  assert_eq(wait(limits, "lee", "4", now), 0L)
}

///|
/// The Argon2id example of RFC 9106, section 5.3. It uses the secret and the
/// associated data, which the server does not.
test "the library gives the published Argon2id result" {
  let tag = @argon2.key(
    Bytes::make(32, b'\x01'),
    Bytes::make(16, b'\x02'),
    secret=Bytes::make(8, b'\x03'),
    ad=Bytes::make(12, b'\x04'),
    kind=Argon2id,
    params={ memory: 32, passes: 3, lanes: 4, },
  )
  assert_true(
    tag ==
    b"\x0d\x64\x0d\xf5\x8d\x78\x76\x6c\x08\xc0\x37\xa3\x4a\x8b\x53\xc9\xd0\x1e\xf0\x45\x2d\x75\xb6\x5e\xb5\x25\x20\xe9\x6b\x01\xe6\x59",
  )
}
