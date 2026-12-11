// Server shell for `read_rule_plan`: C14 bounded recursive fixture-directory
// reads, companion `<stem>_test.rego` reads, scope validation, shared-snapshot
// gate evaluation, and delegation to `@core.build_workspace_rule_plan`
// (SRV-1 through SRV-6).

///|
priv struct FixtureReadBudget {
  mut files_read : Int32
  mut dirs_scanned : Int32
  mut bytes_read : Int64
}

///|
fn parent_folder_of_pack(
  base_root : @core.FolderPath,
  pack_path : String,
) -> @core.FolderPath? {
  resolve_candidate_path(base_root, pack_path).bind(p => p.parent())
}

///|
fn companion_rego_test_path(policy_path : String) -> String? {
  if policy_path.has_suffix("_test.rego") {
    None
  } else if policy_path.has_suffix(".rego") {
    let stem = policy_path.unsafe_substring(
      start=0,
      end=policy_path.length() - 5,
    )
    Some("\{stem}_test.rego")
  } else {
    None
  }
}

///|
/// Reads the optional `<stem>_test.rego` companion file beside a standalone
/// Rego policy using C14 bounded checks inside `required_root`.
/// Missing companion files return `Absent` (not an error); escaping,
/// non-regular, oversized (> 262,144 bytes), or unreadable files return
/// `Refused` without reading disallowed content.
async fn read_companion_rego_test_bounded(
  policy_path : String,
  base_root : @core.FolderPath,
  required_root : @core.FolderPath,
) -> @core.CompanionRegoTest noraise {
  guard companion_rego_test_path(policy_path) is Some(companion_path) else {
    return Absent
  }
  guard resolve_candidate_path(base_root, companion_path) is Some(target) else {
    return Refused(
      path=companion_path,
      reason="invalid Rego test file path `\{companion_path}`",
    )
  }
  match
    inspect_policy_file_checked(
      display_path=companion_path,
      target,
      base_root,
      required_root,
    ) {
    InspectMissing => Absent
    InspectRefused(reason) => Refused(path=companion_path, reason~)
    InspectTooLarge(size~) =>
      Refused(
        path=companion_path,
        reason="\{companion_path}: source is \{size} bytes, which exceeds the limit of \{@packs.admission_max_source_bytes} bytes",
      )
    InspectOk(real_path~, size~) =>
      if size > @packs.admission_max_source_bytes {
        Refused(
          path=companion_path,
          reason="\{companion_path}: source is \{size} bytes, which exceeds the limit of \{@packs.admission_max_source_bytes} bytes",
        )
      } else {
        match
          read_inspected_policy_file(
            display_path=companion_path,
            real_path,
            @packs.admission_max_source_bytes,
          ) {
          PolicyText(raw_text) => Loaded(path=companion_path, raw_text~)
          PolicyMissing => Absent
          PolicyRefused(reason) => Refused(path=companion_path, reason~)
        }
      }
  }
}

