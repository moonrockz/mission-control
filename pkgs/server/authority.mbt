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
  View(@accounts.ClientId)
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
  /// The session at the start of the request. A program has none.
  session : (@accounts.ClientId, @accounts.UserSessionId)?
}

///|
/// Give the owner a session on a client that opened a trusted link.
async fn App::open_launch(
  self : App,
  client : @accounts.ClientId,
) -> Unit raise Refusal {
  let instance = self.current_instance()
  let text = self.new_private_id()
  let server = self.server_run()
  let session = instance.open_launch(
    client,
    @accounts.UserSessionId(text),
    server~,
  ) catch {
    _ => raise Refusal(SIGNED_OUT)
  }
  self.admit(session)
}

///|
/// True while the client has a session. Only its login proves who asks.
fn App::has_session(self : App, client : @accounts.ClientId) -> Bool {
  self.sessions.live.of(client) is Some(_)
}

///|
/// True when a client can get the events of the server. The events have no kind
/// yet, so only the owner of a personal instance gets them.
fn App::sees_events(self : App, client : @accounts.ClientId) -> Bool {
  self.sessions.live.is_launch(client)
}

///|
/// The user of a view or a program. An agent is not a user.
async fn App::actor(self : App, caller : Caller) -> Actor raise Refusal {
  match caller {
    View(client) => {
      guard self.sessions.live.of(client) is Some(id) else {
        raise Refusal(SIGNED_OUT)
      }
      // The server cannot tell an action from a poll, so no request keeps a
      // session alive. A trusted launch has no time limit.
      let account = self.session_account(client, id, by=Background)
      { account, session: Some((client, id)), }
    }
    Program => {
      let instance = self.current_instance()
      let account = instance.launch_account() catch {
        _ => raise Refusal(SIGNED_OUT)
      }
      { account, session: None, }
    }
    Agent => raise Refusal(NOT_PERMITTED)
  }
}

///|
/// True when the user of a request still has access. Ask before a late effect
/// and before a private reply. It reads no file, so there is no wait between
/// the question and the effect. It does not ask the policy again.
fn App::is_current(self : App, actor : Actor) -> Bool {
  match actor.session {
    Some((client, id)) => self.sessions.live.of(client) == Some(id)
    None =>
      self.sessions.records is Some(instance) &&
      instance.access() is PersonalLaunch &&
      instance.owner() == actor.account
  }
}

///|
/// Decide if the user can send this command, from the latest records. The text
/// of the refusal does not show which part of the request was wrong.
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
  let instance = self.current_instance()
  let projects : Array[@app.ProjectId] = []
  for need in needs {
    if need is UseProject(project, _) {
      projects.push(project)
    }
  }
  let now = (self.now)()
  // A policy that nobody can read decides nothing.
  try {
    let policy = @access.InstancePolicy(instance, projects)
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
