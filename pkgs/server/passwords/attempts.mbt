// The limits of password attempts (design AUTH-1). Each attempt pays before its
// check, so many requests at the same time cannot pass together.

///|
/// The free attempts of a login or a client before a delay starts.
let free_attempts : Int32 = 5

///|
/// The longest delay. A wrong password of one person can delay another person
/// with the same login, so the delay has a limit.
let max_delay : Int64 = 60_000L

///|
/// The attempts of the whole instance in one minute.
let instance_attempts : Int32 = 60

///|
let minute : Int64 = 60_000L

///|
/// The most logins and clients with a record.
let max_records : Int32 = 1024

///|
/// One source of attempts. A login is here whether or not it exists.
#derive(Eq, Hash)
priv enum Source {
  Login(@accounts.LocalLogin)
  Client(@accounts.ClientId)
}

///|
/// The attempts of one source without a success. `last` is the time of the
/// last one.
priv struct Attempts {
  count : Int32
  last : @app.UnixMillis
}

///|
/// Raised when the caller must wait. It is the same for each login.
#derive(Eq, Debug)
pub(all) suberror AttemptError {
  /// The milliseconds to wait.
  RetryAfter(Int64)
}

///|
/// The attempts that the server remembers. A restart forgets them.
struct AttemptLimits {
  sources : Map[Source, Attempts]
  window : Attempts
}

///|
/// No attempts.
pub fn AttemptLimits::AttemptLimits() -> AttemptLimits {
  { sources: Map([]), window: { count: 0, last: @app.UnixMillis::zero(), }, }
}

///|
fn elapsed(since : @app.UnixMillis, now : @app.UnixMillis) -> Int64 {
  now.to_int64() - since.to_int64()
}

///|
/// The time that is left of `length`. The result is zero when the clock moved
/// back, because a person must not wait until the clock is right again.
fn remaining(
  since : @app.UnixMillis,
  length : Int64,
  now : @app.UnixMillis,
) -> Int64 {
  let passed = elapsed(since, now)
  if passed < 0L || passed >= length {
    0L
  } else {
    length - passed
  }
}

///|
/// The delay after the last attempt: 1 second after the free attempts, then
/// the double of it each time.
fn Attempts::delay(self : Attempts) -> Int64 {
  let extra = self.count - free_attempts
  if extra < 0 {
    0L
  } else if extra >= 6 {
    max_delay
  } else {
    1000L << extra
  }
}

///|
/// Record an attempt and permit it, or refuse it. A refused attempt does no
/// work and does not make the delay longer.
pub fn AttemptLimits::begin(
  self : AttemptLimits,
  login : @accounts.LocalLogin,
  client : @accounts.ClientId,
  now~ : @app.UnixMillis,
) -> AttemptLimits raise AttemptError {
  let keys = [Source::Login(login), Client(client)]
  let mut wait = if self.window.count >= instance_attempts {
    remaining(self.window.last, minute, now)
  } else {
    0L
  }
  for key in keys {
    if self.sources.get(key) is Some(found) {
      wait = @cmp.maximum(wait, remaining(found.last, found.delay(), now))
    }
  }
  guard wait == 0L else { raise RetryAfter(wait) }
  let sources = self.sources.copy()
  for key in keys {
    let count = sources.get(key).map(found => found.count).unwrap_or(0)
    // The newest record goes to the end of the map.
    sources.remove(key)
    sources[key] = { count: @cmp.minimum(count + 1, 1000), last: now, }
  }
  while sources.length() > max_records {
    guard sources.iter().head() is Some((oldest, _)) else { break }
    sources.remove(oldest)
  }
  let window : Attempts = if self.window.count == 0 ||
    remaining(self.window.last, minute, now) == 0L {
    { count: 1, last: now, }
  } else {
    { ..self.window, count: self.window.count + 1, }
  }
  { sources, window, }
}

///|
/// Forget the attempts of a login and its client after a correct password.
pub fn AttemptLimits::succeed(
  self : AttemptLimits,
  login : @accounts.LocalLogin,
  client : @accounts.ClientId,
) -> AttemptLimits {
  let sources = self.sources.copy()
  sources.remove(Source::Login(login))
  sources.remove(Client(client))
  { ..self, sources, }
}
