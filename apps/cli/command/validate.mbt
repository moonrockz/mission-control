///|
/// A target after the shell found what is at its path.
priv enum TargetRef {
  /// A directory: every document at or below it.
  DirTarget(@core.FolderPath)
  /// A Markdown file: one document of its bundle.
  FileTarget(@core.FolderPath)
  /// A document that a JSONL record names, by bundle label and path.
  DocTarget(@okf.BundleLabel, @okf.BundlePath)
  /// A record's document after its label is resolved: its path. Labels can
  /// differ between runs, so the command matches the path.
  StoreDoc(@core.FolderPath)
}

///|
/// A problem that stops the command: a usage problem (exit code 2), or a
/// failure to read what the command needs (exit code 1, and an `error` record).
priv suberror Stop {
  Stop(String)
  Failure(String)
  /// A failure whose message names a path: the message with the text form of
  /// the path, and the message of the `error` record with its JSONL form.
  FailureAt(String, String)
}

///|
/// The outcome of a stop, for a command that writes with `out`.
fn Writer::stop(self : Writer, stop : Stop) -> Outcome {
  match stop {
    Stop(message) => usage_outcome(message)
    Failure(message) => self.fail(message)
    FailureAt(message, record) => self.fail(message, record~)
  }
}

///|
fn usage_outcome(message : String) -> Outcome {
  { lines: [Stderr("mission-control: \{message}")], exit: ExitCode::usage(), }
}

///|
/// One target path: a directory or a file that exists.
async fn path_target(
  host : Host,
  paths : KbPaths,
  text : String,
) -> TargetRef raise Stop {
  let path = paths.resolve(text)
  // A path that is too long exists, but the command cannot open it.
  if paths.paths.over_limit(path) {
    raise Stop(paths.paths.limit_message(path))
  }
  match entry_at(host.store, paths, path) {
    Some(Dir) => DirTarget(path)
    Some(File) => FileTarget(path)
    None => raise Stop("the target '\{text}' does not exist")
  }
}

///|
/// The targets of standard input: a JSONL record that names a document, or a
/// path, on each line.
async fn stdin_targets(
  host : Host,
  paths : KbPaths,
) -> Array[TargetRef] raise Stop {
  let out = []
  let text = (host.read_stdin)() catch {
    e => raise Failure("cannot read standard input: \{@debug.to_string(e)}")
  }
  for i, raw in text.split("\n").collect() {
    let line = raw.trim(chars=" \t\r").to_owned()
    if line == "" {
      continue
    }
    let n = i + 1
    if line.has_prefix("{") {
      let parsed = @output.Line::parse(line) catch {
        e => raise Stop("standard input line \{n}: \{@debug.to_string(e)}")
      }
      match parsed.record().document() {
        Some((label, path)) => out.push(DocTarget(label, path))
        None =>
          raise Stop(
            "standard input line \{n}: the record names no bundle and path",
          )
      }
    } else {
      out.push(path_target(host, paths, line))
    }
  }
  out
}

///|
/// The bundle roots that hold the targets, and the canonical keys of any
/// discovered OpenSpec tree roots.
async fn roots_of(
  host : Host,
  paths : KbPaths,
  targets : Array[TargetRef],
  strays : Array[@okf.StorePath],
) -> (Array[@core.FolderPath], Array[TargetRef], Map[String, Unit]) raise Stop {
  let resolved : Array[TargetRef] = []
  // One folder with two spellings is one root, with the first spelling (OUT-3).
  let roots : Array[@core.FolderPath] = []
  let keys : Map[String, Unit] = Map([])
  let openspec_keys : Map[String, Unit] = Map([])
  let add = (root : @core.FolderPath) => {
    let key = root.canonical_key()
    if !keys.contains(key) {
      keys[key] = ()
      roots.push(root)
    }
  }
  let add_openspec = (root : @core.FolderPath) => {
    openspec_keys[root.canonical_key()] = ()
    add(root)
  }
  for target in targets {
    match target {
      DirTarget(dir) =>
        // A directory inside an OKF bundle belongs to the outermost bundle that
        // holds it; otherwise check if it is `openspec/`, then scan for OKF
        // bundles and a direct child `openspec/` before walking upward to an
        // enclosing `openspec/` root (design KB-1).
        match enclosing_root(host.store, paths, dir) {
          Some(root) => add(root)
          None =>
            if is_openspec_root(host.store, paths, dir) {
              add_openspec(dir)
            } else {
              // The search for bundles needs only the Markdown files. It reads no other
              // file, so it reads no module of an extension that is outside each bundle.
              let under = paths.dir(dir)
              // A target exists, so only the working folder can be missing here;
              // it then holds no bundle, like an empty folder.
              let set = @provider.load_set(host.store, under~, assets=false) catch {
                NotFound(_) => @okf.DocumentSet([])
                e => raise paths.unreadable(e)
              }
              let discovered = @okf.discover(set, under~)
              let found = discovered.bundles()
              if !found.is_empty() {
                strays.append(discovered.strays().iter().collect())
              }
              for bundle in found {
                add(paths.of_dir(bundle.root()))
              }
              let has_child_openspec = match
                (Some(@core.FolderPath::resolve("openspec", dir)) catch {
                  _ => None
                }) {
                Some(child_openspec) =>
                  if is_openspec_root(host.store, paths, child_openspec) {
                    add_openspec(child_openspec)
                    true
                  } else {
                    false
                  }
                None => false
              }
              if found.length() == 0 && !has_child_openspec {
                match enclosing_openspec_root(host.store, paths, dir) {
                  Some(root) => add_openspec(root)
                  None =>
                    raise Stop(
                      "no OKF bundle is at or above '\{paths.shown(dir)}'",
                    )
                }
              }
            }
        }
      FileTarget(file) => {
        let parent = file.parent().unwrap_or(file)
        match enclosing_root(host.store, paths, parent) {
          Some(root) => add(root)
          None =>
            match enclosing_openspec_root(host.store, paths, parent) {
              Some(root) => add_openspec(root)
              None => raise Stop("no OKF bundle holds '\{paths.shown(file)}'")
            }
        }
      }
      DocTarget(label, path) => {
        // A label is the root relative to the working folder, or from the root
        // of the machine when the run that wrote it had a bundle outside the
        // working folder (OUT-2).
        let text = label.to_string()
        let (near, far) = paths.paths.label_folders(text)
        let is_root = async fn(folder : @core.FolderPath) -> Bool noraise {
          is_bundle_folder(host.store, paths, folder) ||
          is_openspec_root(host.store, paths, folder)
        }
        let root = match far {
          Some(far) if text != "." =>
            if !is_root(near) && is_root(far) {
              far
            } else {
              near
            }
          _ => near
        }
        if is_openspec_root(host.store, paths, root) {
          add_openspec(root)
        } else {
          add(root)
        }
        // A bundle path is relative to the bundle root.
        let file = paths.dir(root).resolve(path)
        resolved.push(StoreDoc(paths.of_file(file)))
        continue
      }
      StoreDoc(_) => ()
    }
    resolved.push(target)
  }
  // A root inside another root is part of the outer bundle.
  let outer = roots.filter(r => {
    !roots.iter().any(o => !o.same_folder(r) && o.contains(r))
  })
  (outer, resolved, openspec_keys)
}

