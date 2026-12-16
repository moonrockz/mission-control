///|
/// Retain the sync adapter's canonical fingerprint unchanged. Locally compare
/// a second digest with task completion markers removed, so ticking an existing
/// task cannot void an otherwise unchanged review.
fn issue_scope_digest(
  files : ArrayView[(@intent.DocumentPath, String)],
) -> String {
  let entries : Array[(String, String)] = []
  for (path, text) in files {
    let normalized = if path.as_str().has_suffix("/tasks.md") {
      text
      .split("\n")
      .map(line => {
        let trimmed = line.trim_start()
        if trimmed.has_prefix("- [x] ") || trimmed.has_prefix("- [X] ") {
          line
          .to_owned()
          .replace(
            old=if trimmed.has_prefix("- [x] ") { "- [x] " } else { "- [X] " },
            new="- [ ] ",
          )
        } else {
          line.to_owned()
        }
      })
      .collect()
      .join("\n")
    } else {
      text
    }
    entries.push((path.as_str(), normalized))
  }
  intake_hash(ToJson::to_json(entries).stringify())
}

///|
fn App::issue_scope_path(
  self : App,
  ws : ResolvedWorkspace,
  link : @intent.SyncLink,
) -> String {
  let key = intake_hash(
    ToJson::to_json(
      (
        ws.ws_ref,
        link.portable_uri().as_str(),
        link.framework_fingerprint().as_str(),
        link.origin_path().as_str(),
      ),
    ).stringify(),
  )
  self.folder.file("issue-scope-" + key + ".sha256")
}

///|
async fn App::issue_scope_matches(
  self : App,
  ws : ResolvedWorkspace,
  link : @intent.SyncLink,
  files : ArrayView[(@intent.DocumentPath, String)],
) -> Bool noraise {
  if link.framework_fingerprint() ==
    @intent.SemanticFingerprint::of_framework_files(files) {
    return true
  }
  let path = self.issue_scope_path(ws, link)
  try {
    self.check_work_store()
    @fs.kind(path, follow_symlink=false) is Regular &&
    @fs.file_size(path) == 64L &&
    @fs.read_file(path).text() == issue_scope_digest(files)
  } catch {
    _ => false
  }
}
