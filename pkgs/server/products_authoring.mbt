// Workspace-confined product authoring, zero-bundle OKF v0.3 bootstrap,
// lossless patching, suite member synchronization, and Git-committed in-place
// Archive / Restore handlers (design SRV-ARCH-1, SRV-AUTH-1).

///|
fn pad2(n : Int64) -> String {
  if n < 10L {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn pad4(n : Int64) -> String {
  if n < 10L {
    "000\{n}"
  } else if n < 100L {
    "00\{n}"
  } else if n < 1000L {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
/// Converts Unix milliseconds into UTC `(year, month, day, hour, minute, second)`
/// using Howard Hinnant's civil-from-days algorithm.
fn utc_parts_from_unix_millis(
  ms : @app.UnixMillis,
) -> (Int64, Int64, Int64, Int64, Int64, Int64) {
  let raw_ms = ms.to_int64()
  let clamped_ms = if raw_ms < 0L { 0L } else { raw_ms }
  let total_secs = clamped_ms / 1000L
  let days = total_secs / 86400L
  let rem_secs = total_secs % 86400L
  let hour = rem_secs / 3600L
  let minute = rem_secs % 3600L / 60L
  let second = rem_secs % 60L
  let z = days + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let mut y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = mp + (if mp < 10L { 3L } else { -9L })
  if m <= 2L {
    y += 1L
  }
  (y, m, d, hour, minute, second)
}

///|
fn iso_date_from_unix_millis(ms : @app.UnixMillis) -> String {
  let (y, m, d, _, _, _) = utc_parts_from_unix_millis(ms)
  "\{pad4(y)}-\{pad2(m)}-\{pad2(d)}"
}

///|
fn iso_timestamp_from_unix_millis(ms : @app.UnixMillis) -> String {
  let (y, m, d, hh, mm, ss) = utc_parts_from_unix_millis(ms)
  "\{pad4(y)}-\{pad2(m)}-\{pad2(d)}T\{pad2(hh)}:\{pad2(mm)}:\{pad2(ss)}Z"
}

///|
/// Verifies physical confinement of `clean_rel` inside `ws_root`, returning
/// typed `ConfinementFailure` variants so refusal codes never match on error
/// text.
async fn verify_product_target_confined(
  ws_root : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
) -> Result[(String, @core.FolderPath), ConfinementFailure] noraise {
  let platform = ws_root.platform()
  let root_real_str = @fs.realpath(ws_root.to_string()) catch {
    err =>
      return Err(
        Io("Could not resolve workspace root physical path: \{reason_of(err)}"),
      )
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ =>
      return Err(
        InvalidPath("Workspace physical root '\{root_real_str}' is invalid."),
      )
  }
  let segs = clean_rel.as_str().split("/").map(s => s.to_owned()).collect()
  let mut cur_fp = ws_root
  for i = 0; i < segs.length() - 1; i = i + 1 {
    cur_fp = @core.FolderPath::resolve(segs[i], cur_fp) catch {
      _ =>
        return Err(
          InvalidPath(
            "Refused target '\{clean_rel.as_str()}': invalid parent path segment '\{segs[i]}'.",
          ),
        )
    }
    let cur_str = cur_fp.to_string()
    let exists = @fs.exists(cur_str) catch { _ => false }
    if exists {
      let k = @fs.kind(cur_str, follow_symlink=false) catch {
        err =>
          return Err(
            Io(
              "Could not inspect parent directory '\{cur_str}': \{reason_of(err)}",
            ),
          )
      }
      if k is SymLink {
        return Err(
          Symlink(
            "Refused target '\{clean_rel.as_str()}': parent path segment '\{segs[i]}' is a symlink.",
          ),
        )
      }
      if !(k is Directory) {
        return Err(
          WrongKind(
            "Refused target '\{clean_rel.as_str()}': parent path segment '\{segs[i]}' is not a directory.",
          ),
        )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err =>
          return Err(
            Io(
              "Could not resolve physical parent directory '\{cur_str}': \{reason_of(err)}",
            ),
          )
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ =>
          return Err(
            InvalidPath("Physical parent path '\{p_real_str}' is invalid."),
          )
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          EscapesWorkspace(
            "Refused target '\{clean_rel.as_str()}': physical parent escapes workspace root.",
          ),
        )
      }
    }
  }
  let target_fp = @core.FolderPath::resolve(clean_rel.as_str(), ws_root) catch {
    _ =>
      return Err(
        InvalidPath(
          "Refused target '\{clean_rel.as_str()}': invalid target path.",
        ),
      )
  }
  let target_abs = target_fp.to_string()
  let target_exists = @fs.exists(target_abs) catch { _ => false }
  if target_exists {
    let tk = @fs.kind(target_abs, follow_symlink=false) catch {
      err =>
        return Err(
          Io(
            "Could not inspect target file '\{clean_rel.as_str()}': \{reason_of(err)}",
          ),
        )
    }
    if tk is SymLink {
      return Err(
        Symlink(
          "Refused target '\{clean_rel.as_str()}': target path is a symlink.",
        ),
      )
    }
    if !(tk is Regular) {
      return Err(
        WrongKind(
          "Refused target '\{clean_rel.as_str()}': target path is not a regular file.",
        ),
      )
    }
    let t_real_str = @fs.realpath(target_abs) catch {
      err =>
        return Err(
          Io(
            "Could not resolve physical target path '\{clean_rel.as_str()}': \{reason_of(err)}",
          ),
        )
    }
    let t_real = @core.FolderPath(t_real_str, platform) catch {
      _ =>
        return Err(
          InvalidPath("Physical target path '\{t_real_str}' is invalid."),
        )
    }
    if !@core.is_physical_path_within_root(root_real, t_real) {
      return Err(
        EscapesWorkspace(
          "Refused target '\{clean_rel.as_str()}': physical file path escapes workspace root.",
        ),
      )
    }
  }
  Ok((target_abs, root_real))
}

///|
/// Creates missing parent directories one segment at a time inside `ws_root`,
/// returning typed `ConfinementFailure` variants on symlink/escape anomalies.
async fn ensure_product_parent_dirs_confined(
  ws_root : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
  root_real : @core.FolderPath,
) -> Result[Unit, ConfinementFailure] noraise {
  let platform = ws_root.platform()
  let segs = clean_rel.as_str().split("/").map(s => s.to_owned()).collect()
  let mut cur_fp = ws_root
  for i = 0; i < segs.length() - 1; i = i + 1 {
    cur_fp = @core.FolderPath::resolve(segs[i], cur_fp) catch {
      _ =>
        return Err(
          InvalidPath(
            "Refused parent directory segment '\{segs[i]}' for '\{clean_rel.as_str()}'.",
          ),
        )
    }
    let cur_str = cur_fp.to_string()
    let exists = @fs.exists(cur_str) catch { _ => false }
    if exists {
      let k = @fs.kind(cur_str, follow_symlink=false) catch {
        err =>
          return Err(Io("Could not inspect '\{cur_str}': \{reason_of(err)}"))
      }
      if k is SymLink {
        return Err(
          Symlink("Refused parent segment '\{segs[i]}': path is a symlink."),
        )
      }
      if !(k is Directory) {
        return Err(
          WrongKind(
            "Refused parent segment '\{segs[i]}': path is not a directory.",
          ),
        )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err =>
          return Err(Io("Could not resolve '\{cur_str}': \{reason_of(err)}"))
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ =>
          return Err(
            InvalidPath("Invalid physical parent path '\{p_real_str}'."),
          )
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          EscapesWorkspace(
            "Refused parent segment '\{segs[i]}': physical directory escapes workspace root.",
          ),
        )
      }
    } else {
      @fs.mkdir(cur_str, recursive=false, allow_exist=true) catch {
        err =>
          return Err(
            Io("Could not create directory '\{cur_str}': \{reason_of(err)}"),
          )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err =>
          return Err(Io("Could not resolve '\{cur_str}': \{reason_of(err)}"))
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ =>
          return Err(
            InvalidPath("Invalid physical parent path '\{p_real_str}'."),
          )
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          EscapesWorkspace(
            "Refused parent segment '\{segs[i]}': created directory escapes workspace root.",
          ),
        )
      }
    }
  }
  Ok(())
}

///|
/// Invalidates in-process folder state and bumps workspace generation after
/// any disk mutation (including partial failures).
fn App::invalidate_workspace_product_caches(
  self : App,
  ws_id : @app.WorkspaceId,
  ws_root : @core.FolderPath,
) -> Unit {
  self.bump_workspace_generation(ws_id)
  self.states.known.remove(ws_root.to_string())
}

///|
/// Maps a `@product.ProductAuthoringError` to a typed
/// `ProductMutationRefusalCode` and human-readable message.
fn authoring_error_to_refusal(
  err : @product.ProductAuthoringError,
) -> (@app.ProductMutationRefusalCode, String) {
  let msg = @core.format_product_authoring_error(err)
  match err {
    ReservedAttributeKey(_) => (ReservedAttributeKey, msg)
    _ => (InvalidPath, msg)
  }
}

///|
/// Creates a brand-new file exclusively (`O_EXCL` / `CreateNew`) after
/// creating contained parent directories and re-checking physical workspace
/// confinement.
async fn write_new_product_file_exclusive(
  ws_root : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
  root_real : @core.FolderPath,
  content : Bytes,
) -> Result[Unit, (@app.ProductMutationRefusalCode, String)] noraise {
  if parent_rel_of(clean_rel.as_str()) is Some(_) {
    match ensure_product_parent_dirs_confined(ws_root, clean_rel, root_real) {
      Ok(_) => ()
      Err(err) =>
        return Err((err.to_refusal_code(non_escape=InvalidPath), err.message()))
    }
  }
  let target_abs = match verify_product_target_confined(ws_root, clean_rel) {
    Ok((abs, _)) => abs
    Err(err) =>
      return Err((err.to_refusal_code(non_escape=InvalidPath), err.message()))
  }
  try {
    let file = @fs.open(
      target_abs,
      mode=WriteOnly,
      create_mode=CreateNew,
      permission=0o644,
    )
    defer file.close()
    file.write(content)
    Ok(())
  } catch {
    @os_error.OSError(_) as err if err.is_EEXIST() =>
      Err((AlreadyExists, "File '\{clean_rel.as_str()}' already exists."))
    err =>
      Err(
        (
          InvalidPath,
          "Could not create '\{clean_rel.as_str()}': \{reason_of(err)}",
        ),
      )
  }
}

///|
/// Atomically replaces an existing file via an exclusive (`O_EXCL`) sibling
/// staging file followed by `replace_file`, verifying physical confinement
/// before staging.
async fn write_existing_product_file_atomic(
  ws_root : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
  content : Bytes,
) -> Result[Unit, (@app.ProductMutationRefusalCode, String)] noraise {
  let target_abs = match verify_product_target_confined(ws_root, clean_rel) {
    Ok((abs, _)) => abs
    Err(err) =>
      return Err((err.to_refusal_code(non_escape=InvalidPath), err.message()))
  }
  let (staged_path, staged_file) = create_beside_with_mode(target_abs, 0o644) catch {
    err =>
      return Err(
        (
          InvalidPath,
          "Failed creating staged file for '\{clean_rel.as_str()}': \{reason_of(err)}",
        ),
      )
  }
  let write_res : Result[Unit, String] = try {
    defer staged_file.close()
    staged_file.write(content)
    Ok(())
  } catch {
    err => Err("Failed writing staged file '\{staged_path}': \{reason_of(err)}")
  }
  if write_res is Err(msg) {
    remove_made(staged_path) catch {
      _ => ()
    }
    return Err((InvalidPath, msg))
  }
  replace_file(staged_path, target_abs) catch {
    err => {
      remove_made(staged_path) catch {
        _ => ()
      }
      return Err(
        (
          InvalidPath,
          "Failed replacing '\{clean_rel.as_str()}': \{reason_of(err)}",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Loads workspace mount configuration, composed sources, local writable
/// product bundles, raw-byte fingerprints, and projected `ProductsReport`
/// under an already-held workspace lock (uses
/// `load_local_writable_product_bundles`, never `inspect_workspace_products`).
async fn App::load_products_under_lock(
  self : App,
  workspace : @app.WorkspaceId,
  ws_root : @core.FolderPath,
) -> (
  @core.MountConfigResult,
  @core.LoadedWorkspaceProducts,
  @app.ProductsReport,
) noraise {
  let cfg = answer(
    @core.load_workspace_mounts(Some(workspace), Some(ws_root), self.host_env),
    self.machine,
  )
  let composed = answer(
    @core.compose_workspace_sources(
      workspace,
      ws_root,
      self.source_adapters,
      self.mount_providers,
      cfg.mounts,
      cfg.source_problems(),
      plan=cfg.plan,
    ),
    self.machine,
  )
  let loaded = answer(
    @core.load_local_writable_product_bundles(ws_root, composed),
    self.machine,
  )
  let raw_fps = compute_raw_product_fingerprints(loaded)
  let (trashed_items, trash_problems) = read_workspace_trash_for_report(ws_root)
  let ws_products = @core.project_loaded_workspace_products(
    workspace,
    loaded,
    raw_fingerprints=raw_fps,
    trashed_items~,
    extra_problems=trash_problems,
  )
  let report : @app.ProductsReport = match ws_products {
    Available(r) => r
    Unavailable(_) =>
      {
        workspace,
        products: [],
        standalone_components: [],
        capabilities: [],
        archived_products: [],
        archived_components: [],
        archived_capabilities: [],
        baseline_policy: None,
        trashed_items,
        writable_bundles: loaded.writable_bundles,
        findings: [],
        problems: trash_problems,
      }
  }
  (cfg, loaded, report)
}

///|
/// Bumps workspace mutation generation, clears cached folder state, refreshes
/// `list_products` through `AnalysisExecutor` (with `force_rehash`), and wraps
/// the reply in `ProductMutationReply::Applied`.
async fn App::finish_product_mutation(
  self : App,
  ws_ref : @app.WorkspaceRef,
  ws_root : @core.FolderPath,
  written_files : Array[String],
  selected_bundle : String?,
  selected_path : String?,
) -> @app.ProductMutationReply raise Refusal {
  self.bump_workspace_generation(ws_ref.workspace)
  self.states.known.remove(ws_root.to_string())
  let refreshed = self.analysis_executor().list_products(ws_ref)
  match refreshed {
    Available(report) =>
      Applied(
        report~,
        written_files=ReadOnlyArray::from_array(written_files),
        selected_bundle~,
        selected_path~,
      )
    Unavailable(reason) =>
      raise Refusal("Saved product changes, but refreshing failed: \{reason}")
  }
}

///|
/// Verifies that a target bundle exists and is a local writable workspace
/// bundle; returns its `LoadedProductBundleEntry` or a refusal.
fn require_local_writable_bundle(
  loaded : @core.LoadedWorkspaceProducts,
  bundle_label : String,
) -> Result[
  @core.LoadedProductBundleEntry,
  (@app.ProductMutationRefusalCode, String),
] {
  for entry in loaded.bundles {
    if entry.stable_label == bundle_label {
      if !(entry.source.container is Workspace) ||
        entry.source.access is ReadOnly {
        return Err(
          (
            ReadOnlySource,
            "Bundle '\{bundle_label}' is read-only or mounted and cannot be modified.",
          ),
        )
      }
      return Ok(entry)
    }
  }
  Err((NotFound, "Bundle '\{bundle_label}' was not found in this workspace."))
}

///|
/// Reads a confined workspace file's raw bytes and checks its fingerprint and
/// lossless UTF-8 encoding.
async fn read_confined_utf8_with_fingerprint(
  ws_root : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
  expected_fingerprint : String?,
) -> Result[
  (String, String, String, @core.FolderPath),
  @app.ProductMutationReply,
] noraise {
  let (target_abs, root_real) = match
    verify_product_target_confined(ws_root, clean_rel) {
    Ok(v) => v
    Err(err) =>
      return Err(
        Refused(
          code=err.to_refusal_code(non_escape=InvalidPath),
          message=err.message(),
        ),
      )
  }
  let target_fp = @core.FolderPath(target_abs, ws_root.platform()) catch {
    _ =>
      return Err(
        Refused(
          code=InvalidPath,
          message="Invalid physical path for '\{clean_rel.as_str()}'.",
        ),
      )
  }
  let raw_bytes = match
    read_raw_file_bytes_capped(
      target_fp,
      @core.max_product_authoring_file_bytes.to_int64(),
    ) {
    Some(b) => b
    None =>
      return Err(
        Refused(
          code=NotFound,
          message="File '\{clean_rel.as_str()}' was not found or exceeds the 2 MiB limit.",
        ),
      )
  }
  let live_fp = @core.raw_byte_fingerprint(raw_bytes)
  if expected_fingerprint is Some(exp) && exp != live_fp {
    return Err(
      FingerprintConflict(
        current_fingerprint=live_fp,
        message="File '\{clean_rel.as_str()}' was modified on disk since it was last loaded.",
      ),
    )
  }
  let text = match @core.decode_lossless_utf8(raw_bytes) {
    Some(t) => t
    None =>
      return Err(
        Refused(
          code=InvalidUtf8Encoding,
          message="File '\{clean_rel.as_str()}' contains invalid UTF-8 bytes and cannot be patched losslessly.",
        ),
      )
  }
  Ok((text, live_fp, target_abs, root_real))
}

///|
/// Checks that `expected` matches `live` active children (order-insensitive via
/// `ChildTargetSnapshot::compare`).
fn child_snapshots_match(
  live : ReadOnlyArray[@app.ChildTargetSnapshot],
  expected : ReadOnlyArray[@app.ChildTargetSnapshot],
) -> Bool {
  if live.length() != expected.length() {
    return false
  }
  let sorted_exp = expected.iter().collect()
  sorted_exp.sort_by(@app.ChildTargetSnapshot::compare)
  for i in 0..<live.length() {
    if live[i] != sorted_exp[i] {
      return false
    }
  }
  true
}

///|
/// Plans a suite `products:` list addition or removal for a local writable
/// suite document, returning `Some((rel, patched_bytes))` when changed.
async fn plan_suite_member_list_sync(
  ws_root : @core.FolderPath,
  loaded : @core.LoadedWorkspaceProducts,
  suite_bundle : String,
  suite_doc_path : String,
  member_bundle : String,
  member_doc_path : String,
  add~ : Bool,
) -> Result[(@core.AuthoringRelPath, Bytes)?, @app.ProductMutationReply] noraise {
  // Only sync local writable suites.
  guard require_local_writable_bundle(loaded, suite_bundle) is Ok(entry) else {
    return Ok(None)
  }
  let suite_rel = match
    @core.join_bundle_and_doc_rel(suite_bundle, suite_doc_path) {
    Ok(r) => r
    Err(_) => return Ok(None)
  }
  let (text, _, _, _) = match
    read_confined_utf8_with_fingerprint(ws_root, suite_rel, None) {
    Ok(v) => v
    Err(reply) => return Err(reply)
  }
  let doc_opt = entry.bundle
    .documents()
    .iter()
    .find_first(d => d.path().to_string() == suite_doc_path)
  let existing_refs : Array[String] = match doc_opt {
    Some(doc) =>
      match doc.metadata().get("products") {
        Some(v) =>
          v.as_texts().map(s => s.trim().to_owned()).filter(s => !s.is_empty())
        None => []
      }
    None => []
  }
  let target_ref = @product.compute_portable_ref(
    source_bundle=suite_bundle,
    source_doc_path=suite_doc_path,
    target_bundle=member_bundle,
    target_doc_path=member_doc_path,
  )
  let next_refs : Array[String] = []
  let mut already_present = false
  for raw in existing_refs {
    let points_to_member = match doc_opt {
      Some(doc) =>
        match
          @product.resolve_path_ref(loaded.knowledge, entry.bundle, doc, raw) {
          Some((tb, td)) =>
            loaded.label_map.get(tb.label()) == Some(member_bundle) &&
            td.path().to_string() == member_doc_path
          None => raw == target_ref
        }
      None => raw == target_ref
    }
    if points_to_member {
      already_present = true
      if add {
        next_refs.push(raw)
      }
    } else {
      next_refs.push(raw)
    }
  }
  if add && !already_present {
    next_refs.push(target_ref)
  }
  if add == already_present {
    return Ok(None)
  }
  let patch : @product.ProductDocPatch = {
    ..@product.ProductDocPatch::empty(),
    member_products: if next_refs.is_empty() {
      Clear
    } else {
      Set(ReadOnlyArray::from_array(next_refs))
    },
  }
  let edited = @product.patch_product_document(text, patch) catch {
    err => {
      let (code, message) = authoring_error_to_refusal(err)
      return Err(Refused(code~, message~))
    }
  }
  if edited.changed {
    Ok(Some((suite_rel, @utf8.encode(edited.text))))
  } else {
    Ok(None)
  }
}

///|
/// Plans a member product's `suite:` field update (set or clear) for a local
/// writable member product document.
async fn plan_member_suite_link_sync(
  ws_root : @core.FolderPath,
  loaded : @core.LoadedWorkspaceProducts,
  member_bundle : String,
  member_doc_path : String,
  suite_bundle : String,
  suite_doc_path : String,
  attach~ : Bool,
) -> Result[(@core.AuthoringRelPath, Bytes)?, @app.ProductMutationReply] noraise {
  guard require_local_writable_bundle(loaded, member_bundle) is Ok(entry) else {
    return Ok(None)
  }
  let member_rel = match
    @core.join_bundle_and_doc_rel(member_bundle, member_doc_path) {
    Ok(r) => r
    Err(_) => return Ok(None)
  }
  let (text, _, _, _) = match
    read_confined_utf8_with_fingerprint(ws_root, member_rel, None) {
    Ok(v) => v
    Err(reply) => return Err(reply)
  }
  let doc_opt = entry.bundle
    .documents()
    .iter()
    .find_first(d => d.path().to_string() == member_doc_path)
  if !attach {
    // Only clear `suite:` if the member explicitly links to this suite.
    let explicit_points_here = match doc_opt {
      Some(doc) =>
        match doc.metadata().text("suite") {
          Some(raw) if !raw.trim().is_empty() =>
            match
              @product.resolve_path_ref(
                loaded.knowledge,
                entry.bundle,
                doc,
                raw,
              ) {
              Some((tb, td)) =>
                loaded.label_map.get(tb.label()) == Some(suite_bundle) &&
                td.path().to_string() == suite_doc_path
              None => false
            }
          _ => false
        }
      None => false
    }
    if !explicit_points_here {
      return Ok(None)
    }
  }
  let suite_ref = @product.compute_portable_ref(
    source_bundle=member_bundle,
    source_doc_path=member_doc_path,
    target_bundle=suite_bundle,
    target_doc_path=suite_doc_path,
  )
  let patch : @product.ProductDocPatch = {
    ..@product.ProductDocPatch::empty(),
    suite: if attach {
      Set(suite_ref)
    } else {
      Clear
    },
  }
  let edited = @product.patch_product_document(text, patch) catch {
    err => {
      let (code, message) = authoring_error_to_refusal(err)
      return Err(Refused(code~, message~))
    }
  }
  if edited.changed {
    Ok(Some((member_rel, @utf8.encode(edited.text))))
  } else {
    Ok(None)
  }
}

///|
/// Plans detaching an explicit `suite:` or `product:` link from a local
/// writable direct child pointing to `(target_bundle, target_doc_path)`.
async fn plan_detach_child_link(
  ws_root : @core.FolderPath,
  loaded : @core.LoadedWorkspaceProducts,
  target_bundle : String,
  target_doc_path : String,
  child_bundle : String,
  child_doc_path : String,
) -> Result[(@core.AuthoringRelPath, Bytes)?, @app.ProductMutationReply] noraise {
  guard require_local_writable_bundle(loaded, child_bundle) is Ok(entry) else {
    return Ok(None)
  }
  let child_rel = match
    @core.join_bundle_and_doc_rel(child_bundle, child_doc_path) {
    Ok(r) => r
    Err(_) => return Ok(None)
  }
  let (text, _, _, _) = match
    read_confined_utf8_with_fingerprint(ws_root, child_rel, None) {
    Ok(v) => v
    Err(reply) => return Err(reply)
  }
  let doc_opt = entry.bundle
    .documents()
    .iter()
    .find_first(d => d.path().to_string() == child_doc_path)
  let mut clear_suite = false
  let mut clear_product = false
  if doc_opt is Some(doc) {
    if doc.metadata().text("suite") is Some(raw) && !raw.trim().is_empty() {
      if @product.resolve_path_ref(loaded.knowledge, entry.bundle, doc, raw)
        is Some((tb, td)) &&
        loaded.label_map.get(tb.label()) == Some(target_bundle) &&
        td.path().to_string() == target_doc_path {
        clear_suite = true
      }
    }
    if doc.metadata().text("product") is Some(raw) && !raw.trim().is_empty() {
      if @product.resolve_path_ref(loaded.knowledge, entry.bundle, doc, raw)
        is Some((tb, td)) &&
        loaded.label_map.get(tb.label()) == Some(target_bundle) &&
        td.path().to_string() == target_doc_path {
        clear_product = true
      }
    }
  }
  if !clear_suite && !clear_product {
    return Ok(None)
  }
  let patch : @product.ProductDocPatch = {
    ..@product.ProductDocPatch::empty(),
    suite: if clear_suite {
      Clear
    } else {
      Keep
    },
    parent_product: if clear_product {
      Clear
    } else {
      Keep
    },
  }
  let edited = @product.patch_product_document(text, patch) catch {
    err => {
      let (code, message) = authoring_error_to_refusal(err)
      return Err(Refused(code~, message~))
    }
  }
  if edited.changed {
    Ok(Some((child_rel, @utf8.encode(edited.text))))
  } else {
    Ok(None)
  }
}

///|
/// Creates or losslessly updates a `Product`, `Product Suite`, or `Component`
/// inside a local writable workspace bundle (design `SRV-AUTH-1`).
async fn App::save_product_resource(
  self : App,
  request : @app.SaveProductResourceRequest,
) -> @app.ProductMutationReply raise Refusal {
  self.save_reviewed_resource(request, None)
}

///|
async fn App::save_reviewed_resource(
  self : App,
  request : @app.SaveProductResourceRequest,
  review : @app.ReviewedCreation?,
) -> @app.ProductMutationReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let platform = ws_root.platform()
  let locked = with_workspace_apply_lock(self.agents, ws_root, async fn() -> @app.ProductMutationReply raise Refusal {
    let (cfg, loaded, live_report) = self.load_products_under_lock(
      request.workspace.workspace,
      ws_root,
    )
    match request.mode {
      Create(draft) => {
        let (target_bundle, target_doc_path, needs_index) = match
          @core.resolve_create_bundle_target(loaded, draft) {
          ExistingOkfBundle(bundle_label~, document_path~, ..) =>
            (bundle_label, document_path, false)
          ExistingFolderBundle(bundle_label~, document_path~, ..) =>
            (bundle_label, document_path, false)
          BootstrapNewBundle(bundle_label~, document_path~) =>
            (bundle_label, document_path, true)
          Refused(code~, message~) => return Refused(code~, message~)
        }
        let new_files : Array[(@core.AuthoringRelPath, Bytes)] = []
        if needs_index {
          if !@core.bundle_dir_is_discoverable(target_bundle, cfg.plan) {
            return Refused(
              code=BundleDiscoveryDisabled,
              message="Cannot bootstrap OKF bundle at '\{target_bundle}': workspace discovery configuration will not discover it.",
            )
          }
          let idx_rel = match @core.bundle_index_rel_path(target_bundle) {
            Ok(r) => r
            Err(msg) => return Refused(code=InvalidPath, message=msg)
          }
          let (idx_abs, _) = match
            verify_product_target_confined(ws_root, idx_rel) {
            Ok(v) => v
            Err(err) =>
              return Refused(
                code=err.to_refusal_code(non_escape=InvalidPath),
                message=err.message(),
              )
          }
          if (@fs.exists(idx_abs) catch { _ => false }) {
            // Parse frontmatter with the exact `OkfScanStrategy` helper so
            // body prose or code blocks mentioning `okf_version:` never spoof
            // an OKF bundle root.
            let idx_fp = @core.FolderPath(idx_abs, platform) catch {
              _ =>
                return Refused(
                  code=InvalidPath,
                  message="Invalid path for '\{idx_rel.as_str()}'.",
                )
            }
            let has_okf_ver = match
              read_raw_file_bytes_capped(
                idx_fp,
                @core.max_product_authoring_file_bytes.to_int64(),
              ) {
              Some(b) =>
                match @core.decode_lossless_utf8(b) {
                  Some(txt) => @core.index_okf_version(txt) is Some(_)
                  None => false
                }
              None => false
            }
            if !has_okf_ver {
              return Refused(
                code=BundleIndexMissingVersion,
                message="Existing '\{idx_rel.as_str()}' does not declare okf_version; refusing to overwrite it during bundle bootstrap.",
              )
            }
          } else {
            let idx_title = if target_bundle == "." {
              draft.title
            } else {
              match target_bundle.rev_find("/") {
                Some(at) => target_bundle[at + 1:].to_owned()
                None => target_bundle
              }
            }
            let idx_text = @product.new_bundle_index_text(idx_title) catch {
              err => {
                let (code, message) = authoring_error_to_refusal(err)
                return Refused(code~, message~)
              }
            }
            new_files.push((idx_rel, @utf8.encode(idx_text)))
          }
        }
        let primary_rel = match
          @core.join_bundle_and_doc_rel(target_bundle, target_doc_path) {
          Ok(r) => r
          Err(msg) => return Refused(code=InvalidPath, message=msg)
        }
        let spec = match
          @core.create_draft_to_spec(target_bundle, target_doc_path, draft) {
          Ok(s) => s
          Err(msg) => return Refused(code=InvalidPath, message=msg)
        }
        let primary_text = @product.new_product_document_text(spec) catch {
          err => {
            let (code, message) = authoring_error_to_refusal(err)
            return Refused(code~, message~)
          }
        }
        new_files.push((primary_rel, @utf8.encode(primary_text)))
        if draft.charter is Some(Linked(path~, create_if_missing=true)) {
          let (_, ch_rel) = match
            @core.resolve_bundle_file_ref(target_bundle, target_doc_path, path) {
            Ok(v) => v
            Err(msg) => return Refused(code=InvalidPath, message=msg)
          }
          let (ch_abs, _) = match
            verify_product_target_confined(ws_root, ch_rel) {
            Ok(v) => v
            Err(err) =>
              return Refused(
                code=err.to_refusal_code(non_escape=InvalidPath),
                message=err.message(),
              )
          }
          if !(@fs.exists(ch_abs) catch { _ => false }) {
            let ch_text = @product.new_charter_document_text(
              "\{draft.title} Charter",
              preamble="Charter for \{draft.title}.",
            ) catch {
              err => {
                let (code, message) = authoring_error_to_refusal(err)
                return Refused(code~, message~)
              }
            }
            new_files.push((ch_rel, @utf8.encode(ch_text)))
          }
        }
        for r in draft.requirements {
          if r is ScaffoldNew(title~, path~, version~, date~, status~) {
            let (_, req_rel) = match
              @core.resolve_bundle_file_ref(
                target_bundle, target_doc_path, path,
              ) {
              Ok(v) => v
              Err(msg) => return Refused(code=InvalidPath, message=msg)
            }
            let req_text = @product.new_requirements_document_text(
              title,
              version?,
              date?,
              status?,
            ) catch {
              err => {
                let (code, message) = authoring_error_to_refusal(err)
                return Refused(code~, message~)
              }
            }
            new_files.push((req_rel, @utf8.encode(req_text)))
          }
        }
        if review is Some(expected) {
          let actual = @core.preview_product_draft_against_loaded(
            loaded,
            request.mode,
          )
          guard expected.preview == actual &&
            actual is Available(markdown~, additional_files~, ..) &&
            markdown == primary_text &&
            new_files.length() == additional_files.length() + 1 &&
            (match expected.index_text {
              None => new_files.length() == 1
              Some(index) =>
                new_files.length() == 2 &&
                new_files[0].1 == @utf8.encode(index) &&
                additional_files.get(0) == Some(new_files[0].0.as_str())
            }) else {
            return Refused(
              code=InvalidPath,
              message="The files changed. Review them again.",
            )
          }
          if expected.document is Some(child) {
            match @core.join_bundle_and_doc_rel(target_bundle, child.path) {
              Ok(path) => new_files.push((path, @utf8.encode(child.markdown)))
              Err(message) => return Refused(code=InvalidPath, message~)
            }
          }
        }
        // Pre-flight duplicate/case-collision check across all files to create.
        for i in 0..<new_files.length() {
          for j in (i + 1)..<new_files.length() {
            if @core.same_relative_path(
                new_files[i].0,
                new_files[j].0,
                platform,
              ) {
              return Refused(
                code=AlreadyExists,
                message="Duplicate or case-colliding target path '\{new_files[j].0.as_str()}'.",
              )
            }
          }
        }
        // Pre-flight physical confinement & non-existence check before any write.
        let mut root_real_opt : @core.FolderPath? = None
        for pair in new_files {
          let (rel, _) = pair
          let (target_abs, rr) = match
            verify_product_target_confined(ws_root, rel) {
            Ok(v) => v
            Err(err) =>
              return Refused(
                code=err.to_refusal_code(non_escape=InvalidPath),
                message=err.message(),
              )
          }
          root_real_opt = Some(rr)
          if (@fs.exists(target_abs) catch { _ => false }) {
            return Refused(
              code=AlreadyExists,
              message="File '\{rel.as_str()}' already exists.",
            )
          }
        }
        // Pre-flight suite member sync edits before writing anything.
        let sync_updates : Array[(@core.AuthoringRelPath, Bytes)] = []
        if draft.kind is Product && draft.suite is Some(sref) {
          match
            plan_suite_member_list_sync(
              ws_root,
              loaded,
              sref.bundle_label,
              sref.document_path,
              target_bundle,
              target_doc_path,
              add=true,
            ) {
            Ok(Some(edit)) => sync_updates.push(edit)
            Ok(None) => ()
            Err(reply) => return reply
          }
        }
        if draft.kind is Suite {
          for mref in draft.member_products {
            match
              plan_member_suite_link_sync(
                ws_root,
                loaded,
                mref.bundle_label,
                mref.document_path,
                target_bundle,
                target_doc_path,
                attach=true,
              ) {
              Ok(Some(edit)) => sync_updates.push(edit)
              Ok(None) => ()
              Err(reply) => return reply
            }
          }
        }
        let root_real = match root_real_opt {
          Some(rr) => rr
          None =>
            return Refused(
              code=InvalidPath,
              message="Could not resolve workspace root.",
            )
        }
        let written : Array[String] = []
        for pair in new_files {
          let (rel, bytes) = pair
          match
            write_new_product_file_exclusive(ws_root, rel, root_real, bytes) {
            Ok(_) => written.push(rel.as_str())
            Err((code, message)) => {
              if !written.is_empty() {
                self.invalidate_workspace_product_caches(
                  request.workspace.workspace,
                  ws_root,
                )
              }
              return Refused(code~, message~)
            }
          }
        }
        for pair in sync_updates {
          let (rel, bytes) = pair
          match write_existing_product_file_atomic(ws_root, rel, bytes) {
            Ok(_) => written.push(rel.as_str())
            Err((code, message)) => {
              if !written.is_empty() {
                self.invalidate_workspace_product_caches(
                  request.workspace.workspace,
                  ws_root,
                )
              }
              return Refused(code~, message~)
            }
          }
        }
        self.finish_product_mutation(
          request.workspace,
          ws_root,
          written,
          Some(target_bundle),
          Some(target_doc_path),
        )
      }
      Update(patch) => {
        match require_local_writable_bundle(loaded, patch.bundle_label) {
          Ok(_) => ()
          Err((code, message)) => return Refused(code~, message~)
        }
        let norm_doc = match
          @core.normalize_product_bundle_doc_path(patch.document_path) {
          Ok(v) => v
          Err(msg) => return Refused(code=InvalidPath, message=msg)
        }
        let primary_rel = match
          @core.join_bundle_and_doc_rel(patch.bundle_label, norm_doc) {
          Ok(r) => r
          Err(msg) => return Refused(code=InvalidPath, message=msg)
        }
        let (existing_text, _, _, root_real) = match
          read_confined_utf8_with_fingerprint(
            ws_root,
            primary_rel,
            Some(patch.expected_fingerprint),
          ) {
          Ok(v) => v
          Err(reply) => return reply
        }
        match @core.check_editable_product_document(existing_text, norm_doc) {
          Ok(_) => ()
          Err((code, message)) => return Refused(code~, message~)
        }
        let patch_spec = match
          @core.update_patch_to_spec(patch.bundle_label, norm_doc, patch) {
          Ok(s) => s
          Err(msg) => return Refused(code=InvalidPath, message=msg)
        }
        let edited = @product.patch_product_document(existing_text, patch_spec) catch {
          err => {
            let (code, message) = authoring_error_to_refusal(err)
            return Refused(code~, message~)
          }
        }
        // Collect secondary files to create (`Linked(create_if_missing=true)` / `ScaffoldNew`).
        let new_files : Array[(@core.AuthoringRelPath, Bytes)] = []
        if patch.charter is Set(Linked(path~, create_if_missing=true)) {
          let (_, ch_rel) = match
            @core.resolve_bundle_file_ref(patch.bundle_label, norm_doc, path) {
            Ok(v) => v
            Err(msg) => return Refused(code=InvalidPath, message=msg)
          }
          let (ch_abs, _) = match
            verify_product_target_confined(ws_root, ch_rel) {
            Ok(v) => v
            Err(err) =>
              return Refused(
                code=err.to_refusal_code(non_escape=InvalidPath),
                message=err.message(),
              )
          }
          if !(@fs.exists(ch_abs) catch { _ => false }) {
            let ch_text = @product.new_charter_document_text(
              "Charter",
              preamble="Charter.",
            ) catch {
              err => {
                let (code, message) = authoring_error_to_refusal(err)
                return Refused(code~, message~)
              }
            }
            new_files.push((ch_rel, @utf8.encode(ch_text)))
          }
        }
        if patch.requirements is Set(reqs) {
          for r in reqs {
            if r is ScaffoldNew(title~, path~, version~, date~, status~) {
              let (_, req_rel) = match
                @core.resolve_bundle_file_ref(
                  patch.bundle_label,
                  norm_doc,
                  path,
                ) {
                Ok(v) => v
                Err(msg) => return Refused(code=InvalidPath, message=msg)
              }
              let req_text = @product.new_requirements_document_text(
                title,
                version?,
                date?,
                status?,
              ) catch {
                err => {
                  let (code, message) = authoring_error_to_refusal(err)
                  return Refused(code~, message~)
                }
              }
              new_files.push((req_rel, @utf8.encode(req_text)))
            }
          }
        }
        // Reject case-colliding secondary paths against primary or each other.
        for i in 0..<new_files.length() {
          if @core.same_relative_path(new_files[i].0, primary_rel, platform) {
            return Refused(
              code=AlreadyExists,
              message="Secondary scaffold path '\{new_files[i].0.as_str()}' collides with target document.",
            )
          }
          for j in (i + 1)..<new_files.length() {
            if @core.same_relative_path(
                new_files[i].0,
                new_files[j].0,
                platform,
              ) {
              return Refused(
                code=AlreadyExists,
                message="Duplicate or case-colliding scaffold path '\{new_files[j].0.as_str()}'.",
              )
            }
          }
        }
        for pair in new_files {
          let (rel, _) = pair
          let (target_abs, _) = match
            verify_product_target_confined(ws_root, rel) {
            Ok(v) => v
            Err(err) =>
              return Refused(
                code=err.to_refusal_code(non_escape=InvalidPath),
                message=err.message(),
              )
          }
          if (@fs.exists(target_abs) catch { _ => false }) {
            return Refused(
              code=AlreadyExists,
              message="File '\{rel.as_str()}' already exists.",
            )
          }
        }
        // Plan suite member sync updates.
        let sync_updates : Array[(@core.AuthoringRelPath, Bytes)] = []
        let prev_prod_opt = live_report.products
          .iter()
          .find_first(p => {
            p.bundle_label == patch.bundle_label && p.document_path == norm_doc
          })
        match patch.suite {
          Keep => ()
          Clear =>
            if prev_prod_opt is Some(prev) && prev.suite is Some(old_s) {
              match
                plan_suite_member_list_sync(
                  ws_root,
                  loaded,
                  old_s.bundle_label,
                  old_s.document_path,
                  patch.bundle_label,
                  norm_doc,
                  add=false,
                ) {
                Ok(Some(e)) => sync_updates.push(e)
                Ok(None) => ()
                Err(reply) => return reply
              }
            }
          Set(new_s) => {
            if prev_prod_opt is Some(prev) &&
              prev.suite is Some(old_s) &&
              (
                old_s.bundle_label != new_s.bundle_label ||
                old_s.document_path != new_s.document_path
              ) {
              match
                plan_suite_member_list_sync(
                  ws_root,
                  loaded,
                  old_s.bundle_label,
                  old_s.document_path,
                  patch.bundle_label,
                  norm_doc,
                  add=false,
                ) {
                Ok(Some(e)) => sync_updates.push(e)
                Ok(None) => ()
                Err(reply) => return reply
              }
            }
            match
              plan_suite_member_list_sync(
                ws_root,
                loaded,
                new_s.bundle_label,
                new_s.document_path,
                patch.bundle_label,
                norm_doc,
                add=true,
              ) {
              Ok(Some(e)) => sync_updates.push(e)
              Ok(None) => ()
              Err(reply) => return reply
            }
          }
        }
        match patch.member_products {
          Keep => ()
          Clear =>
            if prev_prod_opt is Some(prev) {
              for old_m in prev.member_products {
                match
                  plan_member_suite_link_sync(
                    ws_root,
                    loaded,
                    old_m.bundle_label,
                    old_m.document_path,
                    patch.bundle_label,
                    norm_doc,
                    attach=false,
                  ) {
                  Ok(Some(e)) => sync_updates.push(e)
                  Ok(None) => ()
                  Err(reply) => return reply
                }
              }
            }
          Set(next_members) => {
            if prev_prod_opt is Some(prev) {
              for old_m in prev.member_products {
                let still_in = next_members
                  .iter()
                  .any(nm => {
                    nm.bundle_label == old_m.bundle_label &&
                    nm.document_path == old_m.document_path
                  })
                if !still_in {
                  match
                    plan_member_suite_link_sync(
                      ws_root,
                      loaded,
                      old_m.bundle_label,
                      old_m.document_path,
                      patch.bundle_label,
                      norm_doc,
                      attach=false,
                    ) {
                    Ok(Some(e)) => sync_updates.push(e)
                    Ok(None) => ()
                    Err(reply) => return reply
                  }
                }
              }
            }
            for nm in next_members {
              match
                plan_member_suite_link_sync(
                  ws_root,
                  loaded,
                  nm.bundle_label,
                  nm.document_path,
                  patch.bundle_label,
                  norm_doc,
                  attach=true,
                ) {
                Ok(Some(e)) => sync_updates.push(e)
                Ok(None) => ()
                Err(reply) => return reply
              }
            }
          }
        }
        let written : Array[String] = []
        for pair in new_files {
          let (rel, bytes) = pair
          match
            write_new_product_file_exclusive(ws_root, rel, root_real, bytes) {
            Ok(_) => written.push(rel.as_str())
            Err((code, message)) => {
              if !written.is_empty() {
                self.invalidate_workspace_product_caches(
                  request.workspace.workspace,
                  ws_root,
                )
              }
              return Refused(code~, message~)
            }
          }
        }
        if edited.changed {
          match
            write_existing_product_file_atomic(
              ws_root,
              primary_rel,
              @utf8.encode(edited.text),
            ) {
            Ok(_) => written.push(primary_rel.as_str())
            Err((code, message)) => {
              if !written.is_empty() {
                self.invalidate_workspace_product_caches(
                  request.workspace.workspace,
                  ws_root,
                )
              }
              return Refused(code~, message~)
            }
          }
        }
        for pair in sync_updates {
          let (rel, bytes) = pair
          match write_existing_product_file_atomic(ws_root, rel, bytes) {
            Ok(_) => written.push(rel.as_str())
            Err((code, message)) => {
              if !written.is_empty() {
                self.invalidate_workspace_product_caches(
                  request.workspace.workspace,
                  ws_root,
                )
              }
              return Refused(code~, message~)
            }
          }
        }
        self.finish_product_mutation(
          request.workspace,
          ws_root,
          written,
          Some(patch.bundle_label),
          Some(norm_doc),
        )
      }
    }
  })
  match locked {
    Ok(reply) => reply
    Err(msg) => Refused(code=LockUnavailable, message=msg)
  }
}

///|
/// Archives a local writable active product, suite, or component in place by
/// setting `archived: true`, `archived_at`, and optional `archived_note`
/// (design `SRV-ARCH-1`).
async fn App::archive_product_resource(
  self : App,
  request : @app.ArchiveProductResourceRequest,
) -> @app.ProductMutationReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let today = iso_date_from_unix_millis((self.now)())
  let locked = with_workspace_apply_lock(self.agents, ws_root, async fn() -> @app.ProductMutationReply raise Refusal {
    let (_, loaded, live_report) = self.load_products_under_lock(
      request.workspace.workspace,
      ws_root,
    )
    match require_local_writable_bundle(loaded, request.bundle_label) {
      Ok(_) => ()
      Err((code, message)) => return Refused(code~, message~)
    }
    let norm_doc = match
      @core.normalize_product_bundle_doc_path(request.document_path) {
      Ok(v) => v
      Err(msg) => return Refused(code=InvalidPath, message=msg)
    }
    let primary_rel = match
      @core.join_bundle_and_doc_rel(request.bundle_label, norm_doc) {
      Ok(r) => r
      Err(msg) => return Refused(code=InvalidPath, message=msg)
    }
    let (primary_text, _, _, _) = match
      read_confined_utf8_with_fingerprint(
        ws_root,
        primary_rel,
        Some(request.expected_fingerprint),
      ) {
      Ok(v) => v
      Err(reply) => return reply
    }
    let active_descendants = @core.active_descendants_of(
      live_report,
      request.bundle_label,
      norm_doc,
    )
    let planned : Array[(@core.AuthoringRelPath, Bytes)] = []
    let primary_edited = @product.patch_archive_state(
      primary_text,
      Archive(archived_at=Some(today), archived_note=request.note),
    ) catch {
      err => {
        let (code, message) = authoring_error_to_refusal(err)
        return Refused(code~, message~)
      }
    }
    planned.push((primary_rel, @utf8.encode(primary_edited.text)))
    match request.children {
      RefuseIfActiveChildren =>
        if !active_descendants.is_empty() {
          return BlockedByActiveChildren(children=active_descendants)
        }
      Cascade(expected_children~) => {
        if !child_snapshots_match(active_descendants, expected_children) {
          return ChildSetChanged(current_children=active_descendants)
        }
        for child in active_descendants {
          match require_local_writable_bundle(loaded, child.bundle_label) {
            Ok(_) => ()
            Err((code, message)) => return Refused(code~, message~)
          }
          let child_rel = match
            @core.join_bundle_and_doc_rel(
              child.bundle_label,
              child.document_path,
            ) {
            Ok(r) => r
            Err(msg) => return Refused(code=InvalidPath, message=msg)
          }
          let (child_text, _, _, _) = match
            read_confined_utf8_with_fingerprint(
              ws_root,
              child_rel,
              Some(child.document_fingerprint),
            ) {
            Ok(v) => v
            Err(reply) => return reply
          }
          let child_edited = @product.patch_archive_state(
            child_text,
            Archive(archived_at=Some(today), archived_note=request.note),
          ) catch {
            err => {
              let (code, message) = authoring_error_to_refusal(err)
              return Refused(code~, message~)
            }
          }
          planned.push((child_rel, @utf8.encode(child_edited.text)))
        }
      }
      Detach(expected_children~) => {
        if !child_snapshots_match(active_descendants, expected_children) {
          return ChildSetChanged(current_children=active_descendants)
        }
        let direct_children = @core.direct_active_children_of(
          live_report,
          request.bundle_label,
          norm_doc,
        )
        for child in direct_children {
          match
            plan_detach_child_link(
              ws_root,
              loaded,
              request.bundle_label,
              norm_doc,
              child.bundle_label,
              child.document_path,
            ) {
            Ok(Some(edit)) => planned.push(edit)
            Ok(None) => ()
            Err(reply) => return reply
          }
        }
      }
    }
    let written : Array[String] = []
    for pair in planned {
      let (rel, bytes) = pair
      match write_existing_product_file_atomic(ws_root, rel, bytes) {
        Ok(_) => written.push(rel.as_str())
        Err((code, message)) => {
          if !written.is_empty() {
            self.invalidate_workspace_product_caches(
              request.workspace.workspace,
              ws_root,
            )
          }
          return Refused(code~, message~)
        }
      }
    }
    self.finish_product_mutation(
      request.workspace,
      ws_root,
      written,
      Some(request.bundle_label),
      Some(norm_doc),
    )
  })
  match locked {
    Ok(reply) => reply
    Err(msg) => Refused(code=LockUnavailable, message=msg)
  }
}

///|
/// Restores an in-place archived product, suite, or component back to active
/// by losslessly removing `archived`, `archived_at`, and `archived_note`.
async fn App::restore_product_from_archive(
  self : App,
  ws_ref : @app.WorkspaceRef,
  ws_root : @core.FolderPath,
  bundle_label : String,
  document_path : String,
  expected_fingerprint : String,
) -> @app.ProductMutationReply raise Refusal {
  let locked = with_workspace_apply_lock(self.agents, ws_root, async fn() -> @app.ProductMutationReply raise Refusal {
    let (_, loaded, _) = self.load_products_under_lock(
      ws_ref.workspace,
      ws_root,
    )
    match require_local_writable_bundle(loaded, bundle_label) {
      Ok(_) => ()
      Err((code, message)) => return Refused(code~, message~)
    }
    let norm_doc = match
      @core.normalize_product_bundle_doc_path(document_path) {
      Ok(v) => v
      Err(msg) => return Refused(code=InvalidPath, message=msg)
    }
    let primary_rel = match
      @core.join_bundle_and_doc_rel(bundle_label, norm_doc) {
      Ok(r) => r
      Err(msg) => return Refused(code=InvalidPath, message=msg)
    }
    let (text, _, _, _) = match
      read_confined_utf8_with_fingerprint(
        ws_root,
        primary_rel,
        Some(expected_fingerprint),
      ) {
      Ok(v) => v
      Err(reply) => return reply
    }
    let edited = @product.patch_archive_state(text, Restore) catch {
      err => {
        let (code, message) = authoring_error_to_refusal(err)
        return Refused(code~, message~)
      }
    }
    let written : Array[String] = []
    if edited.changed {
      match
        write_existing_product_file_atomic(
          ws_root,
          primary_rel,
          @utf8.encode(edited.text),
        ) {
        Ok(_) => written.push(primary_rel.as_str())
        Err((code, message)) => return Refused(code~, message~)
      }
    }
    self.finish_product_mutation(
      ws_ref,
      ws_root,
      written,
      Some(bundle_label),
      Some(norm_doc),
    )
  })
  match locked {
    Ok(reply) => reply
    Err(msg) => Refused(code=LockUnavailable, message=msg)
  }
}

///|
/// Restores a product, suite, or component from either Archive (`FromArchive`)
/// or the local gitignored Recycle Bin (`FromTrash`).
async fn App::restore_product_resource(
  self : App,
  request : @app.RestoreProductResourceRequest,
) -> @app.ProductMutationReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  match request.target {
    FromArchive(bundle_label~, document_path~, expected_fingerprint~) =>
      self.restore_product_from_archive(
        request.workspace,
        ws_root,
        bundle_label,
        document_path,
        expected_fingerprint,
      )
    FromTrash(entry_id~) =>
      self.restore_product_from_trash(request.workspace, ws_root, entry_id)
  }
}
