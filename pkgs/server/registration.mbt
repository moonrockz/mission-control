///|
fn App::membership_lock(self : App, id : @app.ProjectId) -> @async.Mutex {
  if self.membership_locks.get(id) is Some(lock) {
    return lock
  }
  let lock = @async.Mutex()
  self.membership_locks[id] = lock
  lock
}

///|
async fn App::registered_observation(
  self : App,
  entry : @core.Entry,
  linked? : Array[@app.WorkspaceId],
) -> @core.Observation noraise {
  guard entry.anchor is Repository(backend~, store~, seen~) else {
    return answer(self.backends.observe(entry.anchor), self.machine)
  }
  guard backend == @app.BackendId::git() else {
    return NoAnswer(BackendNotKnown(backend))
  }
  match self.machine.look(store) {
    Folder => ()
    Failed(msg) => return NoAnswer(Failed(msg))
    TimedOut => return NoAnswer(TimedOut)
    File | Missing => return NoAnswer(StoreMissing)
  }
  if !same_store(entry) {
    return NoAnswer(
      Failed(
        "The Git repository has been replaced. Remove this project and add the replacement explicitly.",
      ),
    )
  }
  let gate = Gate(max_tools_at_a_time)
  @async.with_task_group(group => {
    let jobs = seen
      .items()
      .map(item => {
        group.spawn(() => {
          gate.answer(
            @core.inspect_registration(item.root, store),
            self.machine,
          )
        })
      })
    let results = []
    for job in jobs {
      let (checkout, is_linked) = job.wait()
      results.push(checkout)
      if is_linked && linked is Some(ids) {
        ids.push(@core.workspace_id_of(checkout.root))
      }
    }
    if !results.iter().any(row => row.folder == Present) &&
      answer(@core.check_registered_store(store), self.machine) is Some(reason) {
      return NoAnswer(reason)
    }
    Checkouts(ReadOnlyArray::from_array(results))
  }) catch {
    error => NoAnswer(Failed(reason_of(error)))
  }
}

///|
async fn App::resolve_launch_target(
  self : App,
  current : String,
) -> @app.WorkspaceRef? raise Refusal {
  let path = @core.FolderPath(current, self.folder.platform()) catch {
    _ => raise Refusal("Expected an absolute folder.")
  }
  guard self.projects.project_of_folder(path) is Some((entry, Some(workspace))) else {
    return None
  }
  let target : @app.WorkspaceRef = { project: entry.id, workspace, }
  let _ = self.resolve_workspace_root(target) catch { _ => return None }
  Some(target)
}

///|
fn registrations(entry : @core.Entry) -> @core.SeenWorkspaces raise Refusal {
  guard entry.anchor is Repository(seen~, ..) else {
    raise Refusal("Expected a repository.")
  }
  seen
}

///|
fn checkout_branch(c : @core.Checkout) -> String? {
  match c.position {
    OnLine(line~, ..) | Unborn(line~) => Some(line.to_string())
    _ => None
  }
}

///|
async fn App::read_workspace_choices(
  self : App,
  request : @app.ReadWorkspaceChoices,
) -> @app.WorkspaceChoices raise Refusal {
  let entry = self.entry_of(request.project)
  let seen = registrations(entry)
  let paths : Array[@app.WorkspaceChoice] = []
  let mut primary = None
  let mut branches : ReadOnlyArray[@app.LocalBranch] = []
  match request.source {
    Saved =>
      for item in seen.history() {
        paths.push({
          path: item.root.to_string(),
          opened: item.opened,
          branch: None,
          primary: false,
        })
      }
    Discover => {
      let store = require_git_store(entry)
      guard answer(self.backends.observe(entry.anchor), self.machine)
        is Checkouts(all) else {
        raise Refusal("Cannot discover checkouts.")
      }
      for c in all {
        let main = answer(@core.checkout_role(c.root, store), self.machine) ==
          Some(true)
        if main {
          primary = Some(@core.workspace_id_of(c.root))
        }
        if seen.find_root(c.root) is None && c.folder == Present {
          paths.push({
            path: c.root.to_string(),
            branch: checkout_branch(c),
            opened: None,
            primary: main,
          })
        }
      }
      guard answer(@core.local_branches(store), self.machine) is Some(refs) else {
        raise Refusal("Cannot list local branches.")
      }
      branches = refs.filter(b => {
        !all.iter().any(c => checkout_branch(c) == Some(b.name))
      })
    }
  }
  {
    revision: entry.membership_revision(),
    pending: seen.pending(),
    paths: ReadOnlyArray::from_array(paths),
    branches,
    primary,
  }
}

