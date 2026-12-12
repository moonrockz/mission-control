///|
priv struct SyncEnv {
  product_root : @core.FolderPath
  component_root : @core.FolderPath
  server : @server.RunningServer
  mut product_ws : @app.WorkspaceRef?
  mut component_ws : @app.WorkspaceRef?
  mut last_status : @app.IntentSyncStatusReply?
  mut last_adopt : @app.AdoptIntentReply?
  mut last_materialize : @app.MaterializeIntentReply?
  mut last_draft : @app.IntentReconcileDraftReply?
  mut last_apply : @app.ApplyIntentReconcileReply?
}

///|
async fn with_sync_env(run : async (SyncEnv) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-intent-sync-")),
    platform,
  )
  defer @server.remove_tree(temp_root)
  let product_root = temp_root.join_tree(@app.TreePath("product-repo"))
  let component_root = temp_root.join_tree(@app.TreePath("component-repo"))
  @fs.mkdir(product_root.to_string(), recursive=true, allow_exist=true)
  @fs.mkdir(component_root.to_string(), recursive=true, allow_exist=true)
  let home = temp_root.join_tree(@app.TreePath("home"))
  let instance = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": home.to_string(),
  }).instance(@app.InstanceName::dev())
  let ready = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        {
          folder: instance,
          port: Free,
          version: @contracts.Version::current(),
        },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
      )
    })
    let server = ready.get()
    run({
      product_root,
      component_root,
      server,
      product_ws: None,
      component_ws: None,
      last_status: None,
      last_adopt: None,
      last_materialize: None,
      last_draft: None,
      last_apply: None,
    })
    server.stop()
    serving.wait()
  })
}

///|
fn SyncEnv::workspace_root(
  self : SyncEnv,
  side : String,
) -> @core.FolderPath raise {
  match side {
    "product" => self.product_root
    "component" => self.component_root
    _ => fail("unknown workspace side: \{side}")
  }
}

///|
async fn SyncEnv::write_file(
  self : SyncEnv,
  side : String,
  rel : String,
  content : String,
) -> Unit {
  let root = self.workspace_root(side)
  let file = root.join_tree(@app.TreePath(rel))
  guard file.parent() is Some(parent) else {
    fail("expected parent dir for \{rel}")
  }
  @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
  @fs.write_file(
    file.to_string(),
    @utf8.encode(content),
    create_mode=CreateOrTruncate,
  )
}

///|
async fn SyncEnv::read_file(
  self : SyncEnv,
  side : String,
  rel : String,
) -> String {
  let root = self.workspace_root(side)
  let file = root.join_tree(@app.TreePath(rel))
  @utf8.decode_lossy(@fs.read_file(file.to_string()).binary())
}

///|
async fn SyncEnv::ensure_registered(
  self : SyncEnv,
  side : String,
) -> @app.WorkspaceRef {
  match side {
    "product" => {
      if self.product_ws is Some(ws) {
        return ws
      }
      let added = self.server.call(@app.add_project, {
        path: self.product_root.to_string(),
        title: Some(@app.ProjectTitle("billing-product")),
        caption: None,
      })
      let listed = self.server.call(@app.list_workspaces, added.project.id)
      guard listed is Populated(set) else { fail("no product workspace") }
      let ws : @app.WorkspaceRef = {
        project: added.project.id,
        workspace: set.default_id(),
      }
      self.product_ws = Some(ws)
      ws
    }
    "component" => {
      if self.component_ws is Some(ws) {
        return ws
      }
      let added = self.server.call(@app.add_project, {
        path: self.component_root.to_string(),
        title: Some(@app.ProjectTitle("billing-service")),
        caption: None,
      })
      let listed = self.server.call(@app.list_workspaces, added.project.id)
      guard listed is Populated(set) else { fail("no component workspace") }
      let ws : @app.WorkspaceRef = {
        project: added.project.id,
        workspace: set.default_id(),
      }
      self.component_ws = Some(ws)
      ws
    }
    _ => fail("unknown workspace side: \{side}")
  }
}

///|
async fn collect_folder_entries(
  root : String,
  prefix : String,
  entries : Array[@okf.FileEntry],
) -> Unit {
  let names = @fs.readdir(root, sort=true) catch { _ => [] }
  for name in names {
    let full = "\{root}/\{name}"
    let rel = if prefix.is_empty() { name } else { "\{prefix}/\{name}" }
    let kind = @fs.kind(full) catch { _ => continue }
    match kind {
      Directory => collect_folder_entries(full, rel, entries)
      Regular => {
        let content = @utf8.decode_lossy(@fs.read_file(full).binary())
        let sp = @okf.StorePath(rel) catch { _ => continue }
        entries.push({ path: sp, content: Text(content), })
      }
      _ => ()
    }
  }
}

///|
async fn load_folder_document_set(
  root : String,
  prefix : String,
) -> @okf.DocumentSet {
  let entries : Array[@okf.FileEntry] = []
  collect_folder_entries(root, prefix, entries)
  @okf.DocumentSet(entries)
}

///|
fn parse_adapter_id(raw : String) -> @app.AdapterId raise {
  @app.AdapterId::AdapterId(raw) catch {
    _ => fail("invalid adapter id: \{raw}")
  }
}

///|
fn parse_resolution(raw : String) -> @app.WireConflictResolution raise {
  match raw {
    "keep-product" => KeepProductScope
    "keep-framework" => KeepFramework
    _ => fail("unknown conflict resolution: \{raw}")
  }
}

///|
async fn run_openspec_validate_strict(
  cwd : String,
  slug : String,
) -> (Int32, String, String) {
  let (which_code, which_out, _) = @process.collect_output(
    "mise",
    ["which", "openspec"],
    no_console_window=true,
  ) catch {
    _ => return (0, "skipped: mise not available", "")
  }
  let raw_bin = if which_code == 0 {
    which_out.text().trim(chars=" \t\r\n").to_owned()
  } else {
    "openspec"
  }
  if @async.platform is Windows {
    let cmd_bin = if raw_bin.has_suffix(".cmd") || raw_bin.has_suffix(".exe") {
      raw_bin
    } else if (@fs.exists(raw_bin + ".cmd") catch { _ => false }) {
      raw_bin + ".cmd"
    } else {
      raw_bin
    }
    let (code, out, err) = @process.collect_output(
      "cmd",
      ["/c", cmd_bin, "validate", slug, "--type", "change", "--strict"],
      cwd~,
      no_console_window=true,
    )
    (code, out.text(), err.text())
  } else {
    let (code, out, err) = @process.collect_output(
      raw_bin,
      ["validate", slug, "--type", "change", "--strict"],
      cwd~,
      no_console_window=true,
    )
    (code, out.text(), err.text())
  }
}
