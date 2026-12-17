// Server handlers for product-to-framework intent synchronization:
// `intent_sync_status`, `adopt_intent`, `materialize_intent`,
// `plan_intent_reconcile`, and `apply_intent_reconcile` (SYNC-2, SYNC-3, SRV-1).
//
// Enforces per-workspace read/write authorization, deterministic canonical
// sorted cross-instance workspace locks under `BaseFolder::locks()`, durable
// outside-Git link indexing (`<instance-dir>/intent-sync-links.jsonl`),
// locked-under-server `RealPath` containment, exclusive `CreateNew` file
// creation, exact-byte CAS + canonical `draft_digest` binding, and staged
// per-file atomic publication with reverse-order best-effort rollback and
// structured `PartialSyncFailure` recovery.

///|
let intent_sync_lock_timeout_ms : Int32 = 10_000

///|
let max_product_scan_files : Int32 = 512

///|
priv struct ResolvedWorkspace {
  ws_ref : @app.WorkspaceRef
  name : String
  project_title : String
  root : @core.FolderPath
  is_default : Bool
  workspace_count : Int32
}

///|
/// Unambiguous workspace key persisted in `SyncLink` / `SyncLinkIndex`.
/// Uses the workspace's unique `WorkspaceId` whenever a project has multiple
/// worktrees (or this is a non-default worktree) so sibling worktrees sharing
/// the same `project_title` never collide, while retaining the portable
/// `project_title` for single-workspace checkouts relocated between directories.
fn ResolvedWorkspace::sync_workspace_key(self : ResolvedWorkspace) -> String {
  if self.workspace_count > 1 || !self.is_default {
    self.ws_ref.workspace.to_string()
  } else {
    self.project_title
  }
}

///|
/// Keys under which durable link index entries owned by this product workspace
/// may be recorded. Non-default worktrees only match their own unambiguous
/// `WorkspaceId`; default worktrees also match legacy `project_title` entries
/// created before additional worktrees existed.
fn ResolvedWorkspace::lookup_workspace_keys(
  self : ResolvedWorkspace,
) -> Array[@intent.WorkspaceKey] {
  let out : Array[@intent.WorkspaceKey] = []
  let primary_raw = self.sync_workspace_key()
  if (Some(@intent.WorkspaceKey(primary_raw)) catch { _ => None }) is Some(k) {
    out.push(k)
  }
  if self.is_default && self.project_title != primary_raw {
    if (Some(@intent.WorkspaceKey(self.project_title)) catch { _ => None })
      is Some(legacy) {
      out.push(legacy)
    }
  }
  out
}

///|
async fn App::all_registered_workspaces(
  self : App,
) -> Array[ResolvedWorkspace] noraise {
  let out : Array[ResolvedWorkspace] = []
  for entry in self.projects.entries() {
    // A demo is never a peer of ordinary workspaces.
    if self.is_demo(entry.id) {
      continue
    }
    let obs = self.registered_observation(entry)
    let (_, domain_ws, _) = entry.reconcile(obs)
    let title = entry.title.to_string()
    match domain_ws {
      Populated(set) => {
        let workspaces = set.workspaces()
        let count = workspaces.length()
        let default_id = set.default_id()
        for ws in workspaces {
          if ws.folder != Present {
            continue
          }
          out.push({
            ws_ref: { project: entry.id, workspace: ws.id, },
            name: ws.name.to_string(),
            project_title: title,
            root: ws.root,
            is_default: ws.id == default_id,
            workspace_count: count,
          })
        }
      }
      Unavailable(..) | Empty => ()
    }
  }
  out
}

///|
async fn App::resolve_sync_workspace(
  self : App,
  target : @app.WorkspaceRef,
) -> Result[ResolvedWorkspace, String] noraise {
  let ws_root = self.resolve_workspace_root(target) catch {
    Refusal(reason) => return Err(reason)
  }
  let all = self.all_registered_workspaces()
  for rw in all {
    if rw.ws_ref == target {
      return Ok(rw)
    }
  }
  Ok({
    ws_ref: target,
    name: ws_root.name(),
    project_title: ws_root.name(),
    root: ws_root,
    is_default: true,
    workspace_count: 1,
  })
}

///|
async fn App::verified_peer(
  self : App,
  rw : ResolvedWorkspace,
) -> ResolvedWorkspace? noraise {
  let root = self.resolve_workspace_root(rw.ws_ref) catch { _ => return None }
  if root.same_folder(rw.root) {
    Some(rw)
  } else {
    None
  }
}

///|
async fn App::resolve_peer_workspace_by_key(
  self : App,
  target_key : String,
) -> ResolvedWorkspace? noraise {
  let all = self.all_registered_workspaces()
  // 1. Exact unambiguous `WorkspaceId` match takes highest priority.
  for rw in all {
    if rw.ws_ref.workspace.to_string() == target_key {
      return self.verified_peer(rw)
    }
  }
  // 2. Default workspace matching `project_title` (portable single-worktree /
  //    default-worktree key).
  for rw in all {
    if rw.is_default && rw.project_title == target_key {
      return self.verified_peer(rw)
    }
  }
  // 3. Fallback to workspace name, project title, or root folder name.
  for rw in all {
    if rw.name == target_key ||
      rw.project_title == target_key ||
      rw.root.name() == target_key {
      return self.verified_peer(rw)
    }
  }
  None
}

///|
fn App::authorize_sync_workspace(
  self : App,
  rw : ResolvedWorkspace,
  permission : @core.WorkspacePermission,
) -> @core.WorkspaceAccessDecision {
  self.workspace_access_policy.val.check(
    rw.name,
    [
      rw.ws_ref.workspace.to_string(),
      rw.name,
      rw.project_title,
      rw.root.canonical_key(),
    ][:],
    permission,
  )
}

