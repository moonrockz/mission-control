// Local gitignored Recycle Bin (`.mission-control/trash/`) storage, security
// confinement, crash-safe staging with rollback, idempotent restore, and
// confirmed purge via `remove_tree` (design SRV-BIN-1).

///|
/// Checks one path under `.mission-control/` with `follow_symlink=false` and
/// `real_root.contains(real)`, mapping symlink/escape failures to
/// `PathEscapesWorkspace` and other anomalies to `TrashIntegrityError`.
async fn verify_trash_segment(
  real_root : @core.FolderPath,
  path : @core.FolderPath,
  want_dir : Bool,
  label : String,
) -> Result[Bool, (@app.ProductMutationRefusalCode, String)] noraise {
  match check_trash_path_contained(real_root, path, want_dir, label) {
    Ok(exists) => Ok(exists)
    Err(err) =>
      Err((err.to_refusal_code(non_escape=TrashIntegrityError), err.message()))
  }
}

///|
/// Ensures `.mission-control/`, `.mission-control/.gitignore` (ignoring
/// `trash/`), `.mission-control/trash/`, and `.mission-control/trash/entries/`
/// exist and contain no symlinks escaping `real_root`.
async fn ensure_trash_storage_ready(
  ws_root : @core.FolderPath,
) -> Result[
  (@core.FolderPath, @core.FolderPath, @core.FolderPath, @core.FolderPath),
  (@app.ProductMutationRefusalCode, String),
] noraise {
  let real_root = real_path(ws_root) catch {
    err =>
      return Err(
        (
          PathEscapesWorkspace,
          "Could not resolve workspace root: \{reason_of(err)}",
        ),
      )
  }
  let mc_dir = child_folder_path(ws_root, ".mission-control")
  match verify_trash_segment(real_root, mc_dir, true, ".mission-control") {
    Ok(true) => ()
    Ok(false) => {
      @fs.mkdir(
        mc_dir.to_string(),
        permission=0o755,
        recursive=false,
        allow_exist=true,
      ) catch {
        err =>
          return Err(
            (
              TrashIntegrityError,
              "Could not create .mission-control folder: \{reason_of(err)}",
            ),
          )
      }
      match verify_trash_segment(real_root, mc_dir, true, ".mission-control") {
        Ok(true) => ()
        Ok(false) =>
          return Err(
            (
              TrashIntegrityError,
              ".mission-control folder missing after create.",
            ),
          )
        Err(e) => return Err(e)
      }
    }
    Err(e) => return Err(e)
  }
  // Ensure `.mission-control/.gitignore` ignores `trash/` (line-exact).
  let gitignore_path = child_folder_path(mc_dir, ".gitignore")
  let existing_gi = match
    verify_trash_segment(
      real_root, gitignore_path, false, ".mission-control/.gitignore",
    ) {
    Ok(true) =>
      match
        read_raw_file_bytes_capped(
          gitignore_path,
          @core.max_product_authoring_file_bytes.to_int64(),
        ) {
        Some(raw) =>
          match @core.decode_lossless_utf8(raw) {
            Some(text) => text
            None =>
              return Err(
                (
                  InvalidUtf8Encoding,
                  ".mission-control/.gitignore contains invalid UTF-8 bytes.",
                ),
              )
          }
        None =>
          return Err(
            (TrashIntegrityError, "Could not read .mission-control/.gitignore."),
          )
      }
    Ok(false) => ""
    Err(e) => return Err(e)
  }
  let next_gi = @core.ensure_gitignore_ignores_trash(existing_gi)
  if next_gi != existing_gi ||
    !(@fs.exists(gitignore_path.to_string()) catch { _ => false }) {
    let gi_abs = gitignore_path.to_string()
    let (staged_path, staged_file) = create_beside_with_mode(gi_abs, 0o644) catch {
      err =>
        return Err(
          (
            TrashIntegrityError,
            "Failed staging .mission-control/.gitignore: \{reason_of(err)}",
          ),
        )
    }
    let write_res : Result[Unit, String] = try {
      defer staged_file.close()
      staged_file.write(@utf8.encode(next_gi))
      Ok(())
    } catch {
      err =>
        Err("Failed writing .mission-control/.gitignore: \{reason_of(err)}")
    }
    if write_res is Err(msg) {
      remove_made(staged_path) catch {
        _ => ()
      }
      return Err((TrashIntegrityError, msg))
    }
    replace_file(staged_path, gi_abs) catch {
      err => {
        remove_made(staged_path) catch {
          _ => ()
        }
        return Err(
          (
            TrashIntegrityError,
            "Failed replacing .mission-control/.gitignore: \{reason_of(err)}",
          ),
        )
      }
    }
  }
  let trash_dir = child_folder_path(mc_dir, "trash")
  match
    verify_trash_segment(real_root, trash_dir, true, ".mission-control/trash") {
    Ok(true) => ()
    Ok(false) => {
      @fs.mkdir(
        trash_dir.to_string(),
        permission=0o755,
        recursive=false,
        allow_exist=true,
      ) catch {
        err =>
          return Err(
            (
              TrashIntegrityError,
              "Could not create .mission-control/trash: \{reason_of(err)}",
            ),
          )
      }
      match
        verify_trash_segment(
          real_root, trash_dir, true, ".mission-control/trash",
        ) {
        Ok(true) => ()
        Ok(false) =>
          return Err(
            (
              TrashIntegrityError,
              ".mission-control/trash missing after create.",
            ),
          )
        Err(e) => return Err(e)
      }
    }
    Err(e) => return Err(e)
  }
  let entries_dir = child_folder_path(trash_dir, "entries")
  match
    verify_trash_segment(
      real_root, entries_dir, true, ".mission-control/trash/entries",
    ) {
    Ok(true) => ()
    Ok(false) => {
      @fs.mkdir(
        entries_dir.to_string(),
        permission=0o755,
        recursive=false,
        allow_exist=true,
      ) catch {
        err =>
          return Err(
            (
              TrashIntegrityError,
              "Could not create .mission-control/trash/entries: \{reason_of(err)}",
            ),
          )
      }
      match
        verify_trash_segment(
          real_root, entries_dir, true, ".mission-control/trash/entries",
        ) {
        Ok(true) => ()
        Ok(false) =>
          return Err(
            (
              TrashIntegrityError,
              ".mission-control/trash/entries missing after create.",
            ),
          )
        Err(e) => return Err(e)
      }
    }
    Err(e) => return Err(e)
  }
  Ok(
    (
      real_root,
      trash_dir,
      entries_dir,
      child_folder_path(trash_dir, "manifest.json"),
    ),
  )
}

