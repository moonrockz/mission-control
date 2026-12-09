// The profiles of the person who uses this computer (design ACC-1). A profile
// is a placeholder of an account. Each source reads one identity that the
// computer already has, and no source reads a secret.

///|
/// One source of a profile. A source that fails, or that has no identity,
/// gives no profile.
pub(open) trait ProfileSource {
  fn profile(Self) -> Inquiry[@app.Profile?]
}

///|
/// The login of the active account of the GitHub source for `github.com`, on
/// the port `GitHubSource`. The tool runs in `folder`.
pub(all) struct GitHubProfileSource {
  github : &GitHubSource
  folder : FolderPath
}

///|
pub impl ProfileSource for GitHubProfileSource with fn profile(self) {
  self.github
  .active_login(self.folder)
  .map(login => {
    guard login is Ok(login) else { return None }
    let text = login.to_string()
    Some(
      @app.Profile::Profile(
        id=@app.ProfileId::of(GitHub, text),
        display_name=text,
        detail=None,
        source=GitHub,
      ),
    ) catch {
      _ => None
    }
  })
}

///|
/// The global Git identity: `user.name`, with `user.email` as its detail.
/// Git runs in `folder`.
pub(all) struct GitProfileSource {
  folder : FolderPath
}

///|
/// The value of a global Git setting, or `None` when Git has no value or
/// fails.
fn global_git_setting(folder : FolderPath, name : String) -> Inquiry[String?] {
  let call : ToolCall = {
    program: ToolName::git(),
    args: ["config", "--global", "--get", name],
    cwd: folder,
  }
  Run(call, answer => {
    match answer {
      Exited(code=0, stdout~, ..) => {
        let value = stdout.trim().to_owned()
        Done(if value.is_empty() { None } else { Some(value) })
      }
      _ => Done(None)
    }
  })
}

///|
pub impl ProfileSource for GitProfileSource with fn profile(self) {
  global_git_setting(self.folder, "user.name").then(name => {
    guard name is Some(name) else { return Done(None) }
    global_git_setting(self.folder, "user.email").map(email => {
      let identity = email.unwrap_or(name)
      Some(
        @app.Profile::Profile(
          id=@app.ProfileId::of(Git, identity),
          display_name=name,
          detail=email,
          source=Git,
        ),
      ) catch {
        _ => None
      }
    })
  })
}

///|
/// The user of the operating system. The shell reads the name from the
/// environment with `local_user` and gives it here.
pub(all) struct LocalProfileSource {
  user : String?
}

///|
pub impl ProfileSource for LocalProfileSource with fn profile(self) {
  guard self.user is Some(user) else { return Done(None) }
  Done(
    Some(
      @app.Profile::Profile(
        id=@app.ProfileId::of(Local, user),
        display_name=user,
        detail=None,
        source=Local,
      ),
    ),
  ) catch {
    _ => Done(None)
  }
}

///|
/// The name of the user of the operating system from the environment: the
/// variable `USERNAME` on Windows, where the names of variables have no case,
/// and `USER` on Linux and macOS. An empty value is no name.
pub fn local_user(
  platform : Platform,
  env : ArrayView[(String, String)],
) -> String? {
  let found = match platform {
    Windows => env.iter().find_first(pair => pair.0.to_upper() == "USERNAME")
    Linux | MacOs => env.iter().find_first(pair => pair.0 == "USER")
  }
  guard found is Some((_, value)) else { return None }
  let value = value.trim().to_owned()
  if value.is_empty() {
    None
  } else {
    Some(value)
  }
}

///|
/// The rank of a source for the default profile: `GitHub`, then `Git`, then
/// `Local`.
fn default_rank(kind : @app.ProfileKind) -> Int32 {
  match kind {
    GitHub => 0
    Git => 1
    Local => 2
  }
}

///|
/// The reply of `list_profiles` from the answers of the sources. The default
/// is the `GitHub` profile, or the `Git` profile, or the `Local` profile.
pub fn fold_profiles(found : ArrayView[@app.Profile?]) -> @app.Profiles {
  let profiles : Array[@app.Profile] = []
  for profile in found {
    if profile is Some(profile) &&
      !profiles.iter().any(other => other.id == profile.id) {
      profiles.push(profile)
    }
  }
  let mut default : @app.Profile? = None
  for profile in profiles {
    match default {
      Some(current) if default_rank(current.source) <=
        default_rank(profile.source) => ()
      _ => default = Some(profile)
    }
  }
  // Each ID is different and the default is one of the profiles.
  @app.Profiles::Profiles(
    ReadOnlyArray::from_array(profiles),
    default=default.map(profile => profile.id),
  ) catch {
    _ => @app.Profiles::none()
  }
}

///|
pub extend GitHubProfileSource with ProfileSource::{profile}

///|
pub extend GitProfileSource with ProfileSource::{profile}

///|
pub extend LocalProfileSource with ProfileSource::{profile}