///|
fn default_product_urn_for(rw : ResolvedWorkspace) -> @intent.ProductUrn {
  let raw_slug = rw.project_title
    .to_lower()
    .replace_all(old=" ", new="-")
    .replace_all(old="_", new="-")
  let buf = StringBuilder()
  for ch in raw_slug {
    if (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '-' {
      buf.write_char(ch)
    }
  }
  let cleaned = buf.to_string().trim(chars="-").to_owned()
  let suffix = if cleaned.is_empty() { "workspace" } else { cleaned }
  @intent.ProductUrn("urn:mc:product:\{suffix}") catch {
    _ =>
      @intent.ProductUrn("urn:mc:product:workspace") catch {
        _ => abort("urn:mc:product:workspace is valid")
      }
  }
}

///|
async fn canonical_lock_key_of(folder : @core.FolderPath) -> String noraise {
  let platform = folder.platform()
  let canonical_root = match
    (Some(@fs.realpath(folder.to_string())) catch { _ => None }) {
    Some(real_str) =>
      match (Some(@core.FolderPath(real_str, platform)) catch { _ => None }) {
        Some(fp) => fp.canonical_key()
        None => folder.canonical_key()
      }
    None => folder.canonical_key()
  }
  @core.raw_byte_fingerprint(@utf8.encode(canonical_root))
}

///|
fn canonical_lock_filename(key : String) -> String {
  if key.strip_prefix("ws-") is Some(rest) {
    let safe = rest.to_owned().replace_all(old=":", new="-")
    "agent-ws-\{safe}.lock"
  } else if key.strip_prefix("idx-") is Some(rest) {
    let safe = rest.to_owned().replace_all(old=":", new="-")
    "intent-sync-idx-\{safe}.lock"
  } else {
    let safe = key.replace_all(old=":", new="-")
    "workspace-\{safe}.lock"
  }
}

///|
/// Unified canonical cross-instance workspace locking helper shared by BOTH
/// agent authoring (`with_workspace_apply_lock`) and intent sync
/// (`with_intent_sync_locks`). Acquires in-process mutexes from the shared
/// `locks_map` and OS advisory exclusive locks under `BaseFolder::locks()` in
/// deterministic globally sorted key order, releasing in reverse order.
async fn[T] with_canonical_workspace_locks(
  locks_map : Map[String, @async.Mutex],
  locks_folder : @core.FolderPath,
  folders : ArrayView[@core.FolderPath],
  index_path~ : String?,
  timeout_ms~ : Int32,
  body : async () -> T noraise,
) -> Result[T, String] noraise {
  let raw_keys : Array[String] = []
  for f in folders {
    raw_keys.push("ws-" + canonical_lock_key_of(f))
  }
  if index_path is Some(p) {
    raw_keys.push("idx-" + @core.raw_byte_fingerprint(@utf8.encode(p)))
  }
  let ordered_keys = @core.sorted_workspace_lock_keys(raw_keys[:])
  let locks_dir = locks_folder.to_string()
  @fs.mkdir(
    locks_dir,
    recursive=true,
    allow_exist=true,
    permission=private_folder_mode,
  ) catch {
    err =>
      return Err(
        "Could not create workspace lock directory '\{locks_dir}': \{reason_of(err)}",
      )
  }
  let acquired_mutexes : Array[@async.Mutex] = []
  let acquired_files : Array[@fs.File] = []
  let release_all = () => {
    let mut i = acquired_files.length() - 1
    while i >= 0 {
      acquired_files[i].unlock()
      acquired_files[i].close()
      i -= 1
    }
    let mut j = acquired_mutexes.length() - 1
    while j >= 0 {
      acquired_mutexes[j].release()
      j -= 1
    }
  }
  defer release_all()

  for key in ordered_keys {
    let m = match locks_map.get(key) {
      Some(existing) => existing
      None => {
        let created = @async.Mutex()
        locks_map[key] = created
        created
      }
    }
    m.acquire()
    acquired_mutexes.push(m)
    let lock_fp = @core.FolderPath::resolve(
      canonical_lock_filename(key),
      locks_folder,
    ) catch {
      err =>
        return Err("Invalid workspace lock file path: \{@debug.to_string(err)}")
    }
    let lf = @fs.open(
      lock_fp.to_string(),
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=private_file_mode,
    ) catch {
      err =>
        return Err(
          "Could not open workspace lock file '\{lock_fp.to_string()}': \{reason_of(err)}",
        )
    }
    let locked = @async.with_timeout_opt(timeout_ms, () => {
      lf.lock(Exclusive)
      true
    }) catch {
      err => {
        lf.close()
        return Err(
          "Failed acquiring workspace lock '\{lock_fp.to_string()}': \{reason_of(err)}",
        )
      }
    }
    guard locked is Some(true) else {
      lf.close()
      return Err("Timed out waiting for workspace lock after \{timeout_ms}ms.")
    }
    acquired_files.push(lf)
  }
  Ok(body())
}

///|
/// Acquires canonical cross-instance exclusive locks under `BaseFolder::locks()`
/// in sorted order across all target workspaces and the durable link index,
/// sharing the exact same workspace locks and mutex table as agent authoring.
async fn[T] App::with_intent_sync_locks(
  self : App,
  folders : Array[@core.FolderPath],
  body : async () -> T noraise,
) -> Result[T, String] noraise {
  with_canonical_workspace_locks(
    self.agents.workspace_apply_locks,
    self.folder.base().locks(),
    folders[:],
    index_path=Some(self.folder.intent_sync_links()),
    timeout_ms=intent_sync_lock_timeout_ms,
    body,
  )
}

///|
/// Reads and strictly parses the durable outside-Git sync link index. Only a
/// genuinely missing (`ENOENT`) index file is treated as empty; unreadable or
/// corrupt index files fail closed with `SyncLinkIndexError` and are never
/// overwritten.
async fn App::read_sync_link_index(
  self : App,
) -> @core.SyncLinkIndex raise @core.SyncLinkIndexError {
  let path = self.folder.intent_sync_links()
  let raw = @fs.read_file(path).binary() catch {
    @os_error.OSError(_) as err if err.is_ENOENT() =>
      return @core.SyncLinkIndex::empty()
    err => raise LinkIndexUnreadable(path~, reason=reason_of(err))
  }
  guard @core.decode_lossless_utf8(raw) is Some(text) else {
    raise LinkIndexCorrupt(path~, line=1, reason="file is not valid UTF-8")
  }
  @core.SyncLinkIndex::parse_jsonl(text, path~)
}

///|
async fn App::write_sync_link_index(
  self : App,
  index : @core.SyncLinkIndex,
) -> Result[Unit, String] noraise {
  if self.intent_sync_fail_write_path.val == Some("intent-sync-links.jsonl") {
    return Err("Injected write failure on intent-sync-links.jsonl.")
  }
  let dir = self.folder.path()
  make_private_folder(dir) catch {
    err => return Err("Could not prepare instance folder: \{reason_of(err)}")
  }
  write_private(self.folder.intent_sync_links(), index.to_jsonl()) catch {
    err =>
      return Err("Could not persist intent sync link index: \{reason_of(err)}")
  }
  Ok(())
}

///|
priv struct ScannedProductDoc {
  path : @intent.DocumentPath
  raw_text : String
  exact_digest : @intent.ExactByteDigest
  link : @intent.SyncLink?
}

///|
/// Walks Markdown files inside `ws_root` under `RealPath` confinement to
/// discover product intent documents and their `x-intent-sync` projections.
async fn scan_product_intent_docs(
  ws_root : @core.FolderPath,
) -> Array[ScannedProductDoc] noraise {
  scan_product_documents(ws_root, ownership=false) catch {
    _ => []
  }
}

///|
/// Discovery can return partial results. Ownership checks must instead
/// examine every eligible document or stop before writing. In this mode
/// only linked documents count toward the in-memory result limit.
async fn scan_product_documents(
  ws_root : @core.FolderPath,
  ownership~ : Bool,
) -> Array[ScannedProductDoc] raise Refusal {
  fn incomplete() -> Unit raise Refusal {
    if ownership {
      raise Refusal(
        "Cannot confirm all Product Intent links. Check workspace access and the link index.",
      )
    }
  }
  let out : Array[ScannedProductDoc] = []
  let platform = ws_root.platform()
  let root_real_str = @fs.realpath(ws_root.to_string()) catch {
    _ => {
      incomplete()
      return out
    }
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ => {
      incomplete()
      return out
    }
  }
  let stack : Array[(String, String)] = [(ws_root.to_string(), "")]
  while !stack.is_empty() && out.length() < max_product_scan_files {
    guard stack.pop() is Some((abs_dir, rel_prefix)) else { break }
    let entries = @fs.readdir(abs_dir, include_hidden=false, sort=true) catch {
      _ => {
        incomplete()
        continue
      }
    }
    for name in entries {
      if out.length() >= max_product_scan_files {
        break
      }
      if name == ".git" ||
        name == "_build" ||
        name == "node_modules" ||
        name == "target" ||
        name == "openspec" {
        continue
      }
      let child_rel = if rel_prefix.is_empty() {
        name
      } else {
        "\{rel_prefix}/\{name}"
      }
      if child_rel == "docs/superpowers" {
        continue
      }
      let child_fp = @core.FolderPath::resolve(child_rel, ws_root) catch {
        _ => {
          incomplete()
          continue
        }
      }
      let child_abs = child_fp.to_string()
      let k = @fs.kind(child_abs, follow_symlink=false) catch {
        _ => {
          incomplete()
          continue
        }
      }
      if k is SymLink {
        continue
      }
      let real_str = @fs.realpath(child_abs) catch {
        _ => {
          incomplete()
          continue
        }
      }
      let real_fp = @core.FolderPath(real_str, platform) catch {
        _ => {
          incomplete()
          continue
        }
      }
      if !@core.is_physical_path_within_root(root_real, real_fp) {
        incomplete()
        continue
      }
      match k {
        Directory => stack.push((child_abs, child_rel))
        Regular =>
          if name.has_suffix(".md") {
            let doc_path = @intent.DocumentPath(child_rel) catch {
              _ => {
                incomplete()
                continue
              }
            }
            let bytes = @fs.read_file(child_abs).binary() catch {
              _ => {
                incomplete()
                continue
              }
            }
            guard @core.decode_lossless_utf8(bytes) is Some(text) else {
              incomplete()
              continue
            }
            let link = @intent.parse_intent_sync_frontmatter(doc_path, text)
            if ownership && link is None {
              continue
            }
            let exact_digest = @intent.ExactByteDigest::of_bytes(bytes)
            out.push({ path: doc_path, raw_text: text, exact_digest, link, })
          }
        _ => ()
      }
    }
  }
  if out.length() >= max_product_scan_files {
    incomplete()
  }
  out
}

///|
/// Enforces cross-platform portable workspace path safety (including Windows
/// reserved device names, trailing dots/spaces, UNC, and `.git` checks on every
/// host OS) followed by physical `RealPath` workspace containment.
async fn verify_sync_workspace_target(
  ws_root : @core.FolderPath,
  rel_path : String,
) -> Result[(@core.AuthoringRelPath, String, @core.FolderPath), String] noraise {
  ignore(
    @core.AuthoringRelPath(rel_path, @core.Platform::Windows) catch {
      err => return Err(err.message())
    },
  )
  verify_physical_workspace_target(ws_root, rel_path)
}

///|
/// Reads a single contained Markdown file from `ws_root` returning lossless
/// UTF-8 text and raw `ExactByteDigest`.
async fn read_contained_markdown(
  ws_root : @core.FolderPath,
  rel_path : String,
) -> Result[(@intent.DocumentPath, String, @intent.ExactByteDigest)?, String] noraise {
  let (clean_rel, target_abs, _) = match
    verify_sync_workspace_target(ws_root, rel_path) {
    Ok(triple) => triple
    Err(reason) => return Err(reason)
  }
  let exists = @fs.exists(target_abs) catch { _ => false }
  if !exists {
    return Ok(None)
  }
  let bytes = @fs.read_file(target_abs).binary() catch {
    err =>
      return Err("Could not read '\{clean_rel.as_str()}': \{reason_of(err)}")
  }
  guard @core.decode_lossless_utf8(bytes) is Some(text) else {
    return Err("File '\{clean_rel.as_str()}' is not valid lossless UTF-8.")
  }
  let doc_path = @intent.DocumentPath(clean_rel.as_str()) catch {
    _ => return Err("Invalid document path '\{clean_rel.as_str()}'.")
  }
  Ok(Some((doc_path, text, @intent.ExactByteDigest::of_bytes(bytes))))
}

///|
/// Reads all confined framework Markdown files belonging to `(framework, origin_path)`
/// inside `ws_root`, returning `(files, exact_digests)`.
async fn read_framework_artifact_snapshot(
  ws_root : @core.FolderPath,
  framework : @intent.AdapterId,
  origin_path : @intent.DocumentPath,
  superpowers_options~ : @core.SuperpowersAdapterOptions = @core.SuperpowersAdapterOptions::default(),
) -> Result[
  (
    Array[(@intent.DocumentPath, String)],
    Array[(@intent.DocumentPath, @intent.ExactByteDigest)],
  ),
  String,
] noraise {
  let platform = ws_root.platform()
  let files : Array[(@intent.DocumentPath, String)] = []
  let digests : Array[(@intent.DocumentPath, @intent.ExactByteDigest)] = []
  ignore(
    @core.AuthoringRelPath(origin_path.as_str(), @core.Platform::Windows) catch {
      err => return Err(err.message())
    },
  )
  let clean_origin = @core.AuthoringRelPath(origin_path.as_str(), platform) catch {
    err => return Err(err.message())
  }
  let root_real_str = @fs.realpath(ws_root.to_string()) catch {
    err =>
      return Err(
        "Could not resolve workspace root physical path: \{reason_of(err)}",
      )
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ => return Err("Workspace physical root '\{root_real_str}' is invalid.")
  }
  if framework == @intent.AdapterId::openspec() {
    let origin_fp = @core.FolderPath::resolve(clean_origin.as_str(), ws_root) catch {
      _ =>
        return Err("Invalid OpenSpec origin path '\{clean_origin.as_str()}'.")
    }
    let origin_abs = origin_fp.to_string()
    let exists = @fs.exists(origin_abs) catch { _ => false }
    if !exists {
      return Ok((files, digests))
    }
    let okind = @fs.kind(origin_abs, follow_symlink=false) catch {
      err =>
        return Err(
          "Could not inspect '\{clean_origin.as_str()}': \{reason_of(err)}",
        )
    }
    if okind is SymLink {
      return Err("Refused symlink at '\{clean_origin.as_str()}'.")
    }
    let oreal_str = @fs.realpath(origin_abs) catch {
      err =>
        return Err(
          "Could not resolve '\{clean_origin.as_str()}': \{reason_of(err)}",
        )
    }
    let oreal = @core.FolderPath(oreal_str, platform) catch {
      _ => return Err("Invalid physical path for '\{clean_origin.as_str()}'.")
    }
    if !@core.is_physical_path_within_root(root_real, oreal) {
      return Err("Path '\{clean_origin.as_str()}' escapes workspace root.")
    }
    if okind is Regular {
      match read_contained_markdown(ws_root, clean_origin.as_str()) {
        Ok(Some((dp, text, d))) => {
          files.push((dp, text))
          digests.push((dp, d))
        }
        Ok(None) => ()
        Err(reason) => return Err(reason)
      }
      return Ok((files, digests))
    }
    let stack : Array[(String, String)] = [(origin_abs, clean_origin.as_str())]
    while !stack.is_empty() {
      guard stack.pop() is Some((abs_dir, rel_dir)) else { break }
      let entries = @fs.readdir(abs_dir, include_hidden=false, sort=true) catch {
        _ => continue
      }
      for name in entries {
        let child_rel = "\{rel_dir}/\{name}"
        let child_fp = @core.FolderPath::resolve(child_rel, ws_root) catch {
          _ => continue
        }
        let child_abs = child_fp.to_string()
        let ck = @fs.kind(child_abs, follow_symlink=false) catch {
          _ => continue
        }
        if ck is SymLink {
          return Err("Refused symlink at '\{child_rel}'.")
        }
        let creal_str = @fs.realpath(child_abs) catch { _ => continue }
        let creal = @core.FolderPath(creal_str, platform) catch {
          _ => continue
        }
        if !@core.is_physical_path_within_root(root_real, creal) {
          return Err("Path '\{child_rel}' escapes workspace root.")
        }
        match ck {
          Directory => stack.push((child_abs, child_rel))
          Regular =>
            if name.has_suffix(".md") {
              match read_contained_markdown(ws_root, child_rel) {
                Ok(Some((dp, text, d))) => {
                  files.push((dp, text))
                  digests.push((dp, d))
                }
                Ok(None) => ()
                Err(reason) => return Err(reason)
              }
            }
          _ => ()
        }
      }
    }
  } else if framework == @intent.AdapterId::superpowers() {
    let orig_str = clean_origin.as_str()
    let candidate_paths : Array[String] = [orig_str]
    let specs_prefix = superpowers_options.specs_dir().as_str() + "/"
    let plans_prefix = superpowers_options.plans_dir().as_str() + "/"
    if orig_str.strip_prefix(specs_prefix) is Some(rest_view) {
      let filename = rest_view.to_owned()
      if filename.strip_suffix("-design.md") is Some(stem_view) {
        candidate_paths.push("\{plans_prefix}\{stem_view.to_owned()}.md")
      }
    } else if orig_str.strip_prefix(plans_prefix) is Some(rest_view) {
      let filename = rest_view.to_owned()
      if filename.strip_suffix(".md") is Some(stem_view) {
        candidate_paths.push("\{specs_prefix}\{stem_view.to_owned()}-design.md")
      }
    }
    for cand in candidate_paths {
      match read_contained_markdown(ws_root, cand) {
        Ok(Some((dp, text, d))) => {
          files.push((dp, text))
          digests.push((dp, d))
        }
        Ok(None) => ()
        Err(reason) => return Err(reason)
      }
    }
  } else {
    return Err("Unsupported intent sync framework '\{framework.as_str()}'.")
  }
  files.sort_by((a, b) => a.0.compare(b.0))
  digests.sort_by((a, b) => a.0.compare(b.0))
  Ok((files, digests))
}

///|
/// Searches framework files in `ws_root` for a relocated artifact referencing
/// `target_uri` when the recorded `origin_path` is missing.
async fn find_relocated_framework_candidate(
  ws_root : @core.FolderPath,
  target_uri : @intent.PortableIntentUri,
) -> String? noraise {
  let platform = ws_root.platform()
  let root_real_str = @fs.realpath(ws_root.to_string()) catch {
    _ => return None
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ => return None
  }
  for
    sub in [
      "openspec/changes", "docs/superpowers/specs", "docs/superpowers/plans",
    ] {
    let dir_fp = @core.FolderPath::resolve(sub, ws_root) catch { _ => continue }
    let dir_abs = dir_fp.to_string()
    let exists = @fs.exists(dir_abs) catch { _ => false }
    if !exists {
      continue
    }
    let stack : Array[(String, String)] = [(dir_abs, sub)]
    while !stack.is_empty() {
      guard stack.pop() is Some((abs_d, rel_d)) else { break }
      let entries = @fs.readdir(abs_d, include_hidden=false, sort=true) catch {
        _ => continue
      }
      for name in entries {
        if name == "archive" {
          continue
        }
        let child_rel = "\{rel_d}/\{name}"
        let child_fp = @core.FolderPath::resolve(child_rel, ws_root) catch {
          _ => continue
        }
        let child_abs = child_fp.to_string()
        let ck = @fs.kind(child_abs, follow_symlink=false) catch {
          _ => continue
        }
        if ck is SymLink {
          continue
        }
        let creal_str = @fs.realpath(child_abs) catch { _ => continue }
        let creal = @core.FolderPath(creal_str, platform) catch {
          _ => continue
        }
        if !@core.is_physical_path_within_root(root_real, creal) {
          continue
        }
        match ck {
          Directory => stack.push((child_abs, child_rel))
          Regular =>
            if name.has_suffix(".md") {
              let bytes = @fs.read_file(child_abs).binary() catch {
                _ => continue
              }
              if @core.decode_lossless_utf8(bytes) is Some(text) {
                for uri in @intent.extract_portable_intent_uris(text) {
                  if uri.product_urn() == target_uri.product_urn() &&
                    uri.intent_id() == target_uri.intent_id() {
                    if child_rel.has_prefix("openspec/changes/") &&
                      child_rel.has_suffix("/proposal.md") {
                      return Some(
                        child_rel[:child_rel.length() - "/proposal.md".length()].to_owned(),
                      )
                    }
                    return Some(child_rel)
                  }
                }
              }
            }
          _ => ()
        }
      }
    }
  }
  None
}

///|
/// Checks whether `(target_workspace, framework, origin_path)` is already
/// linked in the locked durable local link index OR in any bundle inside the
/// authorized, locked `prod_ws`. Never scans arbitrary unregistered,
/// unauthorized, or unlocked workspaces, and redacts any existing path owned
/// by another product workspace that the caller is not authorized to read.
async fn App::find_existing_framework_link_authorized(
  self : App,
  index : @core.SyncLinkIndex,
  prod_ws : ResolvedWorkspace,
  prod_ws_key : @intent.WorkspaceKey,
  target_workspace : @intent.WorkspaceKey,
  framework : @intent.AdapterId,
  origin_path : @intent.DocumentPath,
) -> (String, String)? noraise {
  if index.find_by_framework_origin(target_workspace~, framework~, origin_path~)
    is Some(entry) {
    if entry.product_workspace() == prod_ws_key {
      let existing = entry.link().product_path().as_str()
      return Some(
        (
          existing,
          "Framework artifact '\{origin_path.as_str()}' is already linked to '\{existing}'.",
        ),
      )
    }
    let can_disclose = match
      self.resolve_peer_workspace_by_key(entry.product_workspace().as_str()) {
      Some(owner_rw) => self.authorize_sync_workspace(owner_rw, Read) is Allowed
      None => false
    }
    if can_disclose {
      let existing = entry.link().product_path().as_str()
      return Some(
        (
          existing,
          "Framework artifact '\{origin_path.as_str()}' is already linked to '\{existing}'.",
        ),
      )
    } else {
      return Some(
        (
          "<redacted>",
          "Framework artifact '\{origin_path.as_str()}' is already linked in another product workspace.",
        ),
      )
    }
  }
  let exists = @fs.exists(prod_ws.root.to_string()) catch { _ => false }
  if exists {
    let docs = scan_product_intent_docs(prod_ws.root)
    for d in docs {
      if d.link is Some(link) {
        if link.target_workspace() == target_workspace &&
          link.framework() == framework &&
          link.origin_path() == origin_path {
          let existing = link.product_path().as_str()
          return Some(
            (
              existing,
              "Framework artifact '\{origin_path.as_str()}' is already linked to '\{existing}'.",
            ),
          )
        }
      }
    }
  }
  None
}

///|
/// Loads the real OKF bundle directory containing `prod_path` inside `ws_root`
/// under strict `RealPath` confinement for evaluating active workflow gates.
async fn load_contained_okf_bundle(
  ws_root : @core.FolderPath,
  prod_path : @intent.DocumentPath,
) -> @okf.Bundle? noraise {
  let bundle_dir = match parent_rel_of(prod_path.as_str()) {
    Some(dir) => dir
    None => ""
  }
  let platform = ws_root.platform()
  let root_real_str = @fs.realpath(ws_root.to_string()) catch {
    _ => return None
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ => return None
  }
  let start_abs = if bundle_dir.is_empty() {
    ws_root.to_string()
  } else {
    let segs = bundle_dir.split("/").map(s => s.to_owned()).collect()
    let mut cur_fp = ws_root
    for seg in segs {
      if seg.is_empty() {
        continue
      }
      cur_fp = @core.FolderPath::resolve(seg, cur_fp) catch { _ => return None }
      let cur_str = cur_fp.to_string()
      let k = @fs.kind(cur_str, follow_symlink=false) catch { _ => return None }
      if k is SymLink || !(k is Directory) {
        return None
      }
      let real_str = @fs.realpath(cur_str) catch { _ => return None }
      let real_fp = @core.FolderPath(real_str, platform) catch {
        _ => return None
      }
      if !@core.is_physical_path_within_root(root_real, real_fp) {
        return None
      }
    }
    cur_fp.to_string()
  }
  let entries : Array[@okf.FileEntry] = []
  let stack : Array[(String, String)] = [(start_abs, bundle_dir)]
  while !stack.is_empty() && entries.length() < max_product_scan_files {
    guard stack.pop() is Some((abs_dir, rel_prefix)) else { break }
    let names = @fs.readdir(abs_dir, include_hidden=false, sort=true) catch {
      _ => continue
    }
    for name in names {
      if entries.length() >= max_product_scan_files {
        break
      }
      if name == ".git" || name == "_build" || name == "node_modules" {
        continue
      }
      let child_rel = if rel_prefix.is_empty() {
        name
      } else {
        "\{rel_prefix}/\{name}"
      }
      let child_fp = @core.FolderPath::resolve(child_rel, ws_root) catch {
        _ => continue
      }
      let child_abs = child_fp.to_string()
      let k = @fs.kind(child_abs, follow_symlink=false) catch { _ => continue }
      if k is SymLink {
        continue
      }
      let real_str = @fs.realpath(child_abs) catch { _ => continue }
      let real_fp = @core.FolderPath(real_str, platform) catch { _ => continue }
      if !@core.is_physical_path_within_root(root_real, real_fp) {
        continue
      }
      match k {
        Directory => stack.push((child_abs, child_rel))
        Regular =>
          if name.has_suffix(".md") ||
            name.has_suffix(".yaml") ||
            name.has_suffix(".yml") {
            let bytes = @fs.read_file(child_abs).binary() catch {
              _ => continue
            }
            guard @core.decode_lossless_utf8(bytes) is Some(text) else {
              continue
            }
            let sp = @okf.StorePath(child_rel) catch { _ => continue }
            entries.push({ path: sp, content: Text(text), })
          }
        _ => ()
      }
    }
  }
  let doc_set = @okf.DocumentSet(entries)
  let root_dir = if bundle_dir.is_empty() {
    @okf.StoreDir::root()
  } else {
    @okf.StoreDir(bundle_dir) catch {
      _ => @okf.StoreDir::root()
    }
  }
  Some(@okf.load_bundle(doc_set, root=root_dir))
}

///|
/// Inspects live workspace intent items through `self.machine` for real
/// packet-backed artifact facts during `ready` exit gate evaluation.
async fn App::inspect_live_intent_items_for_gate(
  self : App,
  ws : ResolvedWorkspace,
) -> Array[@app.WireIntentItem] noraise {
  let reply = self.analysis_executor().list_workspace_intent(ws.ws_ref) catch {
      _ => return []
    }
  reply.items.iter().collect()
}

///|
/// Creates missing parent directories one segment at a time with `0o755` on
/// Unix and strict `RealPath` containment verification before and after each
/// directory creation.
async fn ensure_sync_parent_dirs(
  ws_folder : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
  root_real : @core.FolderPath,
) -> Result[Unit, String] noraise {
  let platform = ws_folder.platform()
  let segs = clean_rel.as_str().split("/").map(s => s.to_owned()).collect()
  let mut cur_fp = ws_folder
  for i = 0; i < segs.length() - 1; i = i + 1 {
    cur_fp = @core.FolderPath::resolve(segs[i], cur_fp) catch {
      _ =>
        return Err(
          "Refused parent directory segment '\{segs[i]}' for '\{clean_rel.as_str()}'.",
        )
    }
    let cur_str = cur_fp.to_string()
    let exists = @fs.exists(cur_str) catch { _ => false }
    if exists {
      let k = @fs.kind(cur_str, follow_symlink=false) catch {
        err => return Err("Could not inspect '\{cur_str}': \{reason_of(err)}")
      }
      if k is SymLink || !(k is Directory) {
        return Err(
          "Refused parent segment '\{segs[i]}': path is a symlink or non-directory.",
        )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err => return Err("Could not resolve '\{cur_str}': \{reason_of(err)}")
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ => return Err("Invalid physical parent path '\{p_real_str}'.")
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          "Refused parent segment '\{segs[i]}': physical directory escapes workspace root.",
        )
      }
    } else {
      @fs.mkdir(
        cur_str,
        recursive=false,
        allow_exist=false,
        permission=shared_folder_mode,
      ) catch {
        @os_error.OSError(_) as err if err.is_EEXIST() => ()
        err =>
          return Err(
            "Could not create directory '\{cur_str}': \{reason_of(err)}",
          )
      }
      if !(@async.platform is Windows) {
        @fs.chmod(cur_str, shared_folder_mode) catch {
          _ => ()
        }
      }
      let k = @fs.kind(cur_str, follow_symlink=false) catch {
        err =>
          return Err(
            "Could not inspect created directory '\{cur_str}': \{reason_of(err)}",
          )
      }
      if k is SymLink || !(k is Directory) {
        return Err(
          "Refused created directory '\{segs[i]}': path is a symlink or non-directory.",
        )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err =>
          return Err(
            "Could not verify created directory '\{cur_str}': \{reason_of(err)}",
          )
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ => return Err("Invalid physical directory path '\{p_real_str}'.")
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          "Refused created directory '\{segs[i]}': escapes workspace root.",
        )
      }
    }
  }
  Ok(())
}

