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
priv enum PolicyFileInspect {
  InspectMissing
  InspectRefused(String)
  InspectOk(real_path~ : String, size~ : Int64)
}

///|
/// Joins a relative path string (possibly containing `.` or `..`) onto `base`
/// without accessing the filesystem, using `@core.FolderPath::resolve` so
/// Windows UNC roots are preserved and drive-relative paths (`C:a.yaml`) are
/// rejected.
fn resolve_candidate_path(
  base : @core.FolderPath,
  raw_text : String,
) -> @core.FolderPath? {
  if raw_text.is_empty() {
    return None
  }
  Some(@core.FolderPath::resolve(raw_text, base)) catch {
    _ => None
  }
}

///|
/// Inspects a candidate policy file with `@packs.check_policy_file` (real-path
/// containment inside `required_root`, regular file kind, and <= 2 MiB size)
/// WITHOUT reading any byte of content. Checks unresolved containment before
/// touching the filesystem so `../` paths cannot probe external file existence.
async fn inspect_policy_file_checked(
  display_path~ : String,
  target : @core.FolderPath,
  base_root : @core.FolderPath,
  required_root : @core.FolderPath,
) -> PolicyFileInspect noraise {
  let target_str = target.to_string()
  let base_root_str = base_root.to_string()
  let root_str = required_root.to_string()
  if !@packs.policy_path_contained_in(target_str, base_root_str) &&
    !@packs.policy_path_contained_in(target_str, root_str) {
    return InspectRefused(
      @packs.PolicyFileError::OutsideRoot(path=display_path, root=root_str).message(),
    )
  }
  let _ = @fs.kind(target_str, follow_symlink=false) catch {
    err if is_missing(err) => return InspectMissing
    err =>
      return InspectRefused(
        "cannot inspect `\{display_path}`: \{reason_of(err)}",
      )
  }
  let real = real_path(target) catch {
    err if is_missing(err) =>
      return InspectRefused(
        "refused policy file `\{display_path}`: target does not exist",
      )
    err =>
      return InspectRefused(
        "cannot resolve real path of `\{display_path}`: \{reason_of(err)}",
      )
  }
  let real_str = real.to_string()
  // Check containment BEFORE opening or inspecting the target file so an
  // escaping symlink never touches out-of-workspace files.
  if !@packs.policy_path_contained_in(real_str, root_str) {
    return InspectRefused(
      @packs.PolicyFileError::OutsideRoot(path=display_path, root=root_str).message(),
    )
  }
  let fs_kind = @fs.kind(real_str, follow_symlink=true) catch {
    err =>
      return InspectRefused(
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
    return InspectRefused(
      @packs.PolicyFileError::NotRegularFile(path=display_path, kind~).message(),
    )
  }
  let size : Int64 = try {
    let f = @fs.open(real_str, mode=ReadOnly)
    defer f.close()
    f.size()
  } catch {
    err =>
      return InspectRefused(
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
    Err(err) => InspectRefused(err.message())
    Ok(_) => InspectOk(real_path=real_str, size~)
  }
}

///|
/// Reads UTF-8 text from an already-inspected policy file up to `limit_bytes`.
async fn read_inspected_policy_file(
  display_path~ : String,
  real_path : String,
  limit_bytes : Int64,
) -> PolicyFileRead noraise {
  let read = read_limited(real_path, limit_bytes) catch {
    err =>
      return PolicyRefused("cannot read `\{display_path}`: \{reason_of(err)}")
  }
  match read {
    NoFile => PolicyMissing
    OverLimit =>
      PolicyRefused(
        "refused policy file `\{display_path}`: exceeds \{limit_bytes} byte limit",
      )
    Content(bytes) => PolicyText(@utf8.decode_lossy(bytes[:]))
  }
}

///|
/// Checks a candidate configuration or policy file with `@packs.check_policy_file`
/// (real-path containment inside `required_root`, regular file kind, and <= 2 MiB
/// size) BEFORE reading any byte of content.
async fn read_policy_file_checked(
  display_path~ : String,
  target : @core.FolderPath,
  base_root : @core.FolderPath,
  required_root : @core.FolderPath,
) -> PolicyFileRead noraise {
  match
    inspect_policy_file_checked(display_path~, target, base_root, required_root) {
    InspectMissing => PolicyMissing
    InspectRefused(reason) => PolicyRefused(reason)
    InspectOk(real_path~, ..) =>
      read_inspected_policy_file(
        display_path~,
        real_path,
        @packs.max_policy_file_bytes,
      )
  }
}

///|
fn make_server_pack_origin(display_path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(display_path) catch {
    _ =>
      @packs.PackOrigin("pack") catch {
        _ => abort("fallback pack origin is invalid")
      }
  }
}

///|
fn make_server_source_size(bytes : Int64) -> @packs.SourceByteSize {
  @packs.SourceByteSize(bytes) catch {
    _ =>
      @packs.SourceByteSize(0L) catch {
        _ => abort("zero source byte size is valid")
      }
  }
}

///|
/// Prepares one candidate rule pack or standalone `.rego` file for `ADMIT-1`
/// admission-limited loading: runs containment/kind/2-MiB checks first, and
/// reads bytes ONLY when the candidate fits within both the 256-source slot cap
/// and the 262,144-byte admission cap.
async fn prepare_server_candidate_source(
  display_path : String,
  base : @core.FolderPath,
  required_root : @core.FolderPath,
  slot_index : Int32,
  on_policy_file_read : ((String) -> Unit)?,
) -> @packs.CandidateSource noraise {
  let origin = make_server_pack_origin(display_path)
  let kind : @packs.CandidateSourceKind = if display_path.has_suffix(".rego") {
    StandaloneRego
  } else {
    YamlPack
  }
  if slot_index >= @packs.admission_max_sources {
    return @packs.CandidateSource(
      origin~,
      kind~,
      size=make_server_source_size(0L),
      read_text=() => Err("slot cap exceeded; source must not be opened"),
    )
  }
  guard resolve_candidate_path(base, display_path) is Some(target) else {
    return @packs.CandidateSource(
      origin~,
      kind~,
      size=make_server_source_size(0L),
      read_text=() => Err("invalid policy file path `\{display_path}`"),
    )
  }
  match
    inspect_policy_file_checked(display_path~, target, base, required_root) {
    InspectMissing =>
      @packs.CandidateSource(origin~, kind~, size=make_server_source_size(0L), read_text=() => {
        Err("file not found: `\{display_path}`")
      })
    InspectRefused(reason) =>
      @packs.CandidateSource(origin~, kind~, size=make_server_source_size(0L), read_text=() => {
        Err(reason)
      })
    InspectOk(real_path~, size~) =>
      if size > @packs.admission_max_source_bytes {
        @packs.CandidateSource(
          origin~,
          kind~,
          size=make_server_source_size(size),
          read_text=() => Err("size cap exceeded; source must not be read"),
        )
      } else {
        if on_policy_file_read is Some(hook) {
          hook(display_path)
        }
        let read_result : Result[String, String] = match
          read_inspected_policy_file(
            display_path~,
            real_path,
            @packs.admission_max_source_bytes,
          ) {
          PolicyText(text) => Ok(text)
          PolicyMissing => Err("file not found: `\{display_path}`")
          PolicyRefused(reason) => Err(reason)
        }
        @packs.CandidateSource(
          origin~,
          kind~,
          size=make_server_source_size(size),
          read_text=() => read_result,
        )
      }
  }
}

///|
fn compile_server_candidate_source(
  candidate : @packs.CandidateSource,
  _layer : @packs.LayerOrigin,
  text : String,
) -> Result[(@packs.RuleSource, @packs.ClassifierCount), String] {
  let origin = candidate.origin()
  match candidate.kind() {
    StandaloneRego => {
      let load = @packs.RegoPolicyLoad::read(origin, text)
      let count = match load {
        Loaded(policy) => policy.compiled_classifiers().length()
        Invalid(_, _) => 0
      }
      let cc = @packs.ClassifierCount(count) catch {
        _ => @packs.ClassifierCount::zero()
      }
      Ok((@packs.RuleSource::RegoSource(load), cc))
    }
    YamlPack => {
      let load = @packs.PackLoad::read(origin, text)
      let count = match load {
        Loaded(pack) => pack.rego_classifier_count()
        Invalid(_, _) => 0
      }
      let cc = @packs.ClassifierCount(count) catch {
        _ => @packs.ClassifierCount::zero()
      }
      Ok((@packs.RuleSource::PackSource(load), cc))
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
      None =>
        return Failed(
          file=rel,
          reason="cannot resolve committed configuration path `\{rel}`",
        )
    }
    match
      read_policy_file_checked(
        display_path=rel,
        target,
        paths.root,
        paths.real_root,
      ) {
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
          // Do not descend into an OpenSpec tree; it is a single bundle root.
          continue
        } else if sorted.contains("index.md") {
          okf_roots.push(dir)
          // Do not split nested sub-indexes into separate bundles (matches kb validate).
          continue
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
              if read_document_raw(paths, listings, ws_p) is RawOf(raw) {
                out.push((child, raw))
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
priv struct PreparedBundleMeta {
  root_rel : String
  label : @okf.BundleLabel
  bundle : @okf.Bundle
  own : @packs.KbSettings
  index_failed : String?
  extra_problems : Array[String]
  bundle_folder : @core.FolderPath?
  real_bundle_root : @core.FolderPath?
  pack_paths : Array[String]
}

///|
priv struct LoadedWorkspaceRulePlans {
  root_plan : @packs.RulePlan
  bundles : Array[@core.ScoringBundleInput]
  root_extra_problems : Array[String]
  lexicon : @ears.Lexicon?
  lexicon_problems : Array[@app.WireViewProblem]
  limits : @packs.RegoClassifierLimits
  effective_settings : @packs.KbSettings
  config_failure : (String, String)?
  loaded_root_sources : Map[String, @packs.RuleSource]
  bundle_layers : Map[String, Array[@packs.Layer]]
}

///|
/// Rebuilds the rule plans with an updated `dictionary` profile while reusing
/// every already-loaded rule pack and policy file (no additional disk reads).
fn LoadedWorkspaceRulePlans::with_dictionary(
  self : LoadedWorkspaceRulePlans,
  dictionary : @core.DictionaryProfile,
) -> LoadedWorkspaceRulePlans {
  let openspec = @openspec.OpenSpecProfile(lexicon?=self.lexicon)
  let policy = @core.build_server_policy_layer(
    self.effective_settings,
    openspec~,
    dictionary~,
    loaded_root_sources=self.loaded_root_sources,
  )
  let mut root_plan = @packs.RulePlan::merge(
    [@okf.okf_v03_conformance(), @okf.advisory()],
    policy,
    [],
    limits=self.limits,
  )
  if self.config_failure is Some((file, reason)) {
    root_plan = root_plan.with_configuration_problem(file, reason)
  }
  let bundles : Array[@core.ScoringBundleInput] = []
  for b in self.bundles {
    let layers : Array[@packs.Layer] = match
      self.bundle_layers.get(b.root_rel) {
      Some(l) => l
      None => []
    }
    let mut b_plan = @packs.RulePlan::merge(
      [okf_conformance_of(b.bundle), @okf.advisory()],
      policy,
      layers[:],
      limits=self.limits,
    )
    if self.config_failure is Some((file, reason)) {
      b_plan = b_plan.with_configuration_problem(file, reason)
    }
    bundles.push(
      @core.ScoringBundleInput(
        root_rel=b.root_rel,
        bundle=b.bundle,
        plan=b_plan,
        extra_problems=b.extra_problems[:],
      ),
    )
  }
  { ..self, root_plan, bundles, }
}

///|
/// Builds a prepared pure `@core.OpenSpecAdapterContext` from loaded workspace
/// rule plans and an optional shared per-request view cache.
fn make_server_intent_adapter_context(
  workspace_id : @app.WorkspaceId,
  loaded : LoadedWorkspaceRulePlans,
  shared_views? : Map[String, (@text.DocumentText, @view.ResourceView)],
) -> @core.OpenSpecAdapterContext {
  let classifiers_for_path = (rel_path : String) => {
    let (plan, _, bundle, doc) = loaded.plan_for_path(rel_path)
    @core.extra_classifiers_from_plan(plan, bundle?, doc?, limits=loaded.limits)
  }
  let caller_facts_for_path = (rel_path : String) => {
    match @core.live_intent_id_for_path(workspace_id, rel_path) {
      Some(id) =>
        match
          (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
            _ => None
          }) {
          Some(container) => [@scoring.containment_fact(container)]
          None => []
        }
      None => []
    }
  }
  let precomputed_views : ((String) -> (@text.DocumentText, @view.ResourceView)?)? = match
    shared_views {
    Some(cache) => Some(rel_path => cache.get(rel_path))
    None => None
  }
  @core.OpenSpecAdapterContext(
    classifiers_for_path~,
    lexicon?=loaded.lexicon,
    limits=loaded.limits,
    precomputed_views?,
    caller_facts_for_path~,
  )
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
/// lexicon, and every in-workspace bundle with its merged rule plan, enforcing
/// `ADMIT-1` admission limits via `@packs.load_plan_sources` before reading or
/// compiling pack or `.rego` policy files.
async fn load_workspace_rule_plans(
  paths : CommentsPaths,
  listings : Listings,
  dictionary~ : @core.DictionaryProfile,
  limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
  on_policy_file_read? : (String) -> Unit,
) -> LoadedWorkspaceRulePlans noraise {
  let lexicon_problems : Array[@app.WireViewProblem] = []
  let lexicon = read_openspec_lexicon(paths, listings, lexicon_problems)
  let openspec = @openspec.OpenSpecProfile(lexicon?)
  let cfg = load_committed_project_config(paths)
  let root_extra_problems : Array[String] = []
  let root_pack_paths : Array[String] = []
  let seen_root_paths : Map[String, Bool] = Map([])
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
        if src_ref is PackPath(path) && !seen_root_paths.contains(path) {
          seen_root_paths[path] = true
          root_pack_paths.push(path)
        }
      }
      (settings, None)
    }
  }

  let (has_openspec, okf_roots) = discover_workspace_bundles_for_scoring(
    listings,
  )
  let all_skip : Array[String] = okf_roots.copy()
  if has_openspec {
    all_skip.push("openspec")
  }

  // Discover OKF bundles and parse their `index.md` settings before opening any
  // pack or `.rego` source so `ADMIT-1` runs in strict plan order:
  // PolicyRoot -> BundleLayer (in bundle order).
  let prepared_bundles : Array[PreparedBundleMeta] = []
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
    let bundle_folder : @core.FolderPath? = if b_root.is_empty() {
      Some(paths.root)
    } else {
      resolve_candidate_path(paths.root, b_root)
    }
    let real_bundle_root : @core.FolderPath? = match bundle_folder {
      Some(bf) => Some(real_path(bf)) catch { _ => None }
      None => None
    }
    let pack_paths : Array[String] = []
    if index_failed is None {
      for src_ref in own.uses {
        if src_ref is PackPath(text) {
          pack_paths.push(text)
        }
      }
    }
    prepared_bundles.push({
      root_rel: b_root,
      label,
      bundle: loaded_bundle,
      own,
      index_failed,
      extra_problems: b_extra,
      bundle_folder,
      real_bundle_root,
      pack_paths,
    })
  }

  // Inspect and conditionally read candidates in strict ADMIT-1 plan order.
  let mut slot_index = 0
  let root_candidates : Array[@packs.CandidateSource] = []
  for path in root_pack_paths {
    let cand = prepare_server_candidate_source(
      path,
      paths.root,
      paths.real_root,
      slot_index,
      on_policy_file_read,
    )
    root_candidates.push(cand)
    slot_index += 1
  }
  let bundle_candidates : Array[
    (@okf.BundleLabel, ReadOnlyArray[@packs.CandidateSource]),
  ] = []
  for meta in prepared_bundles {
    let list : Array[@packs.CandidateSource] = []
    for text in meta.pack_paths {
      let cand = match (meta.bundle_folder, meta.real_bundle_root) {
        (Some(bf), Some(rbr)) =>
          prepare_server_candidate_source(
            text, bf, rbr, slot_index, on_policy_file_read,
          )
        _ => {
          let origin = make_server_pack_origin(text)
          let kind : @packs.CandidateSourceKind = if text.has_suffix(".rego") {
            StandaloneRego
          } else {
            YamlPack
          }
          @packs.CandidateSource(
            origin~,
            kind~,
            size=make_server_source_size(0L),
            read_text=() => {
              Err(
                "refused policy file `\{text}`: cannot resolve real path of bundle root `\{meta.root_rel}`",
              )
            },
          )
        }
      }
      list.push(cand)
      slot_index += 1
    }
    if !list.is_empty() {
      bundle_candidates.push((meta.label, ReadOnlyArray::from_array(list[:])))
    }
  }

  let plan_load = @packs.load_plan_sources(
    @packs.PlanSourceCandidates(
      root=ReadOnlyArray::from_array(root_candidates[:]),
      bundles=ReadOnlyArray::from_array(bundle_candidates[:]),
      command_line=[],
    ),
    compile_server_candidate_source,
  )

  let loaded_root_sources : Map[String, @packs.RuleSource] = Map([])
  let bundle_sources_by_label : Map[
    @okf.BundleLabel,
    Map[String, @packs.RuleSource],
  ] = Map([])
  let record_source = (
    layer : @packs.LayerOrigin,
    origin_text : String,
    src : @packs.RuleSource,
  ) => {
    match layer {
      PolicyRoot => loaded_root_sources[origin_text] = src
      BundleLayer(lbl) =>
        match bundle_sources_by_label.get(lbl) {
          Some(m) => m[origin_text] = src
          None => {
            let m : Map[String, @packs.RuleSource] = Map([])
            m[origin_text] = src
            bundle_sources_by_label[lbl] = m
          }
        }
      CommandLine => ()
    }
  }
  for adm in plan_load.admitted {
    record_source(adm.layer, adm.origin.to_string(), adm.compiled)
  }
  for ref_src in plan_load.refused {
    record_source(
      ref_src.layer,
      ref_src.origin.to_string(),
      ref_src.to_rule_source(),
    )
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
    limits~,
  )
  if config_failure is Some((file, reason)) {
    root_plan = root_plan.with_configuration_problem(file, reason)
  }

  let bundles : Array[@core.ScoringBundleInput] = []
  let bundle_layers : Map[String, Array[@packs.Layer]] = Map([])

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
          limits~,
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
        bundle_layers["openspec"] = []
      }
    }
  }

  for meta in prepared_bundles {
    let b_sources : Array[@packs.RuleSource] = []
    let by_origin = bundle_sources_by_label.get(meta.label)
    for text in meta.pack_paths {
      let key = make_server_pack_origin(text).to_string()
      match by_origin.bind(m => m.get(key)) {
        Some(src) => b_sources.push(src)
        None => ()
      }
    }
    let layers : Array[@packs.Layer] = if meta.index_failed is Some(_) ||
      meta.own.is_empty() {
      []
    } else {
      [
        @packs.Layer::bundle(
          meta.label,
          sources=b_sources[:],
          severities=meta.own.severities[:],
          weights=meta.own.weights[:],
          disabled=meta.own.disabled[:],
        ),
      ]
    }
    let mut b_plan = @packs.RulePlan::merge(
      [okf_conformance_of(meta.bundle), @okf.advisory()],
      policy,
      layers[:],
      limits~,
    )
    if config_failure is Some((file, reason)) {
      b_plan = b_plan.with_configuration_problem(file, reason)
    }
    bundles.push(
      @core.ScoringBundleInput(
        root_rel=meta.root_rel,
        bundle=meta.bundle,
        plan=b_plan,
        extra_problems=meta.extra_problems[:],
      ),
    )
    bundle_layers[meta.root_rel] = layers
  }
  {
    root_plan,
    bundles,
    root_extra_problems,
    lexicon,
    lexicon_problems,
    limits,
    effective_settings,
    config_failure,
    loaded_root_sources,
    bundle_layers,
  }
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
/// Builds the `ResourceView` for every bundle document once into a shared
/// per-request map so both the OpenSpec intent adapter and scoring read the
/// exact same view per document (ADP-1, SRV-1).
fn prebuild_request_views(
  workspace : @app.WorkspaceId,
  loaded : LoadedWorkspaceRulePlans,
) -> Map[String, (@text.DocumentText, @view.ResourceView)] {
  let cache : Map[String, (@text.DocumentText, @view.ResourceView)] = Map([])
  for b_in in loaded.bundles {
    for doc in b_in.bundle.documents() {
      let rel = doc.store_path().to_string()
      if cache.contains(rel) {
        continue
      }
      let text = @text.document_text(doc.text())
      let wp = @resource.WorkspacePath(rel) catch {
        _ =>
          @resource.WorkspacePath("document.md") catch {
            _ => abort("fallback workspace path is invalid")
          }
      }
      let subject = @view.Subject::Unbound(
        at=@resource.Location::InWorkspace(wp),
      )
      let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
        @core.live_intent_id_for_path(workspace, rel) {
        Some(id) =>
          match
            (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
              _ => None
            }) {
            Some(container) => [@scoring.containment_fact(container)]
            None => []
          }
        None => []
      }
      let extra_cls = @core.extra_classifiers_from_plan(
        b_in.plan,
        bundle=b_in.bundle,
        doc~,
        limits=loaded.limits,
      )
      let ctx = @core.ViewContext(
        subject~,
        classifiers=extra_cls[:],
        lexicon?=loaded.lexicon,
        caller_facts=caller_facts[:],
        limits=loaded.limits,
      )
      let view = match
        (Some(@core.resource_view_of(text, ctx)) catch { _ => None }) {
        Some(out) => out.view
        None => {
          let empty_ol = @view.Outline::empty_for(text)
          @view.build_view(subject~, text~, outline=empty_ol) catch {
            _ => abort("empty fallback view failed")
          }
        }
      }
      cache[rel] = (text, view)
    }
  }
  cache
}