///|
/// The files of every root, each one time.
async fn load_roots(
  host : Host,
  paths : KbPaths,
  roots : Array[@core.FolderPath],
) -> @okf.DocumentSet raise Stop {
  let entries : Array[@okf.FileEntry] = []
  let seen : Map[@okf.StorePath, Unit] = Map([])
  for root in roots {
    let under = paths.dir(root)
    let set = @provider.load_set(host.store, under~, assets=true) catch {
      e => raise paths.unreadable(e)
    }
    for entry in set.entries() {
      if !seen.contains(entry.path) {
        seen[entry.path] = ()
        entries.push(entry)
      }
    }
  }
  @okf.DocumentSet(entries)
}

///|
/// The folder that relative pack paths of the configuration start from: the
/// project root of the file that set `kb.use`.
fn config_base(config : @config.Config, paths : KbPaths) -> @core.FolderPath {
  let working = paths.working()
  let path = @config.KeyPath::parse("kb.use") catch { _ => return working }
  match config.origins(path) {
    [] => working
    list =>
      match list[list.length() - 1].location {
        Some(file) => base_of_config_file(paths.paths, file).unwrap_or(working)
        None => working
      }
  }
}

///|
/// The OpenSpec profile, with the EARS lexicon of the first loaded bundle that
/// has an `ears.yaml`.
fn openspec_profile(
  set : @okf.DocumentSet,
  paths : KbPaths,
  roots : Array[@core.FolderPath],
) -> @openspec.OpenSpecProfile {
  for root in roots {
    let dir = paths.dir(root) catch { _ => continue }
    guard store_file(dir, "ears.yaml") is Some(lexicon) else { continue }
    if set.contains(lexicon) {
      return @openspec.OpenSpecProfile::of_tree(set, dir)
    }
  }
  @openspec.OpenSpecProfile::OpenSpecProfile()
}

///|
fn is_rego_path(path : @core.FolderPath) -> Bool {
  path.name().has_suffix(".rego")
}

///|
fn host_core_platform(host : Host) -> @core.Platform {
  match host.platform {
    Some(Windows) => Windows
    Some(MacOs) => MacOs
    Some(Linux) | None => Linux
  }
}

///|
/// The path of the configuration files for a path of the machine.
fn tree_path(host : Host, path : @core.FolderPath) -> @config.FileTreePath? {
  match host.platform {
    Some(platform) =>
      Some(@config.FileTreePath::from_native(path.to_string(), platform)) catch {
        _ => None
      }
    None =>
      Some(@config.FileTreePath::parse(path.to_string())) catch {
        _ => None
      }
  }
}

///|
/// The style of the paths of the platform for the checks of a policy file.
fn path_style(paths : KbPaths) -> @packs.PolicyPathStyle {
  match paths.paths.platform() {
    Windows => Windows
    Linux | MacOs => Posix
  }
}

///|
/// Probes and checks a policy file (rule pack or standalone Rego policy) in the
/// CLI before reading its content. When `required_root` is set, strictly
/// canonicalizes both paths and verifies containment BEFORE calling
/// `host.config_files.probe`, failing closed if canonicalization fails so
/// out-of-root symlink targets are never opened.
/// Returns `Ok(probed_size)` when allowed (`None` if the backend cannot probe).
async fn check_cli_policy_file_size(
  host : Host,
  paths : KbPaths,
  display_path : String,
  file : @core.FolderPath,
  required_root : @core.FolderPath?,
  fallback_size? : Int64,
) -> Result[Int64?, String] noraise {
  let style = path_style(paths)
  let (real_path, root_real) : (@core.FolderPath, String?) = match
    required_root {
    Some(root) => {
      guard (host.real_folder_strict)(root) is Some(resolved_root) else {
        return Err(
          "refused policy file `\{display_path}`: cannot resolve real path of root `\{paths.form(root)}`",
        )
      }
      let root_real_str = resolved_root.to_string()
      guard (host.real_folder_strict)(file) is Some(resolved_target) else {
        return Err("cannot resolve real path of policy file `\{display_path}`")
      }
      // Check containment BEFORE probing/opening the file so out-of-root
      // symlink targets are never opened.
      if !@packs.policy_path_contained_in(
          resolved_target.to_string(),
          root_real_str,
          style=Some(style),
        ) {
        return Err(
          @packs.PolicyFileError::OutsideRoot(
            path=display_path,
            // The root as the project names it: its real path is a path of the host.
            root=paths.form(root),
          ).message(),
        )
      }
      (resolved_target, Some(root_real_str))
    }
    None => ((host.real_folder)(file), None)
  }
  let probe_target = if root_real is Some(_) { real_path } else { file }
  let probed = match tree_path(host, probe_target) {
    Some(path) => host.config_files.probe(path)
    None => None
  }
  let (kind, size, probed_size) : (@packs.PolicyFileKind, Int64, Int64?) = match
    probed {
    Some((k, sz)) => (k, sz, Some(sz))
    None => {
      let is_dir = match (Some(paths.dir(file)) catch { _ => None }) {
        Some(dir) => (Some(host.store.list(dir)) catch { _ => None }) is Some(_)
        None => false
      }
      (
        if is_dir {
          Directory
        } else {
          Regular
        },
        fallback_size.unwrap_or(0L),
        None,
      )
    }
  }
  match
    @packs.check_policy_file(
      display_path~,
      real_path=real_path.to_string(),
      required_root=root_real,
      kind~,
      size~,
      style=Some(style),
    ) {
    Ok(_) => Ok(probed_size)
    Err(e) => Err(e.message())
  }
}

///|
/// Returns `Some(config_base)` when `kb.use` came from a committed project
/// configuration file (`Workspace`, `Member`, or `Legacy`), and `None` when it
/// came from system, user/global, local override, explicit, or environment
/// sources.
fn config_use_required_root(
  config : @config.Config,
  base : @core.FolderPath,
) -> @core.FolderPath? {
  let path = @config.KeyPath::parse("kb.use") catch { _ => return None }
  match config.origins(path) {
    [] => None
    list =>
      match list[list.length() - 1].kind {
        File(Workspace | Member | Legacy) => Some(base)
        _ => None
      }
  }
}

