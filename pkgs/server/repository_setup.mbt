///|
async fn prepare_repository(root : @core.FolderPath) -> Unit raise Refusal {
  guard root.parent() is Some(area) else {
    raise Refusal("Missing repository area.")
  }
  try {
    @fs.mkdir(area.to_string(), permission=0o700, allow_exist=true)
    guard repository_kind(area) is Some(Directory) &&
      real_path(area).same_folder(area) else {
      raise Refusal("The repository area changed.")
    }
    @fs.mkdir(root.to_string(), permission=0o700, allow_exist=false)
    guard real_path(root).same_folder(root) else {
      raise Refusal("The target changed.")
    }
  } catch {
    _ =>
      raise Refusal(
        "Cannot create the destination. Check permissions and review another name.",
      )
  }
  setup_git(root, ["init", "--quiet", "--initial-branch=main", "--template="])
}

///|
async fn App::apply_repository(
  self : App,
  plan : RepositoryPlan,
) -> @app.WorkspaceRef? raise Refusal {
  let root = plan.destination.root
  match plan.destination.operation {
    Exit(id) => {
      ignore(self.verified_demo(id))
      write_private(self.folder.file("left-demo"), "1") catch {
        _ => raise Refusal("Cannot save the choice to leave the demo.")
      }
      ignore(self.remove_project(id))
      return None
    }
    CreateStarter | CreateDemo | Reset(_) => prepare_repository(root)
    Configure(_) => ()
  }
  let mut expected = setup_identity(root)
  if plan.identity is Some(identity) && identity != expected {
    raise Refusal("The target changed.")
  }
  if !plan.files.is_empty() {
    defer self.invalidate_workspace_product_caches(
      @core.workspace_id_of(root),
      root,
    )
    for (path, bytes) in plan.files {
      guard setup_identity(root) == expected else {
        raise Refusal("The target changed.")
      }
      self.require_setup_access(root, Write)
      match write_new_product_file_exclusive(root, path, root, bytes) {
        Ok(_) => ()
        Err((_, reason)) => raise Refusal(reason)
      }
      // Wasm has directory change times. A successful creation changes the
      // parent's time, so take a new baseline after our own write.
      expected = setup_identity(root)
    }
  }
  if plan.report.demo {
    let paths = plan.files.map(item => item.0.as_str())
    setup_git(root, ["add", "--", ..paths])
    setup_git(root, [
      "commit", "--quiet", "-m", "Add Orbit Calendar reminder #42",
    ])
  }
  guard setup_identity(root) == expected else {
    raise Refusal("The target changed.")
  }
  Some(self.activate_repository(plan))
}

