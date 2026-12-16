// Pure server rule-plan assembly from committed project configuration files
// and bundle layers (SRV-1). Performs no I/O.

///|
/// Committed project configuration files in the workspace root, ordered from
/// lowest to highest precedence (YAML/YML before TOML in each directory).
/// Local override files (`mission-control.local.*`), user files, system files,
/// and environment variables are intentionally excluded from server scoring.
pub let committed_project_config_files : ReadOnlyArray[String] = [
  ".config/mission-control/config.yaml", ".config/mission-control/config.yml", ".config/mission-control/config.toml",
  ".mission-control/mission-control.yaml", ".mission-control/mission-control.yml",
  ".mission-control/mission-control.toml", "mission-control.yaml", "mission-control.yml",
  "mission-control.toml",
]

///|
/// Pure result of parsing committed project configuration files for `kb`.
/// Either all committed files parsed (`Loaded`) or a file failed syntax
/// parsing (`Failed`), making mixed partial settings + failure unrepresentable.
#derive(Eq, Debug)
pub(all) enum CommittedProjectKbConfig {
  Loaded(
    settings~ : @packs.KbSettings,
    problems~ : ReadOnlyArray[@packs.SettingProblem],
    /// The problem of each structure declaration that the structure plan
    /// refuses. It is a problem of the configuration, and of a document only
    /// when the document has a file extension of that declaration.
    structure_problems~ : ReadOnlyArray[@packs.SettingProblem],
    /// The committed file that gives the key `file` of each declared extension.
    extension_files~ : ReadOnlyArray[(@extension.ExtensionName, String)],
  )
  Failed(file~ : String, reason~ : String)
}

///|
fn kb_section_json(config : @config.Config) -> Json? {
  config_section_json(config, "kb")
}

///|
/// The value of the section with this name, or `None` when the configuration
/// has no such key.
fn config_section_json(config : @config.Config, name : String) -> Json? {
  let wrapped = Some(@config.get_json(config, name)) catch { _ => None }
  match wrapped {
    Some(Object(fields)) => fields.get("value")
    other => other
  }
}

///|
fn kb_origin_of(config : @config.Config, key : String) -> String? {
  let prefix = key.split(".").map(n => n.to_owned()).collect()
  for entry in config.provenance() {
    let (path, origins) = entry
    let names = path.names()
    guard names.length() >= prefix.length() &&
      names[:prefix.length()].iter().zip(prefix.iter()).all(p => p.0 == p.1) &&
      origins.length() > 0 else {
      continue
    }
    let last = origins[origins.length() - 1]
    return Some(last.location.unwrap_or(last.source))
  }
  None
}

///|
/// Stops YAML parsing as soon as an alias event appears, so committed project
/// YAML files cannot trigger unbounded alias expansion while still permitting
/// empty sections such as `workflow:`.
priv struct YamlAliasGuard {
  mut alias_mark : @yaml.Marker?
}

///|
impl @yaml.MarkedEventReceiver for YamlAliasGuard with fn on_event(
  self,
  event,
  mark,
) {
  if event is Alias(..) {
    self.alias_mark = Some(mark)
    raise @yaml.YamlError(mark~, info="YAML aliases are not supported")
  }
}

///|
/// The YAML format for committed project configuration files: rejects YAML
/// aliases without expanding them, while keeping `workflow:` (empty section)
/// valid.
fn committed_yaml_format() -> @config.Format {
  let base = @config_yaml.format()
  {
    name: base.name,
    extensions: base.extensions,
    parse: (text, origin) => {
      let guard_ : YamlAliasGuard = { alias_mark: None, }
      @yaml.Parser::Parser(text[:]).load(guard_, true) catch {
        @yaml.YamlError(mark~, info~) =>
          if guard_.alias_mark is Some(alias_mark) {
            raise @config.ConfigError::UnsupportedYaml(
              origin~,
              feature="alias",
              line=alias_mark.line,
              column=alias_mark.col,
            )
          } else {
            raise @config.ConfigError::Parse(
              format="YAML",
              origin~,
              message=info,
              line=Some(mark.line),
              column=Some(mark.col),
            )
          }
      }
      (base.parse)(text, origin)
    },
  }
}

