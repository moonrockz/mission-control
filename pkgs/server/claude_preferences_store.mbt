///|
/// The label is safe to display. The private key also distinguishes WSL
/// distributions, whose names may contain personal information.
priv struct ClaudePreferenceHost {
  label : String
  key : String
}

///|
fn ClaudePreferenceHost::ClaudePreferenceHost(
  label : String,
  env : @core.HostEnv,
) -> ClaudePreferenceHost raise Refusal {
  match label {
    "Windows" | "Linux" | "macOS" => { label, key: label, }
    "WSL" => {
      guard env.env_vars.iter().find_first(pair => pair.0 == "WSL_DISTRO_NAME")
        is Some((_, distro)) &&
        !distro.trim().is_empty() else {
        raise Refusal(
          "Restart the server in the intended WSL distribution with WSL_DISTRO_NAME set, or continue manually.",
        )
      }
      { label, key: "WSL/" + distro, }
    }
    _ =>
      raise Refusal(
        "Cannot identify the provider host. Check the server environment or continue manually.",
      )
  }
}

///|
/// Derive the three built-in profile IDs from immutable server identity.
/// An unset installation only has a local compare-and-swap token.
priv struct ClaudePreferenceScope {
  digest : String
  durable : Bool
}

///|
fn ClaudePreferenceScope::ClaudePreferenceScope(
  setup : StoredSetup,
  host : ClaudePreferenceHost,
  folder : @core.InstanceFolder,
) -> ClaudePreferenceScope {
  let owner = match setup.account_id {
    Some(id) => "account/" + id.to_string()
    None => "unconfigured/" + folder.path()
  }
  let key : Json = ["claude", Json::string(owner), Json::string(host.key)]
  {
    digest: intake_hash(key.stringify()),
    durable: setup.account_id is Some(_),
  }
}

///|
fn ClaudePreferenceScope::filename(self : ClaudePreferenceScope) -> String {
  "claude-preferences-" + self.digest + ".json"
}

///|
fn ClaudePreferenceScope::profile_id(
  self : ClaudePreferenceScope,
  choice : @app.ClaudeMethod,
) -> String {
  intake_hash(self.digest + ToJson::to_json(choice).stringify())
}

///|
/// A profile reference cannot supply a method or host of its own. Resolve it
/// against this account's built-ins. Persist only a hash of the Bedrock route.
#derive(ToJson, FromJson)
priv struct ClaudeProfileRef {
  id : String
  route : String?
}

///|
fn ClaudePreferenceScope::resolve(
  self : ClaudePreferenceScope,
  profile : ClaudeProfileRef?,
  account~ : Bool = false,
) -> @app.ClaudeMethod? raise Refusal {
  guard profile is Some(saved) else { return None }
  if saved.route is Some(binding) {
    check_claude_digest(binding)
  }
  for choice in [@app.ClaudeMethod::ApiKey, Subscription, ExistingConnection] {
    if saved.id == self.profile_id(choice) &&
      (if choice is ExistingConnection {
        account || saved.route is Some(_)
      } else {
        saved.route is None
      }) {
      return Some(choice)
    }
  }
  raise Refusal(
    "The selected Claude Code profile is missing. Review the account and host in Settings.",
  )
}

///|
/// Clearing a choice retains the generation. A switch back never restores
/// an earlier approval. No diagnostic, environment or account name is durable.
#derive(ToJson, FromJson)
priv struct ClaudePreferenceFile {
  owner : String
  generation : String
  account : ClaudeProfileRef?
  assist : ClaudeProfileRef?
}

///|
fn ClaudePreferenceFile::revision(
  self : ClaudePreferenceFile,
  binding : String?,
) -> String {
  intake_hash(ToJson::to_json(self).stringify() + binding.unwrap_or(""))
}

///|
priv struct ClaudePreferenceState {
  scope : ClaudePreferenceScope
  file : ClaudePreferenceFile
  account_default : @app.ClaudeMethod?
  override_method : @app.ClaudeMethod?
}

///|
fn ClaudePreferenceState::ClaudePreferenceState(
  scope : ClaudePreferenceScope,
  file : ClaudePreferenceFile,
) -> ClaudePreferenceState raise Refusal {
  {
    scope,
    file,
    account_default: scope.resolve(file.account, account=true),
    override_method: scope.resolve(file.assist),
  }
}

///|
fn ClaudePreferenceState::account_profile_id(
  self : ClaudePreferenceState,
) -> String? {
  if self.scope.durable {
    Some(
      self.scope.profile_id(self.account_default.unwrap_or(ExistingConnection)),
    )
  } else {
    None
  }
}

///|
let claude_storage_error : Refusal = Refusal(
  "Check the private instance files. Keep them outside all workspaces and Git repositories.",
)

///|
fn check_claude_digest(raw : String) -> Unit raise Refusal {
  guard raw.length() == 64 &&
    raw.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    raise claude_storage_error
  }
}

///|
async fn claude_regular_file(path : String) -> Bool {
  let kind = @fs.kind(path, follow_symlink=false) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() => return false
    err => raise err
  }
  guard kind is Regular else { fail("Invalid private file") }
  true
}