///|
/// Reads and validates `.mission-control/trash/manifest.json` under strict
/// `follow_symlink=false` + `real_root.contains(real)` checks.
async fn read_trash_manifest_strict(
  ws_root : @core.FolderPath,
) -> Result[
  (@core.FolderPath, @core.FolderPath, @core.TrashManifest, Bool),
  (@app.ProductMutationRefusalCode, String),
] noraise {
  let real_root = real_path(ws_root) catch {
    err =>
      return Err(
        (
          PathEscapesWorkspace,
          "Could not resolve workspace root: \{reason_of(err)}",
        ),
      )
  }
  let mc_dir = child_folder_path(ws_root, ".mission-control")
  let trash_dir = child_folder_path(mc_dir, "trash")
  let manifest_path = child_folder_path(trash_dir, "manifest.json")
  match verify_trash_segment(real_root, mc_dir, true, ".mission-control") {
    Ok(false) =>
      return Ok((real_root, trash_dir, @core.TrashManifest::empty(), false))
    Ok(true) => ()
    Err(e) => return Err(e)
  }
  match
    verify_trash_segment(real_root, trash_dir, true, ".mission-control/trash") {
    Ok(false) =>
      return Ok((real_root, trash_dir, @core.TrashManifest::empty(), false))
    Ok(true) => ()
    Err(e) => return Err(e)
  }
  match
    verify_trash_segment(
      real_root, manifest_path, false, ".mission-control/trash/manifest.json",
    ) {
    Ok(false) =>
      return Ok((real_root, trash_dir, @core.TrashManifest::empty(), false))
    Ok(true) => ()
    Err(e) => return Err(e)
  }
  let raw = match
    read_raw_file_bytes_capped(
      manifest_path,
      @core.max_product_trash_manifest_bytes.to_int64(),
    ) {
    Some(b) => b
    None =>
      return Err(
        (
          TrashIntegrityError,
          "Could not read .mission-control/trash/manifest.json or file exceeds 4 MiB.",
        ),
      )
  }
  let text = match @core.decode_lossless_utf8(raw) {
    Some(t) => t
    None =>
      return Err(
        (
          TrashIntegrityError,
          ".mission-control/trash/manifest.json contains invalid UTF-8 bytes.",
        ),
      )
  }
  match @core.parse_and_validate_trash_manifest(text) {
    Ok(m) => Ok((real_root, trash_dir, m, true))
    Err(msg) => Err((TrashIntegrityError, msg))
  }
}