///|
/// Dedicated C14 + SRV-6 bounded recursive fixture-directory reader for one YAML
/// pack test case.
///
/// Resolves `fixture_name` relative to `pack_parent` via
/// `@core.FolderPath::resolve`, checks unresolved containment before touching
/// the filesystem, verifies real-path containment inside `required_root` after
/// resolving symlinks for every directory and file, checks regular file kind,
/// enforces the 262,144-byte per-file cap, and enforces the cumulative SRV-6
/// fixture file and byte limits across the request.
async fn read_fixture_directory_bounded(
  fixture_name : String,
  pack_parent : @core.FolderPath,
  base_root : @core.FolderPath,
  required_root : @core.FolderPath,
  limits : @core.RulePlanLimits,
  budget : FixtureReadBudget,
) -> @core.PackFixtureSnapshot noraise {
  let path_style = server_policy_path_style()
  let root_str = required_root.to_string()
  guard resolve_candidate_path(pack_parent, fixture_name) is Some(target_dir) else {
    return Failed(
      path=fixture_name,
      reason="invalid fixture path `\{fixture_name}`",
    )
  }
  let real_dir = match
    resolve_contained_path(target_dir, base_root, required_root, path_style) {
    PathMissing =>
      return Failed(
        path=fixture_name,
        reason="fixture folder not found: `\{fixture_name}`",
      )
    PathOutsideRoot =>
      return Failed(
        path=fixture_name,
        reason=@core.server_policy_file_error_reason(
          @packs.PolicyFileError::OutsideRoot(path=fixture_name, root=root_str),
        ),
      )
    PathError(msg) =>
      return Failed(
        path=fixture_name,
        reason="cannot inspect fixture `\{fixture_name}`: \{msg}",
      )
    PathContained(real~) => real
  }
  let real_dir_str = real_dir.to_string()
  let dir_kind = @fs.kind(real_dir_str, follow_symlink=true) catch {
    err =>
      return Failed(
        path=fixture_name,
        reason="cannot inspect fixture `\{fixture_name}`: \{reason_of(err)}",
      )
  }
  guard dir_kind is Directory else {
    return Failed(
      path=fixture_name,
      reason="fixture `\{fixture_name}` is not a directory",
    )
  }

  if budget.dirs_scanned + 1 > limits.max_fixture_files() {
    return LimitReached
  }
  budget.dirs_scanned += 1
  let files : Array[(String, String)] = []
  let visited_dirs : Map[String, Bool] = Map([])
  let queue : Array[(@core.FolderPath, String, Int32)] = [(real_dir, "", 0)]
  let mut head = 0
  while head < queue.length() {
    let (cur_dir, rel_prefix, depth) = queue[head]
    head += 1
    if depth > 16 {
      return Failed(
        path=fixture_name,
        reason="fixture `\{fixture_name}` exceeds maximum directory depth",
      )
    }
    let dir_key = cur_dir.canonical_key()
    if visited_dirs.contains(dir_key) {
      continue
    }
    visited_dirs[dir_key] = true
    let entries = @fs.readdir(cur_dir.to_string()) catch {
      err => {
        let p = if rel_prefix.is_empty() {
          fixture_name
        } else {
          "\{fixture_name}/\{rel_prefix}"
        }
        return Failed(
          path=p,
          reason="cannot list fixture folder `\{p}`: \{reason_of(err)}",
        )
      }
    }
    entries.sort_by((a, b) => a.lexical_compare(b))
    for name in entries {
      let entry_rel = if rel_prefix.is_empty() {
        name
      } else {
        "\{rel_prefix}/\{name}"
      }
      let entry_display = "\{fixture_name}/\{entry_rel}"
      guard resolve_candidate_path(cur_dir, name) is Some(child_path) else {
        return Failed(
          path=entry_display,
          reason="invalid fixture entry path `\{entry_display}`",
        )
      }
      let child_real = match
        resolve_contained_path(child_path, base_root, required_root, path_style) {
        PathMissing =>
          return Failed(
            path=entry_display,
            reason="fixture file not found: `\{entry_display}`",
          )
        PathOutsideRoot =>
          return Failed(
            path=entry_display,
            reason=@core.server_policy_file_error_reason(
              @packs.PolicyFileError::OutsideRoot(
                path=entry_display,
                root=root_str,
              ),
            ),
          )
        PathError(msg) =>
          return Failed(
            path=entry_display,
            reason="cannot resolve `\{entry_display}`: \{msg}",
          )
        PathContained(real~) => real
      }
      let child_real_str = child_real.to_string()
      let fs_kind = @fs.kind(child_real_str, follow_symlink=true) catch {
        err =>
          return Failed(
            path=entry_display,
            reason="cannot inspect `\{entry_display}`: \{reason_of(err)}",
          )
      }
      match fs_kind {
        Directory => {
          if budget.dirs_scanned + 1 > limits.max_fixture_files() {
            return LimitReached
          }
          budget.dirs_scanned += 1
          queue.push((child_real, entry_rel, depth + 1))
        }
        Regular => {
          let size : Int64 = try {
            let f = @fs.open(child_real_str, mode=ReadOnly)
            defer f.close()
            f.size()
          } catch {
            err =>
              return Failed(
                path=entry_display,
                reason="cannot read `\{entry_display}`: \{reason_of(err)}",
              )
          }
          if size > @packs.admission_max_source_bytes {
            return Failed(
              path=entry_display,
              reason="fixture file `\{entry_display}` is \{size} bytes, exceeding limit \{@packs.admission_max_source_bytes} bytes",
            )
          }
          if budget.files_read + 1 > limits.max_fixture_files() ||
            budget.bytes_read + size > limits.max_fixture_bytes() {
            return LimitReached
          }
          let read = read_limited(
            child_real_str, @packs.admission_max_source_bytes,
          ) catch {
            err =>
              return Failed(
                path=entry_display,
                reason="cannot read `\{entry_display}`: \{reason_of(err)}",
              )
          }
          match read {
            NoFile =>
              return Failed(
                path=entry_display,
                reason="fixture file not found: `\{entry_display}`",
              )
            OverLimit =>
              return Failed(
                path=entry_display,
                reason="fixture file `\{entry_display}` exceeds \{@packs.admission_max_source_bytes} byte limit",
              )
            Content(bytes) => {
              let actual_len = bytes.length().to_int64()
              if budget.files_read + 1 > limits.max_fixture_files() ||
                budget.bytes_read + actual_len > limits.max_fixture_bytes() {
                return LimitReached
              }
              budget.files_read += 1
              budget.bytes_read += actual_len
              files.push((entry_rel, @utf8.decode_lossy(bytes[:])))
            }
          }
        }
        other => {
          let kind : @packs.PolicyFileKind = match other {
            SymLink => SymLink
            _ => Other
          }
          return Failed(
            path=entry_display,
            reason=@packs.PolicyFileError::NotRegularFile(
              path=entry_display,
              kind~,
            ).message(),
          )
        }
      }
    }
  }
  Loaded(ReadOnlyArray::from_array(files))
}