///|
/// A rule source specification prior to `ADMIT-1` admission-limited loading.
priv enum CliSourceSpec {
  BuiltinSource(@packs.RuleSource)
  /// The product profile. Its rules need the types that the workspace of the
  /// bundle declares.
  ProductSource
  /// The planning profile. Its rules need the declared types, and the bundles
  /// and mounts of the workspace of the bundle.
  PlanningSource
  FileSource(
    origin~ : @packs.PackOrigin,
    file~ : @core.FolderPath,
    raw_text~ : String,
    kind~ : @packs.CandidateSourceKind,
    strict_file~ : Bool,
    required_root~ : @core.FolderPath?,
  )
}

///|
/// The specification of a pack file. Its origin names the file in the form of
/// the output of the run.
fn file_source(
  paths : KbPaths,
  file : @core.FolderPath,
  raw_text : String,
  strict_file~ : Bool,
  required_root~ : @core.FolderPath?,
) -> CliSourceSpec raise Stop {
  let origin = @packs.PackOrigin(paths.form(file)) catch {
    _ => raise Stop("the rule pack path is empty")
  }
  let kind : @packs.CandidateSourceKind = if is_rego_path(file) {
    StandaloneRego
  } else {
    YamlPack
  }
  FileSource(origin~, file~, raw_text~, kind~, strict_file~, required_root~)
}

///|
/// The specification of a rule source. A pack path of the command line is
/// relative to the working folder, and a pack path of a file is relative to
/// `base`.
fn cli_source_spec(
  paths : KbPaths,
  source : @request.RuleSourceRef,
  base : @core.FolderPath,
  openspec : @openspec.OpenSpecProfile,
  strict_file~ : Bool,
  required_root~ : @core.FolderPath? = None,
  on_command_line~ : Bool = false,
) -> CliSourceSpec raise Stop {
  match source {
    Builtin(OpenSpec) => BuiltinSource(ProfileSource(openspec))
    Builtin(Product) => ProductSource
    Builtin(Planning) => PlanningSource
    BuiltinRuleSet(OpenSpecQuality) =>
      BuiltinSource(
        ProfileSource(@openspec.OpenSpecQualityProfile(profile=openspec)),
      )
    PackPath(text) => {
      let file = if on_command_line {
        paths.resolve(text)
      } else {
        paths.in_file(text, base)
      }
      file_source(paths, file, text, strict_file~, required_root~)
    }
  }
}

///|
fn zero_byte_size() -> @packs.SourceByteSize {
  @packs.SourceByteSize(0L) catch {
    _ => abort("0 is a valid SourceByteSize")
  }
}

///|
fn byte_size_of(n : Int64) -> @packs.SourceByteSize {
  @packs.SourceByteSize(if n < 0L { 0L } else { n }) catch {
    _ => abort("non-negative byte size")
  }
}

///|
/// Probes containment, file kind, and `ADMIT-1` pre-read limits for one file
/// source, reading its text ONLY when slot < 256 and probed size <= 262,144.
async fn prepare_cli_candidate(
  host : Host,
  paths : KbPaths,
  origin : @packs.PackOrigin,
  file : @core.FolderPath,
  raw_text : String,
  kind : @packs.CandidateSourceKind,
  strict_file : Bool,
  required_root : @core.FolderPath?,
  slot_index : Int32,
) -> @packs.CandidateSource raise Stop {
  if slot_index >= @packs.admission_max_sources {
    return @packs.CandidateSource(origin~, kind~, size=zero_byte_size(), read_text=() => {
      Err("source slot limit exceeded")
    })
  }
  let shown = origin.to_string()
  let probed_size = match
    check_cli_policy_file_size(host, paths, shown, file, required_root) {
    Err(why) =>
      if strict_file {
        raise Stop(why)
      } else {
        return @packs.CandidateSource(origin~, kind~, size=zero_byte_size(), read_text=() => {
          Err(why)
        })
      }
    Ok(sz) => sz
  }
  if probed_size is Some(sz) && sz > @packs.admission_max_source_bytes {
    return @packs.CandidateSource(origin~, kind~, size=byte_size_of(sz), read_text=() => {
      Err("source exceeds admission size limit")
    })
  }
  let store_path = paths.file(file)
  let read : Result[String, String] = Ok(host.store.read_text(store_path)) catch {
    e => Err(paths.read_failure(e))
  }
  match read {
    Err(why) =>
      if strict_file {
        let desc = if kind is StandaloneRego {
          "rule pack or Rego policy file"
        } else {
          "rule pack file"
        }
        raise Stop("'\{raw_text}' is not a built-in profile and not a \{desc}")
      } else {
        @packs.CandidateSource(origin~, kind~, size=zero_byte_size(), read_text=() => {
          Err(why)
        })
      }
    Ok(src) => {
      let actual_bytes = @utf8.encode(src).length().to_int64()
      if actual_bytes > @packs.max_policy_file_bytes {
        let why = @packs.PolicyFileError::TooLarge(
          path=shown,
          size=actual_bytes,
          limit=@packs.max_policy_file_bytes,
        ).message()
        if strict_file {
          raise Stop(why)
        } else {
          return @packs.CandidateSource(
            origin~,
            kind~,
            size=byte_size_of(actual_bytes),
            read_text=() => Err(why),
          )
        }
      }
      match
        check_cli_policy_file_size(
          host,
          paths,
          shown,
          file,
          required_root,
          fallback_size=actual_bytes,
        ) {
        Err(why) =>
          if strict_file {
            raise Stop(why)
          } else {
            @packs.CandidateSource(origin~, kind~, size=zero_byte_size(), read_text=() => {
              Err(why)
            })
          }
        Ok(_) =>
          @packs.CandidateSource(
            origin~,
            kind~,
            size=byte_size_of(actual_bytes),
            read_text=() => Ok(src),
          )
      }
    }
  }
}

///|
/// The specifications of one layer with each pack file one time: two spellings
/// of one file, such as `rules/n.yaml` and `RULES/N.YAML` on Windows, name one
/// pack (OUT-3), as in `kb rules check`.
fn distinct_files(specs : Array[CliSourceSpec]) -> Array[CliSourceSpec] {
  let seen : Map[String, Unit] = Map([])
  specs.filter(spec => {
    guard spec is FileSource(file~, ..) else { return true }
    let key = file.canonical_key()
    if seen.contains(key) {
      false
    } else {
      seen[key] = ()
      true
    }
  })
}