///|
/// Atomically writes `.mission-control/trash/manifest.json` after verifying
/// symlink confinement.
async fn write_trash_manifest_atomic(
  real_root : @core.FolderPath,
  trash_dir : @core.FolderPath,
  manifest : @core.TrashManifest,
) -> Result[Unit, (@app.ProductMutationRefusalCode, String)] noraise {
  let manifest_path = child_folder_path(trash_dir, "manifest.json")
  match
    verify_trash_segment(
      real_root, manifest_path, false, ".mission-control/trash/manifest.json",
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let abs = manifest_path.to_string()
  let (staged_path, staged_file) = create_beside_with_mode(abs, 0o644) catch {
    err =>
      return Err(
        (TrashIntegrityError, "Failed staging manifest.json: \{reason_of(err)}"),
      )
  }
  let bytes = @utf8.encode(@core.encode_trash_manifest(manifest))
  let write_res : Result[Unit, String] = try {
    defer staged_file.close()
    staged_file.write(bytes)
    Ok(())
  } catch {
    err => Err("Failed writing manifest.json: \{reason_of(err)}")
  }
  if write_res is Err(msg) {
    remove_made(staged_path) catch {
      _ => ()
    }
    return Err((TrashIntegrityError, msg))
  }
  replace_file(staged_path, abs) catch {
    err => {
      remove_made(staged_path) catch {
        _ => ()
      }
      return Err(
        (
          TrashIntegrityError,
          "Failed replacing manifest.json: \{reason_of(err)}",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Looks up `(kind, title, was_archived)` for a product, suite, or component
/// in `report` (active or archived).
fn lookup_product_resource_meta(
  report : @app.ProductsReport,
  bundle_label : String,
  document_path : String,
) -> (@app.ProductResourceKind, String, Bool)? {
  for p in report.products {
    if p.bundle_label == bundle_label && p.document_path == document_path {
      return Some(
        (
          match p.kind {
            Product => Product
            Suite => Suite
          },
          p.title,
          false,
        ),
      )
    }
    for c in p.components {
      if c.bundle_label == bundle_label && c.document_path == document_path {
        return Some((Component, c.title, false))
      }
    }
  }
  for c in report.standalone_components {
    if c.bundle_label == bundle_label && c.document_path == document_path {
      return Some((Component, c.title, false))
    }
  }
  for ap in report.archived_products {
    if ap.bundle_label == bundle_label && ap.document_path == document_path {
      return Some((ap.kind, ap.title, true))
    }
  }
  for ac in report.archived_components {
    if ac.bundle_label == bundle_label && ac.document_path == document_path {
      return Some((ac.kind, ac.title, true))
    }
  }
  None
}

///|
/// Reads a workspace file's raw bytes and checks its confinement and optional
/// `expected_fingerprint` without requiring UTF-8 (allowing soft-deleting
/// malformed-UTF-8 files cleanly as exact bytes).
async fn read_confined_raw_with_fingerprint(
  ws_root : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
  expected_fingerprint : String?,
) -> Result[(Bytes, String, String), @app.ProductMutationReply] noraise {
  let (target_abs, _) = match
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
  Ok((raw_bytes, live_fp, target_abs))
}

///|
/// Moves a local writable product, suite, or component (and optionally its
/// active descendants under `Cascade`) into the local gitignored Recycle Bin
/// `.mission-control/trash/` (design `SRV-BIN-1`).
async fn App::bin_product_resource(
  self : App,
  request : @app.BinProductResourceRequest,
) -> @app.ProductMutationReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let trashed_at = iso_timestamp_from_unix_millis((self.now)())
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
    let (primary_bytes, primary_fp, primary_abs) = match
      read_confined_raw_with_fingerprint(
        ws_root,
        primary_rel,
        Some(request.expected_fingerprint),
      ) {
      Ok(v) => v
      Err(reply) => return reply
    }
    let (kind, title, was_archived) = match
      lookup_product_resource_meta(live_report, request.bundle_label, norm_doc) {
      Some(m) => m
      None =>
        return Refused(
          code=NotFound,
          message="Product resource '\{request.bundle_label}:\{norm_doc}' was not found.",
        )
    }
    let active_descendants = if was_archived {
      ([] : ReadOnlyArray[@app.ChildTargetSnapshot])
    } else {
      @core.active_descendants_of(live_report, request.bundle_label, norm_doc)
    }
    // Collect `(orig_rel, abs_path, raw_bytes, fingerprint)` for all files to bin.
    let to_bin : Array[(@core.AuthoringRelPath, String, Bytes, String)] = [
      (primary_rel, primary_abs, primary_bytes, primary_fp),
    ]
    let detach_edits : Array[(@core.AuthoringRelPath, Bytes)] = []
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
          let (cb, cfp, cabs) = match
            read_confined_raw_with_fingerprint(
              ws_root,
              child_rel,
              Some(child.document_fingerprint),
            ) {
            Ok(v) => v
            Err(reply) => return reply
          }
          to_bin.push((child_rel, cabs, cb, cfp))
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
            Ok(Some(edit)) => detach_edits.push(edit)
            Ok(None) => ()
            Err(reply) => return reply
          }
        }
      }
    }
    let (real_root, trash_dir, entries_dir, _) = match
      ensure_trash_storage_ready(ws_root) {
      Ok(v) => v
      Err((code, message)) => return Refused(code~, message~)
    }
    let (_, _, prev_manifest, had_manifest) = match
      read_trash_manifest_strict(ws_root) {
      Ok(v) => v
      Err((code, message)) => return Refused(code~, message~)
    }
    let entry_id = self.next_ulid((self.now)().to_int64()).to_text().to_lower()
    if !@core.is_valid_trash_ulid(entry_id) {
      return Refused(
        code=TrashIntegrityError,
        message="Generated recycle bin identifier '\{entry_id}' is invalid.",
      )
    }
    let entry_dir = child_folder_path(entries_dir, entry_id)
    @fs.mkdir(
      entry_dir.to_string(),
      permission=0o755,
      recursive=false,
      allow_exist=false,
    ) catch {
      err =>
        return Refused(
          code=TrashIntegrityError,
          message="Could not create recycle bin entry folder: \{reason_of(err)}",
        )
    }
    match
      verify_trash_segment(
        real_root,
        entry_dir,
        true,
        ".mission-control/trash/entries/\{entry_id}",
      ) {
      Ok(true) => ()
      Ok(false) =>
        return Refused(
          code=TrashIntegrityError,
          message="Recycle bin entry folder missing after create.",
        )
      Err((code, message)) => return Refused(code~, message~)
    }
    // Stage raw bytes into `entries/<id>/<idx>.md` via O_EXCL.
    let manifest_files : Array[@core.TrashFileManifestRecord] = []
    for idx, item in to_bin {
      let (orig_rel, _, raw_bytes, fp) = item
      let payload_rel = "entries/\{entry_id}/\{idx}.md"
      let payload_fp = child_folder_path(entry_dir, "\{idx}.md")
      let stage_ok : Result[Unit, String] = try {
        let f = @fs.open(
          payload_fp.to_string(),
          mode=WriteOnly,
          create_mode=CreateNew,
          permission=0o644,
        )
        defer f.close()
        f.write(raw_bytes)
        Ok(())
      } catch {
        err => Err("Could not stage '\{payload_rel}': \{reason_of(err)}")
      }
      if stage_ok is Err(msg) {
        remove_tree(entry_dir) catch {
          _ => ()
        }
        return Refused(code=TrashIntegrityError, message=msg)
      }
      manifest_files.push({
        original_path: orig_rel.as_str(),
        payload_path: payload_rel,
        fingerprint: fp,
      })
    }
    let new_entry : @core.TrashEntryManifestRecord = {
      id: entry_id,
      kind,
      title,
      bundle_label: request.bundle_label,
      document_path: norm_doc,
      was_archived,
      trashed_at,
      files: ReadOnlyArray::from_array(manifest_files),
    }
    let next_entries = prev_manifest.entries.iter().collect()
    next_entries.push(new_entry)
    let next_manifest : @core.TrashManifest = {
      version: @core.product_trash_manifest_version,
      entries: ReadOnlyArray::from_array(next_entries),
    }
    // Commit manifest atomically BEFORE removing any workspace file.
    match write_trash_manifest_atomic(real_root, trash_dir, next_manifest) {
      Ok(_) => ()
      Err((code, message)) => {
        remove_tree(entry_dir) catch {
          _ => ()
        }
        return Refused(code~, message~)
      }
    }
    // Remove original workspace files; roll back on any failure.
    let removed_indices : Array[Int32] = []
    let mut remove_err : String? = None
    for idx, item in to_bin {
      let (orig_rel, abs_path, _, _) = item
      try @fs.remove(abs_path) catch {
        err => {
          remove_err = Some(
            "Failed removing '\{orig_rel.as_str()}': \{reason_of(err)}",
          )
          break
        }
      } noraise {
        _ => removed_indices.push(idx)
      }
    }
    if remove_err is Some(msg) {
      // Best-effort rollback of already-removed files and manifest.
      for ridx in removed_indices {
        let (orig_rel, _, raw_bytes, _) = to_bin[ridx]
        ignore(
          write_new_product_file_exclusive(
            ws_root, orig_rel, real_root, raw_bytes,
          ),
        )
      }
      if had_manifest {
        ignore(write_trash_manifest_atomic(real_root, trash_dir, prev_manifest))
      } else {
        @fs.remove(
          child_folder_path(trash_dir, "manifest.json").to_string(),
          allow_missing=true,
        ) catch {
          _ => ()
        }
      }
      remove_tree(entry_dir) catch {
        _ => ()
      }
      return Refused(code=TrashIntegrityError, message=msg)
    }
    // Apply any Detach edits after binning target.
    let written : Array[String] = []
    for item in to_bin {
      written.push(item.0.as_str())
    }
    for edit in detach_edits {
      match write_existing_product_file_atomic(ws_root, edit.0, edit.1) {
        Ok(_) => written.push(edit.0.as_str())
        Err((code, message)) => {
          self.invalidate_workspace_product_caches(
            request.workspace.workspace,
            ws_root,
          )
          return Refused(code~, message~)
        }
      }
    }
    self.finish_product_mutation(
      request.workspace,
      ws_root,
      written,
      None,
      None,
    )
  })
  match locked {
    Ok(reply) => reply
    Err(msg) => Refused(code=LockUnavailable, message=msg)
  }
}

