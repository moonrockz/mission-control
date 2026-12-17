///|
/// Resolve the instance, including a platform alias such as /var on macOS.
/// Never follow a redirect of the managed child directory.
async fn repository_area(
  area : @core.FolderPath,
) -> @core.FolderPath raise Refusal {
  guard area.parent() is Some(parent) else {
    raise Refusal("Missing instance folder.")
  }
  let resolved = real_path(parent) catch {
    _ => raise Refusal("Cannot resolve the instance folder.")
  }
  resolved.child(area.name())
}

///|
fn App::is_demo(self : App, id : @app.ProjectId) -> Bool {
  let entry = self.projects.entry(id) catch { _ => return false }
  self.demo_area.contains(entry.check_folder())
}

///|
priv enum RepositoryOperation {
  CreateStarter
  CreateDemo
  Configure(@app.WorkspaceRef?)
  Reset(@app.ProjectId)
  Exit(@app.ProjectId)
}

///|
priv struct RepositoryDestination {
  root : @core.FolderPath
  operation : RepositoryOperation
  origin : @core.FolderPath?
}

///|
async fn repository_kind(
  path : @core.FolderPath,
) -> @fs.FileKind? raise Refusal {
  Some(@fs.kind(path.to_string(), follow_symlink=false)) catch {
    @os_error.OSError(_) as error if error.is_ENOENT() => None
    _ =>
      raise Refusal(
        "Cannot inspect " + path.to_string() + ". Check permissions.",
      )
  }
}

///|
fn require_local_setup_path(path : @core.FolderPath) -> Unit raise Refusal {
  if path.volume() is Share(..) {
    raise Refusal(
      "Choose a local repository. Network shares are unavailable for setup.",
    )
  }
}

///|
async fn setup_identity(root : @core.FolderPath) -> String raise Refusal {
  guard repository_kind(root) is Some(Directory) &&
    (real_path(root) catch { _ => raise Refusal("Cannot resolve repository.") }).same_folder(
      root,
    ) else {
    raise Refusal("Repository location changed.")
  }
  setup_directory_id(root)
}

///|
#cfg(target="native")
async fn setup_directory_id(root : @core.FolderPath) -> String raise Refusal {
  guard store_identity(root) is Some(id) else {
    raise Refusal("Cannot identify repository folder.")
  }
  id
}

///|
#cfg(target="wasm")
async fn setup_directory_id(root : @core.FolderPath) -> String raise Refusal {
  let (s, ns) = @fs.ctime(root.to_string()) catch {
    _ => raise Refusal("Cannot identify repository folder.")
  }
  s.to_string() + "." + ns.to_string()
}

///|
async fn App::setup_root(
  self : App,
  id : @app.ProjectId,
  requested : @app.WorkspaceId?,
) -> @core.FolderPath raise Refusal {
  let entry = self.entry_of(id)
  require_local_setup_path(entry.check_folder())
  let roots = entry.known_roots()
  let root = match requested {
    Some(ws) => roots.iter().find_first(r => @core.workspace_id_of(r) == ws)
    None if roots is [one] => Some(one)
    None => None
  }
  guard root is Some(path) else {
    raise Refusal("Select a workspace for this project.")
  }
  require_local_setup_path(path)
  self.require_setup_access(path, Read)
  guard same_store(entry) else {
    raise Refusal("The registered repository has changed.")
  }
  ignore(setup_identity(path))
  if entry.anchor is Repository(store~, ..) {
    verify_setup_checkout(path, store)
  }
  path
}

///|
fn App::receipt_path(self : App, root : @core.FolderPath) -> String {
  self.folder.file(
    "demo-" + @runs.sha256_hex(@utf8.encode(root.canonical_key())) + ".json",
  )
}

///|
#derive(ToJson, FromJson)
priv struct DemoReceipt {
  project : @app.ProjectId
  store : String
}

///|
fn App::demo_proof(
  self : App,
  root : @core.FolderPath,
) -> @core.FolderPath raise Refusal {
  @core.FolderPath(self.receipt_path(root), self.folder.platform()) catch {
    _ => raise Refusal("Cannot verify demo location.")
  }
}

///|
fn App::require_setup_access(
  self : App,
  root : @core.FolderPath,
  permission : @core.WorkspacePermission,
) -> Unit raise Refusal {
  let name = @core.default_workspace_name(root).to_string()
  let keys = [
    name,
    root.canonical_key(),
    @core.workspace_id_of(root).to_string(),
  ]
  if self.projects.project_of_folder(root) is Some((entry, _)) {
    keys.push(entry.title.to_string())
    keys.push(entry.id.to_string())
  }
  if self.workspace_access_policy.val.check(name, keys[:], permission)
    is Denied(reason~, ..) {
    raise Refusal(reason)
  }
}