///|
priv enum PublishOutcome {
  Published(Array[String])
  PublishPathEscapes(path~ : String, reason~ : String)
  PublishTargetExists(path~ : String, reason~ : String)
  PublishStaleInput(
    path~ : String,
    expected_digest~ : String?,
    current_digest~ : String?,
    reason~ : String,
  )
  PublishPartialFailure(@app.WirePartialSyncFailure)
  PublishFailed(reason~ : String)
}

///|
priv struct StagedWrite {
  write : @intent.PlannedFileWrite
  ws_root : @core.FolderPath
  clean_rel : @core.AuthoringRelPath
  target_abs : String
  root_real : @core.FolderPath
  mut staged_temp : String?
  mut pre_write_bytes : Bytes?
  written_bytes : Bytes
  written_digest : @intent.ExactByteDigest
}

///|
/// Verifies all `expected_tokens` live on disk under lock using raw
/// unnormalized `ExactByteDigest`.
async fn verify_expected_tokens_under_lock(
  product_root : @core.FolderPath,
  framework_root : @core.FolderPath,
  tokens : ArrayView[@intent.ExpectedFileToken],
) -> PublishOutcome? noraise {
  for tok in tokens {
    let ws_root = match tok.workspace_role() {
      ProductWorkspace => product_root
      FrameworkWorkspace => framework_root
    }
    let (clean_rel, target_abs, _) = match
      verify_sync_workspace_target(ws_root, tok.path().as_str()) {
      Ok(triple) => triple
      Err(reason) =>
        return Some(PublishPathEscapes(path=tok.path().as_str(), reason~))
    }
    let exists = @fs.exists(target_abs) catch { _ => false }
    let live_digest : @intent.ExactByteDigest? = if exists {
      let bytes = @fs.read_file(target_abs).binary() catch {
        err =>
          return Some(
            PublishFailed(
              reason="Could not read '\{clean_rel.as_str()}' under lock: \{reason_of(err)}",
            ),
          )
      }
      Some(@intent.ExactByteDigest::of_bytes(bytes))
    } else {
      None
    }
    if live_digest != tok.expected_digest() {
      return Some(
        PublishStaleInput(
          path=clean_rel.as_str(),
          expected_digest=tok.expected_digest().map(d => d.as_str()),
          current_digest=live_digest.map(d => d.as_str()),
          reason="File '\{clean_rel.as_str()}' changed on disk since planning.",
        ),
      )
    }
  }
  None
}