///|
/// Restores a recycle bin entry (`FromTrash`) back to its original workspace
/// paths after validating manifest integrity, confinement on every segment,
/// payload fingerprints, and path non-collision (treating exact-fingerprint
/// residue from an interrupted bin as idempotently restored).
async fn App::restore_product_from_trash(
  self : App,
  ws_ref : @app.WorkspaceRef,
  ws_root : @core.FolderPath,
  entry_id : String,
) -> @app.ProductMutationReply raise Refusal {
  if !@core.is_valid_trash_ulid(entry_id) {
    return Refused(
      code=TrashIntegrityError,
      message="Invalid recycle bin entry ID '\{entry_id}'.",
    )
  }
  let locked = with_workspace_apply_lock(self.agents, ws_root, async fn() -> @app.ProductMutationReply raise Refusal {
    let (real_root, trash_dir, manifest, has_manifest) = match
      read_trash_manifest_strict(ws_root) {
      Ok(v) => v
      Err((code, message)) => return Refused(code~, message~)
    }
    if !has_manifest {
      return Refused(
        code=NotFound,
        message="Recycle bin entry '\{entry_id}' was not found.",
      )
    }
    let entry_opt = manifest.entries.iter().find_first(e => e.id == entry_id)
    let entry = match entry_opt {
      Some(e) => e
      None =>
        return Refused(
          code=NotFound,
          message="Recycle bin entry '\{entry_id}' was not found.",
        )
    }
    let entries_dir = child_folder_path(trash_dir, "entries")
    match
      verify_trash_segment(
        real_root, entries_dir, true, ".mission-control/trash/entries",
      ) {
      Ok(true) => ()
      Ok(false) =>
        return Refused(
          code=TrashIntegrityError,
          message="Recycle bin entries folder is missing.",
        )
      Err((code, message)) => return Refused(code~, message~)
    }
    let entry_dir = child_folder_path(entries_dir, entry_id)
    match
      verify_trash_segment(
        real_root,
        entry_dir,
        true,
        ".mission-control/trash/entries/\{entry_id}",
      ) {
      Ok(true) => ()
      Ok(false) =>
        return Refused(
          code=TrashIntegrityError,
          message="Recycle bin payload folder for '\{entry_id}' is missing.",
        )
      Err((code, message)) => return Refused(code~, message~)
    }
    // Pre-flight validation across every file in the entry before writing.
    let plan : Array[(@core.AuthoringRelPath, Bytes, Bool)] = []
    let collisions : Array[String] = []
    for fidx, f in entry.files {
      let orig_rel = match
        @core.parse_product_authoring_rel_path(f.original_path) {
        Ok(r) => r
        Err(msg) =>
          return Refused(
            code=TrashIntegrityError,
            message="Invalid restore path in manifest: \{msg}",
          )
      }
      let (target_abs, _) = match
        verify_product_target_confined(ws_root, orig_rel) {
        Ok(v) => v
        Err(err) =>
          return Refused(
            code=err.to_refusal_code(non_escape=InvalidPath),
            message=err.message(),
          )
      }
      let payload_fp = child_folder_path(entry_dir, "\{fidx}.md")
      match
        verify_trash_segment(
          real_root,
          payload_fp,
          false,
          ".mission-control/trash/entries/\{entry_id}/\{fidx}.md",
        ) {
        Ok(true) => ()
        Ok(false) =>
          return Refused(
            code=TrashIntegrityError,
            message="Recycle bin payload file '\{f.payload_path}' is missing.",
          )
        Err((code, message)) => return Refused(code~, message~)
      }
      let payload_bytes = match
        read_raw_file_bytes_capped(
          payload_fp,
          @core.max_product_authoring_file_bytes.to_int64(),
        ) {
        Some(b) => b
        None =>
          return Refused(
            code=TrashIntegrityError,
            message="Could not read recycle bin payload '\{f.payload_path}'.",
          )
      }
      let actual_fp = @core.raw_byte_fingerprint(payload_bytes)
      if actual_fp != f.fingerprint {
        return Refused(
          code=TrashIntegrityError,
          message="Recycle bin payload '\{f.payload_path}' checksum mismatch.",
        )
      }
      let mut already_restored = false
      if (@fs.exists(target_abs) catch { _ => false }) {
        let target_fp = @core.FolderPath(target_abs, ws_root.platform()) catch {
          _ =>
            return Refused(
              code=InvalidPath,
              message="Invalid path '\{orig_rel.as_str()}'.",
            )
        }
        match
          read_raw_file_bytes_capped(
            target_fp,
            @core.max_product_authoring_file_bytes.to_int64(),
          ) {
          Some(live_bytes) if @core.raw_byte_fingerprint(live_bytes) ==
            f.fingerprint => already_restored = true
          _ => collisions.push(orig_rel.as_str())
        }
      }
      plan.push((orig_rel, payload_bytes, already_restored))
    }
    if !collisions.is_empty() {
      let joined = collisions.join(", ")
      return Refused(
        code=RestorePathCollision,
        message="Cannot restore: file(s) already exist at \{joined}.",
      )
    }
    // Restore each missing file exclusively (`O_EXCL`).
    let restored : Array[String] = []
    for item in plan {
      let (orig_rel, payload_bytes, already_restored) = item
      if !already_restored {
        match
          write_new_product_file_exclusive(
            ws_root, orig_rel, real_root, payload_bytes,
          ) {
          Ok(_) => restored.push(orig_rel.as_str())
          Err((code, message)) => return Refused(code~, message~)
        }
      } else {
        restored.push(orig_rel.as_str())
      }
    }
    // Remove entry from manifest atomically, then delete payload folder.
    let remaining : Array[@core.TrashEntryManifestRecord] = []
    for e in manifest.entries {
      if e.id != entry_id {
        remaining.push(e)
      }
    }
    let next_manifest : @core.TrashManifest = {
      version: @core.product_trash_manifest_version,
      entries: ReadOnlyArray::from_array(remaining),
    }
    match write_trash_manifest_atomic(real_root, trash_dir, next_manifest) {
      Ok(_) => ()
      Err((code, message)) => return Refused(code~, message~)
    }
    remove_tree(entry_dir) catch {
      _ => ()
    }
    self.finish_product_mutation(
      ws_ref,
      ws_root,
      restored,
      Some(entry.bundle_label),
      Some(entry.document_path),
    )
  })
  match locked {
    Ok(reply) => reply
    Err(msg) => Refused(code=LockUnavailable, message=msg)
  }
}