///|
/// Loads rule sources for one plan in strict `ADMIT-1` order:
/// `PolicyRoot`, then `BundleLayer`, then `CommandLine`.
async fn load_cli_plan_sources(
  host : Host,
  paths : KbPaths,
  root_specs : Array[CliSourceSpec],
  bundle_label : @okf.BundleLabel,
  bundle_specs : Array[CliSourceSpec],
  cli_specs : Array[CliSourceSpec],
  types : @types.TypeIndex,
  planning : @planning.PlanningWorkspace?,
) -> (
  Array[@packs.RuleSource],
  Array[@packs.RuleSource],
  Array[@packs.RuleSource],
) raise Stop {
  let root_specs = distinct_files(root_specs)
  let bundle_specs = distinct_files(bundle_specs)
  let cli_specs = distinct_files(cli_specs)
  let mut slot = 0
  let root_cands : Array[@packs.CandidateSource] = []
  for spec in root_specs {
    if spec
      is FileSource(
        origin~,
        file~,
        raw_text~,
        kind~,
        strict_file~,
        required_root~,
      ) {
      root_cands.push(
        prepare_cli_candidate(
          host, paths, origin, file, raw_text, kind, strict_file, required_root,
          slot,
        ),
      )
      slot += 1
    }
  }
  let bundle_cands : Array[@packs.CandidateSource] = []
  for spec in bundle_specs {
    if spec
      is FileSource(
        origin~,
        file~,
        raw_text~,
        kind~,
        strict_file~,
        required_root~,
      ) {
      bundle_cands.push(
        prepare_cli_candidate(
          host, paths, origin, file, raw_text, kind, strict_file, required_root,
          slot,
        ),
      )
      slot += 1
    }
  }
  let cli_cands : Array[@packs.CandidateSource] = []
  for spec in cli_specs {
    if spec
      is FileSource(
        origin~,
        file~,
        raw_text~,
        kind~,
        strict_file~,
        required_root~,
      ) {
      cli_cands.push(
        prepare_cli_candidate(
          host, paths, origin, file, raw_text, kind, strict_file, required_root,
          slot,
        ),
      )
      slot += 1
    }
  }
  let candidates = @packs.PlanSourceCandidates(
    root=ReadOnlyArray::from_array(root_cands[:]),
    bundles=[(bundle_label, ReadOnlyArray::from_array(bundle_cands[:]))],
    command_line=ReadOnlyArray::from_array(cli_cands[:]),
  )
  let loaded = @packs.load_plan_rule_sources(candidates)

  let root_loaded : Array[@packs.RuleSource] = []
  let bundle_loaded : Array[@packs.RuleSource] = []
  let cli_loaded : Array[@packs.RuleSource] = []

  // Rebuild each layer's file-backed outcomes in exact per-slot order from
  // `loaded.entries` without matching origin strings across queues.
  let root_files : Array[@packs.RuleSource] = []
  let bundle_files : Array[@packs.RuleSource] = []
  let cli_files : Array[@packs.RuleSource] = []
  for entry in loaded.entries {
    let (layer, src) = match entry {
      Admitted(a) => (a.layer, a.compiled)
      Refused(r) => (r.layer, r.to_rule_source())
    }
    match layer {
      PolicyRoot => root_files.push(src)
      BundleLayer(_) => bundle_files.push(src)
      CommandLine => cli_files.push(src)
    }
  }

  let interleave = (
    specs : Array[CliSourceSpec],
    files : Array[@packs.RuleSource],
    dest : Array[@packs.RuleSource],
  ) => {
    let mut fi = 0
    for spec in specs {
      match spec {
        BuiltinSource(rs) => dest.push(rs)
        ProductSource =>
          dest.push(
            ProfileSource(@product.ProductProfile::ProductProfile(types~)),
          )
        PlanningSource =>
          dest.push(
            ProfileSource(
              @planning.PlanningProfile::PlanningProfile(
                types~,
                workspace?=planning,
              ),
            ),
          )
        FileSource(..) => {
          dest.push(files[fi])
          fi += 1
        }
      }
    }
  }
  interleave(root_specs, root_files, root_loaded)
  interleave(bundle_specs, bundle_files, bundle_loaded)
  interleave(cli_specs, cli_files, cli_loaded)
  (root_loaded, bundle_loaded, cli_loaded)
}

///|
/// The rule that reports configuration and bundle settings that the command
/// does not use. The file of a setting has the form of the output (OUT-1).
fn config_invalid(
  paths : KbPaths,
  problems : Array[@settings.SettingProblem],
) -> @knowledge.RuleSet {
  let issues = problems.map(p => {
    let place = match p.origin {
      Some(o) => "\{paths.origin(o, path => paths.form(path))}: "
      None => ""
    }
    @knowledge.Issue::config(place + p.message)
  })
  let name = @knowledge.RuleName::RuleName("config-invalid") catch {
    _ => panic()
  }
  @knowledge.RuleSet("config", [
    @knowledge.Rule::Rule(name, Warning, _ => issues),
  ])
}

///|
/// The rule that reports the type declarations with a problem.
fn declared_type_invalid(
  problems : ReadOnlyArray[String],
) -> @knowledge.RuleSet {
  let name = @knowledge.RuleName::RuleName("declared-type-invalid") catch {
    _ => panic()
  }
  let issues = problems
    .iter()
    .map(problem => @knowledge.Issue::config(problem))
    .collect()
  @knowledge.RuleSet("types", [
    @knowledge.Rule::Rule(name, Warning, _ => issues),
  ])
}

///|
/// The conformance rule set for the OKF version of a bundle.
fn conformance_of(bundle : @okf.Bundle) -> @knowledge.RuleSet {
  match bundle.okf_version() {
    Some(V03) => @knowledge.okf_v03_conformance()
    _ => @knowledge.okf_v02_conformance()
  }
}

///|
/// The subject of a finding as the output names it.
fn subject_of(
  paths : KbPaths,
  subject : @knowledge.FindingSubject,
) -> @output.Subject {
  match subject {
    InBundle(label, path) => Document(label, path)
    // A record names the path of a stray file in the JSONL form (OUT-1).
    Stray(path) => {
      let written = paths.paths.written(paths.of_file(path))
      Stray(@okf.StorePath(written)) catch {
        _ => Stray(path)
      }
    }
    ProfileSubject(name) => Profile(name)
    PackSubject(path) => Pack(path)
    ConfigSubject => Config
  }
}

