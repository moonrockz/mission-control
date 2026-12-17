// Which Account a request acts for, and what that Account can do (design
// SES-1). The package `access` owns the policy. This file finds the Account and
// asks the policy before a command reads or changes something.

///|
/// The one text for each request that the policy does not allow.
const NOT_PERMITTED : String = "You do not have permission to do this."

///|
/// Who sent a request, as its login shows. No part of a request can choose it.
priv enum Caller {
  /// A browser view or a desktop window.
  View(@core.ClientId)
  /// A program with the secret of the server, such as the command line.
  Program
  /// An agent of this server. Its own grant already limited the command, and it
  /// never uses the rights of a user.
  Agent
}

///|
/// A user whom the server accepted for one request.
priv struct Actor {
  account : @app.AccountId
  /// The view of the request. A program has none.
  client : @core.ClientId?
}

///|
/// Let a client that opened a trusted link act for the owner.
async fn App::open_launch(
  self : App,
  client : @core.ClientId,
) -> Unit raise Refusal {
  ignore(self.current_owner())
  self.sessions.clients.insert(client)
}

///|
/// True while the client has a session. Only its login proves who asks.
fn App::has_session(self : App, client : @core.ClientId) -> Bool {
  self.sessions.clients.contains(client)
}

///|
/// The user of a view or a program. An agent is not a user.
async fn App::actor(self : App, caller : Caller) -> Actor raise Refusal {
  let client = match caller {
    View(client) => Some(client)
    Program => None
    Agent => raise Refusal(NOT_PERMITTED)
  }
  // A client without a session does not make the server read the file.
  if client is Some(client) && !self.has_session(client) {
    raise Refusal(SIGNED_OUT)
  }
  { account: self.current_owner(), client, }
}

///|
/// True when the user of a request still has access. Ask before the work, before
/// a late effect and before a private reply. It reads no file, so there is no
/// wait between the question and the effect.
fn App::is_current(self : App, actor : Actor) -> Bool {
  match actor.client {
    Some(client) => self.has_session(client)
    None => true
  }
}

///|
/// Decide if the user can send this command. The text of the refusal does not
/// show which part of the request was wrong.
async fn App::permit(
  self : App,
  actor : Actor,
  command : String,
  request : Json,
) -> Unit raise Refusal {
  // Nobody can run a command that has no kind.
  let allowed = match @access.CommandAccess::of(command) {
    Some(kind) => self.allows(actor, kind.needs(actor.account, request))
    None => false
  }
  guard allowed else {
    self.record_diagnostic(
      source=RpcCommand,
      severity=Warn,
      name=command,
      summary=NOT_PERMITTED,
      ok=false,
    )
    raise Refusal(NOT_PERMITTED)
  }
}

///|
/// Ask the policy for each need. The policy gets only the projects that the
/// request names. It decides who can use a project, and the command itself says
/// if the project exists.
async fn App::allows(
  self : App,
  actor : Actor,
  needs : ReadOnlyArray[@access.Need],
) -> Bool raise Refusal {
  let owner = self.current_owner()
  let projects : Array[@app.ProjectId] = []
  for need in needs {
    if need is UseProject(project, _) {
      projects.push(project)
    }
  }
  let now = (self.now)()
  // A policy that nobody can read decides nothing.
  try {
    let policy = @access.InstancePolicy(owner, projects)
    for need in needs {
      guard policy.decide(actor.account, need, now~).allowed() else {
        return false
      }
    }
    !needs.is_empty()
  } catch {
    _ => false
  }
}