///|
/// Stages, re-verifies under lock, and publishes a multi-file sync batch in
/// deterministic order: (a) framework files first, (b) product `x-intent-sync`
/// metadata second, and (c) durable local sync link index last. Attempts
/// reverse-order best-effort rollback and returns `PublishPartialFailure` if
/// any write fails after publishing at least one file.
async fn App::publish_sync_batch(
  self : App,
  product_workspace : @intent.WorkspaceKey,
  product_root : @core.FolderPath,
  framework_root : @core.FolderPath,
  writes : ArrayView[@intent.PlannedFileWrite],
  expected_tokens : ArrayView[@intent.ExpectedFileToken],
  next_link : @intent.SyncLink,
  recovery_action : String,
) -> PublishOutcome noraise {
  // 0. Fail closed before touching any workspace file if the durable link
  //    index is unreadable or corrupt (never overwrite a corrupt index).
  let _ = self.read_sync_link_index() catch {
    err => return PublishFailed(reason=err.message())
  }
  // 1. Order writes: framework files first (sorted), product files second (sorted).
  let fw_writes : Array[@intent.PlannedFileWrite] = []
  let prod_writes : Array[@intent.PlannedFileWrite] = []
  for w in writes {
    match w.workspace_role() {
      FrameworkWorkspace => fw_writes.push(w)
      ProductWorkspace => prod_writes.push(w)
    }
  }
  fw_writes.sort_by((a, b) => {
    a.path().as_str().lexical_compare(b.path().as_str())
  })
  prod_writes.sort_by((a, b) => {
    a.path().as_str().lexical_compare(b.path().as_str())
  })
  let ordered : Array[@intent.PlannedFileWrite] = []
  for w in fw_writes {
    ordered.push(w)
  }
  for w in prod_writes {
    ordered.push(w)
  }

  // 2. Verify physical containment for every target path under lock first.
  let staged_list : Array[StagedWrite] = []
  for w in ordered {
    let ws_root = match w.workspace_role() {
      ProductWorkspace => product_root
      FrameworkWorkspace => framework_root
    }
    let (clean_rel, target_abs, root_real) = match
      verify_sync_workspace_target(ws_root, w.path().as_str()) {
      Ok(triple) => triple
      Err(reason) => return PublishPathEscapes(path=w.path().as_str(), reason~)
    }
    let written_bytes = @utf8.encode(w.content())
    staged_list.push({
      write: w,
      ws_root,
      clean_rel,
      target_abs,
      root_real,
      staged_temp: None,
      pre_write_bytes: None,
      written_bytes,
      written_digest: @intent.ExactByteDigest::of_bytes(written_bytes),
    })
  }

  // 3. Re-verify all expected exact-byte concurrency tokens under lock.
  if verify_expected_tokens_under_lock(
      product_root, framework_root, expected_tokens,
    )
    is Some(err_outcome) {
    return err_outcome
  }

  // 4. Verify CreateFile targets do not already exist and capture pre-write
  //    snapshots for UpdateFile targets.
  for item in staged_list {
    let exists = @fs.exists(item.target_abs) catch { _ => false }
    match item.write.kind() {
      CreateFile =>
        if exists {
          return PublishTargetExists(
            path=item.clean_rel.as_str(),
            reason="Target file '\{item.clean_rel.as_str()}' already exists.",
          )
        }
      UpdateFile =>
        if exists {
          let prev = @fs.read_file(item.target_abs).binary() catch {
            err =>
              return PublishFailed(
                reason="Could not capture pre-write snapshot of '\{item.clean_rel.as_str()}': \{reason_of(err)}",
              )
          }
          item.pre_write_bytes = Some(prev)
        }
    }
  }

  let cleanup_unrenamed_temps = async fn() noraise {
    for item in staged_list {
      if item.staged_temp is Some(tmp) {
        remove_made(tmp) catch {
          _ => ()
        }
        item.staged_temp = None
      }
    }
  }

  // 5. Create missing parent directories segment-by-segment under containment
  //    and stage UpdateFile temp files via exclusive `CreateNew`.
  for item in staged_list {
    if parent_rel_of(item.clean_rel.as_str()) is Some(_) {
      match
        ensure_sync_parent_dirs(item.ws_root, item.clean_rel, item.root_real) {
        Ok(_) => ()
        Err(reason) => {
          cleanup_unrenamed_temps()
          return PublishPathEscapes(path=item.clean_rel.as_str(), reason~)
        }
      }
    }
    if item.write.kind() is UpdateFile {
      let (tmp_path, tmp_file) = create_beside_with_mode(
        item.target_abs,
        config_file_mode,
      ) catch {
        err => {
          cleanup_unrenamed_temps()
          return PublishFailed(
            reason="Could not create exclusive temp file for '\{item.clean_rel.as_str()}': \{reason_of(err)}",
          )
        }
      }
      item.staged_temp = Some(tmp_path)
      let write_res : Result[Unit, String] = try {
        defer tmp_file.close()
        tmp_file.write(item.written_bytes)
        Ok(())
      } catch {
        err =>
          Err("Could not write staged file '\{tmp_path}': \{reason_of(err)}")
      }
      if write_res is Err(reason) {
        cleanup_unrenamed_temps()
        return PublishFailed(reason~)
      }
      if !(@async.platform is Windows) {
        @fs.chmod(tmp_path, config_file_mode) catch {
          _ => ()
        }
      }
    }
  }

  // 6. Optional white-box hook right before final pre-publish verification.
  if self.intent_sync_before_publish_hook.val is Some(hook) {
    let first_path = if staged_list.is_empty() {
      ""
    } else {
      staged_list[0].clean_rel.as_str()
    }
    hook(first_path)
  }

  // 7. Re-verify physical containment and live ExactByteDigests immediately
  //    before publishing any file.
  for item in staged_list {
    match verify_sync_workspace_target(item.ws_root, item.clean_rel.as_str()) {
      Ok(_) => ()
      Err(reason) => {
        cleanup_unrenamed_temps()
        return PublishPathEscapes(path=item.clean_rel.as_str(), reason~)
      }
    }
  }
  if verify_expected_tokens_under_lock(
      product_root, framework_root, expected_tokens,
    )
    is Some(err_outcome) {
    cleanup_unrenamed_temps()
    return err_outcome
  }

  // 8. Publish each file atomically in staged order; on mid-batch failure,
  //    attempt reverse-order best-effort rollback and return PartialSyncFailure.
  let published : Array[StagedWrite] = []
  let rollback_and_report_extra = async fn(
    failed_idx : Int32,
    reason : String,
    include_index_remaining : Bool,
    extra_succeeded : String?,
    recovery_override : String?,
  ) -> PublishOutcome noraise {
    cleanup_unrenamed_temps()
    let succeeded_files = published.map(p => p.clean_rel.as_str())
    if extra_succeeded is Some(extra_path) {
      succeeded_files.push(extra_path)
    }
    let rolled_back_files : Array[String] = []
    let mut k = published.length() - 1
    while k >= 0 {
      let rec = published[k]
      let still_contained = verify_sync_workspace_target(
          rec.ws_root,
          rec.clean_rel.as_str(),
        )
        is Ok(_)
      let live_ok = if still_contained {
        let b = @fs.read_file(rec.target_abs).binary() catch {
          _ => Bytes::make(0, b'\x00')
        }
        @intent.ExactByteDigest::of_bytes(b) == rec.written_digest
      } else {
        false
      }
      if live_ok {
        match rec.write.kind() {
          CreateFile => {
            let removed = try {
              @fs.remove(rec.target_abs, allow_missing=true)
              true
            } catch {
              _ => false
            }
            if removed {
              rolled_back_files.push(rec.clean_rel.as_str())
            }
          }
          UpdateFile =>
            if rec.pre_write_bytes is Some(prev) {
              let restored = try {
                let (rb_tmp, rb_file) = create_beside_with_mode(
                  rec.target_abs,
                  config_file_mode,
                )
                errdefer (remove_made(rb_tmp) catch { _ => () })
                {
                  defer rb_file.close()
                  rb_file.write(prev)
                }
                if !(@async.platform is Windows) {
                  @fs.chmod(rb_tmp, config_file_mode) catch {
                    _ => ()
                  }
                }
                replace_file(rb_tmp, rec.target_abs)
                true
              } catch {
                _ => false
              }
              if restored {
                rolled_back_files.push(rec.clean_rel.as_str())
              }
            }
        }
      }
      k -= 1
    }
    let remaining_files : Array[String] = []
    for rem_i = failed_idx; rem_i < staged_list.length(); rem_i = rem_i + 1 {
      remaining_files.push(staged_list[rem_i].clean_rel.as_str())
    }
    if include_index_remaining {
      remaining_files.push("intent-sync-links.jsonl")
    }
    PublishPartialFailure({
      succeeded_files: ReadOnlyArray::from_array(succeeded_files),
      rolled_back_files: ReadOnlyArray::from_array(rolled_back_files),
      remaining_files: ReadOnlyArray::from_array(remaining_files),
      reason,
      recovery_action: recovery_override.unwrap_or(recovery_action),
    })
  }
  let rollback_and_report = async fn(
    failed_idx : Int32,
    reason : String,
    include_index_remaining : Bool,
  ) -> PublishOutcome noraise {
    rollback_and_report_extra(
      failed_idx,
      reason,
      include_index_remaining,
      None,
      None,
    )
  }

  for idx = 0; idx < staged_list.length(); idx = idx + 1 {
    let item = staged_list[idx]
    // Re-check containment immediately before opening/renaming each file.
    match verify_sync_workspace_target(item.ws_root, item.clean_rel.as_str()) {
      Ok(_) => ()
      Err(reason) =>
        if published.is_empty() {
          cleanup_unrenamed_temps()
          return PublishPathEscapes(path=item.clean_rel.as_str(), reason~)
        } else {
          return rollback_and_report(idx, reason, true)
        }
    }
    if self.intent_sync_fail_write_path.val == Some(item.clean_rel.as_str()) {
      let reason = "Injected mid-batch write failure on '\{item.clean_rel.as_str()}'."
      if published.is_empty() {
        cleanup_unrenamed_temps()
        return PublishFailed(reason~)
      } else {
        return rollback_and_report(idx, reason, true)
      }
    }
    match item.write.kind() {
      CreateFile => {
        // Track whether CreateNew actually created `item.target_abs` on disk
        // so a write failure AFTER creation can never leave an untracked
        // truncated file behind.
        let mut created_on_disk = false
        let create_res : Result[Unit, (Bool, String)] = try {
          let f = @fs.open(
            item.target_abs,
            mode=WriteOnly,
            create_mode=CreateNew,
            permission=config_file_mode,
            sync=Data,
          )
          created_on_disk = true
          {
            defer f.close()
            if self.intent_sync_fail_after_create_path.val ==
              Some(item.clean_rel.as_str()) {
              let prefix = if item.written_bytes.length() > 4 {
                item.written_bytes[:4].to_owned()
              } else {
                item.written_bytes
              }
              f.write(prefix)
              fail(
                "Injected write failure after CreateNew on '\{item.clean_rel.as_str()}'.",
              )
            }
            f.write(item.written_bytes)
          }
          if !(@async.platform is Windows) {
            @fs.chmod(item.target_abs, config_file_mode) catch {
              _ => ()
            }
          }
          Ok(())
        } catch {
          @os_error.OSError(_) as err if err.is_EEXIST() =>
            Err(
              (
                true,
                "Target file '\{item.clean_rel.as_str()}' was created concurrently.",
              ),
            )
          err =>
            Err(
              (
                false,
                "Could not create '\{item.clean_rel.as_str()}': \{reason_of(err)}",
              ),
            )
        }
        match create_res {
          Ok(_) => {
            published.push(item)
            if self.intent_sync_after_file_published_hook.val is Some(hook) {
              hook(item.clean_rel.as_str())
            }
          }
          Err((is_exist, reason)) =>
            if created_on_disk {
              // File was already created on disk before write failed; close
              // already ran via defer, so attempt immediate cleanup now.
              let cleanup_ok = if self.intent_sync_fail_cleanup_path.val ==
                Some(item.clean_rel.as_str()) {
                false
              } else {
                try {
                  @fs.remove(item.target_abs, allow_missing=true)
                  true
                } catch {
                  _ => false
                }
              }
              if cleanup_ok {
                if published.is_empty() {
                  cleanup_unrenamed_temps()
                  return PublishFailed(reason~)
                } else {
                  return rollback_and_report(idx, reason, true)
                }
              } else {
                // Cleanup of the partially written file failed: reuse the
                // containment- and digest-guarded rollback helper so any
                // intervening external edit to earlier files is preserved.
                return rollback_and_report_extra(
                  idx,
                  "\{reason} Cleanup of partially written file '\{item.clean_rel.as_str()}' also failed.",
                  true,
                  Some(item.clean_rel.as_str()),
                  Some(
                    "Remove or inspect partially written '\{item.clean_rel.as_str()}', then run: \{recovery_action}",
                  ),
                )
              }
            } else if published.is_empty() {
              cleanup_unrenamed_temps()
              if is_exist {
                return PublishTargetExists(
                  path=item.clean_rel.as_str(),
                  reason~,
                )
              } else {
                return PublishFailed(reason~)
              }
            } else {
              return rollback_and_report(idx, reason, true)
            }
        }
      }
      UpdateFile => {
        guard item.staged_temp is Some(tmp_path) else {
          if published.is_empty() {
            cleanup_unrenamed_temps()
            return PublishFailed(
              reason="Missing staged temp file for '\{item.clean_rel.as_str()}'.",
            )
          } else {
            return rollback_and_report(
              idx,
              "Missing staged temp file for '\{item.clean_rel.as_str()}'.",
              true,
            )
          }
        }
        let rename_res : Result[Unit, String] = try {
          replace_file(tmp_path, item.target_abs)
          Ok(())
        } catch {
          err =>
            Err(
              "Atomic rename failed for '\{item.clean_rel.as_str()}': \{reason_of(err)}",
            )
        }
        match rename_res {
          Ok(_) => {
            item.staged_temp = None
            published.push(item)
          }
          Err(reason) =>
            if published.is_empty() {
              cleanup_unrenamed_temps()
              return PublishFailed(reason~)
            } else {
              return rollback_and_report(idx, reason, true)
            }
        }
      }
    }
  }

  // 9. Phase (c): persist updated durable local sync link index LAST.
  let current_index = self.read_sync_link_index() catch {
    err =>
      if published.is_empty() {
        return PublishFailed(reason=err.message())
      } else {
        return rollback_and_report(staged_list.length(), err.message(), true)
      }
  }
  let next_index = current_index.upsert(product_workspace~, next_link)
  match self.write_sync_link_index(next_index) {
    Ok(_) => ()
    Err(reason) =>
      if published.is_empty() {
        return PublishFailed(reason~)
      } else {
        return rollback_and_report(staged_list.length(), reason, true)
      }
  }

  self.states.known.remove(product_root.to_string())
  self.states.known.remove(framework_root.to_string())
  Published(published.map(p => p.clean_rel.as_str()))
}