///|
async fn ClaudePreferenceScope::read(
  self : ClaudePreferenceScope,
  folder : @core.InstanceFolder,
) -> ClaudePreferenceState raise Refusal {
  let path = folder.file(self.filename())
  let record : ClaudePreferenceFile = try {
    if !self.durable || !claude_regular_file(path) {
      { owner: self.digest, generation: "", account: None, assist: None, }
    } else {
      let file = @fs.open(path, mode=ReadOnly)
      defer file.close()
      guard read_handle_limited(file, 1024L) is ReadBytes(bytes) else {
        fail("Unreadable preference")
      }
      let json = @json.parse(@utf8.decode(bytes), reject_duplicate_keys=true)
      let saved : ClaudePreferenceFile = @json.from_json(json)
      check_claude_digest(saved.generation)
      guard saved.owner == self.digest && json == ToJson::to_json(saved) else {
        fail("Invalid preference")
      }
      saved
    }
  } catch {
    _ => raise claude_storage_error
  }
  ClaudePreferenceState(self, record)
}

///|
async fn App::claude_owner(
  self : App,
  ordinary~ : Bool = false,
) -> StoredSetup raise Refusal {
  try {
    let path = self.folder.file("setup.json")
    let present = claude_regular_file(path)
    if ordinary && !present {
      return {
        account_id: None,
        data: @app.SetupData::empty(),
        history: [],
        entries: [],
      }
    }
    self.check_work_store()
    read_stored_setup(path)
  } catch {
    _ => raise claude_storage_error
  }
}

///|
/// Ordinary sessions inherit the original launcher without using Assist
/// discovery. A legacy installation needs neither an account nor a WSL name.
async fn App::claude_account_profile(
  self : App,
) -> (@app.ClaudeMethod?, String?) raise Refusal {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let setup = self.claude_owner(ordinary=true)
  if setup.account_id is None {
    return (None, None)
  }
  let host = ClaudePreferenceHost(self.assist_host_label(), self.host_env)
  let state = ClaudePreferenceScope(setup, host, self.folder).read(self.folder)
  if state.file.account is Some({ route: Some(saved), .. }) {
    guard self.claude_existing_route() is Ok(current) &&
      current.shared &&
      current.binding == saved else {
      raise Refusal(
        "The saved Bedrock route changed. Check the account default in Claude Code settings before starting a session.",
      )
    }
  }
  (state.account_default, state.account_profile_id())
}

///|
async fn App::claude_account_default(
  self : App,
  snapshot? : ClaudePreferenceState,
) -> @app.ClaudeMethod? raise Refusal {
  match snapshot {
    Some(state) => state.account_default
    None => self.claude_account_profile().0
  }
}

///|
/// Keep both layers and setup under one configuration lock. The executable
/// probe runs after the lock is released. Only deliberate saves create an account.
async fn App::claude_preference_record(
  self : App,
  host : ClaudePreferenceHost,
  action : @app.ClaudePreferenceAction,
) -> (ClaudePreferenceState, Result[ClaudeBedrock, String]) raise Refusal {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let stored = self.claude_owner()
  let current = ClaudePreferenceScope(stored, host, self.folder).read(
    self.folder,
  )
  let route = self.claude_existing_route()
  let (choice, expected) = match action {
    ReadPreferences | CheckAccount | CheckMethod(_) => return (current, route)
    SaveMethod(choice, revision) | SaveDefault(choice, revision) =>
      (Some(choice), revision)
    ClearMethod(revision) | ResetDefault(revision) => (None, revision)
  }
  guard expected == current.file.revision(claude_binding(route)) else {
    raise Refusal(
      "The Claude Code preference or connection changed. Reload settings and review your choice again.",
    )
  }
  if choice is None && stored.account_id is None {
    return (current, route)
  }
  let selected = match (choice, route) {
    (Some(ExistingConnection), _) if action is SaveDefault(_, _) =>
      match route {
        Ok(value) if value.shared => Some(value.binding)
        _ => None
      }
    (Some(ExistingConnection), Err(reason)) => raise Refusal(reason)
    (Some(ExistingConnection), Ok(value)) => Some(value.binding)
    _ => None
  }
  guard (self.random)(32) is Some(bytes) && bytes.length() == 32 else {
    raise Refusal(
      "Cannot create a private preference revision. Retry the save.",
    )
  }
  let setup = match stored.account_id {
    Some(_) => stored
    None => self.save_setup(stored, { ..stored.data, version: 2, }, None)
  }
  let scope = ClaudePreferenceScope(setup, host, self.folder)
  let profile : ClaudeProfileRef? = choice.map(value => {
    id: scope.profile_id(value),
    route: selected,
  })
  let (account, assist) = match action {
    SaveDefault(_, _) | ResetDefault(_) => (profile, current.file.assist)
    _ => (current.file.account, profile)
  }
  let next : ClaudePreferenceFile = {
    owner: scope.digest,
    generation: intake_hash(expected + @runs.sha256_hex(bytes)),
    account,
    assist,
  }
  let state = ClaudePreferenceState(scope, next)
  try {
    self.check_work_store()
    write_private(
      self.folder.file(scope.filename()),
      ToJson::to_json(next).stringify(),
    )
  } catch {
    _ => raise claude_storage_error
  }
  (state, route)
}
