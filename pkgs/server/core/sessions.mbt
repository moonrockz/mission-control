///|
/// The name of the session cookie of one server, such as `mc_stable_3090`.
///
/// A browser sends a cookie to each port of the machine, so the name has the
/// instance and the port. Both parts have only characters that a cookie name
/// can have.
#derive(Eq, Debug)
struct CookieName {
  text : String
}

///|
/// Makes the cookie name of a server.
pub fn CookieName::CookieName(
  instance : @app.InstanceName,
  port : Port,
) -> CookieName {
  { text: "mc_\{instance.to_string()}_\{port.to_int()}", }
}

///|
#derive(Eq, Debug)
priv struct Session {
  token : Secret
  surface : @app.Surface
}

///|
/// The sessions that the server gave. A session is valid until the server ends.
#derive(Eq, Debug)
struct Sessions {
  sessions : Array[Session]
}

///|
/// No sessions.
pub fn Sessions::empty() -> Sessions {
  { sessions: [], }
}

///|
/// Adds a session with a new token.
pub fn Sessions::add(
  self : Sessions,
  token : Secret,
  surface : @app.Surface,
) -> Sessions {
  { sessions: [..self.sessions, { token, surface, }], }
}

///|
/// The kind of view of the session in a `Cookie` header, or `None` if the
/// header has no valid session.
///
/// The header is `name=value` pairs with `;` between them. Other cookies and
/// text that is not a pair are ignored. If the header has several cookies of
/// this name, each one is tried, and the first valid one wins.
pub fn Sessions::find(
  self : Sessions,
  name : CookieName,
  cookie_header : String?,
) -> @app.Surface? {
  guard cookie_header is Some(header) else { return None }
  let mut found = None
  // The loops compare each session, so the time does not tell which one
  // matches.
  for pair in header.split(";") {
    guard pair.trim(chars=" \t").split_once("=") is Some((key, value)) &&
      key == name.text else {
      continue
    }
    let text = value.to_owned()
    for session in self.sessions {
      if session.token.matches(text) && found is None {
        found = Some(session.surface)
      }
    }
  }
  found
}

///|
/// The value of the `Set-Cookie` header for a new session.
///
/// The cookie has no end time and no domain: the browser keeps it until the
/// browser closes, and sends it to `127.0.0.1` only. A script cannot read it,
/// and a request from another site does not have it.
pub fn set_cookie(name : CookieName, token : Secret) -> String {
  "\{name.text}=\{token.to_text()}; Path=/; HttpOnly; SameSite=Strict"
}

///|
pub extend CookieName with Eq::{not_equal, equal}

///|
pub extend CookieName with @debug.Debug::{to_repr}

///|
pub extend Sessions with Eq::{not_equal, equal}

///|
pub extend Sessions with @debug.Debug::{to_repr}