///|
/// Stage the new registration, selection and retirement together. A failed
/// receipt or failed save leaves the previous project list in service.
async fn App::activate_repository(
  self : App,
  plan : RepositoryPlan,
) -> @app.WorkspaceRef raise Refusal {
  let root = plan.destination.root
  let now = (self.now)()
  self.lock.acquire()
  defer self.lock.release()
  let (next, entry) = match plan.destination.operation {
    Configure(Some(ws)) => {
      guard self.setup_root(ws.project, Some(ws.workspace)).same_folder(root) else {
        raise Refusal("The workspace moved.")
      }
      (self.projects, self.entry_of(ws.project))
    }
    _ => {
      let store = root.child(".git")
      verify_setup_checkout(root, store)
      let located : @core.Located = Checkout(
        backend=@app.BackendId::git(),
        store~,
        root~,
      )
      let (next, admission, _) = self.projects.admit(
        located,
        title=@core.default_project_title(located.to_anchor()),
        caption=None,
        now,
      )
      guard admission is Added(entry, WorkspaceRoot(_)) else {
        raise Refusal("The repository registration changed. Review it again.")
      }
      (next, entry.with_registrations(pin_store(entry)))
    }
  }
  let ws : @app.WorkspaceRef = {
    project: entry.id,
    workspace: @core.workspace_id_of(root),
  }
  if plan.report.demo {
    guard self.demo_area.contains(entry.check_folder()) &&
      entry.anchor is Repository(seen~, ..) &&
      seen.store_identity() is Some(store) else {
      raise Refusal("Cannot verify the demo location.")
    }
    let receipt : DemoReceipt = { project: ws.project, store, }
    @fs.write_file(
      self.receipt_path(root),
      ToJson::to_json(receipt).stringify(),
      create_mode=CreateNew,
      permission=0o600,
    ) catch {
      _ => raise Refusal("Cannot record ownership of the demo.")
    }
  }
  let opened = match entry.anchor {
    Repository(seen~, ..) =>
      entry.with_registrations(seen.record_opened(root, now))
    Folder(_) => entry
  }
  let (updated, _) = next.replace_entry(opened).open(entry.id, now) catch {
      _ => raise Refusal("Cannot select the new project.")
    }
  let updated = match plan.destination.operation {
    Reset(id) => {
      ignore(self.verified_demo(id))
      let (retained, _) = updated.remove(id) catch { _ => raise no_project(id) }
      retained
    }
    _ => updated
  }
  if plan.report.demo {
    self.clear_demo_exit()
  }
  ignore(self.save(updated, found=entry.check_folder()))
  if plan.destination.operation is Reset(id) {
    self.observed_workspaces.remove(id)
  }
  ws
}

///|
async fn App::repository_setup(
  self : App,
  request : @app.RepositorySetupRequest,
) -> @app.RepositorySetupReport raise Refusal {
  self.repository_setup_lock.acquire()
  defer self.repository_setup_lock.release()
  guard request.confirm is Some(digest) else {
    return self.repository_plan(request).report
  }
  let destination = self.repository_destination(request.target)
  let root = destination.root
  let project = match destination.operation {
    Configure(Some(ws)) => ws.project
    Reset(id) | Exit(id) => id
    _ =>
      @core.project_id_of(
        @core.Located::Checkout(
          backend=@app.BackendId::git(),
          store=root.child(".git"),
          root~,
        ).to_anchor(),
      )
  }
  let locked = with_workspace_apply_lock(self.agents, root, async fn() raise Refusal {
    let membership = self.membership_lock(project)
    if !(destination.operation is Exit(_)) {
      membership.acquire()
    }
    defer (if !(destination.operation is Exit(_)) { membership.release() })
    let plan = self.repository_plan(request)
    guard plan.destination.root.same_folder(root) else {
      raise Refusal("The destination changed. Review again.")
    }
    guard plan.report.conflicts.is_empty() && digest == plan.report.digest else {
      raise Refusal(
        "The repository or choices changed. Review setup again before confirming.",
      )
    }
    let open = self.apply_repository(plan) catch {
      Refusal(reason) => {
        let recovery = if plan.report.demo {
          "Choose a new demo name for a fresh copy."
        } else {
          "Review the existing repository to continue."
        }
        raise Refusal(
          reason +
          " Any completed additions remain at " +
          plan.report.path +
          ". " +
          recovery,
        )
      }
    }
    { ..plan.report, applied: true, open, }
  })
  match locked {
    Ok(report) => report
    Err(reason) => raise Refusal(reason)
  }
}

///|
/// Leaving one sample must not select another sample on the next launch.
async fn App::after_demo_exit(self : App) -> Bool noraise {
  @fs.exists(self.folder.file("left-demo")) catch {
    _ => true
  }
}

///|
async fn App::resume_demo(
  self : App,
  id : @app.ProjectId,
) -> Unit raise Refusal {
  if self.is_demo(id) {
    self.clear_demo_exit()
  }
}

///|
async fn App::clear_demo_exit(self : App) -> Unit raise Refusal {
  @fs.remove(self.folder.file("left-demo"), allow_missing=true) catch {
    _ => raise Refusal("Cannot save the choice to resume the demo.")
  }
}