///|
fn committed_formats() -> Array[@config.Format] {
  [@config_toml.format(), committed_yaml_format()]
}

///|
/// Parses and merges the committed project configuration files `(rel_path,
/// content)` in precedence order. Gives `Ok(None)` when the caller gives no
/// file, and `Err((rel_path, reason))` when a file does not parse. Reads no
/// environment variable, user file, system file or local override.
fn load_committed_project_config(
  files : ArrayView[(String, String)],
) -> Result[@config.Config?, (String, String)] {
  if files.is_empty() {
    return Ok(None)
  }
  let formats = committed_formats()
  // Validate each file individually so any syntax error names that exact file.
  for pair in files {
    let (rel, raw_content) = pair
    let content = match raw_content {
      ['\u{feff}', .. rest] => rest.to_owned()
      _ => raw_content
    }
    if content.trim().is_empty() {
      continue
    }
    let _ = @config.parse_file(formats, "/" + rel, content) catch {
      err => return Err((rel, err.message()))
    }
  }
  let mut builder = @config.builder()
    |> @config.secret_syntax(@config.SecretSyntax::none())
    |> @config.format(@config_toml.format())
    |> @config.format(committed_yaml_format())
  let by_path : Map[String, String] = Map([])
  for pair in files {
    let (rel, raw_content) = pair
    let content = match raw_content {
      ['\u{feff}', .. rest] => rest.to_owned()
      _ => raw_content
    }
    let path_str = "/" + rel
    by_path[path_str] = content
    builder = builder |> @config.file(path_str)
  }
  let mut tree = @config.FileTree::new()
  let mut loaded_cfg : Result[@config.Config?, (String, String)] = Err(
    (files[0].0, "unloaded"),
  )
  try {
    while true {
      match @config.load(builder, tree) {
        Done(cfg) => {
          loaded_cfg = Ok(Some(cfg))
          break
        }
        Need(requests) =>
          for req in requests {
            tree = match req {
              ReadFile(p) =>
                match by_path.get(p.to_string()) {
                  Some(text) => tree.with_file(p, text)
                  None => tree.with_missing(p)
                }
              ListDir(d) => tree.with_missing(d)
            }
          }
      }
    }
  } catch {
    err => loaded_cfg = Err((files[0].0, err.message()))
  }
  loaded_cfg
}

///|
/// The committed file that gives a key of the configuration, without the `/`
/// that the load puts before each path.
fn committed_origin_of(config : @config.Config, key : String) -> String? {
  kb_origin_of(config, key).map(loc => {
    if loc.has_prefix("/") {
      loc[1:].to_owned()
    } else {
      loc
    }
  })
}

///|
/// Parses and merges the supplied committed project configuration files
/// `(rel_path, content)` in precedence order and decodes their `kb` section.
/// Reads no environment variables, user files, system files, or local overrides.
///
/// If any file fails syntax parsing, returns `Failed` with the file and the
/// reason.
pub fn parse_committed_project_kb_settings(
  files : ArrayView[(String, String)],
) -> CommittedProjectKbConfig {
  let empty : CommittedProjectKbConfig = Loaded(
    settings=@packs.KbSettings::empty(),
    problems=[],
    structure_problems=[],
    extension_files=[],
  )
  match load_committed_project_config(files) {
    Err((file, reason)) => Failed(file~, reason~)
    Ok(None) => empty
    Ok(Some(cfg)) =>
      match kb_section_json(cfg) {
        None => empty
        Some(json) => {
          let origin = (key : String) => committed_origin_of(cfg, key)
          let (settings, probs) = @packs.KbSettings::of_json(
            json,
            scope=ConfigScope,
            prefix="kb",
            origin~,
          )
          let settings = recover_rule_scopes(settings, probs[:], files)
          let extension_files : Array[(@extension.ExtensionName, String)] = []
          for declaration in settings.extensions {
            if origin("kb.extensions.\{declaration.name}.file") is Some(file) {
              extension_files.push((declaration.name, file))
            }
          }
          Loaded(
            settings~,
            problems=ReadOnlyArray::from_array(probs),
            structure_problems=ReadOnlyArray::from_array(
              settings.structure_problems(prefix="kb", origin~),
            ),
            extension_files=ReadOnlyArray::from_array(extension_files),
          )
        }
      }
  }
}