///|
/// Inspects live sync status and drift across product intent documents and the
/// durable outside-Git sync link index (`intent_sync_status`). Read-only.
async fn App::intent_sync_status(
  self : App,
  request : @app.IntentSyncStatusRequest,
) -> @app.IntentSyncStatusReply noraise {
  let prod_ws = match self.resolve_sync_workspace(request.workspace) {
    Ok(rw) => rw
    Err(reason) => return Unavailable(reason~)
  }
  match self.authorize_sync_workspace(prod_ws, Read) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  let exists = @fs.exists(prod_ws.root.to_string()) catch { _ => false }
  if !exists {
    return Unavailable(
      reason="Workspace folder is missing: \{prod_ws.root.to_string()}.",
    )
  }
  let prod_ws_key = @intent.WorkspaceKey(prod_ws.sync_workspace_key()) catch {
    _ =>
      return Unavailable(
        reason="Invalid product workspace key '\{prod_ws.sync_workspace_key()}'.",
      )
  }
  let prod_lookup_keys = prod_ws.lookup_workspace_keys()
  let scanned = scan_product_intent_docs(prod_ws.root)
  let index = self.read_sync_link_index() catch {
    err => return Unavailable(reason=err.message())
  }

  // Build map of live scanned docs by path and by portable identity.
  let docs_by_path : Map[String, ScannedProductDoc] = Map([])
  let docs_by_identity : Map[String, ScannedProductDoc] = Map([])
  for d in scanned {
    docs_by_path[d.path.as_str()] = d
    if d.link is Some(l) {
      let id_key = "\{l.product_urn().as_str()}\u{0}\{l.intent_id().as_str()}"
      docs_by_identity[id_key] = d
    }
  }

  // Merge links discovered from product frontmatter and durable outside-Git
  // index entries STRICTLY scoped to `prod_ws`, without duplicating
  // relocated items or disclosing links owned by other product workspaces.
  let merged_links : Array[(@intent.SyncLink, String?)] = []
  let seen_identity : Map[String, Bool] = Map([])
  for d in scanned {
    if d.link is Some(link) {
      let id_key = "\{link.product_urn().as_str()}\u{0}\{link.intent_id().as_str()}\u{0}\{link.framework().as_str()}"
      if !seen_identity.contains(id_key) {
        seen_identity[id_key] = true
        let mut relocated : String? = None
        for lookup_key in prod_lookup_keys {
          match
            index.find_by_portable_identity(
              product_workspace=lookup_key,
              product_urn=link.product_urn(),
              intent_id=link.intent_id(),
            ) {
            Some(entry) if entry.link().product_path() != link.product_path() => {
              relocated = Some(link.product_path().as_str())
              break
            }
            _ => ()
          }
        }
        merged_links.push((link, relocated))
      }
    }
  }
  ignore(prod_ws_key)
  for lookup_key in prod_lookup_keys {
    for entry in index.entries_for_product_workspace(lookup_key) {
      let idx_link = entry.link()
      let id_key = "\{idx_link.product_urn().as_str()}\u{0}\{idx_link.intent_id().as_str()}\u{0}\{idx_link.framework().as_str()}"
      if !seen_identity.contains(id_key) {
        seen_identity[id_key] = true
        let p_key = "\{idx_link.product_urn().as_str()}\u{0}\{idx_link.intent_id().as_str()}"
        match docs_by_identity.get(p_key) {
          Some(moved_doc) =>
            merged_links.push(
              (
                idx_link.with_product_path(moved_doc.path),
                Some(moved_doc.path.as_str()),
              ),
            )
          None => merged_links.push((idx_link, None))
        }
      }
    }
  }

  let status_items : Array[@app.WireSyncStatusItem] = []
  for pair in merged_links {
    let (link, relocated_product_path) = pair
    if request.item is Some(filter) {
      let f = filter.trim().to_owned()
      let matches = link.product_path().as_str() == f ||
        link.intent_id().as_str() == f ||
        link.origin_path().as_str() == f
      if !matches {
        continue
      }
    }
    let live_prod = docs_by_path.get(link.product_path().as_str())
    let current_prod_fp = live_prod.map(d => {
      @intent.SemanticFingerprint::of_product_document(d.raw_text)
    })
    let prod_exact = live_prod.map(d => d.exact_digest.as_str())
    let peer_ws = self.resolve_peer_workspace_by_key(
      link.target_workspace().as_str(),
    )
    match peer_ws {
      None => {
        let uri = link.portable_uri()
        status_items.push({
          link: @core.sync_link_to_wire(link),
          drift: PeerWorkspaceUnavailable(
            uri=uri.as_str(),
            reason="Peer workspace '\{link.target_workspace().as_str()}' is not registered or unavailable.",
          ),
          current_product_fingerprint: current_prod_fp.map(f => f.as_str()),
          current_framework_fingerprint: None,
          product_exact_digest: prod_exact,
          framework_exact_digest: None,
          relocated_product_path,
          relocation_candidate: None,
        })
      }
      Some(target_rw) => {
        match self.authorize_sync_workspace(target_rw, Read) {
          Denied(workspace~, permission~, reason~) =>
            return UnauthorizedWorkspace(
              workspace~,
              permission=permission.as_str(),
              reason~,
            )
          Allowed => ()
        }
        let (fw_files, fw_digests) = match
          read_framework_artifact_snapshot(
            target_rw.root,
            link.framework(),
            link.origin_path(),
          ) {
          Ok(snap) => snap
          Err(_) => ([], [])
        }
        let current_fw_fp : @intent.SemanticFingerprint? = if fw_files.is_empty() {
          None
        } else {
          Some(@intent.SemanticFingerprint::of_framework_files(fw_files[:]))
        }
        let fw_exact = @core.combined_framework_exact_digest(fw_digests[:]).map(d => {
            d.as_str()
          },
        )
        let drift = @intent.classify_drift(
          recorded_product=link.product_fingerprint(),
          recorded_framework=link.framework_fingerprint(),
          current_product=current_prod_fp,
          current_framework=current_fw_fp,
        )
        let relocation_candidate : String? = if drift is MissingFramework {
          find_relocated_framework_candidate(
            target_rw.root,
            link.portable_uri(),
          )
        } else {
          None
        }
        status_items.push({
          link: @core.sync_link_to_wire(link),
          drift: @core.drift_state_to_wire(drift),
          current_product_fingerprint: current_prod_fp.map(f => f.as_str()),
          current_framework_fingerprint: current_fw_fp.map(f => f.as_str()),
          product_exact_digest: prod_exact,
          framework_exact_digest: fw_exact,
          relocated_product_path,
          relocation_candidate,
        })
      }
    }
  }
  status_items.sort_by((a, b) => {
    a.link.product_path.lexical_compare(b.link.product_path)
  })
  Status(
    workspace=request.workspace.workspace,
    items=ReadOnlyArray::from_array(status_items),
  )
}

