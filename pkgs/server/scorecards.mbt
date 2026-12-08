// Server shell for workspace rule plans, policy-file checked reads,
// `evaluate_workspace_sdlc`, `save_workspace_workflow`, and `read_scorecard`
// (SRV-1, SRV-2, SCORE-5).

///|
priv enum PolicyFileRead {
  PolicyMissing
  PolicyRefused(String)
  PolicyText(String)
}

///|
fn normalize_joined_path(raw : String) -> String {
  let slash = raw.replace_all(old="\\", new="/")
  let is_abs = slash.has_prefix("/")
  let has_drive = slash.length() >= 2 && slash.code_unit_at(1) == 58
  let prefix = if has_drive {
    slash[:2].to_owned() + "/"
  } else if is_abs {
    "/"
  } else {
    ""
  }
  let body = if has_drive {
    let rest = slash[2:].to_owned()
    if rest.has_prefix("/") {
      rest[1:].to_owned()
    } else {
      rest
    }
  } else if is_abs {
    slash[1:].to_owned()
  } else {
    slash
  }
  let stack : Array[String] = []
  for seg_v in body.split("/") {
    let seg = seg_v.to_owned()
    if seg.is_empty() || seg == "." {
      continue
    }
    if seg == ".." {
      if !stack.is_empty() {
        stack.pop() |> ignore
      }
      continue
    }
    stack.push(seg)
  }
  prefix + stack.join("/")
}

///|
/// Joins a relative path string (possibly containing `.` or `..`) onto `base`
/// without accessing the filesystem. Absolute paths outside `base` are parsed
/// directly so `check_policy_file` can reject them uniformly.
fn resolve_candidate_path(
  base : @core.FolderPath,
  raw_text : String,
) -> @core.FolderPath? {
  let cleaned = raw_text.replace_all(old="\\", new="/")
  if cleaned.is_empty() {
    return None
  }
  let joined = if cleaned.has_prefix("/") ||
    (cleaned.length() >= 2 && cleaned.code_unit_at(1) == 58) {
    normalize_joined_path(cleaned)
  } else {
    let base_str = base.to_string().replace_all(old="\\", new="/")
    let combined = if base_str.has_suffix("/") {
      base_str + cleaned
    } else {
      base_str + "/" + cleaned
    }
    normalize_joined_path(combined)
  }
  Some(@core.FolderPath(joined, base.platform())) catch {
    _ => None
  }
}

///|
/// Checks a candidate policy file with `@packs.check_policy_file` (real-path
/// containment inside `required_root`, regular file kind, and <= 2 MiB size)
/// BEFORE reading any byte of content.
async fn read_policy_file_checked(
  display_path~ : String,
  target : @core.FolderPath,
  required_root : @core.FolderPath,
) -> PolicyFileRead noraise {
  let target_str = target.to_string()
  let _ = @fs.kind(target_str, follow_symlink=false) catch {
    err if is_missing(err) => return PolicyMissing
    err =>
      return PolicyRefused(
        "cannot inspect `\{display_path}`: \{reason_of(err)}",
      )
  }
  let real = real_path(target) catch {
    err if is_missing(err) =>
      return PolicyRefused(
        "refused policy file `\{display_path}`: target does not exist",
      )
    err =>
      return PolicyRefused(
        "cannot resolve real path of `\{display_path}`: \{reason_of(err)}",
      )
  }
  let real_str = real.to_string()
  let root_str = required_root.to_string()
  // Check containment BEFORE opening or inspecting the target file so an
  // escaping symlink never touches out-of-workspace files.
  if !@packs.policy_path_contained_in(real_str, root_str) {
    return PolicyRefused(
      @packs.PolicyFileError::OutsideRoot(path=display_path, root=root_str).message(),
    )
  }
  let fs_kind = @fs.kind(real_str, follow_symlink=true) catch {
    err =>
      return PolicyRefused(
        "cannot inspect `\{display_path}`: \{reason_of(err)}",
      )
  }
  let kind : @packs.PolicyFileKind = match fs_kind {
    Regular => Regular
    Directory => Directory
    SymLink => SymLink
    _ => Other
  }
  if !(kind is Regular) {
    return PolicyRefused(
      @packs.PolicyFileError::NotRegularFile(path=display_path, kind~).message(),
    )
  }
  let size : Int64 = try {
    let f = @fs.open(real_str, mode=ReadOnly)
    defer f.close()
    f.size()
  } catch {
    err =>
      return PolicyRefused(
        "cannot read size of `\{display_path}`: \{reason_of(err)}",
      )
  }
  match
    @packs.check_policy_file(
      display_path~,
      real_path=real_str,
      required_root=Some(root_str),
      kind~,
      size~,
    ) {
    Err(err) => PolicyRefused(err.message())
    Ok(_) => {
      let read = read_limited(real_str, @packs.max_policy_file_bytes) catch {
        err =>
          return PolicyRefused(
            "cannot read `\{display_path}`: \{reason_of(err)}",
          )
      }
      match read {
        NoFile => PolicyMissing
        OverLimit =>
          PolicyRefused(
            "refused policy file `\{display_path}`: exceeds 2 MiB limit",
          )
        Content(bytes) => PolicyText(@utf8.decode_lossy(bytes[:]))
      }
    }
  }
}

