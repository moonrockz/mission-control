// Pure policy-file admission check shared by the CLI and the server (SRV-1).
// Checks real-path containment (when required), file kind, and the 2 MiB size
// limit before any caller reads the file's content.

///|
/// Maximum allowed byte size for a policy file (configuration file, rule pack,
/// standalone Rego policy, or bundle root index): 2 MiB.
pub let max_policy_file_bytes : Int64 = 2_097_152L

///|
/// File system kind observed for a candidate policy file.
#derive(Eq, Debug)
pub(all) enum PolicyFileKind {
  Regular
  Directory
  SymLink
  Other
}

///|
/// Reason why a candidate policy file was refused before reading its content.
#derive(Eq, Debug)
pub(all) enum PolicyFileError {
  OutsideRoot(path~ : String, root~ : String)
  NotRegularFile(path~ : String, kind~ : PolicyFileKind)
  TooLarge(path~ : String, size~ : Int64, limit~ : Int64)
}

///|
/// Human-readable message naming the file path and reason for refusal.
pub fn PolicyFileError::message(self : PolicyFileError) -> String {
  match self {
    OutsideRoot(path~, root~) =>
      "refused policy file `\{path}`: real path escapes `\{root}`"
    NotRegularFile(path~, kind~) =>
      match kind {
        Directory =>
          "refused policy file `\{path}`: path is a folder, not a regular file"
        SymLink =>
          "refused policy file `\{path}`: path is a symbolic link, not a regular file"
        _ => "refused policy file `\{path}`: path is not a regular file"
      }
    TooLarge(path~, size~, limit~) => {
      let limit_text = if limit == max_policy_file_bytes {
        "2 MiB (\{limit} bytes)"
      } else {
        "\{limit} bytes"
      }
      "refused policy file `\{path}`: size \{size} bytes exceeds the limit of \{limit_text}"
    }
  }
}

///|
fn normalize_policy_path(path : String) -> String {
  let slash = path.replace_all(old="\\", new="/")
  // Normalize Windows drive letter to lowercase for case-insensitive root check.
  let normalized = if slash.length() >= 2 && slash.code_unit_at(1) == 58 {
    let drive = slash[:1].to_owned().to_lower()
    drive + slash[1:].to_owned()
  } else {
    slash
  }
  let mut end = normalized.length()
  while end > 1 && normalized.code_unit_at(end - 1) == 47 {
    // Keep "c:/" intact.
    if end == 3 && normalized.code_unit_at(1) == 58 {
      break
    }
    end -= 1
  }
  normalized[:end].to_owned()
}

///|
fn has_parent_segment(path : String) -> Bool {
  for seg in path.split("/") {
    if seg == ".." {
      return true
    }
  }
  false
}

///|
/// True when canonical `real_path` is equal to or strictly inside `root`.
/// Rejects empty paths and any unresolved `..` path segments.
pub fn policy_path_contained_in(real_path : String, root : String) -> Bool {
  let p = normalize_policy_path(real_path)
  let r = normalize_policy_path(root)
  if p.is_empty() || r.is_empty() {
    return false
  }
  if has_parent_segment(p) || has_parent_segment(r) {
    return false
  }
  if p == r {
    return true
  }
  if r == "/" {
    return p.has_prefix("/")
  }
  if r.has_suffix("/") {
    p.has_prefix(r)
  } else {
    p.has_prefix(r + "/")
  }
}

///|
/// Pure pre-read check for a policy file (configuration file, rule pack, or
/// standalone Rego policy). Checks:
/// 1. When `required_root` is `Some(root)`, `real_path` is inside `root`.
/// 2. `kind` is `PolicyFileKind::Regular`.
/// 3. `size` is at most `limit` (default: `max_policy_file_bytes`, 2 MiB).
pub fn check_policy_file(
  display_path~ : String,
  real_path~ : String,
  required_root~ : String? = None,
  kind~ : PolicyFileKind,
  size~ : Int64,
  limit~ : Int64 = max_policy_file_bytes,
) -> Result[Unit, PolicyFileError] {
  if required_root is Some(root) {
    if !policy_path_contained_in(real_path, root) {
      return Err(OutsideRoot(path=display_path, root~))
    }
  }
  if !(kind is Regular) {
    return Err(NotRegularFile(path=display_path, kind~))
  }
  if size < 0L || size > limit {
    return Err(TooLarge(path=display_path, size~, limit~))
  }
  Ok(())
}

///|
pub extend PolicyFileKind with Eq::{not_equal, equal}

///|
pub extend PolicyFileKind with @debug.Debug::{to_repr}

///|
pub extend PolicyFileError with Eq::{not_equal, equal}

///|
pub extend PolicyFileError with @debug.Debug::{to_repr}
