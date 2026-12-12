///|
/// Pure cross-platform Git local-environment variable parsing and filtering helpers
/// shared by root `apps/tools` (factory ledger commands) and `apps/tools/port/git`.

///|
/// Host environment matching policy: Git environment variable names are
/// case-insensitive on Windows and case-sensitive on POSIX systems.
#derive(Eq, Debug)
pub(all) enum EnvHost {
  Posix
  Windows
}

///|
/// Parse the output of `git rev-parse --local-env-vars` into non-empty names.
pub fn parse_git_local_env_vars(
  exit_code : Int32,
  stdout : String,
) -> Result[ReadOnlyArray[String], String] {
  if exit_code != 0 {
    return Err(
      "git rev-parse --local-env-vars failed with exit code \{exit_code}",
    )
  }
  let names = stdout
    .split("\n")
    .map(s => s.trim().to_owned())
    .filter(s => !s.is_empty())
    .collect()
  if names.is_empty() {
    return Err("git rev-parse --local-env-vars returned no variable names")
  }
  Ok(ReadOnlyArray::from_array(names))
}

///|
/// Strip repository-local `GIT_*` environment variables so Git commands targeting
/// a specific repository run safely even when invoked inside a Git hook context
/// (`GIT_DIR`, `GIT_INDEX_FILE`, `GIT_WORK_TREE`, etc.). Matching is
/// case-insensitive on Windows.
pub fn filter_git_local_env(
  inherited : Map[String, String],
  local_names : ReadOnlyArray[String],
  host : EnvHost,
) -> Map[String, String] {
  let normalized : Array[String] = match host {
    Posix => local_names.iter().collect()
    Windows => local_names.iter().map(s => s.to_upper()).collect()
  }
  let filtered : Map[String, String] = Map([])
  for key, value in inherited {
    let probe = match host {
      Posix => key
      Windows => key.to_upper()
    }
    if !normalized.contains(probe) {
      filtered[key] = value
    }
  }
  filtered
}

///|
/// Set `name` to `value` in `env`, removing any existing case-variant keys on Windows.
pub fn set_env_var(
  env : Map[String, String],
  name : String,
  value : String,
  host : EnvHost,
) -> Unit {
  if host is Windows {
    let target = name.to_upper()
    let same = env
      .keys()
      .filter(key => key != name && key.to_upper() == target)
      .collect()
    for key in same {
      env.remove(key)
    }
  }
  env[name] = value
}