///|
fn finding_text(
  knowledge : @okf.Knowledge,
  paths : KbPaths,
  f : @knowledge.Finding,
) -> String {
  let place = match f.subject {
    InBundle(label, path) => {
      let file = match
        knowledge.bundles().iter().find_first(b => b.label() == label) {
        Some(b) => paths.shown(paths.of_file(b.store_path_of(path)))
        None => "\{label}:\{path}"
      }
      match f.line {
        Some(line) => "\{file}:\{line}"
        None => file
      }
    }
    Stray(path) => paths.shown(paths.of_file(path))
    ProfileSubject(name) => "profile \{name}"
    PackSubject(path) =>
      match f.line {
        Some(line) => "\{path}:\{line}"
        None => path
      }
    ConfigSubject => "configuration"
  }
  let hint = match f.hint {
    Some(h) if h.contains("\n") => "\n\{h}"
    Some(h) => " (\{h})"
    None => ""
  }
  "\{place}: \{f.severity.to_string()} \{f.rule}: \{f.message}\{hint}"
}

///|
/// The inputs of the rules after the configuration, the targets and the
/// bundles are read.
priv struct Loaded {
  /// The merged configuration that gave `config_settings`.
  config : @config.Config
  config_settings : @settings.KbSettings
  config_base : @core.FolderPath
  config_use_required_root : @core.FolderPath?
  problems : Array[@settings.SettingProblem]
  knowledge : @okf.Knowledge
  set : @okf.DocumentSet
  roots : Array[@core.FolderPath]
  targets : Array[TargetRef]
  strays : Array[@okf.StorePath]
  auto_openspec : Bool
}

///|
/// Reads the configuration, the targets and their bundles.
async fn load_inputs(
  host : Host,
  paths : KbPaths,
  request : @request.ValidateRequest,
) -> Loaded raise Stop {
  let sources : Map[String, String] = Map([])
  let config = @settings.load_config(
    host.config_files,
    host.search_place().all_files(),
    on_file=(file, text) => sources[file] = text,
  ) catch {
    e => raise Failure("cannot read the configuration: \{e.message()}")
  }
  let (decoded, problems) = kb_settings(host, config)
  let files = config
    .reports()
    .iter()
    .filter_map(report => {
      if report.status is Loaded &&
        report.path is Some(file) &&
        sources.get(file) is Some(text) {
        Some((file, text))
      } else {
        None
      }
    })
    .collect()
  let config_settings = @core.recover_rule_scopes(
    decoded,
    problems[:],
    files[:],
  )
  let working = paths.working()
  let targets = match request.targets {
    CurrentDir => [DirTarget(working)]
    Paths(texts) => {
      let out = []
      for text in texts {
        out.push(path_target(host, paths, text.to_string()))
      }
      out
    }
    Stdin => stdin_targets(host, paths)
  }
  let uses_openspec = config_settings.uses
    .iter()
    .any(u => u is Builtin(OpenSpec)) ||
    request.rules.uses.iter().any(u => u is Builtin(OpenSpec))
  let strays = []
  let (roots, targets, openspec_keys) = roots_of(host, paths, targets, strays)
  let auto_openspec = !uses_openspec &&
    roots.iter().any(root => openspec_keys.contains(root.canonical_key()))
  let set = load_roots(host, paths, roots)
  // Labels are relative to the working folder when every bundle is at or below
  // it, and else each label is from the root of the machine (OUT-2).
  let all_below = roots.iter().all(root => working.contains(root))
  let openspec = openspec_profile(set, paths, roots)
  let bundles = []
  for root in roots {
    let text = if all_below {
      paths.paths.label(root)
    } else {
      paths.paths.absolute_label(root)
    }
    let label = @okf.BundleLabel::BundleLabel(text) catch {
      _ => raise Stop("cannot name the bundle at '\{paths.shown(root)}'")
    }
    let dir = paths.dir(root)
    // A profile changes how documents load (derived metadata, assets), so a
    // bundle that turns one on in its own settings loads with it — unless its
    // root index.md exceeds the 2 MiB policy-file limit.
    let plain = @okf.load_bundle(set, root=dir, label~)
    let index_over_limit = match plain.root_index() {
      Some(idx) =>
        @utf8.encode(idx.text()).length().to_int64() >
        @packs.max_policy_file_bytes
      None => false
    }
    let own_openspec = if index_over_limit {
      false
    } else {
      @settings.KbSettings::of_bundle(plain).0.uses
      .iter()
      .any(u => u is Builtin(OpenSpec))
    }
    let root_is_openspec = openspec_keys.contains(root.canonical_key())
    bundles.push(
      if uses_openspec || own_openspec || root_is_openspec {
        @knowledge.load_bundle(set, root=dir, label~, profiles=[openspec])
      } else {
        plain
      },
    )
  }
  let knowledge = @okf.Knowledge(bundles)
  let base = config_base(config, paths)
  {
    config,
    config_settings,
    config_base: base,
    config_use_required_root: config_use_required_root(config, base),
    problems,
    knowledge,
    set,
    roots,
    targets,
    strays,
    auto_openspec,
  }
}

///|
/// The documents that the targets name. A path target names a document of the
/// same folder or file, which on Windows ignores the case of letters (OUT-3).
fn target_keys(
  loaded : Loaded,
  paths : KbPaths,
) -> (Array[@okf.DocKey], Array[@okf.StorePath]) {
  let keys : Array[@okf.DocKey] = []
  let missing : Array[@okf.StorePath] = []
  let add = (key : @okf.DocKey) => if !keys.contains(key) { keys.push(key) }
  let path_of = (document : @okf.Document) => {
    paths.of_file(document.store_path())
  }
  for target in loaded.targets {
    match target {
      DirTarget(dir) =>
        for pair in loaded.knowledge.documents() {
          if dir.contains(path_of(pair.1)) {
            add(@okf.DocKey::of(pair.0, pair.1))
          }
        }
      FileTarget(file) =>
        for pair in loaded.knowledge.documents() {
          if file.same_folder(path_of(pair.1)) {
            add(@okf.DocKey::of(pair.0, pair.1))
          }
        }
      StoreDoc(file) => {
        let found = loaded.knowledge
          .documents()
          .iter()
          .find_first(pair => file.same_folder(path_of(pair.1)))
        match found {
          Some(pair) => add(@okf.DocKey::of(pair.0, pair.1))
          None =>
            match (Some(paths.file(file)) catch { _ => None }) {
              Some(path) => missing.push(path)
              None => ()
            }
        }
      }
      DocTarget(label, path) =>
        match loaded.knowledge.document({ bundle: label, path, }) {
          Some(_) => add({ bundle: label, path, })
          None =>
            match
              loaded.knowledge
              .bundles()
              .iter()
              .find_first(b => b.label() == label) {
              Some(b) => missing.push(b.store_path_of(path))
              None => ()
            }
        }
    }
  }
  (keys, missing)
}