///|
/// Permanently deletes one (`Single`) or all (`All(expected_entry_ids)`)
/// recycle bin entries using `remove_tree` after verifying confinement and
/// stale-set guards (design `SRV-BIN-1`).
async fn App::purge_product_trash(
  self : App,
  request : @app.PurgeProductTrashRequest,
) -> @app.ProductMutationReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let locked = with_workspace_apply_lock(self.agents, ws_root, async fn() -> @app.ProductMutationReply raise Refusal {
    let (real_root, trash_dir, manifest, has_manifest) = match
      read_trash_manifest_strict(ws_root) {
      Ok(v) => v
      Err((code, message)) => return Refused(code~, message~)
    }
    let to_purge : Array[String] = []
    let remaining : Array[@core.TrashEntryManifestRecord] = []
    match request.target {
      Single(entry_id~) => {
        if !@core.is_valid_trash_ulid(entry_id) {
          return Refused(
            code=TrashIntegrityError,
            message="Invalid recycle bin entry ID '\{entry_id}'.",
          )
        }
        let mut found = false
        for e in manifest.entries {
          if e.id == entry_id {
            found = true
            to_purge.push(e.id)
          } else {
            remaining.push(e)
          }
        }
        if !found {
          return Refused(
            code=NotFound,
            message="Recycle bin entry '\{entry_id}' was not found.",
          )
        }
      }
      All(expected_entry_ids~) => {
        let live_ids : Array[String] = manifest.entries
          .iter()
          .map(e => e.id)
          .collect()
        live_ids.sort_by(@core.code_point_compare)
        let exp_ids : Array[String] = expected_entry_ids.iter().collect()
        exp_ids.sort_by(@core.code_point_compare)
        if live_ids != exp_ids {
          return Refused(
            code=TrashSetChanged,
            message="Recycle bin contents changed since you last viewed them. Refresh and try again.",
          )
        }
        for e in manifest.entries {
          to_purge.push(e.id)
        }
      }
    }
    let entries_dir = child_folder_path(trash_dir, "entries")
    let dirs_to_remove : Array[@core.FolderPath] = []
    if !to_purge.is_empty() {
      match
        verify_trash_segment(
          real_root, entries_dir, true, ".mission-control/trash/entries",
        ) {
        Ok(true) =>
          for id in to_purge {
            let ed = child_folder_path(entries_dir, id)
            match
              verify_trash_segment(
                real_root,
                ed,
                true,
                ".mission-control/trash/entries/\{id}",
              ) {
              Ok(true) => dirs_to_remove.push(ed)
              Ok(false) => ()
              Err((code, message)) => return Refused(code~, message~)
            }
          }
        Ok(false) => ()
        Err((code, message)) => return Refused(code~, message~)
      }
    }
    if has_manifest {
      let next_manifest : @core.TrashManifest = {
        version: @core.product_trash_manifest_version,
        entries: ReadOnlyArray::from_array(remaining),
      }
      match write_trash_manifest_atomic(real_root, trash_dir, next_manifest) {
        Ok(_) => ()
        Err((code, message)) => return Refused(code~, message~)
      }
    }
    for ed in dirs_to_remove {
      remove_tree(ed) catch {
        err =>
          return Refused(
            code=TrashIntegrityError,
            message="Failed deleting recycle bin folder '\{ed.to_string()}': \{reason_of(err)}",
          )
      }
    }
    self.finish_product_mutation(request.workspace, ws_root, [], None, None)
  })
  match locked {
    Ok(reply) => reply
    Err(msg) => Refused(code=LockUnavailable, message=msg)
  }
}