///|
async fn App::commit_membership(
  self : App,
  entry : @core.Entry,
  seen : @core.SeenWorkspaces,
  action : String,
  detail : String,
  workspace : @app.WorkspaceId?,
) -> @app.WorkspaceMutation raise Refusal {
  let seen = if action == "forget" || seen.items().is_empty() {
    seen
  } else {
    pin_store(entry.with_registrations(seen))
  }
  let updated = entry.with_registrations(seen)
  let linked = []
  let obs = self.registered_observation(updated, linked~)
  self.lock.acquire()
  defer self.lock.release()
  let current = self.entry_of(entry.id)
  guard current.membership_revision() == entry.membership_revision() else {
    raise Refusal("Workspace selection changed. Refresh and try again.")
  }
  let next = current.with_registrations(seen)
  let (_, domain, _) = next.reconcile(obs)
  let workspaces = membership_wire(next, domain, linked)
  if next != current {
    self.save(self.projects.replace_entry(next)) |> ignore

    self.publish_workspaces(entry.id, workspaces, force=true)
  }
  { project: entry.id, workspace, workspaces, action, detail, }
}

///|
async fn App::bind_root(
  self : App,
  entry : @core.Entry,
  path : String,
  expected : String?,
  tip : String?,
  origin : @core.RegistrationOrigin,
) -> @app.WorkspaceMutation raise Refusal {
  let store = require_git_store(entry)
  let folder = self.states.find_folder(path)
  guard answer(
      self.backends.locate(@core.ValidatedFolder::of_path(folder)),
      self.machine,
    )
    is Checkout(root~, store=actual, ..) &&
    store.same_folder(actual) else {
    raise Refusal("Select a checkout of this repository.")
  }
  let c = answer(@core.registered_checkout(root, store), self.machine)
  guard c.folder == Present &&
    (expected is None || checkout_branch(c) == expected) &&
    (
      tip is None ||
      (c.position is OnLine(revision~, ..) && Some(revision.to_string()) == tip)
    ) else {
    raise Refusal("The selected checkout changed. Refresh and try again.")
  }
  let seen = registrations(entry).remember(root, origin~)
  self.commit_membership(
    entry,
    seen,
    "bind",
    "Registered \{root.to_string()}.",
    Some(@core.workspace_id_of(root)),
  )
}

///|
async fn App::bind_workspace(
  self : App,
  request : @app.BindWorkspace,
) -> @app.WorkspaceMutation raise Refusal {
  let lock = self.membership_lock(request.project)
  lock.acquire()
  defer lock.release()
  self.bind_root(
    self.entry_of(request.project),
    request.path,
    request.branch,
    None,
    Added,
  )
}

///|
async fn App::bind_existing_branch(
  self : App,
  request : @app.BindExistingBranch,
) -> @app.WorkspaceMutation raise Refusal {
  let lock = self.membership_lock(request.project)
  lock.acquire()
  defer lock.release()
  let entry = self.entry_of(request.project)
  let store = require_git_store(entry)
  let path = @core.FolderPath(request.path, store.platform()) catch {
    _ => raise Refusal("Select an absolute destination.")
  }
  guard self.machine.look(path) is Missing &&
    answer(self.backends.observe(entry.anchor), self.machine) is Checkouts(all) &&
    !all.iter().any(c => checkout_branch(c) == Some(request.branch)) else {
    raise Refusal("Choose an unused destination and an available local branch.")
  }
  if answer(
      @core.git_bind_branch(store, path, request.branch, request.tip),
      self.machine,
    )
    is Refused(msg) {
    raise Refusal(msg)
  }
  self.bind_root(
    entry,
    request.path,
    Some(request.branch),
    Some(request.tip),
    Created,
  ) catch {
    Refusal(msg) =>
      raise Refusal(
        "Git created \{request.path}. Registration failed. Inspect and add the checkout. \{msg}",
      )
  }
}

///|
async fn App::confirm_workspaces(
  self : App,
  request : @app.ConfirmWorkspaces,
) -> @app.WorkspaceMutation raise Refusal {
  let lock = self.membership_lock(request.project)
  lock.acquire()
  defer lock.release()
  let entry = self.entry_of(request.project)
  let mut seen = registrations(entry)
  guard seen.pending() && entry.membership_revision() == request.revision else {
    raise Refusal("Saved choices changed. Refresh and try again.")
  }
  for path in request.paths {
    guard seen
      .history()
      .iter()
      .find_first(item => item.root.to_string() == path)
      is Some(item) else {
      raise Refusal("Invalid or repeated saved choice.")
    }
    seen = seen.remember(item.root, origin=Confirmed)
  }
  self.commit_membership(
    entry,
    seen.reviewed(),
    "confirm",
    "Saved workspace selection.",
    None,
  )
}