///|
/// Evaluates the full workspace scorecards (used by `evaluate_workspace_sdlc`,
/// `save_workspace_workflow`, and `read_scorecard`), sharing a single
/// per-request view cache across intent projection and scoring.
async fn App::evaluate_all_scorecards(
  self : App,
  target : @app.WorkspaceRef,
  extra_stray? : (String, String),
) -> @core.WorkspaceScorecards raise Refusal {
  let ws_root = self.resolve_workspace_root(target)
  let paths = CommentsPaths(ws_root)
  let listings = Listings(paths)
  let empty_dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let loaded_base = load_workspace_rule_plans(
    paths,
    listings,
    dictionary=empty_dict,
    limits=self.classifier_limits.val,
    on_policy_file_read?=self.on_policy_file_read.val,
  )
  let shared_views = prebuild_request_views(target.workspace, loaded_base)
  let adapter_ctx = make_server_intent_adapter_context(
    target.workspace,
    loaded_base,
    shared_views~,
  )
  let adapters : Array[&@intent.IntentAdapter] = [
    @core.OpenSpecIntentAdapter(context=adapter_ctx) as &@intent.IntentAdapter,
  ]
  let intent = answer(
    @core.inspect_workspace_intent(target.workspace, ws_root, adapters~),
    self.machine,
  )
  let dict = self.list_workspace_dictionary_with_intent(target, intent)
  let (workflow, wf_notes) = read_workspace_workflow_config(paths, listings)
  let dictionary = @core.DictionaryProfile::of_workspace(dict, intent)
  let loaded = loaded_base.with_dictionary(dictionary)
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
    precomputed_views=shared_views,
    limits=loaded.limits,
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
      let raw = command_document_raw(paths, listings, ws_path)
      let rel = ws_path.to_text()
      let result = self.evaluate_all_scorecards(
        request.workspace,
        extra_stray=(rel, raw),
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
