// Bijective, case-safe, collision-free per-project and per-run stream key
// codecs (design LRUN-1).
//
// Guarantees zero collisions across:
// - Hyphens (`a` + `b-c` vs `a-b` + `c`),
// - Maximum identifier lengths (`ProjectId::short_id()` <= 128, `LiveRunId` <= 64
//   -> encoded run stream name <= 130 ASCII bytes),
// - Case-insensitive filesystems (Windows/macOS: `RunA` -> `r__run_a`,
//   `runa` -> `r_runa`),
// - Windows reserved device names (`p_` and `r_` prefixes prevent `con`, `nul`,
//   `aux`, `com1`..`lpt9`).

///|
/// Encodes a `LiveRunId` into a bijective lowercase-only ASCII key:
/// - `a`..`z`, `0`..`9`, `-` -> literal
/// - `_` -> `__`
/// - `A`..`Z` -> `_<lowercase>`
pub fn encode_run_key(run_id : @app.LiveRunId) -> String {
  let sb = StringBuilder()
  for c in run_id.to_string() {
    if c == '_' {
      sb.write_string("__")
    } else if c >= 'A' && c <= 'Z' {
      sb.write_char('_')
      sb.write_char(c.to_ascii_lowercase())
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Exact inverse of `encode_run_key`. Returns `None` if `encoded` is not a
/// valid canonical encoding of a `LiveRunId`.
pub fn decode_run_key(encoded : String) -> @app.LiveRunId? {
  let chars : Array[Char] = encoded.iter().collect()
  let sb = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '_' {
      if i + 1 >= chars.length() {
        return None
      }
      let next = chars[i + 1]
      if next == '_' {
        sb.write_char('_')
      } else if next >= 'a' && next <= 'z' {
        sb.write_char(next.to_ascii_uppercase())
      } else {
        return None
      }
      i += 2
    } else if (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' {
      sb.write_char(c)
      i += 1
    } else {
      return None
    }
  }
  let raw = sb.to_string()
  Some(@app.LiveRunId(raw)) catch {
    _ => None
  }
}

///|
/// Directory name isolating one project's live run streams inside
/// `<InstanceFolder>/runs/projects/`: `p_<project_short_id>`.
pub fn project_store_dir_name(project_id : @app.ProjectId) -> String {
  "p_\{project_id.short_id()}"
}

///|
/// Stream name inside a project's store: `r_<encode_run_key(run_id)>`.
pub fn run_stream_name(run_id : @app.LiveRunId) -> String {
  "r_\{encode_run_key(run_id)}"
}

///|
/// Exact inverse of `run_stream_name`.
pub fn decode_run_stream_name(stream_name : String) -> @app.LiveRunId? {
  guard stream_name.has_prefix("r_") else { return None }
  decode_run_key(stream_name[2:].to_owned())
}

///|
/// Pure bijective length-prefixed composite key for flat alternate backends:
/// `p<proj_len>:<project_short_id>/r<run_len>:<encoded_run_id>`.
pub fn encode_composite_run_key(
  project_id : @app.ProjectId,
  run_id : @app.LiveRunId,
) -> String {
  let proj = project_id.short_id()
  let encoded_run = encode_run_key(run_id)
  "p\{proj.length()}:\{proj}/r\{encoded_run.length()}:\{encoded_run}"
}

///|
/// Exact inverse of `encode_composite_run_key`.
pub fn decode_composite_run_key(
  composite : String,
) -> (@app.ProjectId, @app.LiveRunId)? {
  guard composite.has_prefix("p") else { return None }
  let after_p = composite[1:].to_owned()
  guard after_p.find(":") is Some(colon1) else { return None }
  let proj_len_str = after_p[:colon1].to_owned()
  let proj_len = @string.parse_int(proj_len_str) catch { _ => return None }
  guard proj_len >= 1 else { return None }
  let rest1 = after_p[colon1 + 1:].to_owned()
  guard rest1.length() >= proj_len + 3 else { return None }
  let proj_short = rest1[:proj_len].to_owned()
  let after_proj = rest1[proj_len:].to_owned()
  guard after_proj.has_prefix("/r") else { return None }
  let after_r = after_proj[2:].to_owned()
  guard after_r.find(":") is Some(colon2) else { return None }
  let run_len_str = after_r[:colon2].to_owned()
  let run_len = @string.parse_int(run_len_str) catch { _ => return None }
  guard run_len >= 1 else { return None }
  let encoded_run = after_r[colon2 + 1:].to_owned()
  guard encoded_run.length() == run_len else { return None }
  let project_id = @app.ProjectId("urn:mc:proj:\{proj_short}") catch {
    _ => return None
  }
  guard decode_run_key(encoded_run) is Some(run_id) else { return None }
  // Ensure canonical round-trip (rejects leading zeros in lengths, etc.)
  guard encode_composite_run_key(project_id, run_id) == composite else {
    return None
  }
  Some((project_id, run_id))
}
