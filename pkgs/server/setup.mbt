///|
async fn read_setup(path : String) -> @app.SetupData raise Refusal {
  let text = @fs.read_file(path).text() catch {
    @os_error.OSError(_) as err if err.is_ENOENT() =>
      return @app.SetupData::empty()
    err => raise Refusal("Cannot read setup.json. " + reason_of(err))
  }
  let data : @app.SetupData = @json.from_json(@json.parse(text)) catch {
    _ =>
      raise Refusal(
        "Cannot read setup.json. Restore the instance file before saving setup.",
      )
  }
  guard data.version == 1 else {
    raise Refusal("Unsupported setup.json version. Update Mission Control.")
  }
  @core.parse_setup(data) catch {
    _ =>
      raise Refusal(
        "Cannot read setup.json. Restore the instance file before saving setup.",
      )
  }
}

///|
async fn App::guided_setup(
  self : App,
  request : @app.SetupRequest,
) -> @app.SetupReport raise Refusal {
  let path = self.folder.file("setup.json")
  let prior = read_setup(path)
  let added = match request.action {
    Register(path) =>
      Some(self.add_project({ path, title: None, caption: None, }))
    _ => None
  }
  if added is Some({ project: p, target: WorkspaceRoot(ws), .. }) {
    ignore(self.open_workspace({ project: p.id, workspace: ws, }))
  }
  let projects = self.list_projects()
  let id = match (added, request.project) {
    (Some(result), _) => Some(result.project.id)
    (None, Some(id)) => Some(id)
    _ if @core.last_opened(projects) is Some(p) => Some(p.id)
    _ if prior.current is Some(pid) && projects.iter().any(p => p.id == pid) =>
      prior.current
    _ => None
  }
  let project = projects.iter().find_first(p => Some(p.id) == id)
  if request.project is Some(pid) && added is None {
    ignore(self.entry_of(pid))
  }
  let catalog : Array[@app.SetupProduct] = []
  let mut notice = None
  let mut selected = None
  let found : Array[String] = []
  if project is Some(p) {
    let workspace = match self.list_workspaces(p.id) {
      Populated(set) => {
        let requested = match added {
          Some({ target: WorkspaceRoot(ws), .. }) => Some(ws)
          Some(_) => None
          None => request.workspace
        }
        match requested {
          Some(ws) => set.get(ws)
          None => Some(set.default_workspace())
        }
      }
      _ => None
    }
    selected = workspace
    if workspace is Some(ws) {
      let workspace = ws.id
      let target : @app.WorkspaceRef = { project: p.id, workspace, }
      match ws.position {
        OnLine(line~, ..) | Unborn(line~) =>
          found.push("Git checkout on " + line.to_string())
        Detached(_) => found.push("Git checkout at a detached revision")
        Unversioned => found.push("Local folder")
      }
      let root = Some(self.resolve_workspace_root(target)) catch { _ => None }
      if root is Some(folder) {
        for
          name in [
            "README.md", "mission-control.toml", "mission-control.local.toml",
          ] {
          if (@fs.exists(folder.child(name).to_string()) catch { _ => false }) {
            found.push(name)
          }
        }
      }
      match
        (self.list_products(target) catch {
          Refusal(reason) => @app.WorkspaceProducts::Unavailable(reason)
        }) {
        Available(report) =>
          for item in report.products {
            if item.kind is Product {
              catalog.push({
                name: item.title,
                source: Some({
                  target,
                  bundle: item.bundle_label,
                  document: item.document_path,
                }),
              })
            }
          }
        Unavailable(reason) => notice = Some(reason)
      }
    }
  }
  if request.action is Product(link) {
    guard link.project == project.map(p => p.id) else {
      raise Refusal("The repository changed. Reopen setup.")
    }
    if link.product.source is Some(_) &&
      !catalog.contains(link.product) &&
      !prior.products.iter().any(l => l.product == link.product) {
      raise Refusal("The product changed. Refresh the catalog.")
    }
  }
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let before = read_setup(path)
  let current = @core.refresh_catalog(before, catalog)
  let updated = @core.apply_setup(current, request.action) catch {
    err => raise Refusal(err.message())
  }
  let data = match added {
    Some(result) =>
      {
        ..updated,
        current: Some(result.project.id),
        skipped: updated.skipped.filter(s => s.step != "repository"),
      }
    None => updated
  }
  if data != current {
    write_private(path, ToJson::to_json(data).stringify()) catch {
      err => raise Refusal("Cannot save setup.json. " + reason_of(err))
    }
  }
  {
    data,
    discovery: found.join(" · "),
    workspace: selected,
    project,
    catalog: ReadOnlyArray::from_array(catalog),
    notice,
  }
}