///|
async fn App::verified_demo(
  self : App,
  id : @app.ProjectId,
) -> @core.FolderPath raise Refusal {
  guard self.is_demo(id) else {
    raise Refusal("Select a managed demo repository.")
  }
  let root = self.setup_root(id, None)
  guard root.parent() is Some(parent) &&
    parent.same_folder(self.demo_area) &&
    repository_kind(parent) is Some(Directory) &&
    repository_kind(root) is Some(Directory) &&
    repository_kind(root.child(".git")) is Some(Directory) else {
    raise Refusal("The demo location has changed.")
  }
  self.require_setup_access(root, Read)
  self.require_setup_access(root, Write)
  let proof = self.demo_proof(root)
  let bytes = read_regular_file_bytes_capped(proof, 1024L) catch { _ => None }
  let receipt : DemoReceipt? = try {
    match bytes {
      Some(data) =>
        Some(
          @json.from_json(
            @json.parse(@utf8.decode(data), reject_duplicate_keys=true),
          ),
        )
      None => None
    }
  } catch {
    _ => None
  }
  guard receipt is Some(record) &&
    record.project == id &&
    self.entry_of(id).anchor is Repository(seen~, ..) &&
    seen.store_identity() is Some(identity) &&
    matching_store(record.store, identity) else {
    raise Refusal("Cannot verify this demo. All files have been kept.")
  }
  root
}

///|
async fn App::next_demo(
  self : App,
  name : String,
) -> @core.FolderPath raise Refusal {
  let area = self.demo_area
  guard repository_kind(area) is (None | Some(Directory)) else {
    raise Refusal("The demo directory is unavailable.")
  }
  for i in 1..<10000 {
    let candidate = area.child(
      if i == 1 {
        name
      } else {
        name + "-" + i.to_string()
      },
    )
    if repository_kind(candidate) is None &&
      repository_kind(self.demo_proof(candidate)) is None {
      return candidate
    }
  }
  raise Refusal("Choose a different demo name.")
}

///|
async fn App::repository_destination(
  self : App,
  target : @app.RepositoryTarget,
) -> RepositoryDestination raise Refusal {
  require_local_setup_path(self.folder.demos())
  match target {
    Starter(raw) | Demo(raw) => {
      let name = @core.RepositoryName(raw) catch {
        _ =>
          raise Refusal(
            "Use 1–64 letters, digits, dots, dashes or underscores. Start with a letter, digit or underscore and avoid reserved names.",
          )
      }
      let demo = target is Demo(_)
      let area = if demo {
        self.demo_area
      } else {
        repository_area(self.folder.starters())
      }
      guard repository_kind(area) is (None | Some(Directory)) else {
        raise Refusal("The repository directory is unavailable.")
      }
      {
        root: name.under(area),
        operation: if demo {
          CreateDemo
        } else {
          CreateStarter
        },
        origin: None,
      }
    }
    ResetDemo(id) | ExitDemo(id) => {
      let root = self.verified_demo(id)
      if target is ExitDemo(_) {
        { root, operation: Exit(id), origin: None, }
      } else {
        {
          root: self.next_demo("orbit-calendar"),
          operation: Reset(id),
          origin: Some(root),
        }
      }
    }
    Existing(_) | Registered(_, _) | DemoCopy(_, _) | CopyPath(_) => {
      let folder = match target {
        Registered(id, ws) | DemoCopy(id, ws) => self.setup_root(id, ws)
        Existing(raw) | CopyPath(raw) => {
          let input = @core.FolderPath(raw, self.folder.platform()) catch {
            _ => raise Refusal("Use an absolute local checkout path.")
          }
          require_local_setup_path(input)
          self.require_setup_access(input, Read)
          guard repository_kind(input) is Some(Directory) else {
            raise Refusal("Select an existing directory, not a symbolic link.")
          }
          self.states.find_folder(input.to_string())
        }
        _ => raise Refusal("Select a repository.")
      }
      require_local_setup_path(folder)
      guard !self.demo_area.contains(folder) && !folder.contains(self.demo_area) else {
        raise Refusal("Choose a repository separate from the demo area.")
      }
      self.require_setup_access(folder, Read)
      let registered : @app.WorkspaceRef? = match
        self.projects.project_of_folder(folder) {
        Some((entry, Some(workspace))) if entry
          .known_roots()
          .iter()
          .any(r => r.same_folder(folder)) =>
          Some({ project: entry.id, workspace, })
        _ => None
      }
      if registered is Some(ws) {
        guard self
          .setup_root(ws.project, Some(ws.workspace))
          .same_folder(folder) else {
          raise Refusal("Select the root of the registered workspace.")
        }
      } else {
        guard repository_kind(folder.child(".git")) is Some(Directory) else {
          raise Refusal(
            "Select the root of a local Git repository or a registered workspace.",
          )
        }
        verify_setup_checkout(folder, folder.child(".git"))
        if target is Existing(_) {
          let anchor = @core.Located::Checkout(
            backend=@app.BackendId::git(),
            store=folder.child(".git"),
            root=folder,
          ).to_anchor()
          if self.projects
            .entries()
            .iter()
            .any(e => e.anchor.same_anchor(anchor)) {
            raise Refusal(
              "This Git store is already registered. Add this workspace to its project before setup.",
            )
          }
        }
      }
      if target is (DemoCopy(_, _) | CopyPath(_)) {
        let raw = folder.name() + "-demo"
        let name = @core.RepositoryName(raw).under(self.demo_area).name() catch {
            _ => "orbit-demo"
          }
        {
          root: self.next_demo(name),
          operation: CreateDemo,
          origin: Some(folder),
        }
      } else {
        { root: folder, operation: Configure(registered), origin: None, }
      }
    }
  }
}