///|
/// The inputs and the rule plans of `kb validate` and of the commands that
/// show its rules.
priv struct Prepared {
  /// The paths of the run.
  paths : KbPaths
  loaded : Loaded
  stray_report : @knowledge.Report?
  /// The bundles that share a plan, and the plan.
  groups : Array[(Array[@okf.Bundle], @packs.RulePlan)]
  problems : Array[@settings.SettingProblem]
  /// What the command tells the user about the permit, when a rule plan uses an extension.
  extension_warnings : ReadOnlyArray[@settings.SettingProblem]
  /// The type declarations of the workspace that have no effect or no clear
  /// meaning, each with its files.
  type_problems : ReadOnlyArray[String]
}

///|
/// The types that the files below one folder declare.
priv struct DeclaredTypes {
  /// The key of the workspace root, or of the bundle root when the bundle is in
  /// no workspace.
  root : String
  /// The folder of the workspace. `None` when the bundle is in no workspace.
  folder : @core.FolderPath?
  types : @types.TypeIndex
  /// The bundles and mounts of the workspace, when the command read them for
  /// the planning rules.
  mut planning : @planning.PlanningWorkspace?
}

///|
/// The declared types for a bundle. `known` has the types that this run already
/// read, so the command reads each workspace one time.
async fn declared_types_of(
  host : Host,
  bundle_root : @core.FolderPath,
  known : Array[DeclaredTypes],
) -> DeclaredTypes noraise {
  let workspace = host.ask(@core.find_workspace_root(bundle_root))
  let root = workspace.unwrap_or(bundle_root).canonical_key()
  if known.iter().find_first(item => item.root == root) is Some(item) {
    return item
  }
  let types = match workspace {
    Some(folder) => host.ask(@core.load_root_types(folder, host.host_env()))
    None => host.ask(@core.load_bundle_types(bundle_root))
  }
  let found : DeclaredTypes = {
    root,
    folder: workspace,
    types,
    planning: None,
  }
  known.push(found)
  found
}

///|
/// The bundles and mounts in which the planning rules look for the target of a
/// link and for a repeated identifier, as the server does. The command reads
/// them one time for each workspace. `None` for a bundle that is in no
/// workspace: the rules then look in the bundles of the run.
async fn DeclaredTypes::planning_workspace(
  self : DeclaredTypes,
  host : Host,
  paths : KbPaths,
  roots : Array[@core.FolderPath],
) -> @planning.PlanningWorkspace? noraise {
  if self.planning is None && self.folder is Some(folder) {
    let found = host.ask(
      @core.load_root_planning_workspace(
        folder,
        host.host_env(),
        types=self.types,
        run_dir=path => Some(paths.dir(path)) catch { _ => None },
        in_run=path => roots.iter().any(root => root.same_folder(path)),
      ),
    )
    self.planning = Some(found)
  }
  self.planning
}

///|
/// The report for the name `planning` in `kb.use` when a file is at the path
/// `planning` in the folder: an earlier version read this file as a rule pack.
async fn planning_name_problem(
  host : Host,
  folder : @core.FolderPath,
  key~ : String,
  origin~ : String?,
) -> @settings.SettingProblem? noraise {
  let path = folder.child(@request.BuiltinProfile::Planning.name())
  let looked = host.ask(@core.Inquiry::Look(path, seen => Done(seen)))
  if looked is File {
    Some({ key, origin, message: @packs.planning_name_message(), })
  } else {
    None
  }
}

///|
/// The bundles that share a rule plan, with the loaded rule sources of each layer. The
/// group grows while the command reads the bundles, and the merge comes after the last one.
priv struct PlanDraft {
  bundles : Array[@okf.Bundle]
  /// The key of the workspace of these bundles.
  root : String
  /// The types that the workspace of these bundles declares.
  types : @types.TypeIndex
  own : @settings.KbSettings
  root_sources : Array[@packs.RuleSource]
  sources : Array[@packs.RuleSource]
  cli_sources : Array[@packs.RuleSource]
}

///|
/// The extensions that the rule sources of the draft name, with the rule layer of each.
fn PlanDraft::extension_uses(self : PlanDraft) -> Array[@packs.ExtensionUse] {
  let uses = @packs.extension_uses_of(self.root_sources, PolicyRoot)
  uses.append(
    @packs.extension_uses_of(self.sources, BundleLayer(self.bundles[0].label())),
  )
  uses.append(@packs.extension_uses_of(self.cli_sources, CommandLine))
  uses
}

///|
/// One draft for each bundle when the rule plan of the draft uses an extension, and the
/// draft itself when it has no use. `uses` are the uses of that rule plan. A rule plan has
/// one call port for each extension and rule layer, and a guest can keep state between its
/// calls. The server makes one rule plan for each bundle, so the command does the same
/// here, and the two programs give the same findings for one workspace.
fn PlanDraft::for_each_call_port(
  self : PlanDraft,
  uses : ArrayView[@packs.ExtensionUse],
) -> Array[PlanDraft] {
  if self.bundles.length() < 2 || uses.is_empty() {
    return [self]
  }
  self.bundles.map(bundle => { ..self, bundles: [bundle], })
}

///|
/// The folder that holds an OpenSpec bundle root, or `None` when the root is
/// not an OpenSpec bundle.
fn openspec_parent_folder(root : @core.FolderPath) -> @core.FolderPath? {
  if root.name() == "openspec" {
    root.parent()
  } else {
    None
  }
}

