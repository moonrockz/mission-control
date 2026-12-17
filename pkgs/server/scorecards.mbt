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
  InspectTooLarge(size~ : Int64)
  InspectOk(real_path~ : String, size~ : Int64)
}

///|
priv enum PreparedPolicyFileMeta {
  PreparedRead(
    path~ : String,
    is_rego~ : Bool,
    raw_text~ : String,
    base_root~ : @core.FolderPath,
    required_root~ : @core.FolderPath,
  )
  PreparedTooLarge(
    path~ : String,
    is_rego~ : Bool,
    size_bytes~ : Int64,
    limit_bytes~ : Int64,
  )
  PreparedUnreadable(path~ : String, is_rego~ : Bool, reason~ : String)
}

///|
priv struct LoadedBundleRuleMeta {
  has_layer : Bool
  index_rel : String
  own_settings : @packs.KbSettings
  own_problems : ReadOnlyArray[@packs.SettingProblem]
  index_failed : String?
  /// True when the scan of the Markdown files of the bundle stopped at its
  /// file limit.
  truncated : Bool
  file_metas : ReadOnlyArray[(PreparedPolicyFileMeta, String?)]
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
fn server_policy_path_style() -> @packs.PolicyPathStyle {
  match machine_platform() {
    Windows => Windows
    Linux | MacOs => Posix
  }
}

///|
priv enum ContainedPathCheck {
  PathMissing
  PathContained(real~ : @core.FolderPath)
  PathOutsideRoot
  PathError(String)
}

///|
/// Walks upward from `target.parent()` to the nearest existing ancestor
/// inside `base_root`/`required_root` and returns `true` when that ancestor
/// resolves outside `required_root` or cannot be proven contained (such as a
/// dangling ancestor symlink).
async fn ancestors_escape_root(
  target : @core.FolderPath,
  base_root : @core.FolderPath,
  required_root : @core.FolderPath,
  path_style : @packs.PolicyPathStyle,
) -> Bool noraise {
  let root_str = required_root.to_string()
  let mut cur_opt = target.parent()
  while cur_opt is Some(cur) {
    if cur.same_folder(required_root) {
      return false
    }
    let cur_str = cur.to_string()
    let lkind_res : Result[@fs.FileKind, Error] = Ok(
      @fs.kind(cur_str, follow_symlink=false),
    ) catch {
      err => Err(err)
    }
    match lkind_res {
      Err(err) if is_missing(err) => {
        if cur.same_folder(base_root) {
          return false
        }
        cur_opt = cur.parent()
      }
      Err(_) => return true
      Ok(_) => {
        let real_res : Result[@core.FolderPath, Error] = Ok(real_path(cur)) catch {
          err => Err(err)
        }
        match real_res {
          Ok(real_anc) =>
            return !@packs.policy_path_contained_in(
              real_anc.to_string(),
              root_str,
              style=Some(path_style),
            )
          Err(_) => return true
        }
      }
    }
  }
  false
}

///|
/// Verifies unresolved containment, ancestor symlink containment, and real-path
/// containment of `target` inside `required_root` without leaking whether an
/// out-of-root target exists (uniform `PathOutsideRoot` for both existing and
/// dangling symlink escapes and for missing paths beneath escaping ancestor
/// symlinks).
async fn resolve_contained_path(
  target : @core.FolderPath,
  base_root : @core.FolderPath,
  required_root : @core.FolderPath,
  path_style : @packs.PolicyPathStyle,
) -> ContainedPathCheck noraise {
  let target_str = target.to_string()
  let base_root_str = base_root.to_string()
  let root_str = required_root.to_string()
  if !@packs.policy_path_contained_in(
      target_str,
      base_root_str,
      style=Some(path_style),
    ) &&
    !@packs.policy_path_contained_in(
      target_str,
      root_str,
      style=Some(path_style),
    ) {
    return PathOutsideRoot
  }
  let lkind = @fs.kind(target_str, follow_symlink=false) catch {
    err if is_missing(err) =>
      if ancestors_escape_root(target, base_root, required_root, path_style) {
        return PathOutsideRoot
      } else {
        return PathMissing
      }
    err =>
      if ancestors_escape_root(target, base_root, required_root, path_style) {
        return PathOutsideRoot
      } else {
        return PathError(reason_of(err))
      }
  }
  let real = real_path(target) catch {
    err =>
      if lkind is SymLink ||
        ancestors_escape_root(target, base_root, required_root, path_style) {
        return PathOutsideRoot
      } else if is_missing(err) {
        return PathMissing
      } else {
        return PathError(reason_of(err))
      }
  }
  if !@packs.policy_path_contained_in(
      real.to_string(),
      root_str,
      style=Some(path_style),
    ) {
    return PathOutsideRoot
  }
  PathContained(real~)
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
  let path_style = server_policy_path_style()
  let root_str = required_root.to_string()
  let real = match
    resolve_contained_path(target, base_root, required_root, path_style) {
    PathMissing => return InspectMissing
    PathOutsideRoot =>
      return InspectRefused(
        @core.server_policy_file_error_reason(
          @packs.PolicyFileError::OutsideRoot(path=display_path, root=root_str),
        ),
      )
    PathError(msg) =>
      return InspectRefused("cannot inspect `\{display_path}`: \{msg}")
    PathContained(real~) => real
  }
  let real_str = real.to_string()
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
      style=Some(path_style),
    ) {
    Err(@packs.PolicyFileError::TooLarge(size=sz, ..)) =>
      InspectTooLarge(size=sz)
    Err(err) => InspectRefused(@core.server_policy_file_error_reason(err))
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
    InspectTooLarge(size~) =>
      PolicyRefused(
        @packs.PolicyFileError::TooLarge(
          path=display_path,
          size~,
          limit=@packs.max_policy_file_bytes,
        ).message(),
      )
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
/// admission-limited loading: runs containment/kind/size checks first, and
/// reads bytes ONLY when the candidate fits within both the 256-source slot cap
/// and the 262,144-byte admission cap. Also returns `PreparedPolicyFileMeta`
/// so `read_rule_plan` never re-reads policy files from disk.
async fn prepare_server_candidate_source(
  display_path : String,
  base : @core.FolderPath,
  required_root : @core.FolderPath,
  slot_index : Int32,
  on_policy_file_read : ((String) -> Unit)?,
) -> (@packs.CandidateSource, PreparedPolicyFileMeta) noraise {
  let origin = make_server_pack_origin(display_path)
  let is_rego = display_path.has_suffix(".rego")
  let kind : @packs.CandidateSourceKind = if is_rego {
    StandaloneRego
  } else {
    YamlPack
  }
  if slot_index >= @packs.admission_max_sources {
    let reason = "rule plan exceeds the limit of \{@packs.admission_max_sources} sources"
    return (
      @packs.CandidateSource(origin~, kind~, size=make_server_source_size(0L), read_text=() => {
        Err("slot cap exceeded; source must not be opened")
      }),
      PreparedUnreadable(path=display_path, is_rego~, reason~),
    )
  }
  guard resolve_candidate_path(base, display_path) is Some(target) else {
    let reason = "invalid policy file path `\{display_path}`"
    return (
      @packs.CandidateSource(origin~, kind~, size=make_server_source_size(0L), read_text=() => {
        Err(reason)
      }),
      PreparedUnreadable(path=display_path, is_rego~, reason~),
    )
  }
  match
    inspect_policy_file_checked(display_path~, target, base, required_root) {
    InspectMissing => {
      let reason = "file not found: `\{display_path}`"
      (
        @packs.CandidateSource(
          origin~,
          kind~,
          size=make_server_source_size(0L),
          read_text=() => Err(reason),
        ),
        PreparedUnreadable(path=display_path, is_rego~, reason~),
      )
    }
    InspectRefused(reason) =>
      (
        @packs.CandidateSource(
          origin~,
          kind~,
          size=make_server_source_size(0L),
          read_text=() => Err(reason),
        ),
        PreparedUnreadable(path=display_path, is_rego~, reason~),
      )
    InspectTooLarge(size~) =>
      (
        @packs.CandidateSource(
          origin~,
          kind~,
          size=make_server_source_size(size),
          read_text=() => Err("size cap exceeded; source must not be read"),
        ),
        PreparedTooLarge(
          path=display_path,
          is_rego~,
          size_bytes=size,
          limit_bytes=@packs.admission_max_source_bytes,
        ),
      )
    InspectOk(real_path~, size~) =>
      if size > @packs.admission_max_source_bytes {
        (
          @packs.CandidateSource(
            origin~,
            kind~,
            size=make_server_source_size(size),
            read_text=() => Err("size cap exceeded; source must not be read"),
          ),
          PreparedTooLarge(
            path=display_path,
            is_rego~,
            size_bytes=size,
            limit_bytes=@packs.admission_max_source_bytes,
          ),
        )
      } else {
        if on_policy_file_read is Some(hook) {
          hook(display_path)
        }
        match
          read_inspected_policy_file(
            display_path~,
            real_path,
            @packs.admission_max_source_bytes,
          ) {
          PolicyText(text) =>
            (
              @packs.CandidateSource(
                origin~,
                kind~,
                size=make_server_source_size(size),
                read_text=() => Ok(text),
              ),
              PreparedRead(
                path=display_path,
                is_rego~,
                raw_text=text,
                base_root=base,
                required_root~,
              ),
            )
          PolicyMissing => {
            let reason = "file not found: `\{display_path}`"
            (
              @packs.CandidateSource(
                origin~,
                kind~,
                size=make_server_source_size(size),
                read_text=() => Err(reason),
              ),
              PreparedUnreadable(path=display_path, is_rego~, reason~),
            )
          }
          PolicyRefused(reason) =>
            (
              @packs.CandidateSource(
                origin~,
                kind~,
                size=make_server_source_size(size),
                read_text=() => Err(reason),
              ),
              PreparedUnreadable(path=display_path, is_rego~, reason~),
            )
        }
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
  name == ".dev" ||
  name == ".agents" ||
  name == ".claude" ||
  name == ".codex" ||
  name == ".cursor" ||
  name == ".gemini" ||
  name == ".grok" ||
  name == ".opencode" ||
  name == ".github" ||
  name == ".beads" ||
  name == ".bsp" ||
  name == ".bloop" ||
  name == ".metals"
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
/// Default maximum number of Markdown files collected per bundle during scoring
/// discovery.
let default_max_bundle_markdown_files : Int32 = 1024

///|
/// Traverses a single subtree (depth-first, bounded by `max_files` and depth
/// 16), returning `true` if any Markdown file or subdirectory was omitted by a
/// limit. With `read_text=false` it reads no file: each name that ends with
/// `.md` gives its path with an empty text.
async fn walk_bundle_markdown_subtree(
  paths : CommentsPaths,
  listings : Listings,
  root_dir : String,
  start_dir : String,
  start_depth : Int32,
  skip_dirs : ArrayView[String],
  max_files : Int32,
  out : Array[(String, String)],
  seen : Map[String, Bool],
  descend~ : (String) -> Bool,
  accept~ : (String) -> Bool,
  read_text~ : Bool,
) -> Bool noraise {
  let mut truncated = false
  let stack : Array[(String, Int32)] = [(start_dir, start_depth)]
  while !stack.is_empty() {
    guard stack.pop() is Some((dir, depth)) else { break }
    if seen.contains(dir) {
      continue
    }
    if depth > 16 {
      truncated = true
      continue
    }
    if dir != root_dir && skip_dirs.contains(dir) {
      continue
    }
    seen[dir] = true
    match listings.names_of(dir) {
      Listed(names) => {
        let sorted = names.copy()
        sorted.sort_by((a, b) => a.lexical_compare(b))
        let subdirs : Array[(String, Int32)] = []
        for name in sorted {
          if should_skip_walk_dir(name) {
            continue
          }
          let child = if dir.is_empty() { name } else { "\{dir}/\{name}" }
          if name.has_suffix(".md") || @core.is_design_input(child) {
            if !accept(child) {
              continue
            }
            if out.length() >= max_files {
              truncated = true
              return true
            }
            if !read_text {
              out.push((child, ""))
            } else if (Some(@resource.WorkspacePath(child)) catch { _ => None })
              is Some(ws_p) {
              if read_document_raw(paths, listings, ws_p) is RawOf(raw) {
                out.push((child, raw))
              }
            }
          } else if descend(child) && listings.names_of(child) is Listed(_) {
            if !seen.contains(child) &&
              !(child != root_dir && skip_dirs.contains(child)) {
              subdirs.push((child, depth + 1))
            }
          }
        }
        // Push in reverse order so lexicographically earlier directories pop first.
        let mut idx = subdirs.length() - 1
        while idx >= 0 {
          stack.push(subdirs[idx])
          idx -= 1
        }
      }
      OutsideRoot | Unlisted => ()
    }
  }
  truncated
}

///|
/// Collects Markdown files (`.md`) under `root_dir` (excluding nested bundle
/// roots in `skip_dirs`) using bounded `read_document_raw`. For an OpenSpec
/// tree (`root_dir == "openspec"`), visits live change packets under
/// `openspec/changes/<id>` (excluding `archive`) before `openspec/specs` and
/// `openspec/changes/archive`. Returns `(files, truncated)` where `truncated`
/// is `true` if any Markdown file or subdirectory was omitted by the file or
/// depth cap. With `read_text=false` it reads no file, and each file has an
/// empty text.
async fn read_bundle_markdown_files(
  paths : CommentsPaths,
  listings : Listings,
  root_dir : String,
  skip_dirs : ArrayView[String],
  max_files~ : Int32 = default_max_bundle_markdown_files,
  descend~ : (String) -> Bool = _ => true,
  accept~ : (String) -> Bool = _ => true,
  read_text~ : Bool = true,
) -> (Array[(String, String)], Bool) noraise {
  let out : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  let mut truncated = false
  if root_dir == "openspec" {
    // Phase 1: prioritize live change packets under `openspec/changes/*`
    // (excluding `archive`) so deep delta specs are never starved by main specs.
    if listings.names_of("openspec/changes") is Listed(change_names) {
      let sorted_changes = change_names.copy()
      sorted_changes.sort_by((a, b) => a.lexical_compare(b))
      for name in sorted_changes {
        if name == "archive" || should_skip_walk_dir(name) {
          continue
        }
        let child = "openspec/changes/\{name}"
        if listings.names_of(child) is Listed(_) {
          if walk_bundle_markdown_subtree(
              paths,
              listings,
              root_dir,
              child,
              2,
              skip_dirs,
              max_files,
              out,
              seen,
              descend~,
              accept~,
              read_text~,
            ) {
            truncated = true
          }
        }
      }
    }
  }
  // Phase 2: walk remaining subtrees deterministically.
  if walk_bundle_markdown_subtree(
      paths,
      listings,
      root_dir,
      root_dir,
      0,
      skip_dirs,
      max_files,
      out,
      seen,
      descend~,
      accept~,
      read_text~,
    ) {
    truncated = true
  }
  (out, truncated)
}

///|
fn okf_conformance_of(bundle : @okf.Bundle) -> @knowledge.RuleSet {
  match bundle.okf_version() {
    Some(V03) => @knowledge.okf_v03_conformance()
    _ => @knowledge.okf_v02_conformance()
  }
}

///|
priv struct PreparedBundleMeta {
  root_rel : String
  index_rel : String
  label : @okf.BundleLabel
  bundle : @okf.Bundle
  own : @packs.KbSettings
  own_problems : ReadOnlyArray[@packs.SettingProblem]
  index_failed : String?
  truncated : Bool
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
  root_setting_problems : ReadOnlyArray[@packs.SettingProblem]
  root_file_metas : ReadOnlyArray[(PreparedPolicyFileMeta, String?)]
  bundle_rule_metas : Map[String, LoadedBundleRuleMeta]
  all_skip_dirs : ReadOnlyArray[String]
  lexicon : @ears.Lexicon?
  lexicon_problems : Array[@app.WireViewProblem]
  limits : @packs.RegoClassifierLimits
  effective_settings : @packs.KbSettings
  config_failure : (String, String)?
  ordered_root_sources : ReadOnlyArray[@packs.RuleSource]
  /// The rule layers of each bundle, by its folder. The rules of the product and
  /// the planning profile need more than the bundle.
  bundle_layers : Map[String, (WorkspaceLookup) -> Array[@packs.Layer]]
  /// The extensions of the request, with the bytes that it read.
  extensions : WorkspaceExtensions
  /// The uses of an extension in the policy root. Each rule plan has them.
  root_uses : ReadOnlyArray[@packs.ExtensionUse]
  /// The uses of an extension in the rule plan of each bundle, by its folder.
  bundle_uses : Map[String, ReadOnlyArray[@packs.ExtensionUse]]
  /// The file limit of the scan of the Markdown files of a bundle.
  max_bundle_files : Int32
}

///|
/// True when the workspace has at least one OKF bundle (as opposed to an
/// OpenSpec-only workspace with no `index.md` bundle, design PROB-1).
fn LoadedWorkspaceRulePlans::has_okf_bundle(
  self : LoadedWorkspaceRulePlans,
) -> Bool {
  self.bundles
  .iter()
  .any(b => b.root_rel != "openspec" || b.bundle.root_index() is Some(_))
}

///|
/// What the rules of the built-in profiles read from the workspace and not from
/// the bundle that they check.
priv struct WorkspaceLookup {
  /// The types that the workspace declares.
  types : @types.TypeIndex
  /// The bundles and mounts in which the planning rules look.
  planning : @planning.PlanningWorkspace?
}

///|
/// The rules of a built-in profile that read from the workspace.
fn WorkspaceLookup::source(
  self : WorkspaceLookup,
  profile : @packs.BuiltinProfile,
) -> @packs.RuleSource? {
  match profile {
    OpenSpec => None
    Product => Some(ProfileSource(@product.ProductProfile(types=self.types)))
    Planning =>
      Some(
        ProfileSource(
          @planning.PlanningProfile(types=self.types, workspace?=self.planning),
        ),
      )
  }
}

///|
/// True when a file is at the path `planning` in the folder. The name selects
/// the built-in profile, so the settings report such a file.
async fn is_planning_name_a_file(
  folder : @core.FolderPath,
  real_folder : @core.FolderPath,
) -> Bool noraise {
  let name = @packs.BuiltinProfile::Planning.name()
  guard resolve_candidate_path(folder, name) is Some(target) else {
    return false
  }
  inspect_policy_file_checked(display_path=name, target, folder, real_folder)
  is (InspectOk(..) | InspectTooLarge(..))
}

///|
/// True when a rule plan of the workspace uses the profile `planning`.
fn LoadedWorkspaceRulePlans::uses_planning(
  self : LoadedWorkspaceRulePlans,
) -> Bool {
  let names_it = (settings : @packs.KbSettings) => {
    settings.uses.iter().any(source => source is Builtin(Planning))
  }
  names_it(self.effective_settings) ||
  self.bundle_rule_metas
  .iter()
  .any(entry => entry.1.has_layer && names_it(entry.1.own_settings))
}

///|
/// Rebuilds the rule plans with an updated `dictionary` profile, the types that
/// the workspace declares and the bundles for the planning rules, while reusing every already-loaded rule pack
/// and policy file (no additional disk reads).
fn LoadedWorkspaceRulePlans::with_dictionary(
  self : LoadedWorkspaceRulePlans,
  dictionary : @core.DictionaryProfile,
  types~ : @types.TypeIndex,
  planning? : @planning.PlanningWorkspace,
) -> LoadedWorkspaceRulePlans {
  let openspec = @openspec.OpenSpecProfile(lexicon?=self.lexicon)
  let policy = @core.build_server_policy_layer(
    self.effective_settings,
    openspec~,
    dictionary~,
    ordered_root_sources=self.ordered_root_sources[:],
    types~,
    planning?,
  )
  // A new rule plan asks the host again, so it has its own call ports. It reads no file.
  //
  // The views of a request come from the plans of `self`, so the calls of the extension
  // classifiers went through the call ports of those plans. The new plans validate with
  // these views, and their extension checks call through the new call ports. An extension
  // that is a classifier and a check in one rule layer thus has two instances in a
  // request, each with its own count of failures and its own total time.
  //
  // Each new plan gets the stops of the plan that it replaces. Without them the stop of a
  // call port has no finding `extension-stopped`, and a check calls an extension that the
  // host stopped for its classifier, which the command does not do.
  let mut root_plan = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
    limits=self.limits,
    extensions=self.extensions.source(),
    extension_uses=self.root_uses[:],
  ).with_stops_of(self.root_plan)
  if self.config_failure is Some((file, reason)) {
    root_plan = root_plan.with_configuration_problem(file, reason)
  }
  let bundles : Array[@core.ScoringBundleInput] = []
  for b in self.bundles {
    let layers : Array[@packs.Layer] = match
      self.bundle_layers.get(b.root_rel) {
      Some(layers_with) => layers_with({ types, planning, })
      None => []
    }
    let b_uses = self.bundle_uses.get(b.root_rel).unwrap_or(self.root_uses)
    let mut b_plan = @packs.RulePlan::merge(
      [okf_conformance_of(b.bundle), @knowledge.advisory()],
      policy,
      layers[:],
      limits=self.limits,
      extensions=self.extensions.source(),
      extension_uses=b_uses[:],
      scope=[b.bundle.label()],
    ).with_stops_of(b.plan)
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
    @core.extra_classifiers_from_plan(
      plan,
      bundle?,
      doc?,
      limits=loaded.limits,
      include_openspec=@core.should_include_openspec_classifiers(
        rel_path,
        bundle?,
      ),
    )
  }
  let designs = @core.workspace_designs(loaded.bundles[:])
  let caller_facts_for_path = (rel_path : String) => {
    match @core.live_intent_id_for_path(workspace_id, rel_path, designs?) {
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
    classifier_mode=PlanOrdered,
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
  max_bundle_files~ : Int32 = default_max_bundle_markdown_files,
  extensions~ : ServerExtensions = ServerExtensions(),
) -> LoadedWorkspaceRulePlans noraise {
  let lexicon_problems : Array[@app.WireViewProblem] = []
  let lexicon = read_openspec_lexicon(paths, listings, lexicon_problems)
  let openspec = @openspec.OpenSpecProfile(lexicon?)
  let cfg = load_committed_project_config(paths)
  let root_extra_problems : Array[String] = []
  let root_setting_problems_arr : Array[@packs.SettingProblem] = []
  let root_pack_paths : Array[String] = []
  // A setting problem of the policy root, also for the scorecard of a document.
  let root_setting_problem = (p : @packs.SettingProblem) => {
    root_setting_problems_arr.push(p)
    let where_ = match p.origin {
      Some(o) => " (\{o})"
      None => ""
    }
    root_extra_problems.push("\{p.key}\{where_}: \{p.message}")
  }
  let (effective_settings, config_failure) : (
    @packs.KbSettings,
    (String, String)?,
  ) = match cfg {
    Failed(file~, reason~) => (@packs.KbSettings::empty(), Some((file, reason)))
    Loaded(settings~, problems~, structure_problems~, ..) => {
      for p in problems {
        root_setting_problem(p)
      }
      if settings.uses.iter().any(source => source is Builtin(Planning)) &&
        is_planning_name_a_file(paths.root, paths.real_root) {
        root_setting_problem({
          key: "kb.use",
          origin: settings.origins
          .iter()
          .filter_map(entry => {
            match entry {
              ("kb.use", Setting(file~, ..)) => Some(file)
              _ => None
            }
          })
          .head(),
          message: @packs.planning_name_message(),
        })
      }
      // A refused structure declaration is a problem of the configuration. It is not a
      // problem of each document: `read_resource_view` gives it to the view of a document
      // that has a file extension of the declaration.
      for p in structure_problems {
        root_setting_problems_arr.push(p)
      }
      for src_ref in settings.uses {
        if src_ref is PackPath(path) {
          root_pack_paths.push(path)
        }
      }
      (settings, None)
    }
  }

  // Only the committed project configuration declares the extensions of a workspace, and
  // each of them is a declaration of a project.
  let workspace_extensions = match cfg {
    Loaded(settings~, extension_files~, ..) =>
      WorkspaceExtensions(extensions, settings.extensions, extension_files)
    Failed(..) => WorkspaceExtensions(extensions, [], [])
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
    let (b_files, b_truncated) = read_bundle_markdown_files(
      paths,
      listings,
      b_root,
      all_skip[:],
      max_files=max_bundle_files,
    )
    if b_truncated {
      let label_disp = if b_root.is_empty() { "." } else { b_root }
      b_extra.push(
        "bundle `\{label_disp}` reached the \{max_bundle_files}-file scan limit; scorecard is incomplete",
      )
    }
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
    let own_openspec = own.uses.iter().any(u => u is Builtin(OpenSpec))
    let loaded_bundle = if own_openspec {
      @knowledge.load_bundle(set, root=store_dir, label~, profiles=[openspec])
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
    if bundle_folder is Some(folder) &&
      real_bundle_root is Some(real_root) &&
      own.uses.iter().any(source => source is Builtin(Planning)) &&
      is_planning_name_a_file(folder, real_root) {
      own_problems.push({
        key: "\{@packs.bundle_key}.use",
        origin: Some(index_rel),
        message: @packs.planning_name_message(),
      })
    }
    for sp in own_problems {
      b_extra.push("\{index_rel} (\{sp.key}): \{sp.message}")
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
      index_rel,
      label,
      bundle: loaded_bundle,
      own,
      own_problems: ReadOnlyArray::from_array(own_problems),
      index_failed,
      truncated: b_truncated,
      extra_problems: b_extra,
      bundle_folder,
      real_bundle_root,
      pack_paths,
    })
  }

  // Inspect and conditionally read PolicyRoot candidates once in strict ADMIT-1
  // order, then evaluate each bundle's rule plan independently against
  // PolicyRoot so separate bundles do not exhaust one another's 256-source or
  // 128-classifier budgets (ADMIT-1).
  let root_candidates : Array[@packs.CandidateSource] = []
  let raw_root_metas : Array[PreparedPolicyFileMeta] = []
  for i, path in root_pack_paths {
    let (cand, meta) = prepare_server_candidate_source(
      path,
      paths.root,
      paths.real_root,
      i,
      on_policy_file_read,
    )
    root_candidates.push(cand)
    raw_root_metas.push(meta)
  }
  let root_only_load = @packs.load_plan_rule_sources(
    @packs.PlanSourceCandidates(
      root=ReadOnlyArray::from_array(root_candidates[:]),
      bundles=[],
      command_line=[],
    ),
  )
  let ordered_root_arr : Array[@packs.RuleSource] = []
  let root_file_metas_arr : Array[(PreparedPolicyFileMeta, String?)] = []
  for i, entry in root_only_load.entries {
    let meta = raw_root_metas[i]
    match entry {
      Admitted(a) => {
        ordered_root_arr.push(a.compiled)
        root_file_metas_arr.push((meta, None))
      }
      Refused(r) => {
        ordered_root_arr.push(r.to_rule_source())
        let (final_meta, adm_err) : (PreparedPolicyFileMeta, String?) = match
          r.refusal {
          SourceTooLarge(size~, limit_bytes~) =>
            (
              PreparedTooLarge(
                path=r.origin.to_string(),
                is_rego=r.kind is StandaloneRego,
                size_bytes=size.bytes(),
                limit_bytes~,
              ),
              None,
            )
          TooManySources(_)
          | TooManyRegoClassifiers(..)
          | TooManyExtensionClassifiers(..)
          | TooManyExtensionChecks(..) => (meta, Some(r.message()))
          PackOrRegoError(_) | ReadFailed(_) | ParseOrCompileFailed(_) =>
            (meta, None)
        }
        root_file_metas_arr.push((final_meta, adm_err))
      }
    }
  }
  let ordered_root_sources = ReadOnlyArray::from_array(ordered_root_arr[:])

  let policy = @core.build_server_policy_layer(
    effective_settings,
    openspec~,
    dictionary~,
    ordered_root_sources=ordered_root_sources[:],
  )
  // The server reads the file of an extension only for a rule plan that uses it. Only the
  // merge knows the uses: a rule with an extension check that a layer turns off is no use
  // of its extension. The merge is synchronous, and the read of a file is not. So a first
  // merge without extensions gives the uses, and the server reads the files of these
  // before the merge that has the extensions. The rule plan of the policy root has no
  // bundle, so it has no scope.
  let root_uses = ReadOnlyArray::from_array(
    @packs.extension_uses_of(ordered_root_sources[:], PolicyRoot),
  )
  let merge_root = (source : @packs.ExtensionSource) => {
    @packs.RulePlan::merge(
      [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
      policy,
      [],
      limits~,
      extensions=source,
      extension_uses=root_uses[:],
    )
  }
  if !root_uses.is_empty() {
    workspace_extensions.read_used(
      paths,
      merge_root(@packs.ExtensionSource::none()).extension_uses()[:],
      on_file_read?=on_policy_file_read,
    )
  }
  let mut root_plan = merge_root(workspace_extensions.source())
  if config_failure is Some((file, reason)) {
    root_plan = root_plan.with_configuration_problem(file, reason)
  }

  let bundles : Array[@core.ScoringBundleInput] = []
  let bundle_layers : Map[String, (WorkspaceLookup) -> Array[@packs.Layer]] = Map([],
  )
  let bundle_uses : Map[String, ReadOnlyArray[@packs.ExtensionUse]] = Map([])
  let bundle_rule_metas : Map[String, LoadedBundleRuleMeta] = Map([])

  if has_openspec {
    let (os_files, os_truncated) = read_bundle_markdown_files(
      paths,
      listings,
      "openspec",
      okf_roots[:],
      max_files=max_bundle_files,
    )
    let os_extra = root_extra_problems.copy()
    if os_truncated {
      let trunc_msg = "bundle `openspec` reached the \{max_bundle_files}-file scan limit; scorecard is incomplete"
      os_extra.push(trunc_msg)
      root_extra_problems.push(trunc_msg)
      root_plan = root_plan.with_configuration_problem("openspec", trunc_msg)
    }
    if (Some(@okf.DocumentSet::of_texts(os_files[:])) catch { _ => None })
      is Some(set) {
      let label = @okf.BundleLabel("openspec") catch {
        _ => abort("openspec is a valid BundleLabel")
      }
      if (Some(
          @knowledge.load_bundle(set, root=@okf.StoreDir("openspec"), label~, profiles=[
            openspec,
          ]),
        ) catch {
          _ => None
        })
        is Some(os_bundle) {
        let mut os_plan = @packs.RulePlan::merge(
          [okf_conformance_of(os_bundle), @knowledge.advisory()],
          policy,
          [],
          limits~,
          extensions=workspace_extensions.source(),
          extension_uses=root_uses[:],
          scope=[label],
        )
        if config_failure is Some((file, reason)) {
          os_plan = os_plan.with_configuration_problem(file, reason)
        }
        if os_truncated {
          os_plan = os_plan.with_configuration_problem(
            "openspec",
            "bundle `openspec` reached the \{max_bundle_files}-file scan limit; scorecard is incomplete",
          )
        }
        bundles.push(
          @core.ScoringBundleInput(
            root_rel="openspec",
            designs=@core.DesignSelection(os_files.iter()),
            bundle=os_bundle,
            plan=os_plan,
            extra_problems=os_extra[:],
          ),
        )
        bundle_layers["openspec"] = _ => []
        bundle_uses["openspec"] = root_uses
        bundle_rule_metas["openspec"] = {
          has_layer: false,
          index_rel: "openspec/index.md",
          own_settings: @packs.KbSettings::empty(),
          own_problems: [],
          index_failed: None,
          truncated: os_truncated,
          file_metas: [],
        }
      }
    }
  }

  for meta in prepared_bundles {
    let b_cands : Array[@packs.CandidateSource] = []
    let raw_b_metas : Array[PreparedPolicyFileMeta] = []
    let mut b_slot = root_candidates.length()
    for text in meta.pack_paths {
      let (cand, fmeta) = match (meta.bundle_folder, meta.real_bundle_root) {
        (Some(bf), Some(rbr)) =>
          prepare_server_candidate_source(
            text, bf, rbr, b_slot, on_policy_file_read,
          )
        _ => {
          let origin = make_server_pack_origin(text)
          let is_rego = text.has_suffix(".rego")
          let kind : @packs.CandidateSourceKind = if is_rego {
            StandaloneRego
          } else {
            YamlPack
          }
          let reason = "refused policy file `\{text}`: cannot resolve real path of bundle root `\{meta.root_rel}`"
          (
            @packs.CandidateSource(
              origin~,
              kind~,
              size=make_server_source_size(0L),
              read_text=() => Err(reason),
            ),
            PreparedUnreadable(path=text, is_rego~, reason~),
          )
        }
      }
      b_cands.push(cand)
      raw_b_metas.push(fmeta)
      b_slot += 1
    }
    let b_sources : Array[@packs.RuleSource] = []
    let profile_slots : Array[(Int32, @packs.BuiltinProfile)] = []
    let no_lookup : WorkspaceLookup = {
      types: @types.TypeIndex::empty(),
      planning: None,
    }
    if meta.index_failed is None {
      for src_ref in meta.own.uses {
        match src_ref {
          Builtin(OpenSpec) => b_sources.push(ProfileSource(openspec))
          Builtin(profile) =>
            if no_lookup.source(profile) is Some(source) {
              profile_slots.push((b_sources.length(), profile))
              b_sources.push(source)
            }
          BuiltinRuleSet(OpenSpecQuality) =>
            b_sources.push(
              ProfileSource(@openspec.OpenSpecQualityProfile(profile=openspec)),
            )
          PackPath(_) => ()
        }
      }
    }
    let b_file_metas_arr : Array[(PreparedPolicyFileMeta, String?)] = []
    if !b_cands.is_empty() {
      let b_load = @packs.load_plan_rule_sources(
        @packs.PlanSourceCandidates(
          root=ReadOnlyArray::from_array(root_candidates[:]),
          bundles=[(meta.label, ReadOnlyArray::from_array(b_cands[:]))],
          command_line=[],
        ),
      )
      let mut b_meta_idx = 0
      for entry in b_load.entries {
        match entry {
          Admitted(a) if a.layer == BundleLayer(meta.label) => {
            b_sources.push(a.compiled)
            if b_meta_idx < raw_b_metas.length() {
              b_file_metas_arr.push((raw_b_metas[b_meta_idx], None))
              b_meta_idx += 1
            }
          }
          Refused(r) if r.layer == BundleLayer(meta.label) => {
            b_sources.push(r.to_rule_source())
            if b_meta_idx < raw_b_metas.length() {
              let fmeta = raw_b_metas[b_meta_idx]
              b_meta_idx += 1
              let (final_meta, adm_err) : (PreparedPolicyFileMeta, String?) = match
                r.refusal {
                SourceTooLarge(size~, limit_bytes~) =>
                  (
                    PreparedTooLarge(
                      path=r.origin.to_string(),
                      is_rego=r.kind is StandaloneRego,
                      size_bytes=size.bytes(),
                      limit_bytes~,
                    ),
                    None,
                  )
                TooManySources(_)
                | TooManyRegoClassifiers(..)
                | TooManyExtensionClassifiers(..)
                | TooManyExtensionChecks(..) => (fmeta, Some(r.message()))
                PackOrRegoError(_) | ReadFailed(_) | ParseOrCompileFailed(_) =>
                  (fmeta, None)
              }
              b_file_metas_arr.push((final_meta, adm_err))
            }
          }
          _ => ()
        }
      }
    }
    let has_layer = meta.index_failed is None && !meta.own.is_empty()
    let layers_with = (lookup : WorkspaceLookup) => {
      if !has_layer {
        return []
      }
      let sources = b_sources.copy()
      for entry in profile_slots {
        if lookup.source(entry.1) is Some(source) {
          sources[entry.0] = source
        }
      }
      [
        @packs.Layer::bundle(
          meta.label,
          sources=sources[:],
          severities=meta.own.severities[:],
          scopes=meta.own.scopes[:],
          weights=meta.own.weights[:],
          disabled=meta.own.disabled[:],
          provenance=meta.own.origins[:],
        ),
      ]
    }
    let layers : Array[@packs.Layer] = layers_with(no_lookup)
    let b_uses = if has_layer {
      ReadOnlyArray::from_array(
        [
          ..root_uses,
          ..@packs.extension_uses_of(b_sources[:], BundleLayer(meta.label)),
        ],
      )
    } else {
      root_uses
    }
    let merge_bundle = (source : @packs.ExtensionSource) => {
      @packs.RulePlan::merge(
        [okf_conformance_of(meta.bundle), @knowledge.advisory()],
        policy,
        layers[:],
        limits~,
        extensions=source,
        extension_uses=b_uses[:],
        scope=[meta.label],
      )
    }
    // As for the policy root: the first merge gives the uses of the rule plan of this
    // bundle, and the server reads only their files.
    if !b_uses.is_empty() {
      workspace_extensions.read_used(
        paths,
        merge_bundle(@packs.ExtensionSource::none()).extension_uses()[:],
        on_file_read?=on_policy_file_read,
      )
    }
    let mut b_plan = merge_bundle(workspace_extensions.source())
    if config_failure is Some((file, reason)) {
      b_plan = b_plan.with_configuration_problem(file, reason)
    }
    if meta.truncated {
      let label_disp = if meta.root_rel.is_empty() {
        "."
      } else {
        meta.root_rel
      }
      b_plan = b_plan.with_configuration_problem(
        label_disp,
        "bundle `\{label_disp}` reached the \{max_bundle_files}-file scan limit; scorecard is incomplete",
      )
    }
    bundles.push(
      @core.ScoringBundleInput(
        root_rel=meta.root_rel,
        bundle=meta.bundle,
        plan=b_plan,
        extra_problems=meta.extra_problems[:],
      ),
    )
    bundle_layers[meta.root_rel] = layers_with
    bundle_uses[meta.root_rel] = b_uses
    bundle_rule_metas[meta.root_rel] = {
      has_layer,
      index_rel: meta.index_rel,
      own_settings: meta.own,
      own_problems: meta.own_problems,
      index_failed: meta.index_failed,
      truncated: meta.truncated,
      file_metas: ReadOnlyArray::from_array(b_file_metas_arr),
    }
  }
  {
    root_plan,
    bundles,
    root_extra_problems,
    root_setting_problems: ReadOnlyArray::from_array(root_setting_problems_arr),
    root_file_metas: ReadOnlyArray::from_array(root_file_metas_arr),
    bundle_rule_metas,
    all_skip_dirs: ReadOnlyArray::from_array(all_skip),
    lexicon,
    lexicon_problems,
    limits,
    effective_settings,
    config_failure,
    ordered_root_sources,
    bundle_layers,
    extensions: workspace_extensions,
    root_uses,
    bundle_uses,
    max_bundle_files,
  }
}

///|
/// Reads one workflow pack file with the read of a policy file: the real path
/// is in the workspace root, and the file is a regular file of at most 2 MiB.
/// A file that the server cannot read gives `PackRefused` with the reason.
async fn read_workflow_pack_file(
  paths : CommentsPaths,
  display_path : String,
) -> @core.WorkflowPackFile noraise {
  guard resolve_candidate_path(paths.root, display_path) is Some(target) else {
    return PackRefused(
      path=display_path,
      reason="the path `\{display_path}` is not a path in the workspace root",
    )
  }
  match
    read_policy_file_checked(display_path~, target, paths.root, paths.real_root) {
    PolicyMissing =>
      PackRefused(path=display_path, reason="file not found: `\{display_path}`")
    PolicyRefused(reason) => PackRefused(path=display_path, reason~)
    PolicyText(text) => PackText(path=display_path, text~)
  }
}

///|
/// Reads the section `workflow` of the committed project configuration files
/// of the workspace root. Reads no local override, user, system or
/// environment setting. A file that is not there gives no setting. A file
/// that the read refuses gives the policy of a configuration that the server
/// cannot read, with one problem that names the file: the server then cannot
/// know if the policy root names a workflow.
async fn read_committed_workflow_policy(
  paths : CommentsPaths,
) -> @core.CommittedWorkflowPolicy noraise {
  let found : Array[(String, String)] = []
  for rel in @core.committed_project_config_files {
    let refused = (reason : String) => {
      @core.CommittedWorkflowPolicy::not_readable(rel, reason)
    }
    guard resolve_candidate_path(paths.root, rel) is Some(target) else {
      return refused("cannot resolve committed configuration path `\{rel}`")
    }
    match
      read_policy_file_checked(
        display_path=rel,
        target,
        paths.root,
        paths.real_root,
      ) {
      PolicyMissing => ()
      PolicyRefused(reason) => return refused(reason)
      PolicyText(content) => found.push((rel, content))
    }
  }
  @core.parse_committed_project_workflow_policy(found[:])
}

///|
/// Reads the workflow files of a workspace (SRV-1): the settings file
/// `.mission-control/workflow.toml`, the section `workflow` of the committed
/// project configuration, each pack file of its key `use`, and the first 64
/// files with the extension `.yaml` of `.mission-control/workflows/` in the
/// order of the names. A file of the folder that the key `use` names is a pack
/// of the policy root only.
async fn read_workspace_workflow_files(
  paths : CommentsPaths,
  listings : Listings,
) -> @core.WorkflowFiles noraise {
  let wf_path = @resource.WorkspacePath(@core.workflow_settings_file) catch {
    _ => abort(".mission-control/workflow.toml is valid")
  }
  let settings_text : String? = match read_document(paths, listings, wf_path) {
    DocumentOf(text, _) => Some(text.as_str())
    NotThere | Outside | Large | Unreadable(_) => None
  }
  let policy = read_committed_workflow_policy(paths)
  // The files of the key `use`, one time each, capped at
  // `max_workflow_pack_files`.
  let policy_targets : Set[String] = Set([])
  let policy_packs : Array[@core.WorkflowPackFile] = []
  let policy_uses : ReadOnlyArray[String] = match policy {
    Loaded(uses~, ..) => uses
    NotReadable(..) => []
  }
  for path in policy_uses {
    if policy_packs.length() >= @core.max_workflow_pack_files {
      break
    }
    match resolve_candidate_path(paths.root, path) {
      Some(target) => {
        let key = target.canonical_key()
        if policy_targets.contains(key) {
          continue
        }
        policy_targets.insert(key)
      }
      None => ()
    }
    policy_packs.push(read_workflow_pack_file(paths, path))
  }
  let workspace_packs : Array[@core.WorkflowPackFile] = []
  let mut folder_file_count : Int32? = None
  match listings.names_of(@core.workflow_packs_folder) {
    Listed(names) => {
      let (selected, count) = @core.workflow_pack_file_names(names[:])
      folder_file_count = count
      for name in selected {
        let display_path = "\{@core.workflow_packs_folder}/\{name}"
        let of_policy = match resolve_candidate_path(paths.root, display_path) {
          Some(target) => policy_targets.contains(target.canonical_key())
          None => false
        }
        if !of_policy {
          workspace_packs.push(read_workflow_pack_file(paths, display_path))
        }
      }
    }
    OutsideRoot | Unlisted => ()
  }
  {
    settings_text,
    policy,
    policy_packs: ReadOnlyArray::from_array(policy_packs),
    workspace_packs: ReadOnlyArray::from_array(workspace_packs),
    folder_file_count,
  }
}

///|
/// Reads the workflow files of a workspace and makes its workflow.
async fn read_workspace_workflow(
  paths : CommentsPaths,
  listings : Listings,
) -> @core.WorkspaceWorkflow noraise {
  @core.WorkspaceWorkflow::of_files(
    read_workspace_workflow_files(paths, listings),
  )
}

///|
/// Builds the `ResourceView` for every bundle document once into a shared
/// per-request map so both the OpenSpec intent adapter and scoring read the
/// exact same view per document (ADP-1, SRV-1).
///
/// The build of the views of a large workspace takes seconds of processor
/// time, and the server has one thread. The function thus gives the event loop
/// a turn after each document, so that the server answers other requests and
/// sends the keep-alive messages of its connections during the build. It
/// holds `view_build_lock` during the build: two requests that build views at
/// the same time would take turns after each document, and each one would
/// finish late. With the lock, the request that came first finishes first.
///
/// The turns are only for this build. The load of the rule plans before it
/// and the steps of the caller after it run without a turn.
async fn App::prebuild_request_views(
  self : App,
  workspace : @app.WorkspaceId,
  loaded : LoadedWorkspaceRulePlans,
) -> Map[String, (@text.DocumentText, @view.ResourceView)] noraise {
  self.view_build_lock.acquire()
  defer self.view_build_lock.release()
  let cache : Map[String, (@text.DocumentText, @view.ResourceView)] = Map([])
  for b_in in loaded.bundles {
    for doc in b_in.bundle.documents() {
      let rel = doc.store_path().to_string()
      if cache.contains(rel) {
        continue
      }
      @async.pause()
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
        @core.live_intent_id_for_path(workspace, rel, designs?=b_in.designs) {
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
        include_openspec=@core.should_include_openspec_classifiers(
          rel,
          bundle=b_in.bundle,
        ),
      )
      let ctx = @core.ViewContext(
        subject~,
        classifiers=extra_cls[:],
        lexicon?=loaded.lexicon,
        caller_facts=caller_facts[:],
        limits=loaded.limits,
        classifier_mode=PlanOrdered,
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
/// Read-only command `read_scorecard`: dispatches through `AnalysisExecutor`.
async fn App::read_scorecard(
  self : App,
  request : @app.ReadScorecardRequest,
) -> @app.ScorecardReply raise Refusal {
  self.analysis_executor().read_scorecard(request)
}
