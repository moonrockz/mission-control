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
fn is_ascii_letter(cu : UInt16) -> Bool {
  (cu >= 65 && cu <= 90) || (cu >= 97 && cu <= 122)
}

///|
fn is_valid_unc_path(slash : String) -> Bool {
  if !slash.has_prefix("//") {
    return false
  }
  let rest = slash[2:].to_owned()
  let mut parts = 0
  for seg in rest.split("/") {
    if parts < 2 {
      if seg.is_empty() {
        return false
      }
      parts += 1
    } else {
      break
    }
  }
  parts >= 2
}

///|
fn normalize_policy_path(path : String) -> String? {
  let slash = path.replace_all(old="\\", new="/")
  if slash.is_empty() {
    return None
  }
  if slash.has_prefix("//") {
    if !is_valid_unc_path(slash) {
      return None
    }
    let lowered = slash.to_lower()
    let mut end = lowered.length()
    while end > 2 && lowered.code_unit_at(end - 1) == 47 {
      end -= 1
    }
    return Some(lowered[:end].to_owned())
  }
  if slash.length() >= 2 &&
    is_ascii_letter(slash.code_unit_at(0)) &&
    slash.code_unit_at(1) == 58 {
    // Reject drive-relative paths like "C:" or "C:a.yaml".
    if slash.length() < 3 || slash.code_unit_at(2) != 47 {
      return None
    }
    let lowered = slash.to_lower()
    let mut end = lowered.length()
    while end > 3 && lowered.code_unit_at(end - 1) == 47 {
      end -= 1
    }
    return Some(lowered[:end].to_owned())
  }
  let mut end = slash.length()
  while end > 1 && slash.code_unit_at(end - 1) == 47 {
    end -= 1
  }
  Some(slash[:end].to_owned())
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
/// Rejects empty paths, bare `//` / `\\` roots, drive-relative Windows paths,
/// and any unresolved `..` path segments.
pub fn policy_path_contained_in(real_path : String, root : String) -> Bool {
  guard normalize_policy_path(real_path) is Some(p) else { return false }
  guard normalize_policy_path(root) is Some(r) else { return false }
  if has_parent_segment(p) || has_parent_segment(r) {
    return false
  }
  if p == r {
    return true
  }
  if r == "/" {
    return p.has_prefix("/") && !p.has_prefix("//")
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