///|
/// Hydrates one prepared policy file record into a `@core.PolicyFileInput` by
/// reading pack fixtures (for valid YAML packs with tests) or companion
/// `<stem>_test.rego` files (for valid standalone Rego policies) under C14 and
/// SRV-6 bounds.
async fn hydrate_policy_file_input(
  meta : PreparedPolicyFileMeta,
  admission_refusal : String?,
  limits : @core.RulePlanLimits,
  budget : FixtureReadBudget,
) -> @core.PolicyFileInput noraise {
  match meta {
    PreparedTooLarge(path~, is_rego~, size_bytes~, limit_bytes~) =>
      TooLarge(path~, is_rego~, size_bytes~, limit_bytes~)
    PreparedUnreadable(path~, is_rego~, reason~) =>
      Unreadable(path~, is_rego~, reason~)
    PreparedRead(path~, is_rego~, raw_text~, base_root~, required_root~) => {
      if admission_refusal is Some(_) {
        return Read(
          path~,
          is_rego~,
          raw_text~,
          admission_refusal~,
          fixtures=[],
          companion_rego_test=Absent,
        )
      }
      let origin = make_server_pack_origin(path)
      if is_rego {
        let companion : @core.CompanionRegoTest = match
          @packs.RegoPolicyLoad::read(origin, raw_text) {
          Loaded(_) =>
            read_companion_rego_test_bounded(path, base_root, required_root)
          Invalid(_, _) => Absent
        }
        Read(
          path~,
          is_rego=true,
          raw_text~,
          admission_refusal=None,
          fixtures=[],
          companion_rego_test=companion,
        )
      } else {
        let fixtures_arr : Array[(String, @core.PackFixtureSnapshot)] = []
        if @packs.PackLoad::read(origin, raw_text) is Loaded(pack) {
          let tests = pack.tests()
          if !tests.is_empty() {
            let parent_opt = parent_folder_of_pack(base_root, path)
            let seen : Map[String, Bool] = Map([])
            for tc in tests {
              let fname = tc.fixture()
              if seen.contains(fname) {
                continue
              }
              seen[fname] = true
              let snap : @core.PackFixtureSnapshot = match parent_opt {
                Some(pack_parent) =>
                  read_fixture_directory_bounded(
                    fname, pack_parent, base_root, required_root, limits, budget,
                  )
                None =>
                  Failed(
                    path=fname,
                    reason="cannot resolve parent folder of pack `\{path}`",
                  )
              }
              fixtures_arr.push((fname, snap))
              if snap is LimitReached {
                break
              }
            }
          }
        }
        Read(
          path~,
          is_rego=false,
          raw_text~,
          admission_refusal=None,
          fixtures=ReadOnlyArray::from_array(fixtures_arr),
          companion_rego_test=Absent,
        )
      }
    }
  }
}

///|
/// Read-only command `read_rule_plan`: dispatches through the
/// `AnalysisExecutor` boundary (BND-1).
async fn App::read_rule_plan(
  self : App,
  request : @app.ReadRulePlan,
) -> @app.WireRulePlanReply raise Refusal {
  self.analysis_executor().read_rule_plan(request)
}