///|
fn infer_framework_from_path(raw_path : String) -> @intent.AdapterId {
  let norm = raw_path.replace_all(old="\\", new="/")
  if norm.has_prefix("docs/superpowers/") || norm.has_suffix("-design.md") {
    @intent.AdapterId::superpowers()
  } else {
    @intent.AdapterId::openspec()
  }
}

///|
/// Adopts an unlinked framework artifact into a product knowledge bundle
/// (`adopt_intent`). Writes only when `dry_run == false`.
async fn App::adopt_intent(
  self : App,
  request : @app.AdoptIntentRequest,
) -> @app.AdoptIntentReply noraise {
  let prod_ws = match self.resolve_sync_workspace(request.workspace) {
    Ok(rw) => rw
    Err(reason) => return Failed(reason~)
  }
  let source_ref = request.source_workspace.unwrap_or(request.workspace)
  let fw_ws = match self.resolve_sync_workspace(source_ref) {
    Ok(rw) => rw
    Err(reason) =>
      return PeerWorkspaceUnavailable(uri=request.framework_path, reason~)
  }
  // Per-workspace authorization BEFORE acquiring locks or accessing disk.
  match self.authorize_sync_workspace(fw_ws, Read) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  if !request.dry_run {
    match self.authorize_sync_workspace(prod_ws, Write) {
      Denied(workspace~, permission~, reason~) =>
        return UnauthorizedWorkspace(
          workspace~,
          permission=permission.as_str(),
          reason~,
        )
      Allowed => ()
    }
  } else {
    match self.authorize_sync_workspace(prod_ws, Read) {
      Denied(workspace~, permission~, reason~) =>
        return UnauthorizedWorkspace(
          workspace~,
          permission=permission.as_str(),
          reason~,
        )
      Allowed => ()
    }
  }

  let platform = prod_ws.root.platform()
  ignore(
    @core.AuthoringRelPath(request.bundle, @core.Platform::Windows) catch {
      err =>
        return PathEscapesWorkspace(path=request.bundle, reason=err.message())
    },
  )
  let bundle_rel = @core.AuthoringRelPath(request.bundle, platform) catch {
    err =>
      return PathEscapesWorkspace(path=request.bundle, reason=err.message())
  }
  ignore(
    @core.AuthoringRelPath(request.framework_path, @core.Platform::Windows) catch {
      err =>
        return PathEscapesWorkspace(
          path=request.framework_path,
          reason=err.message(),
        )
    },
  )
  let origin_rel = @core.AuthoringRelPath(request.framework_path, platform) catch {
    err =>
      return PathEscapesWorkspace(
        path=request.framework_path,
        reason=err.message(),
      )
  }
  let bundle_path = @intent.DocumentPath(bundle_rel.as_str()) catch {
    _ =>
      return PathEscapesWorkspace(
        path=request.bundle,
        reason="Bundle path is invalid.",
      )
  }
  let origin_path = @intent.DocumentPath(origin_rel.as_str()) catch {
    _ =>
      return PathEscapesWorkspace(
        path=request.framework_path,
        reason="Framework path is invalid.",
      )
  }
  let framework = match request.framework {
    Some(fw) =>
      @intent.AdapterId(fw.to_string()) catch {
        _ =>
          return Failed(
            reason="Invalid framework identifier '\{fw.to_string()}'.",
          )
      }
    None => infer_framework_from_path(origin_path.as_str())
  }
  let adapter = @core.sync_adapter_for(framework, platform~) catch {
    err => return Failed(reason=err.message())
  }
  let intent_id_opt : @intent.IntentKey? = match request.intent_id {
    Some(raw) =>
      Some(
        @intent.IntentKey(raw) catch {
          _ => return Failed(reason="Invalid intent_id '\{raw}'.")
        },
      )
    None => None
  }
  let prod_ws_key = @intent.WorkspaceKey(prod_ws.sync_workspace_key()) catch {
    _ =>
      return Failed(
        reason="Invalid product workspace key '\{prod_ws.sync_workspace_key()}'.",
      )
  }
  let target_ws_key = @intent.WorkspaceKey(fw_ws.sync_workspace_key()) catch {
    _ =>
      return Failed(
        reason="Invalid workspace key '\{fw_ws.sync_workspace_key()}'.",
      )
  }
  let product_urn = default_product_urn_for(prod_ws)

  let run_adopt = async fn() -> @app.AdoptIntentReply noraise {
    let index = self.read_sync_link_index() catch {
      err => return Failed(reason=err.message())
    }
    if self.find_existing_framework_link_authorized(
        index, prod_ws, prod_ws_key, target_ws_key, framework, origin_path,
      )
      is Some((existing, reason)) {
      return AlreadyLinked(existing~, reason~)
    }
    let (fw_files, fw_digests) = match
      read_framework_artifact_snapshot(fw_ws.root, framework, origin_path) {
      Ok(snap) => snap
      Err(reason) =>
        if reason.contains("symlink") || reason.contains("escapes") {
          return PathEscapesWorkspace(path=origin_path.as_str(), reason~)
        } else {
          return Failed(reason~)
        }
    }
    let plan = adapter.plan_adopt(
      @intent.AdoptInput(
        product_urn~,
        bundle_path~,
        intent_id=intent_id_opt,
        target_workspace=target_ws_key,
        origin_path~,
        framework_files=fw_files,
        framework_digests=fw_digests,
      ),
    ) catch {
      InvalidPath(input~, reason~) =>
        return PathEscapesWorkspace(path=input, reason~)
      AlreadyLinked(existing~) =>
        return AlreadyLinked(
          existing~,
          reason="Artifact is already linked to '\{existing}'.",
        )
      err => return Failed(reason=err.message())
    }
    // Check target product file doesn't exist yet even in dry-run? On dry-run
    // report the plan; on apply, publish_sync_batch enforces CreateNew.
    if request.dry_run {
      return Planned(
        link=@core.sync_link_to_wire(plan.link()),
        writes=ReadOnlyArray::from_array(
          plan.writes().iter().map(@core.planned_write_to_wire).collect(),
        ),
        expected_tokens=ReadOnlyArray::from_array(
          plan
          .expected_tokens()
          .iter()
          .map(@core.expected_token_to_wire)
          .collect(),
        ),
      )
    }
    let recovery = "mission-control intent adopt \{origin_path.as_str()} --bundle \{bundle_path.as_str()} --framework \{framework.as_str()}"
    match
      self.publish_sync_batch(
        prod_ws_key,
        prod_ws.root,
        fw_ws.root,
        plan.writes()[:],
        plan.expected_tokens()[:],
        plan.link(),
        recovery,
      ) {
      Published(files) => {
        self.bump_workspace_generation(prod_ws.ws_ref.workspace)
        Adopted(
          link=@core.sync_link_to_wire(plan.link()),
          written_files=ReadOnlyArray::from_array(files),
        )
      }
      PublishPathEscapes(path~, reason~) => PathEscapesWorkspace(path~, reason~)
      PublishTargetExists(path~, reason~) => TargetAlreadyExists(path~, reason~)
      PublishStaleInput(path~, reason~, ..) => StaleInput(path~, reason~)
      PublishPartialFailure(report) => PartialSyncFailure(report)
      PublishFailed(reason~) => Failed(reason~)
    }
  }

  match self.with_intent_sync_locks([prod_ws.root, fw_ws.root], run_adopt) {
    Ok(reply) => reply
    Err(reason) => Failed(reason~)
  }
}

///|
/// Materializes a `Ready` product intent document into native framework files
/// (`materialize_intent`), checking Change 1's active `refine -> deliver`
/// `ready` exit gate when one is active. Writes only when `dry_run == false`.
async fn App::materialize_intent(
  self : App,
  request : @app.MaterializeIntentRequest,
) -> @app.MaterializeIntentReply noraise {
  self.materialize_with_work(request, None)
}