///|
/// A bad override must not remove a prior constraint. Only on a scope
/// diagnostic, replay the already-read files in precedence order. A file
/// contributes either the complete entry for a rule or none of it.
pub fn recover_rule_scopes(
  settings : @packs.KbSettings,
  problems : ArrayView[@packs.SettingProblem],
  files : ArrayView[(String, String)],
) -> @packs.KbSettings {
  guard problems
    .iter()
    .any(p => {
      p.key == "kb.exclude" ||
      p.key == "kb.scope" ||
      p.key.has_prefix("kb.scope.")
    }) else {
    return settings
  }
  let recovered : Array[@packs.ScopeSetting] = []
  for pair in files {
    let (file, text) = pair
    // The parser only needs the format here. Retain the real source below.
    let name = if file.has_suffix(".toml") {
      "layer.toml"
    } else {
      "layer.yaml"
    }
    guard load_committed_project_config([(name, text)]) is Ok(Some(cfg)) &&
      kb_section_json(cfg) is Some(json) else {
      continue
    }
    let (valid, _) = @packs.KbSettings::of_json(json, origin=_ => Some(file))
    for setting in valid.scopes {
      if !settings.scopes.iter().any(s => s.field == setting.field) {
        recovered.push(setting)
      }
    }
  }
  {
    ..settings,
    scopes: ReadOnlyArray::from_array([..recovered, ..settings.scopes]),
  }
}

///|
/// One problem of the section `workflow` of the committed project
/// configuration: the key, the committed file that gives the key, and a
/// sentence that says what is wrong.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkflowSectionProblem {
  key : String
  file : String
  message : String
}

///|
pub extend WorkflowSectionProblem with Eq::{not_equal, equal}

///|
pub extend WorkflowSectionProblem with @debug.Debug::{to_repr}

///|
/// What the key `preset` of the section `workflow` of the committed project
/// configuration states. The key names the workflow of the policy root.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum CommittedPreset {
  /// The section does not have the key.
  NotStated
  /// The text of the key, and the committed file that gives the key. The text
  /// is not always the name of a workflow.
  Stated(text~ : String, file~ : String)
  /// The key has a value that is not a text, in this committed file.
  NotText(file~ : String)
}

///|
pub extend CommittedPreset with Eq::{not_equal, equal}

///|
pub extend CommittedPreset with @debug.Debug::{to_repr}

///|
/// Why a committed project configuration file could not supply a workflow
/// policy: either the file itself failed to read or parse (`LoadFailed`), or
/// it parsed cleanly as a table/mapping but its `workflow` key had an invalid
/// schema (`SchemaError`).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum WorkflowUnreadableCause {
  LoadFailed
  SchemaError
}

///|
pub extend WorkflowUnreadableCause with Eq::{not_equal, equal}

///|
pub extend WorkflowUnreadableCause with @debug.Debug::{to_repr}

///|
/// The section `workflow` of the committed project configuration: the
/// workflow policy of the policy root. Either all committed files parsed and
/// every `workflow` key was a section or empty (`Loaded`), or a committed file
/// could not be read or parsed or its `workflow` key was not a section
/// (`NotReadable`).
#derive(Eq, Debug)
pub(all) enum CommittedWorkflowPolicy {
  /// All committed project configuration files parsed and any `workflow` key
  /// was a section or empty.
  /// What the key `preset` states.
  Loaded(
    preset~ : CommittedPreset,
    /// The workflow pack files of the key `use`, as paths from the workspace
    /// root, in the order of the list (capped at `max_workflow_pack_files`).
    uses~ : ReadOnlyArray[String],
    /// The problems of the section.
    problems~ : ReadOnlyArray[WorkflowSectionProblem],
  )
  /// The server cannot read the section `workflow`: this committed file
  /// cannot be read or does not parse, or its key `workflow` is not a
  /// section. The server then cannot know the workflow policy of the policy
  /// root and refuses every workspace selection.
  NotReadable(
    file~ : String,
    problem~ : WorkflowSectionProblem,
    cause~ : WorkflowUnreadableCause,
  )
}