///|
/// Loads a single pack or standalone Rego policy file after running
/// `read_policy_file_checked` against `required_root`.
async fn load_server_pack_or_rego(
  display_path : String,
  base : @core.FolderPath,
  required_root : @core.FolderPath,
) -> @packs.RuleSource noraise {
  let origin = @packs.PackOrigin(display_path) catch {
    _ =>
      @packs.PackOrigin("pack") catch {
        _ => abort("fallback pack origin is invalid")
      }
  }
  let is_rego = display_path.has_suffix(".rego")
  let make_invalid = (reason : String) => {
    let err = @packs.PackError(line=1, problem=Unreadable(reason))
    if is_rego {
      @packs.RuleSource::RegoSource(Invalid(origin, err))
    } else {
      @packs.RuleSource::PackSource(Invalid(origin, err))
    }
  }
  guard resolve_candidate_path(base, display_path) is Some(target) else {
    return make_invalid("invalid policy file path `\{display_path}`")
  }
  match read_policy_file_checked(display_path~, target, required_root) {
    PolicyMissing => make_invalid("file not found: `\{display_path}`")
    PolicyRefused(reason) => make_invalid(reason)
    PolicyText(content) =>
      if is_rego {
        RegoSource(@packs.RegoPolicyLoad::read(origin, content))
      } else {
        PackSource(@packs.PackLoad::read(origin, content))
      }
  }
}

///|
/// Loads ONLY the committed project configuration files in the workspace root
/// (never local override, user, system, or environment settings).
async fn load_committed_project_config(
  paths : CommentsPaths,
) -> @core.CommittedProjectKbConfig noraise {
  let found : Array[(String, String)] = []
  for rel in @core.committed_project_config_files {
    let target = match resolve_candidate_path(paths.root, rel) {
      Some(p) => p
      None => continue
    }
    match read_policy_file_checked(display_path=rel, target, paths.real_root) {
      PolicyMissing => ()
      PolicyRefused(reason) => return Failed(file=rel, reason~)
      PolicyText(content) => found.push((rel, content))
    }
  }
  @core.parse_committed_project_kb_settings(found[:])
}

///|
fn should_skip_walk_dir(name : String) -> Bool {
  name == ".git" ||
  name == "node_modules" ||
  name == "_build" ||
  name == ".mooncakes" ||
  name == "target" ||
  name == ".mission-control" ||
  name == ".dev"
}

///|
/// Walks the workspace tree to discover all OKF bundle directories (containing
/// `index.md`) and whether an `openspec/` tree exists.
async fn discover_workspace_bundles_for_scoring(
  listings : Listings,
) -> (Bool, Array[String]) noraise {
  let okf_roots : Array[String] = []
  let mut has_openspec = false
  let queue : Array[(String, Int32)] = [("", 0)]
  let mut head = 0
  while head < queue.length() {
    let (dir, depth) = queue[head]
    head += 1
    if depth > 16 {
      continue
    }
    match listings.names_of(dir) {
      Listed(names) => {
        let sorted = names.copy()
        sorted.sort_by((a, b) => a.lexical_compare(b))
        if dir == "openspec" &&
          (
            sorted.contains("specs") ||
            sorted.contains("changes") ||
            sorted.contains("config.yaml")
          ) {
          has_openspec = true
        } else if sorted.contains("index.md") {
          okf_roots.push(dir)
        }
        for name in sorted {
          if should_skip_walk_dir(name) {
            continue
          }
          let child = if dir.is_empty() { name } else { "\{dir}/\{name}" }
          if listings.names_of(child) is Listed(_) {
            queue.push((child, depth + 1))
          }
        }
      }
      OutsideRoot | Unlisted => ()
    }
  }
  okf_roots.sort_by((a, b) => a.lexical_compare(b))
  (has_openspec, okf_roots)
}

