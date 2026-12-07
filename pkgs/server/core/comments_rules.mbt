// The pure rules of the comments of a workspace that the server applies: the
// relocator of the archive of an OpenSpec change, the line of
// `.mission-control/.gitattributes` for the logs, and the actor of an event
// from the Git identity of the workspace.

///|
/// The path of the archive folder of OpenSpec changes.
let openspec_archive_text : String = "openspec/changes/archive"

///|
/// The relocator of the archive of an OpenSpec change.
///
/// The OpenSpec CLI moves `openspec/changes/<name>/` to
/// `openspec/changes/archive/<YYYY-MM-DD>-<name>/`, where the date is the day in
/// the local time of the machine. A change whose name already starts with a
/// date and a hyphen (`YYYY-MM-DD-`) keeps its name in the archive.
///
/// - A name that starts with `YYYY-MM-DD-` gives
///   `openspec/changes/archive/<name>/<rest>` when the archive folder has that
///   entry, with no check of the date.
/// - Each other name gives `openspec/changes/archive/<date>-<name>/<rest>` for
///   each entry of the archive folder with a valid date that is not more than
///   one day before the day, in UTC, of the last binding. The local day can be
///   one day before the UTC day. A bare date such as `2025-11-01`, with no
///   hyphen after it, is such a normal name.
pub struct OpenSpecArchive {
  priv archive : @resource.WorkspacePath
}

///|
/// The relocator of the archive of an OpenSpec change.
pub fn OpenSpecArchive::OpenSpecArchive() -> OpenSpecArchive {
  { archive: openspec_archive(), }
}

///|
/// The archive folder, as a workspace path.
fn openspec_archive() -> @resource.WorkspacePath {
  @resource.WorkspacePath(openspec_archive_text) catch {
    _ => abort("openspec/changes/archive is a workspace path")
  }
}

///|
/// The name of the change and the segments below its folder, when `path` is a
/// file below `openspec/changes/<name>/` that is not in the archive.
fn change_of(path : @resource.WorkspacePath) -> (String, ArrayView[String])? {
  let segments = path.segments()
  guard segments.length() >= 4 &&
    segments[0] == "openspec" &&
    segments[1] == "changes" &&
    segments[2] != "archive" else {
    return None
  }
  Some((segments[2], segments[3:]))
}

///|
/// True when `name` starts with `YYYY-MM-DD-`, the pattern
/// `^\d{4}-\d{2}-\d{2}-` of the OpenSpec CLI.
fn has_date_prefix(name : String) -> Bool {
  guard name.length() >= 11 else { return false }
  for index in 0..<11 {
    let unit = name.code_unit_at(index)
    let valid = if index == 4 || index == 7 || index == 10 {
      unit == '-'
    } else {
      unit >= '0' && unit <= '9'
    }
    if !valid {
      return false
    }
  }
  true
}

///|
/// The path `<archive>/<folder>/<rest>`, or `None` when the text is not a
/// workspace path.
fn archived_path(
  folder : String,
  rest : ArrayView[String],
) -> @resource.WorkspacePath? {
  let parts = [openspec_archive_text, folder]
  for segment in rest {
    parts.push(segment)
  }
  Some(@resource.WorkspacePath(parts.join("/"))) catch {
    _ => None
  }
}

///|
pub impl @resource.Relocator for OpenSpecArchive with fn folders_to_list(
  self,
  path,
) {
  match change_of(path) {
    Some(_) => [self.archive]
    None => []
  }
}

///|
pub impl @resource.Relocator for OpenSpecArchive with fn relocate(
  self,
  path,
  bound_at,
  listings,
) {
  guard change_of(path) is Some((name, rest)) else { return [] }
  let entries = listings.get(self.archive).unwrap_or([])
  let found : Array[@resource.WorkspacePath] = []
  if has_date_prefix(name) {
    if entries.contains(name) && archived_path(name, rest) is Some(moved) {
      found.push(moved)
    }
    return found
  }
  let earliest = bound_at.utc_day() - 1L
  for entry in entries {
    guard entry.length() == name.length() + 11 &&
      entry.code_unit_at(10) == '-' &&
      entry.has_suffix(name) &&
      @resource.day_of_date(entry[0:10]) is Some(day) &&
      day >= earliest else {
      continue
    }
    if archived_path(entry, rest) is Some(moved) {
      found.push(moved)
    }
  }
  found.sort()
  found
}

///|
/// The line of `.mission-control/.gitattributes` that Git needs to merge the
/// logs of two branches with no conflict and to keep `LF` in them.
pub let jsonl_attributes_line : String = "*.jsonl text eol=lf merge=union"

///|
/// The text of `.mission-control/.gitattributes` with the line for the logs,
/// or `None` when the text already has the line. Each other line stays as it
/// is. A line is equal when it is equal without the white space around it.
pub fn with_jsonl_attributes(text : String) -> String? {
  for line in text.split("\n") {
    if line.trim() == jsonl_attributes_line {
      return None
    }
  }
  let separator = if text.is_empty() || text.has_suffix("\n") {
    ""
  } else {
    "\n"
  }
  Some(text + separator + jsonl_attributes_line + "\n")
}

///|
/// The actor of the events that a person writes in a workspace: `human:<email>`
/// with the value of `git config user.email` in the workspace, without the
/// white space around it.
///
/// The actor is `human:local` when the workspace is not in a Git work tree,
/// when the value is absent, or when `human:<email>` is not a valid
/// `@resource.Actor`. Git accepts each text as `user.email`, such as
/// `Ana <ana@example.org>`, so a value that is not valid does not stop a comment.
pub fn comments_actor(root : FolderPath) -> Inquiry[@resource.Actor] {
  let fallback = @resource.Actor::local_human()
  let inside : ToolCall = {
    program: ToolName::git(),
    args: ["rev-parse", "--is-inside-work-tree"],
    cwd: root,
  }
  let email : ToolCall = {
    program: ToolName::git(),
    args: ["config", "--get", "user.email"],
    cwd: root,
  }
  Run(inside, answer => {
    guard answer is Exited(code=0, stdout~, ..) && stdout.trim() == "true" else {
      return Done(fallback)
    }
    Run(email, answer => {
      guard answer is Exited(code=0, stdout~, ..) else { return Done(fallback) }
      let address = stdout.trim().to_owned()
      guard !address.is_empty() else { return Done(fallback) }
      Done(@resource.Actor("human:" + address) catch { _ => fallback })
    })
  })
}