///|
/// Both entry points share planning, live gate checks and batch publication.
/// A tracked publication additionally holds its ledger lock inside the
/// workspace and index locks, through the final durable work update.
async fn App::materialize_with_work(
  self : App,
  request : @app.MaterializeIntentRequest,
  work : Tracked?,
) -> @app.MaterializeIntentReply noraise {
  let prod_ws = match self.resolve_sync_workspace(request.workspace) {
    Ok(rw) => rw
    Err(reason) => return Failed(reason~)
  }
  let target_ref = request.target_workspace.unwrap_or(request.workspace)
  let fw_ws = match self.resolve_sync_workspace(target_ref) {
    Ok(rw) => rw
    Err(reason) =>
      return PeerWorkspaceUnavailable(uri=request.product_intent, reason~)
  }
  // Per-workspace authorization BEFORE locking or touching disk.
  match self.authorize_sync_workspace(prod_ws, Read) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  if !request.dry_run {
    match self.authorize_sync_workspace(prod_ws, Write) {
      Denied(workspace~, permission~, reason~) =>
        return UnauthorizedWorkspace(
          workspace~,
          permission=permission.as_str(),
          reason~,
        )
      Allowed => ()
    }
    match self.authorize_sync_workspace(fw_ws, Write) {
      Denied(workspace~, permission~, reason~) =>
        return UnauthorizedWorkspace(
          workspace~,
          permission=permission.as_str(),
          reason~,
        )
      Allowed => ()
    }
  } else {
    match self.authorize_sync_workspace(fw_ws, Read) {
      Denied(workspace~, permission~, reason~) =>
        return UnauthorizedWorkspace(
          workspace~,
          permission=permission.as_str(),
          reason~,
        )
      Allowed => ()
    }
  }

  let platform = prod_ws.root.platform()
  let framework = @intent.AdapterId(request.framework.to_string()) catch {
    _ =>
      return Failed(
        reason="Invalid framework identifier '\{request.framework.to_string()}'.",
      )
  }
  let adapter = @core.sync_adapter_for(framework, platform~) catch {
    err => return Failed(reason=err.message())
  }
  let prod_ws_key = @intent.WorkspaceKey(prod_ws.sync_workspace_key()) catch {
    _ =>
      return Failed(
        reason="Invalid product workspace key '\{prod_ws.sync_workspace_key()}'.",
      )
  }
  let target_ws_key = @intent.WorkspaceKey(fw_ws.sync_workspace_key()) catch {
    _ =>
      return Failed(
        reason="Invalid target workspace key '\{fw_ws.sync_workspace_key()}'.",
      )
  }
  let default_urn = default_product_urn_for(prod_ws)

  let run_materialize = async fn() -> @app.MaterializeIntentReply noraise {
    if work is Some(record) {
      match self.recover_publication(prod_ws, record) {
        Some(reply) => return reply
        None => ()
      }
    }
    let (prod_path, prod_text, prod_digest) = match
      read_contained_markdown(prod_ws.root, request.product_intent) {
      Ok(Some(triple)) => triple
      Ok(None) =>
        return Failed(
          reason="Product intent file '\{request.product_intent}' does not exist.",
        )
      Err(reason) =>
        return PathEscapesWorkspace(path=request.product_intent, reason~)
    }
    let prod_doc = @intent.parse_product_intent_document(
      path=prod_path,
      raw_text=prod_text,
      default_product_urn=default_urn,
      exact_digest=prod_digest,
    ) catch {
      err => return Failed(reason=err.message())
    }
    if !(prod_doc.status() is Ready) {
      return NotReady(
        reason="Product intent '\{prod_path.as_str()}' must have status 'Ready' before materializing (found '\{prod_doc.status().as_str()}').",
      )
    }
    // Evaluate Change 1's active `refine -> deliver` `ready` exit gate against
    // REAL workspace/bundle artifact facts (fail closed if workflow config
    // cannot be read or any required artifact is missing; never trust
    // self-declared frontmatter lists such as `x-ready-artifacts`).
    let selected_files = if work is Some(_) {
      self.read_workflow_files_strict_for(prod_ws.ws_ref)
    } else {
      self.read_workflow_files_for(prod_ws.ws_ref)
    }
    let wf_files = match selected_files {
      Ok(files) => files
      Err(reason) =>
        return NotReady(
          reason="Cannot evaluate active workflow ready exit gate: \{reason}",
        )
    }
    let ws_wf = @core.WorkspaceWorkflow::of_files(wf_files)
    if @core.has_active_ready_exit_gate(ws_wf) {
      let bundle_opt = load_contained_okf_bundle(prod_ws.root, prod_path)
      let live_items = self.inspect_live_intent_items_for_gate(prod_ws)
      let observed = @okf.Instant::of_millis((self.now)().to_int64())
      match
        @core.evaluate_ready_exit_gate_for_bundle(
          ws_wf,
          bundle_opt,
          prod_path.as_str(),
          prod_doc.product_urn(),
          prod_doc.intent_id(),
          live_items[:],
          observed~,
        ) {
        GateUnsatisfied(reason~, ..) => return NotReady(reason~)
        GateNotActive | GateSatisfied => ()
      }
    }
    let index = self.read_sync_link_index() catch {
      err => return Failed(reason=err.message())
    }
    if index.find_by_portable_identity(
        product_workspace=prod_ws_key,
        product_urn=prod_doc.product_urn(),
        intent_id=prod_doc.intent_id(),
      )
      is Some(existing) &&
      existing.link().framework() == framework {
      return AlreadyLinked(
        existing=existing.link().origin_path().as_str(),
        reason="Product intent '\{prod_path.as_str()}' is already linked to '\{existing.link().origin_path().as_str()}'.",
      )
    }
    let plan = adapter.plan_materialize(
      @intent.MaterializeInput(
        product_doc=prod_doc,
        slug=request.slug,
        target_workspace=target_ws_key,
        capability=request.capability,
        date=request.date,
      ),
    ) catch {
      NotReady(reason~) => return NotReady(reason~)
      AlreadyLinked(existing~) =>
        return AlreadyLinked(
          existing~,
          reason="Product intent is already linked to '\{existing}'.",
        )
      InvalidPath(input~, reason~) =>
        return PathEscapesWorkspace(path=input, reason~)
      err => return Failed(reason=err.message())
    }
    if request.dry_run {
      return Planned(
        link=@core.sync_link_to_wire(plan.link()),
        writes=ReadOnlyArray::from_array(
          plan.writes().iter().map(@core.planned_write_to_wire).collect(),
        ),
        expected_tokens=ReadOnlyArray::from_array(
          plan
          .expected_tokens()
          .iter()
          .map(@core.expected_token_to_wire)
          .collect(),
        ),
      )
    }
    if work is Some(record) {
      if self.reserve_outputs(
          prod_ws,
          record,
          plan.link(),
          plan.writes()[:],
          prod_digest,
          ws_wf,
        )
        is Err(reason) {
        return NotReady(reason~)
      }
    }
    let recovery = "mission-control intent reconcile \{prod_path.as_str()}"
    match
      self.publish_sync_batch(
        prod_ws_key,
        prod_ws.root,
        fw_ws.root,
        plan.writes()[:],
        plan.expected_tokens()[:],
        plan.link(),
        recovery,
      ) {
      Published(files) => {
        self.bump_workspace_generation(prod_ws.ws_ref.workspace)
        self.bump_workspace_generation(fw_ws.ws_ref.workspace)
        if work is Some(record) {
          if self.finish_publication(record) is Refused(reason) {
            return Failed(reason~)
          }
        }
        Materialized(
          link=@core.sync_link_to_wire(plan.link()),
          written_files=ReadOnlyArray::from_array(files),
        )
      }
      PublishPathEscapes(path~, reason~) => PathEscapesWorkspace(path~, reason~)
      PublishTargetExists(path~, reason~) => TargetAlreadyExists(path~, reason~)
      PublishStaleInput(path~, reason~, ..) => StaleInput(path~, reason~)
      PublishPartialFailure(report) => PartialSyncFailure(report)
      PublishFailed(reason~) => Failed(reason~)
    }
  }

  match
    self.with_intent_sync_locks([prod_ws.root, fw_ws.root], async fn() -> @app.MaterializeIntentReply noraise {
      if work is None {
        return run_materialize()
      }
      let mut reply : @app.MaterializeIntentReply = Failed(
        reason="Cannot lock the discovery.",
      )
      self.workflow_ledger.store.val.with_project_lock(
        request.workspace.project,
        () => reply = run_materialize(),
      ) catch {
        err => return Failed(reason=err.message())
      }
      reply
    }) {
    Ok(reply) => reply
    Err(reason) => Failed(reason~)
  }
}

///|
/// Locates the `SyncLink` for `product_intent_arg` by inspecting product
/// frontmatter first and falling back to the durable local sync link index.
async fn App::locate_sync_link_for(
  self : App,
  prod_ws : ResolvedWorkspace,
  product_intent_arg : String,
) -> Result[(@intent.SyncLink, @intent.ProductIntentDoc?), String] noraise {
  let default_urn = default_product_urn_for(prod_ws)
  let read_res = read_contained_markdown(prod_ws.root, product_intent_arg)
  let prod_doc_opt : @intent.ProductIntentDoc? = match read_res {
    Ok(Some((dp, text, digest))) => {
      let parsed = @intent.parse_product_intent_document(
        path=dp,
        raw_text=text,
        default_product_urn=default_urn,
        exact_digest=digest,
      ) catch {
        err => return Err(err.message())
      }
      Some(parsed)
    }
    Ok(None) => None
    Err(reason) => return Err(reason)
  }
  if prod_doc_opt is Some(doc) && doc.existing_link() is Some(link) {
    return Ok((link, Some(doc)))
  }
  let prod_lookup_keys = prod_ws.lookup_workspace_keys()
  if prod_lookup_keys.is_empty() {
    return Err(
      "Invalid product workspace key '\{prod_ws.sync_workspace_key()}'.",
    )
  }
  let index = self.read_sync_link_index() catch {
    err => return Err(err.message())
  }
  if (Some(@intent.DocumentPath(product_intent_arg)) catch { _ => None })
    is Some(dp) {
    for lookup_key in prod_lookup_keys {
      if index.find_by_product_path(product_workspace=lookup_key, dp)
        is Some(entry) {
        return Ok((entry.link(), prod_doc_opt))
      }
    }
  }
  for lookup_key in prod_lookup_keys {
    for entry in index.entries_for_product_workspace(lookup_key) {
      let l = entry.link()
      if l.intent_id().as_str() == product_intent_arg ||
        l.product_path().as_str() == product_intent_arg {
        return Ok((l, prod_doc_opt))
      }
    }
  }
  Err("No intent sync link found for '\{product_intent_arg}'.")
}