///|
/// Builds the built-in `member-of` containment fact for documents of a live
/// OpenSpec change in `kb validate`, using the canonicalized workspace IDs
/// resolved via `host.real_folder` (matching the server on macOS symlinks and
/// Windows drive paths, CONT-1).
fn cli_containment_caller_facts(
  workspace_by_bundle_root : Map[String, @app.WorkspaceId],
) -> (@okf.Bundle, @okf.Document) -> ReadOnlyArray[
  (@view.Fact, @view.FactOrigin),
] {
  (bundle, doc) => {
    let root_str = bundle.root().to_string()
    guard workspace_by_bundle_root.get(root_str) is Some(ws_id) else {
      return []
    }
    let rel = "openspec" + doc.path().to_string()
    match @core.live_intent_id_for_path(ws_id, rel) {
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
}

///|
async fn prepare(
  host : Host,
  request : @request.ValidateRequest,
) -> Prepared raise Stop {
  let paths = kb_paths(host, request.format)
  let loaded = load_inputs(host, paths, request)
  let knowledge = loaded.knowledge
  let openspec = openspec_profile(loaded.set, paths, loaded.roots)
  let workspace_by_bundle_root : Map[String, @app.WorkspaceId] = Map([])
  for bundle in knowledge.bundles() {
    let root_str = bundle.root().to_string()
    if !workspace_by_bundle_root.contains(root_str) {
      if openspec_parent_folder(paths.of_dir(bundle.root()))
        is Some(parent_folder) {
        let resolved = (host.real_folder)(parent_folder)
        workspace_by_bundle_root[root_str] = @core.workspace_id_of(resolved)
      }
    }
  }
  let caller_facts = cli_containment_caller_facts(workspace_by_bundle_root)
  // Determine whether `kb.use` came from a committed project file (which
  // requires workspace-root containment) or from user/system/local override.
  let root_use_required_root = loaded.config_use_required_root
  // Prepare source specs without reading or compiling yet; `load_cli_plan_sources`
  // evaluates PolicyRoot -> BundleLayer -> CommandLine in strict ADMIT-1 order.
  let root_specs : Array[CliSourceSpec] = []
  for source in loaded.config_settings.uses {
    root_specs.push(
      cli_source_spec(
        paths,
        source,
        loaded.config_base,
        openspec,
        strict_file=false,
        required_root=root_use_required_root,
      ),
    )
  }
  if loaded.auto_openspec {
    root_specs.push(
      cli_source_spec(
        paths,
        Builtin(OpenSpec),
        loaded.config_base,
        openspec,
        strict_file=false,
        required_root=root_use_required_root,
      ),
    )
  }
  let cli_specs : Array[CliSourceSpec] = []
  for source in request.rules.uses {
    cli_specs.push(
      cli_source_spec(
        paths,
        source,
        paths.working(),
        openspec,
        strict_file=true,
        on_command_line=true,
      ),
    )
  }
  let uses_planning = (specs : Array[CliSourceSpec]) => {
    specs.iter().any(spec => spec is PlanningSource)
  }
  let problems = loaded.problems.copy()
  if uses_planning(root_specs) {
    let origin = loaded.config_settings.origins
      .iter()
      .filter_map(entry => {
        match entry {
          ("kb.use", Setting(file~, ..)) => Some(file)
          _ => None
        }
      })
      .head()
    if planning_name_problem(host, loaded.config_base, key="kb.use", origin~)
      is Some(problem) {
      problems.push(problem)
    }
  }
  // Group the bundles: bundles without their own settings and with the same
  // OKF version share one plan; a bundle with settings has its own.
  // The planning rules of a plan look in the workspace of its bundles.
  let shared_planning = uses_planning(root_specs) || uses_planning(cli_specs)
  let drafts : Array[PlanDraft] = []
  let declared_types : Array[DeclaredTypes] = []
  for bundle in knowledge.bundles() {
    let index_too_large = match bundle.root_index() {
      Some(index) => {
        let size = @utf8.encode(index.text()).length().to_int64()
        if size > @packs.max_policy_file_bytes {
          let shown = paths.form(paths.of_file(index.store_path()))
          problems.push({
            key: @settings.bundle_key,
            origin: Some(shown),
            message: "file size \{size} bytes exceeds the limit of 2 MiB; bundle layer ignored",
          })
          true
        } else {
          false
        }
      }
      None => false
    }
    let (own, bundle_problems) = if index_too_large {
      (@settings.KbSettings::empty(), [])
    } else {
      @settings.KbSettings::of_bundle(bundle)
    }
    problems.append(bundle_problems)
    let base = paths.of_dir(bundle.root())
    let declared = declared_types_of(host, base, declared_types)
    let types = declared.types
    let shared = own.is_empty()
    if shared {
      let same = drafts
        .iter()
        .find_first(draft => {
          draft.types == types &&
          (draft.root == declared.root || !shared_planning) &&
          draft.bundles[0].okf_version() == bundle.okf_version() &&
          @settings.KbSettings::of_bundle(draft.bundles[0]).0.is_empty()
        })
      if same is Some(draft) {
        draft.bundles.push(bundle)
        continue
      }
    }
    let bundle_specs : Array[CliSourceSpec] = []
    for source in own.uses {
      // A bundle pack path is relative to the bundle root and stays inside it.
      let spec = match source {
        PackPath(text) => {
          let pack = @settings.bundle_pack_path(bundle, text) catch {
            _ => {
              problems.push({
                key: @settings.bundle_key + ".use",
                origin: Some(bundle.label().to_string()),
                message: "`\{text}` leaves the bundle",
              })
              continue
            }
          }
          file_source(
            paths,
            paths.of_file(pack),
            text,
            strict_file=false,
            required_root=Some(base),
          )
        }
        Builtin(_) | BuiltinRuleSet(_) =>
          cli_source_spec(paths, source, base, openspec, strict_file=false)
      }
      bundle_specs.push(spec)
    }
    if uses_planning(bundle_specs) &&
      planning_name_problem(
        host,
        base,
        key=@settings.bundle_key + ".use",
        origin=Some(bundle.label().to_string()),
      )
      is Some(problem) {
      problems.push(problem)
    }
    let planning = if shared_planning || uses_planning(bundle_specs) {
      declared.planning_workspace(host, paths, loaded.roots)
    } else {
      None
    }
    let (root_sources, sources, cli_sources) = load_cli_plan_sources(
      host,
      paths,
      root_specs,
      bundle.label(),
      bundle_specs,
      cli_specs,
      types,
      planning,
    )
    drafts.push({
      bundles: [bundle],
      root: declared.root,
      types,
      own,
      root_sources,
      sources,
      cli_sources,
    })
  }
  // Use the project folder for selectors even when the command runs below it.
  // Keep the display labels relative to the working directory.
  let mut selection_base = paths.working()
  for report in loaded.config.reports() {
    if report.kind is File(Workspace | Member | Legacy | LocalOverride) &&
      report.status is Loaded &&
      report.path is Some(file) &&
      base_of_config_file(paths.paths, file) is Some(base) &&
      base.contains(paths.working()) {
      selection_base = base
      break
    }
  }
  let selection_root = paths.dir(selection_base)
  let merge_draft = (
    draft : PlanDraft,
    source : @packs.ExtensionSource,
    root_only : Bool,
  ) => {
    let { bundles, own, root_sources, sources, cli_sources, .. } = draft
    let bundle = bundles[0]
    let policy = @packs.PolicyLayer(
      sources=root_sources,
      severities=loaded.config_settings.severities,
      scopes=loaded.config_settings.scopes,
      weights=loaded.config_settings.weights,
      disabled=loaded.config_settings.disabled,
      overridable=loaded.config_settings.overridable,
      trust_lower_facts=loaded.config_settings.trust_lower_facts,
      provenance=loaded.config_settings.origins,
    )
    let cli_settings = @packs.KbSettings::from_command_line(
      severities=request.rules.severities,
      disabled=request.rules.skips,
    )
    let command_line = @packs.Layer::command_line(
      sources=cli_sources,
      severities=request.rules.severities,
      disabled=request.rules.skips,
      provenance=cli_settings.origins,
    )
    let layer = @packs.Layer::bundle(
      bundle.label(),
      sources~,
      severities=own.severities,
      scopes=own.scopes,
      weights=own.weights,
      disabled=own.disabled,
      provenance=own.origins,
    )
    // The command keeps the findings of these bundles from this plan, so the plan calls an
    // extension only for their documents.
    @packs.RulePlan::merge(
      [conformance_of(bundle), @knowledge.advisory()],
      policy,
      if root_only {
        [command_line]
      } else {
        [layer, command_line]
      },
      caller_facts~,
      extensions=source,
      extension_uses=draft.extension_uses(),
      selection_root~,
      scope=bundles.map(item => item.label()),
    )
  }
  // Only the merge knows the uses of a rule plan: a rule with an extension check that a
  // layer turns off is no use of its extension. The merge is synchronous, and the read of
  // a file is not. So a first merge without extensions gives the uses of each draft, and
  // the command reads the file of each used extension here, one time for the run.
  let used : Array[@extension.ExtensionName] = []
  let split : Array[PlanDraft] = []
  for draft in drafts {
    let uses = if draft.extension_uses().is_empty() {
      []
    } else {
      merge_draft(draft, @packs.ExtensionSource::none(), false).extension_uses()
    }
    for use_ in uses {
      if !used.contains(use_.name) {
        used.push(use_.name)
      }
    }
    split.append(draft.for_each_call_port(uses[:]))
  }
  let extensions = run_extensions(
    host,
    paths,
    loaded.config,
    loaded.config_settings,
    used,
  )
  let groups : Array[(Array[@okf.Bundle], @packs.RulePlan)] = []
  for draft in split {
    groups.push((draft.bundles, merge_draft(draft, extensions.source(), false)))
  }
  // Discovery already collected unbundled paths. An explicit scope opts
  // directory validation into checking them once, outside any bundle layer.
  let stray_report = if !loaded.strays.is_empty() &&
    request.select.is_empty() &&
    loaded.config_settings.scopes
    .iter()
    .any(s => {
      match s.field {
        Targets(name) | Exclude(name) => name.to_string() == "stray-markdown"
        Shared => true
      }
    }) &&
    drafts is [first, ..] {
    let root = merge_draft(first, @packs.ExtensionSource::none(), true)
    let selected = loaded.strays.filter(p => {
      if loaded.roots.any(r => paths.dir(r).contains(p)) {
        return false
      }
      let relative = if selection_root.contains(p) {
        p
        .segments()
        .exact_view(start=selection_root.segments().length())
        .to_owned()
        .join("/")
      } else {
        ""
      }
      root.includes_stray(relative)
    })
    let rules = root
      .rule_sets()
      .iter()
      .flat_map(set => set.rules().iter())
      .filter(r => r.name().to_string() == "stray-markdown")
      .collect()
    Some(
      @knowledge.validate(
        @okf.Knowledge([], strays=selected[:]),
        [@knowledge.RuleSet("advisory", rules)],
        host.clock,
        config=root.config(),
      ),
    )
  } else {
    None
  }
  {
    paths,
    loaded,
    groups,
    problems,
    stray_report,
    extension_warnings: extensions.warnings,
    type_problems: ReadOnlyArray::from_iter(
      declared_types
      .iter()
      .flat_map(item => @core.type_problem_texts(item.types).iter()),
    ),
  }
}

///|
/// `kb validate`.
async fn kb_validate(
  host : Host,
  request : @request.ValidateRequest,
) -> Outcome {
  let out = Writer::new(request.format)
  let {
    paths,
    loaded,
    groups,
    problems,
    stray_report,
    extension_warnings,
    type_problems,
  } = prepare(host, request) catch { stop => return out.stop(stop) }
  out.warn_in(paths, extension_warnings)
  let knowledge = loaded.knowledge
  // One validation run for each group, over all the knowledge.
  let reports = []
  for group in groups {
    let (bundles, plan) = group
    let report = @knowledge.validate(
      knowledge,
      plan.rule_sets() +
      [config_invalid(paths, problems), declared_type_invalid(type_problems)],
      host.clock,
      config=plan.config(),
      profiles=plan.profiles(),
    )
    let keys = []
    for b in bundles {
      for d in b.documents() {
        keys.push(@okf.DocKey::of(b, d))
      }
    }
    reports.push(report.restrict(keys))
  }
  if stray_report is Some(report) {
    reports.push(report)
  }
  let all = @knowledge.Report::merge(reports)
  // The target set: the targets, the select filters, then related documents.
  let (keys, missing) = target_keys(loaded, paths)
  let selected = keys.filter(key => {
    guard knowledge.document(key) is Some(doc) &&
      knowledge.bundles().iter().find_first(b => b.label() == key.bundle)
      is Some(b) else {
      return false
    }
    request.select.iter().all(f => f.matches(b, doc))
  })
  let target_set = match request.related {
    None => selected
    Some(related) => {
      let profiles = match groups {
        [] => []
        [first, ..] => first.1.profiles()
      }
      @knowledge.build_graph(knowledge, profiles~).related(
        selected,
        related.depth,
        related.direction,
        missing~,
      )
    }
  }
  let report = all.restrict(target_set)
  for f in report.findings() {
    out.record(
      Finding({
        severity: f.severity,
        rule: f.rule,
        subject: subject_of(paths, f.subject),
        line: f.line,
        message: f.message,
        hint: f.hint,
      }),
      finding_text(knowledge, paths, f),
    )
  }
  let count = (severity : @knowledge.Severity) => {
    @output.Count::of_length(
      report.findings().iter().filter(f => f.severity == severity).collect(),
    )
  }
  let errors = count(Error)
  let warnings = count(Warning)
  let info = count(Info)
  let checked = @output.Count::of_length(target_set)
  let fails = report.fails(strict=request.strict)
  let result = if fails { "fails" } else { "passes" }
  out.record(
    Summary({ errors, warnings, info, fails, checked, }),
    "\{errors.to_int()} errors, \{warnings.to_int()} warnings, \{info.to_int()} info in \{checked.to_int()} documents: the check \{result}",
  )
  out.done(if fails { ExitCode::failure() } else { ExitCode::success() })
}