///|
/// Collects all Markdown files (`.md`) under `root_dir` (excluding nested
/// bundle roots in `skip_dirs`) using bounded `read_document`.
async fn read_bundle_markdown_files(
  paths : CommentsPaths,
  listings : Listings,
  root_dir : String,
  skip_dirs : ArrayView[String],
) -> Array[(String, String)] noraise {
  let out : Array[(String, String)] = []
  let queue : Array[(String, Int32)] = [(root_dir, 0)]
  let mut head = 0
  while head < queue.length() && out.length() < 1024 {
    let (dir, depth) = queue[head]
    head += 1
    if depth > 16 {
      continue
    }
    if dir != root_dir && skip_dirs.contains(dir) {
      continue
    }
    match listings.names_of(dir) {
      Listed(names) => {
        let sorted = names.copy()
        sorted.sort_by((a, b) => a.lexical_compare(b))
        for name in sorted {
          if should_skip_walk_dir(name) {
            continue
          }
          let child = if dir.is_empty() { name } else { "\{dir}/\{name}" }
          if name.has_suffix(".md") {
            if (Some(@resource.WorkspacePath(child)) catch { _ => None })
              is Some(ws_p) {
              if read_document(paths, listings, ws_p) is DocumentOf(text, _) {
                out.push((child, text.as_str()))
              }
            }
          } else if listings.names_of(child) is Listed(_) {
            queue.push((child, depth + 1))
          }
        }
      }
      OutsideRoot | Unlisted => ()
    }
  }
  out
}

///|
fn okf_conformance_of(bundle : @okf.Bundle) -> @okf.RuleSet {
  match bundle.okf_version() {
    Some(V03) => @okf.okf_v03_conformance()
    _ => @okf.okf_v02_conformance()
  }
}

///|
priv struct LoadedWorkspaceRulePlans {
  root_plan : @packs.RulePlan
  bundles : Array[@core.ScoringBundleInput]
  root_extra_problems : Array[String]
  lexicon : @ears.Lexicon?
  lexicon_problems : Array[@app.WireViewProblem]
}

///|
/// Finds the rule plan, extra problems, and enclosing bundle/document for a
/// specific workspace-relative path: the innermost enclosing bundle's plan, or
/// the policy-root plan when the path is in no bundle.
fn LoadedWorkspaceRulePlans::plan_for_path(
  self : LoadedWorkspaceRulePlans,
  rel_path : String,
) -> (@packs.RulePlan, Array[String], @okf.Bundle?, @okf.Document?) {
  let mut best : (Int32, @core.ScoringBundleInput)? = None
  for b in self.bundles {
    let matches = if b.root_rel.is_empty() {
      true
    } else {
      rel_path == b.root_rel || rel_path.has_prefix(b.root_rel + "/")
    }
    if matches {
      let depth = b.root_rel.length()
      match best {
        None => best = Some((depth, b))
        Some((prev_depth, _)) if depth > prev_depth => best = Some((depth, b))
        _ => ()
      }
    }
  }
  match best {
    Some((_, b)) => {
      let doc = b.bundle
        .documents()
        .iter()
        .find_first(d => d.store_path().to_string() == rel_path)
      (b.plan, b.extra_problems.iter().collect(), Some(b.bundle), doc)
    }
    None => (self.root_plan, self.root_extra_problems.copy(), None, None)
  }
}

