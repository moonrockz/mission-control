// The problems of a workspace (`list_workspace_problems`): a pure projection
// from the values that the evaluation of the workspace has to one list
// (design SRV-1, SRC-1 and SRV-3 of the change `add-problems-panel`). No
// function of this file reads a file.

///|
/// The configuration layer of a configuration file. The loader of the mount
/// configuration reads the layers in this order.
#derive(Eq, Debug)
pub(all) enum ConfigLayer {
  /// A configuration file of the system.
  System
  /// A configuration file of the user.
  User
  /// A configuration file in the workspace.
  Workspace
}

///|
/// The label of the subject of a problem of a configuration file of the
/// user.
pub let user_configuration_label : String = "User configuration"

///|
/// The label of the subject of a problem of a configuration file of the
/// system.
pub let system_configuration_label : String = "System configuration"

///|
/// The label of the subject of a problem of a configuration file of the
/// workspace layer that is not below the workspace root.
pub let workspace_configuration_label : String = "Workspace configuration"

///|
/// The label of the subject of a problem that is about the workspace root
/// folder.
pub let workspace_root_label : String = "Workspace root"

///|
/// The label of the subject of a discovery problem of the workspace checkout.
pub let workspace_container_label : String = "Workspace"

///|
/// The fallback label of a workflow problem that has no source and no workflow
/// name.
pub let default_workflow_label : String = "Workflow"

///|
/// The path of a file from the workspace root, with `/` between its parts, or
/// `None` when the file is not below the root. `origin` is the path of the
/// file as the host gives it. The platform of the root decides the rule: on
/// Windows, `\` and `/` are both separators and the case of a letter makes no
/// difference.
pub fn workspace_relative_path(
  origin : String,
  workspace_root : FolderPath,
) -> String? {
  let windows = workspace_root.platform() is Windows
  let slashes = (text : String) => {
    if windows {
      text.replace_all(old="\\", new="/")
    } else {
      text
    }
  }
  let file = slashes(origin)
  let root = {
    let text = slashes(workspace_root.to_string())
    if text.has_suffix("/") {
      text
    } else {
      text + "/"
    }
  }
  let (file_key, root_key) = if windows {
    (ascii_lower(file), ascii_lower(root))
  } else {
    (file, root)
  }
  guard file_key.has_prefix(root_key) && file.length() > root.length() else {
    return None
  }
  // The ASCII lower-case form has the same length, so the root has the same
  // number of code units in `file`.
  Some(file[root.length():].to_owned())
}

///|
/// The subject of a problem of a configuration file (design SRC-1). A file in
/// the workspace gives its path from the workspace root. A file of the user or
/// of the system gives a fixed label, so no path of the host is in the
/// subject.
pub fn configuration_subject(
  layer : ConfigLayer,
  origin : @app.ConfigOrigin,
  workspace_root : FolderPath,
) -> @app.WireFindingSubject {
  match layer {
    System => Other(label=system_configuration_label)
    User => Other(label=user_configuration_label)
    Workspace =>
      match workspace_relative_path(origin.to_string(), workspace_root) {
        Some(path) => Configuration(path~)
        None => Other(label=workspace_configuration_label)
      }
  }
}

///|
/// A problem of the configuration of the sources, with the subject that the
/// list shows for it.
#derive(Eq, Debug)
pub(all) struct ConfigurationProblem {
  subject : @app.WireFindingSubject
  problem : @app.SourceProblem
}

///|
/// The configuration file of a source problem, or `None` for a discovery
/// problem, which names a container and not a file.
fn origin_of_source_problem(problem : @app.SourceProblem) -> @app.ConfigOrigin? {
  match problem {
    ConfigReadFailed(origin~, ..)
    | ConfigParseFailed(origin~, ..)
    | ConfigTooLarge(origin~)
    | InvalidMountName(origin~, ..)
    | InvalidBundleEntry(origin~, ..)
    | InvalidDiscoverySetting(origin~, ..) => Some(origin)
    DiscoveryLimitReached(..) | DiscoveryScopeUnreadable(..) => None
  }
}

///|
/// The subject of a discovery problem: the container that the strategy read.
fn container_subject(
  container : @app.BundleContainer,
) -> @app.WireFindingSubject {
  match container {
    Workspace => Other(label=workspace_container_label)
    Mount(id) => Other(label=id.to_string())
  }
}

