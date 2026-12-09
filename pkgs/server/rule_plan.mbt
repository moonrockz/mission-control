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
        reason=@packs.PolicyFileError::OutsideRoot(
          path=fixture_name,
          root=root_str,
        ).message(),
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
            reason=@packs.PolicyFileError::OutsideRoot(
              path=entry_display,
              root=root_str,
            ).message(),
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
/// Read-only command `read_rule_plan`: returns the workspace rule plan for the
/// policy root or one workspace-tree bundle without writing any file or making
/// any binding or scorecard (SRV-1 through SRV-6).
async fn App::read_rule_plan(
  self : App,
  request : @app.ReadRulePlan,
) -> @app.WireRulePlanReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let paths = CommentsPaths(ws_root)
  let listings = Listings(paths)
  let empty_dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let loaded_base = load_workspace_rule_plans(
    paths,
    listings,
    dictionary=empty_dict,
    limits=self.classifier_limits.val,
    on_policy_file_read?=self.on_policy_file_read.val,
    extensions=self.extensions,
  )

  // Validate scope against workspace-tree bundles before doing extra work so
  // unknown or mount bundle source IDs fail fast with a message naming the ID.
  if request.scope is Bundle(source~) {
    let found = loaded_base.bundles
      .iter()
      .any(b => {
        (Some(
          @core.workspace_bundle_source_id(
            request.workspace.workspace,
            b.root_rel,
          ),
        ) catch {
          _ => None
        }) ==
        Some(source)
      })
    if !found {
      raise Refusal(
        "Unknown workspace bundle source `\{source.to_string()}`: only bundles of the workspace tree have a rule plan.",
      )
    }
  }

  let shared_views = self.prebuild_request_views(
    request.workspace.workspace,
    loaded_base,
  )
  let adapter_ctx = make_server_intent_adapter_context(
    request.workspace.workspace,
    loaded_base,
    shared_views~,
  )
  let adapters : Array[&@intent.IntentAdapter] = [
    @core.OpenSpecIntentAdapter(context=adapter_ctx) as &@intent.IntentAdapter,
  ]
  let intent = answer(
    @core.inspect_workspace_intent(
      request.workspace.workspace,
      ws_root,
      adapters~,
    ),
    self.machine,
  )
  let dict = self.list_workspace_dictionary_committed_only(
    request.workspace,
    intent,
  )
  let (workflow, wf_notes) = read_workspace_workflow_config(paths, listings)
  let dictionary = @core.DictionaryProfile::of_workspace(dict, intent)
  let loaded = loaded_base.with_dictionary(dictionary)

  // Collect stray Markdown files outside all workspace bundles.
  let stray_docs : Array[(String, String)] = if loaded.all_skip_dirs.contains(
      "",
    ) {
    []
  } else {
    let (strays, _) = read_bundle_markdown_files(
      paths,
      listings,
      "",
      loaded.all_skip_dirs[:],
    )
    strays
  }

  // Evaluate live gates from the same snapshot (SRV-5). Any scoring error
  // yields `Unavailable` gate results instead of failing `read_rule_plan`.
  let gate_eval : Result[@core.WorkspaceScorecards, String] = Ok(
    @core.evaluate_workspace_scorecards(
      workspace=request.workspace.workspace,
      intent~,
      dict~,
      workflow~,
      root_plan=loaded.root_plan,
      bundles=loaded.bundles[:],
      stray_docs=stray_docs[:],
      lexicon?=loaded.lexicon,
      precomputed_views=shared_views,
      limits=loaded.limits,
      root_extra_problems=loaded.root_extra_problems[:],
      initial_notes=wf_notes,
      inject_error?=self.scoring_error_hook.val,
    ),
  ) catch {
    err => Err("\{err}")
  }
  let gates = @core.wire_gate_policy_of(gate_eval)

  // Hydrate policy file fixtures and companion Rego tests in deterministic
  // PolicyRoot -> sorted bundle order under SRV-6 limits.
  let limits = self.rule_plan_limits.val
  let fixture_budget : FixtureReadBudget = {
    files_read: 0,
    dirs_scanned: 0,
    bytes_read: 0L,
  }
  let root_file_inputs : Array[@core.PolicyFileInput] = []
  for pair in loaded.root_file_metas {
    root_file_inputs.push(
      hydrate_policy_file_input(pair.0, pair.1, limits, fixture_budget),
    )
  }

  let ordered_bundles = loaded.bundles.copy()
  ordered_bundles.sort_by((a, b) => {
    @core.code_point_compare(
      @core.bundle_location_key(a.root_rel),
      @core.bundle_location_key(b.root_rel),
    )
  })
  let bundle_inputs : Array[@core.RulePlanBundleInput] = []
  let extra_problems : Array[@app.WireRulePlanProblem] = []
  for b in ordered_bundles {
    let source = @core.workspace_bundle_source_id(
      request.workspace.workspace,
      b.root_rel,
    ) catch {
      err => {
        if request.scope is PolicyRoot {
          let index_path = if b.root_rel.is_empty() {
            "index.md"
          } else {
            "\{b.root_rel}/index.md"
          }
          extra_problems.push(
            File(
              path=index_path,
              reason="bundle path `\{b.root_rel}` cannot form a workspace bundle source ID: \{@debug.to_string(err)}",
            ),
          )
        }
        continue
      }
    }
    let meta_opt = loaded.bundle_rule_metas.get(b.root_rel)
    let (has_layer, index_rel, own_settings, own_problems, index_failed, fmetas) = match
      meta_opt {
      Some(m) =>
        (
          m.has_layer,
          m.index_rel,
          m.own_settings,
          m.own_problems,
          m.index_failed,
          m.file_metas,
        )
      None =>
        (
          false,
          if b.root_rel.is_empty() {
            "index.md"
          } else {
            "\{b.root_rel}/index.md"
          },
          @packs.KbSettings::empty(),
          ReadOnlyArray::from_array([]),
          None,
          ReadOnlyArray::from_array([]),
        )
    }
    let b_file_inputs : Array[@core.PolicyFileInput] = []
    for pair in fmetas {
      b_file_inputs.push(
        hydrate_policy_file_input(pair.0, pair.1, limits, fixture_budget),
      )
    }
    bundle_inputs.push(
      @core.RulePlanBundleInput(
        root_rel=b.root_rel,
        source~,
        bundle=b.bundle,
        plan=b.plan,
        has_layer~,
        index_rel~,
        own_settings~,
        own_problems=own_problems[:],
        index_failed?,
        file_inputs=b_file_inputs[:],
      ),
    )
  }

  @core.build_workspace_rule_plan(
    workspace=request.workspace.workspace,
    scope=request.scope,
    root=@core.RulePlanRootInput(
      plan=loaded.root_plan,
      settings=loaded.effective_settings,
      setting_problems=ReadOnlyArray::from_array(loaded.root_setting_problems),
      config_failure?=loaded.config_failure,
      extra_problems=ReadOnlyArray::from_array(extra_problems),
      file_inputs=ReadOnlyArray::from_array(root_file_inputs),
    ),
    gates~,
    bundles=ReadOnlyArray::from_array(bundle_inputs),
    stray_docs=ReadOnlyArray::from_array(stray_docs),
    options=@core.RulePlanEvalOptions(
      lexicon?=loaded.lexicon,
      precomputed_views=shared_views,
      classifier_limits=loaded.limits,
      limits~,
    ),
  ) catch {
    err => raise Refusal(err.message())
  }
}