///|
/// Loads committed project configuration, policy-root sources, optional OpenSpec
/// lexicon, and every in-workspace bundle with its merged rule plan.
async fn load_workspace_rule_plans(
  paths : CommentsPaths,
  listings : Listings,
  dictionary~ : @core.DictionaryProfile,
) -> LoadedWorkspaceRulePlans noraise {
  let lexicon_problems : Array[@app.WireViewProblem] = []
  let lexicon = read_openspec_lexicon(paths, listings, lexicon_problems)
  let openspec = @openspec.OpenSpecProfile(lexicon?)
  let cfg = load_committed_project_config(paths)
  let root_extra_problems : Array[String] = []
  let loaded_root_sources : Map[String, @packs.RuleSource] = Map([])
  let (effective_settings, config_failure) : (
    @packs.KbSettings,
    (String, String)?,
  ) = match cfg {
    Failed(file~, reason~) => (@packs.KbSettings::empty(), Some((file, reason)))
    Loaded(settings~, problems~) => {
      for p in problems {
        let where_ = match p.origin {
          Some(o) => " (\{o})"
          None => ""
        }
        root_extra_problems.push("\{p.key}\{where_}: \{p.message}")
      }
      for src_ref in settings.uses {
        if src_ref is PackPath(path) && !loaded_root_sources.contains(path) {
          loaded_root_sources[path] = load_server_pack_or_rego(
            path,
            paths.root,
            paths.real_root,
          )
        }
      }
      (settings, None)
    }
  }
  let policy = @core.build_server_policy_layer(
    effective_settings,
    openspec~,
    dictionary~,
    loaded_root_sources~,
  )
  let mut root_plan = @packs.RulePlan::merge(
    [@okf.okf_v03_conformance(), @okf.advisory()],
    policy,
    [],
  )
  if config_failure is Some((file, reason)) {
    root_plan = root_plan.with_configuration_problem(file, reason)
  }

  let (has_openspec, okf_roots) = discover_workspace_bundles_for_scoring(
    listings,
  )
  let bundles : Array[@core.ScoringBundleInput] = []

  if has_openspec {
    let os_files = read_bundle_markdown_files(
      paths,
      listings,
      "openspec",
      okf_roots[:],
    )
    if (Some(@okf.DocumentSet::of_texts(os_files[:])) catch { _ => None })
      is Some(set) {
      let label = @okf.BundleLabel("openspec") catch { _ => panic() }
      if (Some(
          @okf.load_bundle(set, root=@okf.StoreDir("openspec"), label~, profiles=[
            openspec,
          ]),
        ) catch {
          _ => None
        })
        is Some(os_bundle) {
        let mut os_plan = @packs.RulePlan::merge(
          [okf_conformance_of(os_bundle), @okf.advisory()],
          policy,
          [],
        )
        if config_failure is Some((file, reason)) {
          os_plan = os_plan.with_configuration_problem(file, reason)
        }
        bundles.push(
          @core.ScoringBundleInput(
            root_rel="openspec",
            bundle=os_bundle,
            plan=os_plan,
            extra_problems=root_extra_problems[:],
          ),
        )
      }
    }
  }

  let all_skip : Array[String] = okf_roots.copy()
  if has_openspec {
    all_skip.push("openspec")
  }
  for b_root in okf_roots {
    let index_rel = if b_root.is_empty() {
      "index.md"
    } else {
      "\{b_root}/index.md"
    }
    let b_extra : Array[String] = root_extra_problems.copy()
    let index_read = match
      (Some(@resource.WorkspacePath(index_rel)) catch { _ => None }) {
      Some(wp) => read_document(paths, listings, wp)
      None => Unreadable("invalid index path")
    }
    let index_failed : String? = match index_read {
      DocumentOf(_, _) => None
      Large =>
        Some("\{index_rel}: file is larger than 2 MiB; bundle layer ignored")
      Outside =>
        Some("\{index_rel}: path escapes workspace; bundle layer ignored")
      Unreadable(reason) =>
        Some("\{index_rel}: \{reason}; bundle layer ignored")
      NotThere => Some("\{index_rel}: file missing; bundle layer ignored")
    }
    let b_files = read_bundle_markdown_files(
      paths,
      listings,
      b_root,
      all_skip[:],
    )
    guard (Some(@okf.DocumentSet::of_texts(b_files[:])) catch { _ => None })
      is Some(set) else {
      continue
    }
    let label_text = if b_root.is_empty() { "." } else { b_root }
    let label = @okf.BundleLabel(label_text) catch { _ => continue }
    let store_dir = if b_root.is_empty() {
      @okf.StoreDir::root()
    } else {
      @okf.StoreDir(b_root) catch {
        _ => continue
      }
    }
    let plain = @okf.load_bundle(set, root=store_dir, label~)
    let (own, own_problems) = match index_failed {
      Some(reason) => {
        b_extra.push(reason)
        (@packs.KbSettings::empty(), [])
      }
      None => @packs.KbSettings::of_bundle(plain)
    }
    for sp in own_problems {
      b_extra.push("\{index_rel} (\{sp.key}): \{sp.message}")
    }
    let own_openspec = own.uses.iter().any(u => u is Builtin(OpenSpec))
    let loaded_bundle = if own_openspec {
      @okf.load_bundle(set, root=store_dir, label~, profiles=[openspec])
    } else {
      plain
    }
    let bundle_folder = if b_root.is_empty() {
      paths.root
    } else {
      match resolve_candidate_path(paths.root, b_root) {
        Some(f) => f
        None => paths.root
      }
    }
    let real_bundle_root = real_path(bundle_folder) catch {
      _ => paths.real_root
    }
    let b_sources : Array[@packs.RuleSource] = []
    for src_ref in own.uses {
      match src_ref {
        // `policy` at PolicyRoot already includes `openspec` and
        // `openspec-quality`; adding them again on a bundle layer causes
        // duplicate-rule `rule-override-refused` findings.
        Builtin(OpenSpec) | BuiltinRuleSet(OpenSpecQuality) => ()
        PackPath(text) =>
          b_sources.push(
            load_server_pack_or_rego(text, bundle_folder, real_bundle_root),
          )
      }
    }
    let layers : Array[@packs.Layer] = if index_failed is Some(_) ||
      own.is_empty() {
      []
    } else {
      [
        @packs.Layer::bundle(
          label,
          sources=b_sources[:],
          severities=own.severities[:],
          weights=own.weights[:],
          disabled=own.disabled[:],
        ),
      ]
    }
    let mut b_plan = @packs.RulePlan::merge(
      [okf_conformance_of(loaded_bundle), @okf.advisory()],
      policy,
      layers[:],
    )
    if config_failure is Some((file, reason)) {
      b_plan = b_plan.with_configuration_problem(file, reason)
    }
    bundles.push(
      @core.ScoringBundleInput(
        root_rel=b_root,
        bundle=loaded_bundle,
        plan=b_plan,
        extra_problems=b_extra[:],
      ),
    )
  }
  { root_plan, bundles, root_extra_problems, lexicon, lexicon_problems, }
}