///|
/// True when `ch` is an ASCII letter (`a`–`z` or `A`–`Z`).
fn is_ascii_letter(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
/// Lower-cases an ASCII letter, leaving every other character unchanged.
fn ascii_lower_char(ch : Char) -> Char {
  if ch >= 'A' && ch <= 'Z' {
    Int32::unsafe_to_char(ch.to_int() + 32)
  } else {
    ch
  }
}

///|
/// True when `ch` can continue a path segment (ASCII letter, digit, `_`, `-`,
/// or `.`). Used to prevent a root prefix like `/code/payments` from matching
/// a sibling folder such as `/code/payments-extra`.
fn is_path_segment_char(ch : Char) -> Bool {
  is_ascii_letter(ch) ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '-' ||
  ch == '.'
}

///|
/// True when `ch` is a path separator on `platform`. On POSIX, `\` is an
/// ordinary filename character and not a separator.
fn is_path_sep(ch : Char, windows : Bool) -> Bool {
  ch == '/' || (windows && ch == '\\')
}

///|
/// True when `ch` can appear inside a contiguous path token in an error
/// message.
fn is_path_token_char(ch : Char) -> Bool {
  match ch {
    ' '
    | '\t'
    | '\n'
    | '\r'
    | '`'
    | '\''
    | '"'
    | '('
    | ')'
    | '['
    | ']'
    | '{'
    | '}'
    | ','
    | ';'
    | '<'
    | '>' => false
    _ => true
  }
}

///|
/// The forms of a path of the host on `platform`: as-is on POSIX, and both
/// as-is and with `/` in place of each `\` on Windows.
fn path_forms(path : String, platform : Platform) -> Array[String] {
  guard platform is Windows else { return [path] }
  let forward = path.replace_all(old="\\", new="/")
  if forward == path {
    [path]
  } else {
    [path, forward]
  }
}

///|
/// The last part of a path of the host, respecting `platform`. On POSIX, `\`
/// is not a separator.
fn file_name_of(path : String, platform : Platform) -> String {
  let normalized = if platform is Windows {
    path.replace_all(old="\\", new="/")
  } else {
    path
  }
  match normalized.rev_find("/") {
    Some(at) => normalized[at + 1:].to_owned()
    None => normalized
  }
}

///|
/// The directory part of a path without its trailing separator, or `None` when
/// the path has no directory part.
fn parent_dir_of(path : String, platform : Platform) -> String? {
  let windows = platform is Windows
  let mut last_sep : Int32? = None
  for index, ch in path {
    if is_path_sep(ch, windows) {
      last_sep = Some(index)
    }
  }
  match last_sep {
    Some(at) if at > 0 => Some(path[:at].to_owned())
    _ => None
  }
}

///|
/// Replaces occurrences of `raw_prefix` in `text` respecting `platform` (ASCII
/// case-insensitive and both `\` and `/` forms on Windows; exact on POSIX).
///
/// - `prefix/<rest>` (or `prefix\<rest>` on Windows) becomes `<rest>`.
/// - A bare `prefix` followed by end-of-text or a non-segment character
///   becomes `replace_bare` when provided.
/// - A sibling path sharing a text prefix (such as `/code/payments-extra/a`
///   for prefix `/code/payments`) is left untouched.
fn replace_path_prefix(
  text : String,
  raw_prefix : String,
  platform : Platform,
  replace_bare~ : String?,
  basename_subpaths~ : Bool = false,
) -> String {
  let windows = platform is Windows
  let mut trimmed = raw_prefix
  while trimmed.length() > 0 {
    let last = trimmed[trimmed.length() - 1]
    if last == '/' || (windows && last == '\\') {
      trimmed = trimmed[:trimmed.length() - 1].to_owned()
    } else {
      break
    }
  }
  guard !trimmed.is_empty() else { return text }
  let mut current = text
  for form in path_forms(trimmed, platform) {
    let src : Array[Char] = current.iter().collect()
    let needle : Array[Char] = form.iter().collect()
    let nlen = needle.length()
    guard nlen > 0 && src.length() >= nlen else { continue }
    let out = StringBuilder(capacity=current.length())
    let mut i = 0
    while i < src.length() {
      let at_start_boundary = i == 0 ||
        (!is_path_segment_char(src[i - 1]) && !is_path_sep(src[i - 1], windows))
      let mut matched = false
      if at_start_boundary && i + nlen <= src.length() {
        let mut eq = true
        for k in 0..<nlen {
          let a = src[i + k]
          let b = needle[k]
          let same = if windows {
            ascii_lower_char(a) == ascii_lower_char(b)
          } else {
            a == b
          }
          if !same {
            eq = false
            break
          }
        }
        if eq {
          let end = i + nlen
          if end < src.length() && is_path_sep(src[end], windows) {
            if basename_subpaths {
              let mut j = end + 1
              while j < src.length() && is_path_token_char(src[j]) {
                j = j + 1
              }
              while j > end + 1 && (src[j - 1] == ':' || src[j - 1] == '.') {
                j = j - 1
              }
              let sub_buf = StringBuilder(capacity=j - (end + 1))
              for k in (end + 1)..<j {
                sub_buf.write_char(src[k])
              }
              let base = file_name_of(sub_buf.to_string(), platform)
              if !base.is_empty() {
                out.write_string(base)
              }
              i = j
            } else {
              i = end + 1
            }
            matched = true
          } else if replace_bare is Some(bare) &&
            (
              end == src.length() ||
              (
                !is_path_segment_char(src[end]) &&
                !is_path_sep(src[end], windows)
              )
            ) {
            out.write_string(bare)
            i = end
            matched = true
          }
        }
      }
      if !matched {
        out.write_char(src[i])
        i = i + 1
      }
    }
    current = out.to_string()
  }
  current
}

///|
/// Strips directory prefixes from any remaining absolute host paths inside a
/// `User` or `System` configuration error message (for example,
/// `ConfigError::Ambiguous`, which lists multiple full paths), leaving only
/// each file's basename.
fn strip_host_path_dirs(text : String, platform : Platform) -> String {
  let windows = platform is Windows
  let src : Array[Char] = text.iter().collect()
  let out = StringBuilder(capacity=text.length())
  let mut i = 0
  while i < src.length() {
    let at_boundary = i == 0 ||
      !is_path_token_char(src[i - 1]) ||
      src[i - 1] == ':' ||
      src[i - 1] == '='
    let starts_abs = if !at_boundary {
      false
    } else if windows {
      (
        i + 2 < src.length() &&
        is_ascii_letter(src[i]) &&
        src[i + 1] == ':' &&
        is_path_sep(src[i + 2], true)
      ) ||
      (i + 1 < src.length() && src[i] == '\\' && src[i + 1] == '\\')
    } else {
      src[i] == '/'
    }
    if starts_abs {
      let mut j = i
      while j < src.length() && is_path_token_char(src[j]) {
        j = j + 1
      }
      // Keep trailing sentence punctuation (`:` or `.` at end of token) out of
      // the path token.
      while j > i && (src[j - 1] == ':' || src[j - 1] == '.') {
        j = j - 1
      }
      let token_buf = StringBuilder(capacity=j - i)
      let mut seps = 0
      for k in i..<j {
        if is_path_sep(src[k], windows) {
          seps = seps + 1
        }
        token_buf.write_char(src[k])
      }
      let token = token_buf.to_string()
      let should_strip = if windows { seps >= 1 } else { seps >= 2 }
      if should_strip {
        let base = file_name_of(token, platform)
        if !base.is_empty() {
          out.write_string(base)
          i = j
          continue
        }
      }
    }
    out.write_char(src[i])
    i = i + 1
  }
  out.to_string()
}

///|
/// Removes any workspace host root paths from `text`, replacing paths inside a
/// root with workspace-relative paths and bare root mentions with `.`.
fn scrub_host_roots(
  text : String,
  host_roots : ReadOnlyArray[FolderPath],
) -> String {
  let mut current = text
  for root in host_roots {
    current = replace_path_prefix(
      current,
      root.to_string(),
      root.platform(),
      replace_bare=Some("."),
    )
  }
  current
}

///|
/// The reason of a configuration problem with no path of the host that the
/// server knows: the name of the configuration file is in the place of its
/// path, directory prefixes of `User`/`System` config paths (including
/// ambiguous config listings) are stripped to basenames, and any path below
/// the workspace root is written from that root.
fn reason_without_host_paths(
  reason : String,
  origin : @app.ConfigOrigin?,
  layer : ConfigLayer,
  workspace_root : FolderPath,
) -> String {
  let platform = workspace_root.platform()
  let mut text = reason
  if origin is Some(file) {
    let path = file.to_string()
    let name = file_name_of(path, platform)
    let is_external_layer = layer is (User | System)
    text = replace_path_prefix(
      text,
      path,
      platform,
      replace_bare=Some(name),
      basename_subpaths=is_external_layer,
    )
    if is_external_layer {
      if parent_dir_of(path, platform) is Some(dir) {
        text = replace_path_prefix(
          text,
          dir,
          platform,
          replace_bare=None,
          basename_subpaths=true,
        )
      }
    }
  }
  if layer is (User | System) {
    text = strip_host_path_dirs(text, platform)
  }
  replace_path_prefix(
    text,
    workspace_root.to_string(),
    platform,
    replace_bare=Some("."),
  )
}

///|
/// A source problem whose reason has no path of the host that the server
/// knows. A problem without a free text of the host stays as it is.
fn source_problem_without_host_paths(
  problem : @app.SourceProblem,
  layer : ConfigLayer,
  workspace_root : FolderPath,
) -> @app.SourceProblem {
  match problem {
    ConfigReadFailed(origin~, reason~) =>
      ConfigReadFailed(
        origin~,
        reason=reason_without_host_paths(
          reason,
          Some(origin),
          layer,
          workspace_root,
        ),
      )
    ConfigParseFailed(origin~, reason~) =>
      ConfigParseFailed(
        origin~,
        reason=reason_without_host_paths(
          reason,
          Some(origin),
          layer,
          workspace_root,
        ),
      )
    DiscoveryScopeUnreadable(strategy~, container~, reason~) =>
      DiscoveryScopeUnreadable(
        strategy~,
        container~,
        reason=reason_without_host_paths(reason, None, layer, workspace_root),
      )
    ConfigTooLarge(..)
    | InvalidMountName(..)
    | InvalidBundleEntry(..)
    | InvalidDiscoverySetting(..)
    | DiscoveryLimitReached(..) => problem
  }
}

///|
/// The configuration problems of a workspace for the list of problems.
///
/// `mount` is the result of the loader of the mount configuration, which pairs
/// each problem with its layer. `composed` is the list of problems of the
/// source composition: it has the problems of the loader again, and the
/// discovery problems. So this function takes the problems of a file from
/// `mount` and only the discovery problems from `composed`.
///
/// The reason of each problem has no path of the host that the server knows
/// (`reason_without_host_paths`).
pub fn configuration_problems_of(
  mount : MountConfigResult,
  composed : ReadOnlyArray[@app.SourceProblem],
  workspace_root : FolderPath,
) -> ReadOnlyArray[ConfigurationProblem] {
  let out : Array[ConfigurationProblem] = []
  let add = (
    subject : @app.WireFindingSubject,
    layer : ConfigLayer,
    problem : @app.SourceProblem,
  ) => {
    out.push({
      subject,
      problem: source_problem_without_host_paths(problem, layer, workspace_root),
    })
  }
  for entry in mount.problems {
    let problem = entry.problem
    let layer = entry.layer
    let subject = match origin_of_source_problem(problem) {
      Some(origin) => configuration_subject(layer, origin, workspace_root)
      None =>
        match problem {
          DiscoveryLimitReached(container~, ..)
          | DiscoveryScopeUnreadable(container~, ..) =>
            container_subject(container)
          _ => Other(label=workspace_configuration_label)
        }
    }
    add(subject, layer, problem)
  }
  for problem in composed {
    match problem {
      DiscoveryLimitReached(container~, ..)
      | DiscoveryScopeUnreadable(container~, ..) =>
        add(container_subject(container), Workspace, problem)
      _ => ()
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// A file that a rule plan reads its settings from.
#derive(Eq, Debug)
pub(all) enum PlanFile {
  /// A configuration file of the policy root, by its path from the workspace
  /// root.
  ConfigurationFile(String)
  /// The `index.md` of a bundle, by its path from the workspace root.
  BundleIndex(String)
}

///|
fn PlanFile::subject(self : PlanFile) -> @app.WireFindingSubject {
  match self {
    ConfigurationFile(path) => Configuration(path~)
    BundleIndex(path) => Document(path~)
  }
}

///|
/// A problem of the rule plan of the policy root or of a bundle (design
/// SRC-1). The list has no rule plan problem for a policy file that did not
/// load, for an extension that is not usable, or for a merge issue, because
/// the validation reports each of these as a finding of a rule of the merge.
#derive(Eq, Debug)
pub(all) enum RulePlanProblemInput {
  /// A problem of the merge of the layers.
  Merge(@packs.MergeProblem)
  /// A setting that is not valid.
  Setting(file~ : PlanFile, key~ : String, message~ : String)
  /// A configuration file or an index file that did not load.
  NotLoaded(file~ : PlanFile, reason~ : String)
}

///|
/// Raised when a scan file limit is not positive.
#derive(Eq, Debug)
pub(all) suberror ScanLimitError {
  /// A scan limit must be at least 1.
  NonPositiveLimit(Int32)
}

///|
/// A positive file limit for a Markdown scan (`>= 1`).
#derive(Eq, Debug)
pub struct ScanFileLimit {
  priv value : Int32
}

///|
/// Constructs a positive `ScanFileLimit`, refusing values less than 1.
pub fn ScanFileLimit::ScanFileLimit(
  value : Int32,
) -> ScanFileLimit raise ScanLimitError {
  guard value >= 1 else { raise NonPositiveLimit(value) }
  { value, }
}

///|
/// Returns the positive integer limit.
pub fn ScanFileLimit::to_int(self : ScanFileLimit) -> Int32 {
  self.value
}

///|
/// A scan of Markdown files that stopped at its file limit.
#derive(Eq, Debug)
pub(all) enum ScanLimit {
  /// The scan of the Markdown files of the bundle in this folder. The folder
  /// is a path from the workspace root, and is empty for the root.
  Bundle(root~ : String, limit~ : ScanFileLimit)
  /// The scan of the Markdown files outside the bundles.
  OutsideBundles(limit~ : ScanFileLimit)
}

///|
/// Constructs a `ScanLimit::Bundle`, refusing non-positive limits.
pub fn ScanLimit::bundle(
  root~ : String,
  limit~ : Int32,
) -> ScanLimit raise ScanLimitError {
  Bundle(root~, limit=ScanFileLimit::ScanFileLimit(limit))
}

///|
/// Constructs a `ScanLimit::OutsideBundles`, refusing non-positive limits.
pub fn ScanLimit::outside_bundles(
  limit~ : Int32,
) -> ScanLimit raise ScanLimitError {
  OutsideBundles(limit=ScanFileLimit::ScanFileLimit(limit))
}

///|
/// The findings of one validation of the evaluation: of the policy root, or
/// of one bundle.
pub struct ValidationFindings {
  findings : ReadOnlyArray[@knowledge.Finding]
  /// The bundle of the validation, or `None` for the policy root.
  bundle : @okf.Bundle?
  plan : @packs.RulePlan
  /// The file of a finding about the configuration that names no file: the
  /// `index.md` of the bundle, or the configuration file of the policy root.
  config_file : String
}

///|
/// The findings of the validation of the policy root.
pub fn ValidationFindings::of_policy_root(
  findings : ReadOnlyArray[@knowledge.Finding],
  plan~ : @packs.RulePlan,
  config_file~ : String,
) -> ValidationFindings {
  { findings, bundle: None, plan, config_file, }
}

///|
/// The findings of the validation of one bundle.
pub fn ValidationFindings::of_bundle(
  findings : ReadOnlyArray[@knowledge.Finding],
  bundle~ : @okf.Bundle,
  plan~ : @packs.RulePlan,
  index_file~ : String,
) -> ValidationFindings {
  { findings, bundle: Some(bundle), plan, config_file: index_file, }
}

///|
/// What the checks of a workspace reported, as the evaluation has it.
pub struct ProblemInputs {
  validations : ReadOnlyArray[ValidationFindings]
  plan_problems : ReadOnlyArray[RulePlanProblemInput]
  configuration : ReadOnlyArray[ConfigurationProblem]
  scan_limits : ReadOnlyArray[ScanLimit]
  term_audit : ReadOnlyArray[@app.WireTermAuditFinding]
  /// The name of the effective workflow, used as the subject label for a
  /// workflow problem that has no source.
  workflow_name : @app.WireWorkflowName?
  workflow_problems : ReadOnlyArray[@app.WireWorkflowProblem]
  /// The committed configuration file that failed to load/parse for the
  /// workflow policy (as opposed to a post-parse schema error on `workflow`).
  unloaded_workflow_file : String?
  /// Workspace host roots (logical and canonical) to scrub from all projected
  /// problem messages.
  host_roots : ReadOnlyArray[FolderPath]
}

///|
pub fn ProblemInputs::ProblemInputs(
  validations~ : ReadOnlyArray[ValidationFindings] = [],
  plan_problems~ : ReadOnlyArray[RulePlanProblemInput] = [],
  configuration~ : ReadOnlyArray[ConfigurationProblem] = [],
  scan_limits~ : ReadOnlyArray[ScanLimit] = [],
  term_audit~ : ReadOnlyArray[@app.WireTermAuditFinding] = [],
  workflow_name~ : @app.WireWorkflowName? = None,
  workflow_problems~ : ReadOnlyArray[@app.WireWorkflowProblem] = [],
  unloaded_workflow_file~ : String? = None,
  host_roots~ : ReadOnlyArray[FolderPath] = [],
) -> ProblemInputs {
  {
    validations,
    plan_problems,
    configuration,
    scan_limits,
    term_audit,
    workflow_name,
    workflow_problems,
    unloaded_workflow_file,
    host_roots,
  }
}

///|
/// What the shell gives the evaluation of a workspace for the list of
/// problems, besides the rule plans, the bundles and the dictionary.
pub struct ProblemSources {
  /// The Markdown files outside the bundles, by their paths from the
  /// workspace root. The evaluation needs the paths only: no rule reads the
  /// text of such a file.
  stray_paths : ReadOnlyArray[String]
  /// The configuration file of the policy root, for a finding about the
  /// configuration that names no file.
  root_config_file : String
  /// The setting problems, and the configuration and index files that did not
  /// load, of the policy root and of each bundle. The evaluation adds the
  /// merge problems of each plan.
  plan_problems : ReadOnlyArray[RulePlanProblemInput]
  configuration : ReadOnlyArray[ConfigurationProblem]
  scan_limits : ReadOnlyArray[ScanLimit]
  /// Workspace host roots (logical and canonical) to scrub from all projected
  /// problem messages.
  host_roots : ReadOnlyArray[FolderPath]
}

///|
/// The default configuration file of the policy root.
pub let default_root_config_file : String = "mission-control.toml"

///|
pub fn ProblemSources::ProblemSources(
  stray_paths~ : ReadOnlyArray[String] = [],
  root_config_file~ : String = default_root_config_file,
  plan_problems~ : ReadOnlyArray[RulePlanProblemInput] = [],
  configuration~ : ReadOnlyArray[ConfigurationProblem] = [],
  scan_limits~ : ReadOnlyArray[ScanLimit] = [],
  host_roots~ : ReadOnlyArray[FolderPath] = [],
) -> ProblemSources {
  {
    stray_paths,
    root_config_file,
    plan_problems,
    configuration,
    scan_limits,
    host_roots,
  }
}

///|
/// True for a control character of ASCII: U+0000 to U+001F, and U+007F.
fn is_control_character(character : Char) -> Bool {
  let code = character.to_int()
  code < 0x20 || code == 0x7f
}

///|
/// The text of a message with a space in the place of each control character.
/// A row of the list shows one line. The JSON form of a control character has
/// six bytes, so a message of control characters is six times as long in a
/// reply as its limit says.
fn without_control_characters(text : String) -> String {
  guard text.iter().any(is_control_character) else { return text }
  let out = StringBuilder(capacity=text.length())
  for character in text {
    out.write_char(
      if is_control_character(character) {
        ' '
      } else {
        character
      },
    )
  }
  out.to_string()
}

///|
/// Makes a problem from the facts of a check. Workspace host roots are
/// scrubbed, each control character becomes a space, and the message is cut to
/// the limit of a problem message. A line that is less than 1 is not a line,
/// so the problem then has no line.
fn problem_of_check(
  severity : @app.WireFindingSeverity,
  source : @app.WireProblemSource,
  subject : @app.WireFindingSubject,
  line : Int32?,
  text : String,
  host_roots~ : ReadOnlyArray[FolderPath],
) -> @app.WireProblem {
  let scrubbed = scrub_host_roots(text, host_roots)
  let message = @app.ProblemMessage::cut(without_control_characters(scrubbed))
  match line {
    Some(number) if number >= 1 =>
      @app.WireProblem::WireProblem(
        severity~,
        source~,
        subject~,
        line=number,
        message~,
      ) catch {
        LineBelowOne(_) =>
          @app.WireProblem::without_line(severity~, source~, subject~, message~)
      }
    _ => @app.WireProblem::without_line(severity~, source~, subject~, message~)
  }
}

///|
/// The rule that `pkgs/okf/validation.mbt:671` emits when a setting names a
/// rule that no rule set defines. Kept coupled to `validation.mbt`'s message
/// format (`\`<rule>\``) until OKF exposes a structured unknown-rule field.
let unknown_rule_of_settings : @knowledge.RuleName = @knowledge.RuleName::RuleName(
  "validation-config-unknown-rule",
) catch {
  _ => abort("validation-config-unknown-rule is a valid RuleName")
}

///|
/// True when the finding tells again what a problem of the merge of `plan`
/// tells: a setting names a rule that no layer defines. The merge reports the
/// name as the problem `UnknownRule`, with the setting and its file, and
/// gives the name to the validation, which reports it again with this rule.
fn repeats_unknown_rule_problem(
  finding : @knowledge.Finding,
  plan : @packs.RulePlan,
) -> Bool {
  guard finding.rule == unknown_rule_of_settings else { return false }
  for problem in plan.problems() {
    if problem is UnknownRule(rule~, ..) &&
      finding.message.contains("`\{rule}`") {
      return true
    }
  }
  false
}

///|
/// The problems of the findings of one validation.
///
/// A finding of a Prose Term Audit rule gives no problem here: the list has
/// each finding of the audit one time, with the source `TermAudit`. The
/// validation of a bundle gives no problem for a file outside the bundles:
/// the validation of the policy root reports the findings of these files. A
/// finding that tells again an `UnknownRule` problem of the plan gives no
/// problem: the list has the problem of the rule plan.
fn rule_problems_of(
  validation : ValidationFindings,
  host_roots : ReadOnlyArray[FolderPath],
) -> Array[@app.WireProblem] {
  let out : Array[@app.WireProblem] = []
  for finding in validation.findings {
    if is_term_audit_rule(finding.rule) {
      continue
    }
    if finding.subject is Stray(_) && validation.bundle is Some(_) {
      continue
    }
    if repeats_unknown_rule_problem(finding, validation.plan) {
      continue
    }
    out.push(
      problem_of_check(
        severity_to_wire(finding.severity),
        Rule(rule=finding.rule.to_string()),
        finding_subject_to_wire(
          finding,
          validation.bundle,
          validation.plan,
          validation.config_file,
        ),
        finding.line,
        finding.message,
        host_roots~,
      ),
    )
  }
  out
}

///|
/// A name for a layer in a message, such as `the bundle design`.
fn layer_text(layer : @packs.LayerOrigin) -> String {
  match layer {
    PolicyRoot | CommandLine => "the policy root"
    BundleLayer(label) => "the bundle `\{label}`"
  }
}

///|
/// The problem of one rule plan problem. Each has the severity `Error`.
fn rule_plan_problem_of(
  input : RulePlanProblemInput,
  host_roots : ReadOnlyArray[FolderPath],
) -> @app.WireProblem {
  let (subject, text) : (@app.WireFindingSubject, String) = match input {
    Merge(DuplicateDefinition(rule~, source~, layer~)) =>
      (
        PolicyFile(path=source),
        "The rule `\{rule}` has more than one definition in \{layer_text(layer)}.",
      )
    Merge(UnknownRule(rule~, source~, layer~)) => {
      let text = "No layer defines the rule `\{rule}`."
      match change_source_to_wire(source) {
        Setting(file~, key~) => {
          let subject : @app.WireFindingSubject = match layer {
            BundleLayer(_) => Document(path=file)
            PolicyRoot | CommandLine => Configuration(path=file)
          }
          (subject, "\{text} The setting `\{key}` names it.")
        }
        RuleDefinition(source~) =>
          (PolicyFile(path=source), "\{text} A rule definition names it.")
        CommandLineOption(option~) =>
          (
            Other(label=rule.to_string()),
            "\{text} The option `\{option}` names it.",
          )
        Default(source~) =>
          (
            Other(label=rule.to_string()),
            "\{text} A default of `\{source}` names it.",
          )
      }
    }
    Setting(file~, key~, message~) =>
      (file.subject(), "The setting `\{key}` is not valid: \{message}")
    NotLoaded(file~, reason~) => (file.subject(), reason)
  }
  problem_of_check(Error, RulePlan, subject, None, text, host_roots~)
}

///|
fn source_name_rule_text(rule : @app.SourceNameRule) -> String {
  match rule {
    Empty => "it is empty"
    TooLong => "it has more than 64 characters"
    InvalidStart => "its first character is not a lower-case letter or a digit"
    InvalidChar =>
      "it has a character that is not a lower-case letter, a digit, `.`, `_` or `-`"
  }
}

///|
fn discovery_limit_text(limit : @app.DiscoveryLimit) -> String {
  match limit {
    Folders(value) => "its limit of \{value} folders"
    Depth(value) => "its limit of \{value} folder levels"
    Names(value) => "its limit of \{value} top-level names"
  }
}

///|
/// The problem of one configuration problem. A discovery problem is a
/// `Warning`, because the server did its work for the part that it read. Each
/// other problem is an `Error`. The message does not name the file: the
/// subject does.
fn configuration_problem_of(
  input : ConfigurationProblem,
  host_roots : ReadOnlyArray[FolderPath],
) -> @app.WireProblem {
  let (severity, text) : (@app.WireFindingSeverity, String) = match
    input.problem {
    ConfigReadFailed(reason~, ..) =>
      (Error, "The server cannot read the configuration file: \{reason}")
    ConfigParseFailed(reason~, ..) =>
      (Error, "The server cannot parse the configuration file: \{reason}")
    ConfigTooLarge(..) =>
      (Error, "The configuration file is larger than the limit of 1 MiB.")
    InvalidMountName(name~, rule~, ..) =>
      (
        Error,
        "The mount name `\{name}` is not valid: \{source_name_rule_text(rule)}.",
      )
    InvalidBundleEntry(name~, reason~, ..) =>
      (Error, "The bundle entry `\{name}` is not valid: \{reason}")
    InvalidDiscoverySetting(key~, reason~, ..) =>
      (Error, "The discovery setting `\{key}` is not valid: \{reason}")
    DiscoveryLimitReached(strategy~, limit~, ..) =>
      (
        Warning,
        "The discovery strategy `\{strategy}` stopped at \{discovery_limit_text(limit)}. It did not read the other folders.",
      )
    DiscoveryScopeUnreadable(strategy~, reason~, ..) =>
      (
        Warning,
        "The discovery strategy `\{strategy}` cannot read this container: \{reason}",
      )
  }
  problem_of_check(
    severity,
    Configuration,
    input.subject,
    None,
    text,
    host_roots~,
  )
}

///|
/// The problem of a scan that stopped at its file limit: a `Warning` that
/// names the folder and the limit.
fn scan_limit_problem_of(
  input : ScanLimit,
  host_roots : ReadOnlyArray[FolderPath],
) -> @app.WireProblem {
  let (label, text) = match input {
    Bundle(root~, limit~) =>
      (
        if root.is_empty() {
          workspace_root_label
        } else {
          root
        },
        "The scan of the Markdown files of this bundle stopped at its limit of \{limit.to_int()} files. The checks did not read the other files.",
      )
    OutsideBundles(limit~) =>
      (
        workspace_root_label,
        "The scan of the Markdown files outside the bundles stopped at its limit of \{limit.to_int()} files. The list has no problem for the other files.",
      )
  }
  problem_of_check(
    Warning,
    Configuration,
    Other(label~),
    None,
    text,
    host_roots~,
  )
}

///|
/// The problem of one Prose Term Audit finding: a `Warning` for the document,
/// with no line.
fn term_audit_problem_of(
  finding : @app.WireTermAuditFinding,
  host_roots : ReadOnlyArray[FolderPath],
) -> @app.WireProblem {
  problem_of_check(
    Warning,
    TermAudit,
    Document(path=finding.document_path),
    None,
    "Use `\{finding.suggested_label}` in place of `\{finding.term}`.",
    host_roots~,
  )
}

///|
/// The severity of a workflow problem (design SRC-1): `Error` when the server
/// does not use the selected workflow or one of its packs (`NotUsable` and
/// `PackInvalid`), and `Warning` for each other code.
fn workflow_problem_severity(
  code : @app.WireWorkflowProblemCode,
) -> @app.WireFindingSeverity {
  match code {
    NotUsable
    | PackInvalid
    | NestedWorkflowUnknown
    | NestedWorkflowCycle
    | NestedWorkflowLimitExceeded => Error
    OverrideRefused
    | ChangeRefused
    | ChangeNotApplied
    | NameConflict
    | PolicyNotApplied
    | Unknown(_) => Warning
  }
}

///|
/// The subject of a workflow problem from its `WireWorkflowSource` (design
/// SRC-1): `PolicyFile` for `PackFile`, `Configuration` for `Setting`, and
/// `Other` with the workflow name for `BuiltIn` or for no source.
fn workflow_problem_subject(
  source : @app.WireWorkflowSource?,
  workflow_name : @app.WireWorkflowName?,
) -> @app.WireFindingSubject {
  match source {
    Some(PackFile(path)) => PolicyFile(path~)
    Some(Setting(file~, ..)) => Configuration(path=file)
    Some(BuiltIn(name)) => Other(label=name.to_string())
    None =>
      Other(
        label=match workflow_name {
          Some(name) => name.to_string()
          None => default_workflow_label
        },
      )
  }
}

///|
/// The problem of one workflow problem of the effective workflow.
fn workflow_problem_of(
  problem : @app.WireWorkflowProblem,
  workflow_name : @app.WireWorkflowName?,
  host_roots : ReadOnlyArray[FolderPath],
) -> @app.WireProblem {
  problem_of_check(
    workflow_problem_severity(problem.code),
    Workflow(code=problem.code),
    workflow_problem_subject(problem.source, workflow_name),
    None,
    problem.message,
    host_roots~,
  )
}

///|
/// True when a configuration problem tells that the server cannot read or
/// parse the file.
fn is_unloaded_configuration(problem : @app.SourceProblem) -> Bool {
  problem is (ConfigReadFailed(..) | ConfigParseFailed(..) | ConfigTooLarge(..))
}

///|
/// Makes the list of the problems of a workspace from what its checks
/// reported (design SRC-1 and SRV-3). It reads no file.
///
/// - Each finding of a document gives one problem. Two equal findings of one
///   document give two problems.
/// - Problems that are equal in their five fields and are about no document
///   give one problem. The validation of each bundle reports again a finding
///   of the policy root, and the plan of each bundle has again a problem of
///   the policy root.
/// - A configuration file that the server cannot read or parse gives one
///   problem, with the source `Configuration`. The rule plan problem and the
///   workflow file-load failure for the same file are not repeated.
/// - The reply has the order, the counts and the limit of
///   `@app.WorkspaceProblems::of_all`.
pub fn problems_of(
  workspace~ : @app.WorkspaceId,
  inputs~ : ProblemInputs,
) -> @app.WorkspaceProblems {
  let host_roots = inputs.host_roots
  let all : Array[@app.WireProblem] = []
  for validation in inputs.validations {
    all.append(rule_problems_of(validation, host_roots))
  }
  let config_unloaded : Array[@app.WireFindingSubject] = []
  let all_unloaded : Array[@app.WireFindingSubject] = []
  for input in inputs.configuration {
    if is_unloaded_configuration(input.problem) &&
      input.subject is Configuration(..) {
      config_unloaded.push(input.subject)
      all_unloaded.push(input.subject)
    }
    all.push(configuration_problem_of(input, host_roots))
  }
  for input in inputs.plan_problems {
    if input is NotLoaded(file=ConfigurationFile(path), ..) {
      let subject : @app.WireFindingSubject = Configuration(path~)
      if config_unloaded.contains(subject) {
        continue
      }
      all_unloaded.push(subject)
    }
    all.push(rule_plan_problem_of(input, host_roots))
  }
  for input in inputs.scan_limits {
    all.push(scan_limit_problem_of(input, host_roots))
  }
  for finding in inputs.term_audit {
    all.push(term_audit_problem_of(finding, host_roots))
  }
  for problem in inputs.workflow_problems {
    // A committed configuration file that failed to load/parse already has a
    // `Configuration` or `RulePlan` problem; do not repeat the file-load
    // `PackInvalid` for that same file. Post-parse schema errors on `workflow`
    // (where `unloaded_workflow_file` is `None`) are preserved.
    if problem.code is PackInvalid &&
      problem.source is Some(Setting(file~, key="workflow")) &&
      inputs.unloaded_workflow_file == Some(file) &&
      all_unloaded.contains(Configuration(path=file)) {
      continue
    }
    all.push(workflow_problem_of(problem, inputs.workflow_name, host_roots))
  }
  // Equal problems are adjacent in the order of a reply, so one pass removes
  // the repeated ones that are about no document.
  all.sort_by(@app.WireProblem::compare)
  let kept : Array[@app.WireProblem] = []
  for problem in all {
    if !(problem.subject is Document(..)) &&
      kept.last() is Some(previous) &&
      previous == problem {
      continue
    }
    kept.push(problem)
  }
  @app.WorkspaceProblems::of_all(
    workspace~,
    problems=ReadOnlyArray::from_array(kept),
  )
}

///|
pub extend ScanLimitError with Eq::{not_equal, equal}

///|
pub extend ScanLimitError with @debug.Debug::{to_repr}

///|
pub extend ScanFileLimit with Eq::{not_equal, equal}

///|
pub extend ScanFileLimit with @debug.Debug::{to_repr}

///|
pub extend ConfigLayer with Eq::{not_equal, equal}

///|
pub extend ConfigLayer with @debug.Debug::{to_repr}

///|
pub extend ConfigurationProblem with Eq::{not_equal, equal}

///|
pub extend ConfigurationProblem with @debug.Debug::{to_repr}

///|
pub extend PlanFile with Eq::{not_equal, equal}

///|
pub extend PlanFile with @debug.Debug::{to_repr}

///|
pub extend RulePlanProblemInput with Eq::{not_equal, equal}

///|
pub extend RulePlanProblemInput with @debug.Debug::{to_repr}

///|
pub extend ScanLimit with Eq::{not_equal, equal}

///|
pub extend ScanLimit with @debug.Debug::{to_repr}