///|
async fn App::forget_workspace(
  self : App,
  request : @app.ForgetWorkspace,
) -> @app.WorkspaceMutation raise Refusal {
  let lock = self.membership_lock(request.workspace.project)
  lock.acquire()
  defer lock.release()
  let entry = self.entry_of(request.workspace.project)
  let seen = registrations(entry)
  guard entry.membership_revision() == request.revision &&
    seen.find_id(request.workspace.workspace) is Some(_) else {
    raise Refusal("Workspace selection changed. Refresh and try again.")
  }
  self.commit_membership(
    entry,
    seen.forget(request.workspace.workspace),
    "forget",
    "Forgot the registration. Files are unchanged.",
    None,
  )
}

///|
async fn save_registrations(
  path : String,
  before : @core.ProjectList,
  next : @core.ProjectList,
  platform : @core.Platform,
) -> Unit {
  let previous = Some(@fs.read_file(path).text()) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() => None
    err => raise err
  }
  if previous is Some(text) {
    guard @core.ProjectList::of_file_text(text, platform) == before else {
      fail("The project file changed outside the server.")
    }
    if @core.is_legacy_project_file(text) {
      let backup = path + ".v1"
      let existing = Some(@fs.read_file(backup).text()) catch {
        @os_error.OSError(_) as err if err.is_ENOENT() => None
        err => raise err
      }
      match existing {
        Some(saved) if saved != text =>
          fail("A different backup exists at \{backup}.")
        None => write_private(backup, text)
        _ => ()
      }
    }
  }
  let encoded = next.to_file_text()
  guard @core.ProjectList::of_file_text(encoded, platform) == next else {
    fail("Invalid registration set.")
  }
  write_private(path, encoded)
}

///|
fn membership_wire(
  entry : @core.Entry,
  domain : @core.DomainProjectWorkspaces,
  linked : Array[@app.WorkspaceId],
) -> @app.ProjectWorkspaces {
  let result = domain.to_wire()
  if entry.anchor is Repository(seen~, ..) && result is Populated(set) {
    Populated(
      set.with_registration(
        Some({
          revision: entry.membership_revision(),
          pending: seen.pending(),
          linked: ReadOnlyArray::from_array(linked),
        }),
      ),
    )
  } else {
    result
  }
}

///|
#cfg(target="native")
#borrow(path, output)
extern "C" fn directory_identity(
  path : Bytes,
  output : FixedArray[Byte],
) -> Int32 = "mission_control_store_identity"

///|
#cfg(target="native")
#warnings("-67")
async fn store_identity(store : @core.FolderPath) -> String? noraise {
  let bytes = FixedArray::make(16, b'\x00')
  guard directory_identity(@utf8.encode(store.to_string() + "\u{0}"), bytes) ==
    1 else {
    return None
  }
  Some("directory-" + @core.raw_byte_fingerprint(Bytes::from_array(bytes)))
}

///|
/// Wasm exposes timestamps but not directory IDs. Git may rewrite config
/// when renaming a branch and objects/info when repacking. Retain independent
/// evidence so either operation alone keeps the repository available.
#cfg(target="wasm")
async fn store_identity(store : @core.FolderPath) -> String? noraise {
  let stamps = []
  for
    path in [
      store.child("objects").child("info"),
      store.child("refs").child("tags"),
      store.child("config"),
    ] {
    let (seconds, nanos) = @fs.ctime(path.to_string()) catch {
      _ => {
        stamps.push("-")
        continue
      }
    }
    stamps.push("\{seconds}.\{nanos}")
  }
  if stamps.iter().all(s => s == "-") {
    None
  } else {
    Some("wasm:" + stamps.join(","))
  }
}

///|
fn matching_store(expected : String, actual : String) -> Bool {
  if expected == actual {
    return true
  }
  guard expected.has_prefix("wasm:") && actual.has_prefix("wasm:") else {
    return false
  }
  let old = expected[5:].split(",").collect()
  let current = actual[5:].split(",").collect()
  guard old.length() == 3 && current.length() == 3 else { return false }
  for i in 0..<3 {
    if old[i] != "-" && old[i] == current[i] {
      return true
    }
  }
  false
}

///|
async fn same_store(entry : @core.Entry) -> Bool noraise {
  guard entry.anchor is Repository(seen~, store~, ..) &&
    seen.store_identity() is Some(expected) else {
    return true
  }
  guard store_identity(store) is Some(actual) else { return false }
  matching_store(expected, actual)
}

///|
async fn pin_store(entry : @core.Entry) -> @core.SeenWorkspaces raise Refusal {
  guard entry.anchor is Repository(seen~, store~, ..) &&
    store_identity(store) is Some(identity) else {
    raise Refusal("Cannot verify the repository directory.")
  }
  if seen.store_identity() is Some(expected) &&
    !matching_store(expected, identity) {
    raise Refusal(
      "The repository has been replaced. Remove the old project and add the new one.",
    )
  }
  seen.with_store_identity(identity)
}