///|
/// Reads `.mission-control/workflow.toml` via bounded workspace-confined read.
async fn read_workspace_workflow_config(
  paths : CommentsPaths,
  listings : Listings,
) -> (@app.WireWorkflowConfig, Array[String]) noraise {
  let wf_path = @resource.WorkspacePath(".mission-control/workflow.toml") catch {
    _ => abort(".mission-control/workflow.toml is valid")
  }
  match read_document(paths, listings, wf_path) {
    DocumentOf(text, _) => @core.parse_workflow_toml(text.as_str())
    NotThere | Outside | Large | Unreadable(_) =>
      (@core.default_workflow_config(), [])
  }
}

///|
/// Evaluates the full workspace scorecards (used by `evaluate_workspace_sdlc`,
/// `save_workspace_workflow`, and `read_scorecard`).
async fn App::evaluate_all_scorecards(
  self : App,
  target : @app.WorkspaceRef,
  extra_stray? : (String, String),
) -> @core.WorkspaceScorecards raise Refusal {
  let ws_root = self.resolve_workspace_root(target)
  let paths = CommentsPaths(ws_root)
  let listings = Listings(paths)
  let intent = answer(
    @core.inspect_workspace_intent(target.workspace, ws_root),
    self.machine,
  )
  let dict = self.list_workspace_dictionary(target)
  let (workflow, wf_notes) = read_workspace_workflow_config(paths, listings)
  let dictionary = @core.DictionaryProfile::of_workspace(dict, intent)
  let loaded = load_workspace_rule_plans(paths, listings, dictionary~)
  let stray_docs : Array[(String, String)] = match extra_stray {
    Some(pair) => [pair]
    None => []
  }
  @core.evaluate_workspace_scorecards(
    workspace=target.workspace,
    intent~,
    dict~,
    workflow~,
    root_plan=loaded.root_plan,
    bundles=loaded.bundles[:],
    stray_docs=stray_docs[:],
    lexicon?=loaded.lexicon,
    root_extra_problems=loaded.root_extra_problems[:],
    initial_notes=wf_notes,
    inject_error?=self.scoring_error_hook.val,
  ) catch {
    err => raise Refusal("scoring failed: \{err}")
  }
}

///|
/// Read-only command `read_scorecard`: returns the scorecard of one workspace
/// document, live intent item, or the workspace itself without writing any file.
async fn App::read_scorecard(
  self : App,
  request : @app.ReadScorecardRequest,
) -> @app.ScorecardReply raise Refusal {
  match request.target {
    Document(path~) => {
      let ws_root = self.resolve_workspace_root(request.workspace)
      let paths = CommentsPaths(ws_root)
      let listings = Listings(paths)
      let ws_path = request_path(path)
      let (text, _) = command_document(paths, listings, ws_path)
      let rel = ws_path.to_text()
      let result = self.evaluate_all_scorecards(
        request.workspace,
        extra_stray=(rel, text.as_str()),
      )
      match result.doc_replies.get(rel) {
        Some(reply) => reply
        None => raise Refusal("No scorecard found for document '\{rel}'.")
      }
    }
    Item(item_id~) => {
      let result = self.evaluate_all_scorecards(request.workspace)
      match result.item_replies.get(item_id) {
        Some(reply) => reply
        None => raise Refusal("Unknown intent item '\{item_id}' in workspace.")
      }
    }
    Workspace => self.evaluate_all_scorecards(request.workspace).workspace_reply
  }
}