///|
pub extend CommittedWorkflowPolicy with Eq::{not_equal, equal}

///|
pub extend CommittedWorkflowPolicy with @debug.Debug::{to_repr}

///|
/// The policy of a workspace whose committed project configuration has no
/// section `workflow`.
pub fn CommittedWorkflowPolicy::none() -> CommittedWorkflowPolicy {
  Loaded(preset=NotStated, uses=[], problems=[])
}

///|
/// The policy of a workspace with a committed project configuration file
/// that the server cannot read or parse. The server cannot know the workflow
/// policy of the policy root then: the policy is `NotReadable` with one
/// problem that names the file and the reason.
pub fn CommittedWorkflowPolicy::not_readable(
  file : String,
  reason : String,
) -> CommittedWorkflowPolicy {
  NotReadable(
    file~,
    problem={
      key: "workflow",
      file,
      message: "the project configuration `\{file}` cannot be read, so the server cannot know the workflow policy of the policy root and uses the default workflow: \{reason}",
    },
    cause=LoadFailed,
  )
}

///|
/// Parses and merges the committed project configuration files `(rel_path,
/// content)` in precedence order directly on the raw Ion AST and reads their
/// section `workflow`: the key `preset` and the key `use`. Each other key of
/// the section gives a problem. A key `preset` whose value is not a text
/// (including YAML `null`/`~`/empty and TOML timestamps or tables) gives a
/// problem, and the policy keeps the fact that the section states the key.
/// When a file does not parse, uses YAML aliases, or has a top-level
/// `workflow` key whose value is neither a section nor YAML null, the policy
/// is `NotReadable` and names that file. This is also the result when a file
/// of higher precedence has a section. A top-level `workflow` key with no
/// value (YAML `workflow:`) is an empty section. With no file, the policy has
/// no setting and no problem. Reads no local override file.
pub fn parse_committed_project_workflow_policy(
  files : ArrayView[(String, String)],
) -> CommittedWorkflowPolicy {
  if files.is_empty() {
    return CommittedWorkflowPolicy::none()
  }
  let formats = committed_formats()
  // Parse each file individually on the raw Ion AST (before struct merging,
  // null stripping, or JSON conversion) so NaN/Inf, nulls, timestamps, empty
  // subtables, YAML aliases, and per-file field origins remain exact.
  let parsed_files : Array[(String, @ion.Ion)] = []
  for pair in files {
    let (rel, raw_content) = pair
    let content = match raw_content {
      ['\u{feff}', .. rest] => rest.to_owned()
      _ => raw_content
    }
    if content.trim().is_empty() {
      continue
    }
    let parsed = @config.parse_file(formats, "/" + rel, content) catch {
      err => return CommittedWorkflowPolicy::not_readable(rel, err.message())
    }
    parsed_files.push((rel, parsed.to_ion()))
  }
  let merged_fields : Map[String, (String, @ion.Ion)] = Map([])
  for pair in parsed_files {
    let (rel, root) = pair
    guard root.kind() is Struct(root_fields) else {
      return CommittedWorkflowPolicy::not_readable(
        rel, "root must be a table or mapping",
      )
    }
    for field in root_fields {
      if field.name().text() != Some("workflow") {
        continue
      }
      match field.value().kind() {
        Null(_) => ()
        Struct(section_fields) =>
          for entry in section_fields {
            if entry.name().text() is Some(name) {
              merged_fields[name] = (rel, entry.value())
            }
          }
        _ =>
          return NotReadable(
            file=rel,
            problem={
              key: "workflow",
              file: rel,
              message: "the key `workflow` of `\{rel}` must be a section with the keys `preset` and `use`, so the server cannot know the workflow policy of the policy root and uses the default workflow",
            },
            cause=SchemaError,
          )
      }
    }
  }
  if merged_fields.is_empty() {
    return CommittedWorkflowPolicy::none()
  }
  let problems : Array[WorkflowSectionProblem] = []
  let uses : Array[String] = []
  let mut preset : CommittedPreset = NotStated
  for name, origin_and_value in merged_fields {
    let (file, value) = origin_and_value
    let key = "workflow.\{name}"
    match (name, value.kind()) {
      ("preset", String(text)) => preset = Stated(text~, file~)
      ("preset", _) => {
        preset = NotText(file~)
        problems.push({
          key,
          file,
          message: "the key `\{key}` of `\{file}` must be the name of a workflow",
        })
      }
      ("use", List(items)) => {
        let mut total_valid = 0
        for item in items {
          match item.kind() {
            String(path) if !path.trim().is_empty() => {
              total_valid += 1
              if uses.length() < max_workflow_pack_files {
                uses.push(path)
              }
            }
            _ =>
              problems.push({
                key,
                file,
                message: "the key `\{key}` of `\{file}` must be a list of paths of workflow pack files",
              })
          }
        }
        if total_valid > max_workflow_pack_files {
          problems.push({
            key,
            file,
            message: "the key `\{key}` of `\{file}` lists \{total_valid} workflow pack files, and the server reads only the first \{max_workflow_pack_files}",
          })
        }
      }
      ("use", _) =>
        problems.push({
          key,
          file,
          message: "the key `\{key}` of `\{file}` must be a list of paths of workflow pack files",
        })
      _ =>
        problems.push({
          key,
          file,
          message: "the key `\{key}` of `\{file}` is not a key of the section `workflow`, which has the keys `preset` and `use`",
        })
    }
  }
  Loaded(
    preset~,
    uses=ReadOnlyArray::from_array(uses),
    problems=ReadOnlyArray::from_array(problems),
  )
}

