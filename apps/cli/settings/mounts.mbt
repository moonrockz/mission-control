///|
/// Maximum configuration file size read by the trust-layered mount loader (1 MiB).
let max_mount_config_bytes : Int32 = 1024 * 1024

///|
/// `workspace.mounts` settings loaded separately per trust tier using the
/// shared 4-target loader in `pkgs/server/core`.
#derive(Eq, Debug)
pub struct WorkspaceMountsConfig {
  result : @core.MountConfigResult
}

///|
async fn run_mount_config_inquiry(
  files : &ConfigFiles,
  platform : @config.Platform,
  inquiry : @core.Inquiry[@core.MountConfigResult],
) -> @core.MountConfigResult noraise {
  let mut step = inquiry
  for _ in 0..<4096 {
    match step {
      Done(result) => return result
      ReadFile(path, next) | ReadFileUpTo(path, _, next) => {
        let ftp : @config.FileTreePath? = Some(
          @config.FileTreePath::from_native(path.to_string(), platform),
        ) catch {
          _ => None
        }
        let answer : @core.FileText = match ftp {
          None => Missing
          Some(tree_path) =>
            match files.read(tree_path) {
              None => Missing
              Some(text) =>
                if text.length() * 4 > max_mount_config_bytes &&
                  @utf8.encode(text).length() > max_mount_config_bytes {
                  TooLarge
                } else {
                  Found(text)
                }
            }
        }
        step = next(answer)
      }
      Names(path, next) => {
        let ftp : @config.FileTreePath? = Some(
          @config.FileTreePath::from_native(path.to_string(), platform),
        ) catch {
          _ => None
        }
        let listing : @core.Listing = match ftp {
          None => Missing
          Some(tree_path) =>
            match files.list(tree_path) {
              None => Missing
              Some(entries) =>
                Entries(
                  ReadOnlyArray::from_iter(entries.iter().map(e => e.name)),
                )
            }
        }
        step = next(listing)
      }
      Look(_, next) => step = next(Missing)
      RealPath(path, next) => step = next(Resolved(path))
      Run(_, next) => step = next(NotInstalled)
    }
  }
  {
    mounts: [],
    problems: [],
    warnings: [],
    errors: [],
    plan: @core.DiscoveryPlan::default(),
  }
}

///|
/// Loads `workspace.mounts` across isolated system, user, project, and local
/// files for `place`, ignoring `MISSION_CONTROL__WORKSPACE__MOUNTS__*`.
pub async fn WorkspaceMountsConfig::load(
  files : &ConfigFiles,
  place : SearchPlace,
) -> WorkspaceMountsConfig noraise {
  let path_platform = place.path_platform()
  let cfg_platform : @config.Platform = match path_platform {
    Linux => Linux
    MacOs => MacOs
    Windows => Windows
  }
  let host_env : @core.HostEnv = {
    platform: path_platform,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: ReadOnlyArray::from_iter(place.env_vars.iter()),
  }
  let result = run_mount_config_inquiry(
    files,
    cfg_platform,
    @core.load_workspace_mounts(None, place.working_dir, host_env),
  )
  { result, }
}

///|
/// The underlying evaluated mounts, problems, warnings, and errors.
pub fn WorkspaceMountsConfig::result(
  self : WorkspaceMountsConfig,
) -> @core.MountConfigResult {
  self.result
}

///|
/// Displays each valid or trust-refused mount as a `config show` setting entry
/// with its origin file.
pub fn WorkspaceMountsConfig::settings(
  self : WorkspaceMountsConfig,
) -> ReadOnlyArray[(String, Json, String)] {
  let out : Array[(String, Json, String)] = []
  for mount in self.result.mounts {
    match mount {
      Accepted(spec) => {
        let key = "workspace.mounts.\{spec.name}"
        let value = Json::object({
          "kind": spec.kind.to_json(),
          "role": Json::string(spec.role.wire_name()),
          "path": Json::string(spec.target().display()),
          "access": Json::string(spec.access().wire_name()),
          "trust": Json::string(spec.trust().wire_name()),
        })
        out.push((key, value, spec.origin.to_string()))
      }
      Refused(r) => {
        if r.reason is InvalidEntry(_) {
          continue
        }
        let key = "workspace.mounts.\{r.name}"
        let fields : Map[String, Json] = {
          "status": Json::string("refused"),
          "reason": Json::string(@core.mount_refusal_summary(r.reason)),
          "trust": Json::string(r.trust.wire_name()),
        }
        if r.kind is Some(k) {
          fields["kind"] = k.to_json()
        }
        if r.role is Some(role) {
          fields["role"] = Json::string(role.wire_name())
        }
        if r.target is Some(t) {
          fields["path"] = Json::string(t)
        }
        out.push((key, Json::object(fields), r.origin.to_string()))
      }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Validation errors and unknown-key warnings from `workspace.mounts`, including
/// file-level size or read problems so `config show` never drops mounts silently.
pub fn WorkspaceMountsConfig::problems(
  self : WorkspaceMountsConfig,
) -> (ReadOnlyArray[SettingProblem], ReadOnlyArray[SettingProblem]) {
  let errors : Array[SettingProblem] = self.result.errors
    .iter()
    .map(d => SettingProblem::{
      key: d.key,
      origin: Some(d.origin.to_string()),
      message: d.message,
    })
    .collect()
  for entry in self.result.problems {
    match entry.problem {
      ConfigTooLarge(origin~) =>
        errors.push({
          key: "workspace.mounts",
          origin: Some(origin.to_string()),
          message: "configuration file exceeds the 1 MiB mount config size limit.",
        })
      ConfigReadFailed(origin~, reason~) =>
        errors.push({
          key: "workspace.mounts",
          origin: Some(origin.to_string()),
          message: "cannot read mount configuration file: \{reason}",
        })
      ConfigParseFailed(..)
      | InvalidMountName(..)
      | InvalidBundleEntry(..)
      | InvalidDiscoverySetting(..)
      | DiscoveryLimitReached(..)
      | DiscoveryScopeUnreadable(..) => ()
    }
  }
  let warnings = ReadOnlyArray::from_iter(
    self.result.warnings
    .iter()
    .map(d => SettingProblem::{
      key: d.key,
      origin: Some(d.origin.to_string()),
      message: d.message,
    }),
  )
  (ReadOnlyArray::from_array(errors), warnings)
}

///|
pub extend WorkspaceMountsConfig with Eq::{not_equal, equal}

///|
pub extend WorkspaceMountsConfig with @debug.Debug::{to_repr}