///|
/// Plans a reviewable reconcile draft with canonical `draft_digest`, expected
/// exact-byte tokens, and explicit conflicts (`plan_intent_reconcile`).
/// Always read-only.
async fn App::plan_intent_reconcile(
  self : App,
  request : @app.PlanIntentReconcileRequest,
) -> @app.IntentReconcileDraftReply noraise {
  let prod_ws = match self.resolve_sync_workspace(request.workspace) {
    Ok(rw) => rw
    Err(reason) => return Failed(reason~)
  }
  match self.authorize_sync_workspace(prod_ws, Read) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  let (link, prod_doc_opt) = match
    self.locate_sync_link_for(prod_ws, request.product_intent) {
    Ok(pair) => pair
    Err(reason) =>
      if reason.contains("symlink") ||
        reason.contains("escapes") ||
        reason.contains("traversal") ||
        reason.contains("relative") ||
        reason.contains("Windows") {
        return PathEscapesWorkspace(path=request.product_intent, reason~)
      } else {
        return Failed(reason~)
      }
  }
  let fw_ws = match
    self.resolve_peer_workspace_by_key(link.target_workspace().as_str()) {
    Some(rw) => rw
    None =>
      return PeerWorkspaceUnavailable(
        uri=link.portable_uri().as_str(),
        reason="Peer workspace '\{link.target_workspace().as_str()}' is not registered or unavailable.",
      )
  }
  match self.authorize_sync_workspace(fw_ws, Read) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  let (fw_files, fw_digests) = match
    read_framework_artifact_snapshot(
      fw_ws.root,
      link.framework(),
      link.origin_path(),
    ) {
    Ok(snap) => snap
    Err(reason) =>
      return PathEscapesWorkspace(path=link.origin_path().as_str(), reason~)
  }
  let adapter = @core.sync_adapter_for(
    link.framework(),
    platform=prod_ws.root.platform(),
  ) catch {
    err => return Failed(reason=err.message())
  }
  let decisions = request.resolutions
    .iter()
    .map(@core.conflict_decision_from_wire)
    .collect()
  let draft = adapter.plan_reconcile(
    @intent.ReconcileInput(
      link~,
      product_doc=prod_doc_opt,
      framework_files=fw_files,
      framework_digests=fw_digests,
      resolutions=decisions,
    ),
  ) catch {
    err => return Failed(reason=err.message())
  }
  let prod_exact = prod_doc_opt.map(d => d.exact_digest().as_str())
  let fw_exact = @core.combined_framework_exact_digest(fw_digests[:]).map(d => {
    d.as_str()
  })
  Draft(
    link=@core.sync_link_to_wire(draft.link()),
    drift=@core.drift_state_to_wire(draft.drift()),
    draft_digest=draft.draft_digest().as_str(),
    current_product_fingerprint=draft
      .current_product_fingerprint()
      .map(f => f.as_str()),
    current_framework_fingerprint=draft
      .current_framework_fingerprint()
      .map(f => f.as_str()),
    product_exact_digest=prod_exact,
    framework_exact_digest=fw_exact,
    conflicts=ReadOnlyArray::from_array(
      draft.conflicts().iter().map(@core.sync_conflict_to_wire).collect(),
    ),
    resolutions=ReadOnlyArray::from_array(
      draft.resolutions().iter().map(@core.conflict_decision_to_wire).collect(),
    ),
    writes=ReadOnlyArray::from_array(
      draft.writes().iter().map(@core.planned_write_to_wire).collect(),
    ),
    expected_tokens=ReadOnlyArray::from_array(
      draft.expected_tokens().iter().map(@core.expected_token_to_wire).collect(),
    ),
    approval_required=draft.approval_required(),
  )
}

///|
/// Applies a reviewed reconcile draft only when `approved == true`, live
/// exact-byte concurrency tokens match, and the recomputed canonical
/// `draft_digest` matches (`apply_intent_reconcile`).
async fn App::apply_intent_reconcile(
  self : App,
  request : @app.ApplyIntentReconcileRequest,
) -> @app.ApplyIntentReconcileReply noraise {
  if !request.approved {
    return ApprovalRequired(
      reason="Reconciliation requires explicit approval (`approved = true`).",
    )
  }
  let parsed_draft_digest = @intent.DraftDigest(request.draft_digest) catch {
    _ =>
      return DraftDigestMismatch(
        expected_digest=request.draft_digest,
        actual_digest="",
        reason="Malformed draft_digest '\{request.draft_digest}'.",
      )
  }
  let prod_ws = match self.resolve_sync_workspace(request.workspace) {
    Ok(rw) => rw
    Err(reason) => return Failed(reason~)
  }
  // Check read/write on product workspace before locking or reading disk.
  match self.authorize_sync_workspace(prod_ws, Read) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  match self.authorize_sync_workspace(prod_ws, Write) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  let (initial_link, _) = match
    self.locate_sync_link_for(prod_ws, request.product_intent) {
    Ok(pair) => pair
    Err(reason) =>
      if reason.contains("symlink") ||
        reason.contains("escapes") ||
        reason.contains("traversal") {
        return PathEscapesWorkspace(path=request.product_intent, reason~)
      } else {
        return Failed(reason~)
      }
  }
  let fw_ws = match
    self.resolve_peer_workspace_by_key(initial_link.target_workspace().as_str()) {
    Some(rw) => rw
    None =>
      return PeerWorkspaceUnavailable(
        uri=initial_link.portable_uri().as_str(),
        reason="Peer workspace '\{initial_link.target_workspace().as_str()}' is not registered or unavailable.",
      )
  }
  match self.authorize_sync_workspace(fw_ws, Read) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }
  match self.authorize_sync_workspace(fw_ws, Write) {
    Denied(workspace~, permission~, reason~) =>
      return UnauthorizedWorkspace(
        workspace~,
        permission=permission.as_str(),
        reason~,
      )
    Allowed => ()
  }

  let run_apply = async fn() -> @app.ApplyIntentReconcileReply noraise {
    let (link, prod_doc_opt) = match
      self.locate_sync_link_for(prod_ws, request.product_intent) {
      Ok(pair) => pair
      Err(reason) => return Failed(reason~)
    }
    let (fw_files, fw_digests) = match
      read_framework_artifact_snapshot(
        fw_ws.root,
        link.framework(),
        link.origin_path(),
      ) {
      Ok(snap) => snap
      Err(reason) =>
        return PathEscapesWorkspace(path=link.origin_path().as_str(), reason~)
    }
    // 1. Verify caller's expected product/framework exact-byte concurrency tokens.
    let live_prod_exact = prod_doc_opt.map(d => d.exact_digest().as_str())
    let live_fw_exact = @core.combined_framework_exact_digest(fw_digests[:]).map(d => {
        d.as_str()
      },
    )
    if request.expected_product_digest is Some(exp_p) &&
      live_prod_exact != Some(exp_p) {
      return StaleInput(
        path=link.product_path().as_str(),
        expected_digest=Some(exp_p),
        current_digest=live_prod_exact,
        reason="Product intent raw bytes changed on disk since planning.",
      )
    }
    if request.expected_framework_digest is Some(exp_f) &&
      live_fw_exact != Some(exp_f) {
      return StaleInput(
        path=link.origin_path().as_str(),
        expected_digest=Some(exp_f),
        current_digest=live_fw_exact,
        reason="Framework artifact raw bytes changed on disk since planning.",
      )
    }
    for tok in request.expected_tokens {
      let ws_root = match tok.workspace_role {
        ProductWorkspace => prod_ws.root
        FrameworkWorkspace => fw_ws.root
      }
      let (_, target_abs, _) = match
        verify_sync_workspace_target(ws_root, tok.path) {
        Ok(triple) => triple
        Err(reason) => return PathEscapesWorkspace(path=tok.path, reason~)
      }
      let exists = @fs.exists(target_abs) catch { _ => false }
      let live : String? = if exists {
        let bytes = @fs.read_file(target_abs).binary() catch {
          err =>
            return Failed(
              reason="Could not read '\{tok.path}': \{reason_of(err)}",
            )
        }
        Some(@intent.ExactByteDigest::of_bytes(bytes).as_str())
      } else {
        None
      }
      if live != tok.expected_digest {
        return StaleInput(
          path=tok.path,
          expected_digest=tok.expected_digest,
          current_digest=live,
          reason="File '\{tok.path}' changed on disk since planning.",
        )
      }
    }
    // 2. Recompute reconcile draft under lock from live snapshots and resolutions.
    let adapter = @core.sync_adapter_for(
      link.framework(),
      platform=prod_ws.root.platform(),
    ) catch {
      err => return Failed(reason=err.message())
    }
    let decisions = request.resolutions
      .iter()
      .map(@core.conflict_decision_from_wire)
      .collect()
    let raw_draft = adapter.plan_reconcile(
      @intent.ReconcileInput(
        link~,
        product_doc=prod_doc_opt,
        framework_files=fw_files,
        framework_digests=fw_digests,
        resolutions=decisions,
      ),
    ) catch {
      err => return Failed(reason=err.message())
    }
    let draft = match self.intent_sync_draft_tamper_hook.val {
      Some(tamper) if !raw_draft.writes().is_empty() => {
        let tampered_writes : Array[@intent.PlannedFileWrite] = []
        for idx, w in raw_draft.writes() {
          if idx == 0 {
            tampered_writes.push(
              @intent.PlannedFileWrite(
                workspace_role=w.workspace_role(),
                path=w.path(),
                kind=w.kind(),
                content=tamper(w.content()),
              ),
            )
          } else {
            tampered_writes.push(w)
          }
        }
        @intent.ReconcileDraft(
          link=raw_draft.link(),
          drift=raw_draft.drift(),
          current_product_fingerprint=raw_draft.current_product_fingerprint(),
          current_framework_fingerprint=raw_draft.current_framework_fingerprint(),
          conflicts=raw_draft.conflicts().iter().collect(),
          resolutions=raw_draft.resolutions().iter().collect(),
          writes=tampered_writes,
          expected_tokens=raw_draft.expected_tokens().iter().collect(),
          approval_required=raw_draft.approval_required(),
        )
      }
      _ => raw_draft
    }
    if !draft.conflicts().is_empty() && draft.writes().is_empty() {
      return UnresolvedConflicts(
        conflicts=ReadOnlyArray::from_array(
          draft.conflicts().iter().map(@core.sync_conflict_to_wire).collect(),
        ),
        reason="Reconcile has \{draft.conflicts().length()} unresolved conflict(s).",
      )
    }
    // 3. Verify canonical draft_digest matches the human-approved draft.
    if draft.draft_digest() != parsed_draft_digest {
      return DraftDigestMismatch(
        expected_digest=parsed_draft_digest.as_str(),
        actual_digest=draft.draft_digest().as_str(),
        reason="Recomputed reconcile draft digest '\{draft.draft_digest().as_str()}' does not match approved digest '\{parsed_draft_digest.as_str()}'.",
      )
    }
    if draft.writes().is_empty() {
      return Applied(
        link=@core.sync_link_to_wire(draft.link()),
        written_files=[],
        draft_digest=draft.draft_digest().as_str(),
      )
    }
    let prod_ws_key = @intent.WorkspaceKey(prod_ws.sync_workspace_key()) catch {
      _ =>
        return Failed(
          reason="Invalid product workspace key '\{prod_ws.sync_workspace_key()}'.",
        )
    }
    let recovery = "mission-control intent reconcile \{link.product_path().as_str()}"
    match
      self.publish_sync_batch(
        prod_ws_key,
        prod_ws.root,
        fw_ws.root,
        draft.writes()[:],
        draft.expected_tokens()[:],
        draft.link(),
        recovery,
      ) {
      Published(files) => {
        self.bump_workspace_generation(prod_ws.ws_ref.workspace)
        self.bump_workspace_generation(fw_ws.ws_ref.workspace)
        Applied(
          link=@core.sync_link_to_wire(draft.link()),
          written_files=ReadOnlyArray::from_array(files),
          draft_digest=draft.draft_digest().as_str(),
        )
      }
      PublishPathEscapes(path~, reason~) => PathEscapesWorkspace(path~, reason~)
      PublishTargetExists(path~, reason~) => Failed(reason="\{path}: \{reason}")
      PublishStaleInput(path~, expected_digest~, current_digest~, reason~) =>
        StaleInput(path~, expected_digest~, current_digest~, reason~)
      PublishPartialFailure(report) => PartialSyncFailure(report)
      PublishFailed(reason~) => Failed(reason~)
    }
  }

  match self.with_intent_sync_locks([prod_ws.root, fw_ws.root], run_apply) {
    Ok(reply) => reply
    Err(reason) => Failed(reason~)
  }
}