///|
/// Builds the server's policy-root layer from committed project `kb` settings,
/// adding `openspec`, `openspec-quality`, and `dictionary` as policy-root
/// sources (never built-in rule sets). Adds `openspec` and `openspec-quality`
/// only when `settings.uses` does not already name them. `types` has the types
/// that the workspace declares, for the rules of the product and the planning
/// profile. `planning` has the bundles in which the planning rules look.
pub fn build_server_policy_layer(
  settings : @packs.KbSettings,
  openspec~ : @openspec.OpenSpecProfile,
  dictionary~ : DictionaryProfile,
  loaded_root_sources~ : Map[String, @packs.RuleSource] = Map([]),
  ordered_root_sources~ : ArrayView[@packs.RuleSource] = [],
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
  planning? : @planning.PlanningWorkspace,
) -> @packs.PolicyLayer {
  let sources : Array[@packs.RuleSource] = []
  let mut has_openspec = false
  let mut has_openspec_quality = false
  let mut pack_idx = 0
  for src_ref in settings.uses {
    match src_ref {
      Builtin(OpenSpec) => {
        has_openspec = true
        sources.push(ProfileSource(openspec))
      }
      Builtin(Product) =>
        sources.push(ProfileSource(@product.ProductProfile(types~)))
      Builtin(Planning) =>
        sources.push(
          ProfileSource(@planning.PlanningProfile(types~, workspace?=planning)),
        )
      BuiltinRuleSet(OpenSpecQuality) => {
        has_openspec_quality = true
        sources.push(
          ProfileSource(@openspec.OpenSpecQualityProfile(profile=openspec)),
        )
      }
      PackPath(path) => {
        let resolved : @packs.RuleSource? = if pack_idx <
          ordered_root_sources.length() {
          let s = ordered_root_sources[pack_idx]
          pack_idx += 1
          Some(s)
        } else {
          loaded_root_sources.get(path)
        }
        match resolved {
          Some(loaded) => sources.push(loaded)
          None => {
            let origin = @packs.PackOrigin(path) catch {
              _ =>
                @packs.PackOrigin("pack") catch {
                  _ => abort("fallback pack origin is invalid")
                }
            }
            let err = @packs.PackError(
              line=1,
              problem=Unreadable("file not loaded"),
            )
            if path.has_suffix(".rego") {
              sources.push(RegoSource(Invalid(origin, err)))
            } else {
              sources.push(PackSource(Invalid(origin, err)))
            }
          }
        }
      }
    }
  }
  if !has_openspec {
    sources.push(ProfileSource(openspec))
  }
  if !has_openspec_quality {
    sources.push(
      ProfileSource(@openspec.OpenSpecQualityProfile(profile=openspec)),
    )
  }
  sources.push(ProfileSource(dictionary))
  @packs.PolicyLayer(
    sources=sources[:],
    severities=settings.severities[:],
    scopes=settings.scopes[:],
    weights=settings.weights[:],
    disabled=settings.disabled[:],
    overridable=settings.overridable[:],
    trust_lower_facts=settings.trust_lower_facts[:],
    provenance=settings.origins[:],
  )
}

