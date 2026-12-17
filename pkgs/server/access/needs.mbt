// What a command needs before it can run for a signed-in user (design SES-1).
// The tool registry already gives the scope and the effect of each command, so
// this file adds only the exceptions. A new command without a place in the
// registry has no need here, and then nobody can run it.

///|
/// One exact permission on one exact resource of the instance.
#derive(Eq, Debug)
pub(all) enum Need {
  /// See the name and the version of the instance.
  Visit
  /// Use the profile, the methods and the links of this Account.
  UseAccount(@app.AccountId)
  /// Issue and withdraw invitations.
  ManageInvitations
  /// Change the sign-in methods of the instance and who can register.
  ManageRegistration
  /// Work on one project. The effect is a part of the permission, so a
  /// permission to read never permits a change.
  UseProject(@app.ProjectId, @app.ToolEffect)
  /// Use the computer of the operator, or what belongs to no one project. A
  /// shared instance gives this to nobody, also not to its administrator.
  Operate
}

///|
/// The kind of a command. The server adds the caller and the project.
#derive(Eq, Debug)
pub(all) enum CommandAccess {
  Visit
  /// Only the Account of the caller. The command takes no other Account.
  OwnAccount
  /// The project of the request.
  OneProject(@app.ToolEffect)
  /// `setup_access` decides for each request.
  Setup
  Operate
}

///|
/// The kind of a command, or `None` for a command that nobody classified.
pub fn CommandAccess::of(command : String) -> CommandAccess? {
  guard @app.find_tool_spec(command) is Some(spec) else { return None }
  Some(
    match (spec.scope, command) {
      (WorkspaceScoped | ProjectScoped, _) => OneProject(spec.effect)
      (InstanceScoped, "app_info") => Visit
      (InstanceScoped, "list_profiles") => OwnAccount
      (InstanceScoped, "guided_setup") => Setup
      (InstanceScoped, _) => Operate
    },
  )
}

///|
/// Everything that one request needs. The caller must have all of it.
///
/// A request that should name a project and does not, or that nobody can read,
/// needs the operator. So a mistake in a request never gives more access.
pub fn CommandAccess::needs(
  self : CommandAccess,
  caller : @app.AccountId,
  request : Json,
) -> ReadOnlyArray[Need] {
  match self {
    Visit => [Visit]
    OwnAccount => [UseAccount(caller)]
    Operate => [Operate]
    OneProject(effect) => {
      let projects = named_projects(request)
      if projects.is_empty() {
        [Operate]
      } else {
        projects.map(project => UseProject(project, effect))
      }
    }
    Setup => {
      let setup : @app.SetupRequest = @json.from_json(request) catch {
        _ => return [Operate]
      }
      let needs : Array[Need] = []
      for kind in setup_access(setup) {
        for need in kind.needs(caller, request) {
          needs.push(need)
        }
      }
      ReadOnlyArray::from_array(needs)
    }
  }
}

///|
/// Each project that a request names, at each depth. A feedback target names
/// one as `project:<identifier>`. A text inside a comment or a path is not a
/// project, because the whole text must be the identifier.
fn named_projects(request : Json) -> ReadOnlyArray[@app.ProjectId] {
  let found : Array[@app.ProjectId] = []
  fn visit(json : Json) -> Unit {
    match json {
      String(text) => {
        let id = text.strip_prefix("project:").map(id => id.to_owned())
        let project = @app.ProjectId(id.unwrap_or(text)) catch { _ => return }
        if !found.contains(project) {
          found.push(project)
        }
      }
      Array(items) => items.each(visit)
      Object(fields) => fields.each((_, value) => visit(value))
      _ => ()
    }
  }

  visit(request)
  ReadOnlyArray::from_array(found)
}

///|
/// The kinds of one setup request. The request needs all of them. The reply
/// shows the project and the folder that the request names, so a personal
/// action also needs the permission to read that project.
pub fn setup_access(
  request : @app.SetupRequest,
) -> ReadOnlyArray[CommandAccess] {
  let action = setup_action_access(request.action)
  if request.project is None && request.workspace is None {
    [action]
  } else {
    [action, OneProject(ReadOnly)]
  }
}

///|
/// An action on the directory changes what all users see. A verification or a
/// link through this command uses the GitHub CLI of the operator. A user links
/// GitHub through the private endpoint of the Account.
fn setup_action_access(action : @app.SetupAction) -> CommandAccess {
  match action {
    Status | Unlink(_) | Persona(_) | Skip(_) => OwnAccount
    VerifyGitHub
    | LinkNew(_)
    | ConfirmExisting(_)
    | LinkAccount(_)
    | Directory(_)
    | PreviewCreation(_)
    | CreateReviewed(_)
    | PreviewFactorySetup(_)
    | ApplyFactorySetup(_)
    | Register(_)
    | Product(_)
    | Record(_) => Operate
  }
}
