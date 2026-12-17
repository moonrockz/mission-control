// The user sessions of one run of the server (design SES-1). `session.mbt`
// says whether a session agrees with the records. This file adds the one
// session of each client and the time limits. It reads no clock, and a restart
// forgets everything here.

///|
/// The longest time between two actions of a signed-in person.
pub let session_idle_limit : Int64 = 1_800_000L

///|
/// The longest time after the proof, also for a person who stays active.
pub let session_total_limit : Int64 = 43_200_000L

///|
/// A clock that moves back by more than this ends the explicit sign-ins,
/// because their age is not known any more. Smaller corrections are usual.
let clock_correction : Int64 = 60_000L

///|
/// Why a request uses a session.
#derive(Eq, Debug)
pub(all) enum SessionUse {
  /// A person did something. This starts the idle time again.
  Person
  /// A poll, a push or delayed work. It never keeps a session alive.
  Background
}

///|
priv struct LiveSession {
  session : UserSession
  opened : @app.UnixMillis
  /// The last action of the person.
  used : @app.UnixMillis
}

///|
struct UserSessions {
  live : ReadOnlyArray[LiveSession]
  /// The latest time that the store saw.
  latest : @app.UnixMillis
}

///|
/// No sessions.
pub fn UserSessions::UserSessions() -> UserSessions {
  { live: [], latest: @app.UnixMillis::zero(), }
}

///|
/// True when the clock does not end the session. The trusted local launch has
/// no time limit, because the person gave no proof that can become old.
fn UserSessions::in_time(
  self : UserSessions,
  live : LiveSession,
  now : @app.UnixMillis,
) -> Bool {
  guard live.session.how is Proven(_, _) else { return true }
  let now = now.to_int64()
  now >= self.latest.to_int64() - clock_correction &&
  now - live.used.to_int64() < session_idle_limit &&
  now - live.opened.to_int64() < session_total_limit
}

///|
/// The latest time after a step. A clock that went back too far ended each
/// explicit sign-in, so the time starts again there. Many small steps back
/// count together, because the earlier time stays.
fn UserSessions::seen(
  self : UserSessions,
  now : @app.UnixMillis,
) -> @app.UnixMillis {
  if now.to_int64() < self.latest.to_int64() - clock_correction {
    now
  } else {
    later(self.latest, now)
  }
}

///|
fn later(a : @app.UnixMillis, b : @app.UnixMillis) -> @app.UnixMillis {
  if a.to_int64() < b.to_int64() {
    b
  } else {
    a
  }
}

///|
fn UserSession::agrees(self : UserSession, instance : Instance) -> Bool {
  try instance.caller(self, client=self.client, server=self.server) catch {
    SessionEnded => false
  } noraise {
    _ => true
  }
}

///|
/// Keep the new session of a client, and end its earlier one. The two can
/// belong to different users. The second value names the other clients whose
/// session the clock ended, as in `settle`.
pub fn UserSessions::open(
  self : UserSessions,
  session : UserSession,
  now~ : @app.UnixMillis,
) -> (UserSessions, ReadOnlyArray[ClientId]) {
  let others = self.live.filter(old => old.session.client != session.client)
  let live = others.filter(old => self.in_time(old, now))
  (
    {
      live: ReadOnlyArray::from_array(
        [..live, { session, opened: now, used: now, }],
      ),
      latest: self.seen(now),
    },
    others.filter(old => !self.in_time(old, now)).map(old => old.session.client),
  )
}

///|
/// End the session of a client that signs out or is gone.
pub fn UserSessions::sign_out(
  self : UserSessions,
  client : ClientId,
) -> UserSessions {
  { ..self, live: self.live.filter(old => old.session.client != client), }
}

///|
/// The session of a client at the start of its request. Work that continues
/// later keeps this value and does not ask again.
pub fn UserSessions::of(
  self : UserSessions,
  client : ClientId,
) -> UserSessionId? {
  self.live
  .iter()
  .find_first(l => l.session.client == client)
  .map(l => l.session.id)
}

///|
/// True while the client holds the session of a trusted local launch. Such a
/// client belongs to the owner of a personal instance, who sees each event.
pub fn UserSessions::is_launch(self : UserSessions, client : ClientId) -> Bool {
  self.live
  .iter()
  .any(l => l.session.client == client && l.session.how is Launch)
}

///|
/// The Account that a request acts for now. `id` is the session in which the
/// request or the delayed work started, so the work of one user cannot
/// continue as the next user of the same client.
pub fn UserSessions::caller(
  self : UserSessions,
  instance : Instance,
  id : UserSessionId,
  client~ : ClientId,
  server~ : ServerRunId,
  by~ : SessionUse,
  now~ : @app.UnixMillis,
) -> (UserSessions, @app.AccountId) raise SessionError {
  guard self.live.iter().find_first(l => l.session.id == id) is Some(found) &&
    self.in_time(found, now) else {
    raise SessionEnded
  }
  let account = instance.caller(found.session, client~, server~)
  let latest = later(self.latest, now)
  guard by is Person else { return ({ ..self, latest, }, account) }
  let live = self.live.map(l => {
    if l.session.id == id {
      { ..l, used: later(l.used, now), }
    } else {
      l
    }
  })
  ({ live, latest, }, account)
}

///|
/// Remove each session that the records or the clock ended. The second value
/// names their clients, so that the server can stop what they still receive.
pub fn UserSessions::settle(
  self : UserSessions,
  instance : Instance,
  now~ : @app.UnixMillis,
) -> (UserSessions, ReadOnlyArray[ClientId]) {
  let ends = (l : LiveSession) => {
    !(self.in_time(l, now) && l.session.agrees(instance))
  }
  (
    { live: self.live.filter(l => !ends(l)), latest: self.seen(now), },
    self.live.filter(ends).map(l => l.session.client),
  )
}