///|
/// True when a workspace document should run `OpenSpecProfile` classifiers:
/// either it lives under `openspec/` or its enclosing bundle opts into the
/// built-in `openspec` profile via `x-mission-control.use`.
pub fn should_include_openspec_classifiers(
  rel_path : String,
  bundle? : @okf.Bundle,
) -> Bool {
  if rel_path.has_prefix("openspec/") {
    return true
  }
  match bundle {
    Some(b) =>
      @packs.KbSettings::of_bundle(b).0.uses
      .iter()
      .any(u => u is Builtin(OpenSpec))
    None => false
  }
}

///|
/// True when a bundle rooted at `root_rel` loads with `OpenSpecProfile`, which
/// derives OpenSpec types from paths such as `specs/<capability>/spec.md`: the
/// bundle is the `openspec/` tree, or its `index.md` opts into the built-in
/// `openspec` profile. Other bundles keep their documents untyped, so a Spec
/// Kit `specs/001-feature/spec.md` under a workspace-root bundle is not an
/// OpenSpec specification.
pub fn bundle_uses_openspec_profile(
  root_rel : String,
  bundle : @okf.Bundle,
) -> Bool {
  root_rel == "openspec" ||
  @packs.KbSettings::of_bundle(bundle).0.uses
  .iter()
  .any(u => u is Builtin(OpenSpec))
}

///|
/// Returns the ordered classifiers of a rule plan for passing into `ViewContext`
/// (with `classifier_mode=PlanOrdered`), preserving the plan's exact TIER-4
/// order between `OpenSpecProfile` and `PolicyRoot`/bundle pack classifiers.
/// When `include_openspec` is false, excludes `OpenSpecProfile`'s classifiers
/// by profile name so non-OpenSpec Knowledge Base documents keep their views.
pub fn extra_classifiers_from_plan(
  plan : @packs.RulePlan,
  bundle? : @okf.Bundle,
  doc? : @okf.Document,
  limits? : @packs.RegoClassifierLimits,
  include_openspec~ : Bool = true,
) -> Array[(&@view.Classifier, @view.FactOrigin)] {
  if include_openspec {
    plan.classifiers_for(bundle?, doc?, limits?)
  } else {
    plan.classifiers_for(bundle?, doc?, limits?, exclude_profiles=["openspec"])
  }
}

///|
/// Formats the merge issues of a rule plan as human-readable strings for
/// `ScorecardReply.problems` and `ResourceViewReply.problems`.
pub fn format_plan_merge_problems(plan : @packs.RulePlan) -> Array[String] {
  let out : Array[String] = []
  for pair in plan.issues() {
    let (rule, issue) = pair
    let where_ = match issue.subject.path_text() {
      Some(p) => " (\{p})"
      None => ""
    }
    out.push("\{rule}\{where_}: \{issue.message}")
  }
  out
}

///|
pub extend CommittedProjectKbConfig with Eq::{not_equal, equal}

///|
pub extend CommittedProjectKbConfig with @debug.Debug::{to_repr}
