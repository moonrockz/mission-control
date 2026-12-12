///|
/// Pure Git VCS backend implementing `@core.VcsBackend` via `@core.Inquiry[T]`.
/// Requires Git >= 2.36 for `--path-format=absolute` and `worktree list --porcelain -z`.
pub struct GitBackend {}

///|
/// Creates a `GitBackend` instance.
pub fn GitBackend::GitBackend() -> GitBackend {
  GitBackend::{ }
}

///|
/// One parsed non-bare working tree stanza from `git worktree list --porcelain -z`.
#derive(Eq, Debug)
pub(all) struct ParsedWorktree {
  root : @core.FolderPath
  position : @app.Position
  prunable : Bool
  locked : Bool
}

///|
priv enum GitHead {
  OnBranch(line~ : @app.LineName, revision~ : @app.RevisionId)
  UnbornBranch(line~ : @app.LineName)
  DetachedHead(revision~ : @app.RevisionId)
}

///|
priv enum GitStanza {
  BareStore
  Tree(
    root~ : @core.FolderPath,
    head~ : GitHead,
    prunable~ : Bool,
    locked~ : Bool,
  )
}

///|
fn trim_ascii_whitespace(text : String) -> String {
  let chars : Array[Char] = text.iter().collect()
  let mut start = 0
  let mut end = chars.length()
  while start < end && chars[start] is (' ' | '\t' | '\n' | '\r') {
    start += 1
  }
  while end > start && chars[end - 1] is (' ' | '\t' | '\n' | '\r') {
    end -= 1
  }
  let buf = StringBuilder()
  for i in start..<end {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn split_lines(text : String) -> Array[String] {
  let lines : Array[String] = []
  for part in text.split("\n") {
    let trimmed = trim_ascii_whitespace(part.to_owned())
    if !trimmed.is_empty() {
      lines.push(trimmed)
    }
  }
  lines
}

///|
fn is_all_zero_hex(text : String) -> Bool {
  !text.is_empty() && text.iter().all(c => c == '0')
}

///|
fn parse_stanza(
  tokens : Array[String],
  platform : @core.Platform,
) -> GitStanza? {
  guard !tokens.is_empty() else { return None }
  let mut root : @core.FolderPath? = None
  let mut head_raw : String? = None
  let mut branch_raw : String? = None
  let mut is_bare = false
  let mut is_detached = false
  let mut prunable = false
  let mut locked = false
  for token in tokens {
    if token.strip_prefix("worktree ") is Some(path_view) {
      let path_str = path_view.to_owned()
      root = Some(@core.FolderPath::FolderPath(path_str, platform)) catch {
        _ => None
      }
    } else if token.strip_prefix("HEAD ") is Some(rev_view) {
      head_raw = Some(trim_ascii_whitespace(rev_view.to_owned()))
    } else if token.strip_prefix("branch ") is Some(ref_view) {
      let raw_ref = trim_ascii_whitespace(ref_view.to_owned())
      let name = match raw_ref.strip_prefix("refs/heads/") {
        Some(short_ref) => short_ref.to_owned()
        None => raw_ref
      }
      branch_raw = Some(name)
    } else if token == "bare" {
      is_bare = true
    } else if token == "detached" {
      is_detached = true
    } else if token == "prunable" || token.has_prefix("prunable ") {
      prunable = true
    } else if token == "locked" || token.has_prefix("locked ") {
      locked = true
    }
  }
  guard root is Some(worktree_root) else { return None }
  if is_bare {
    return Some(BareStore)
  }
  let head : GitHead? = match (branch_raw, head_raw, is_detached) {
    (Some(branch_text), Some(rev_text), false) =>
      if is_all_zero_hex(rev_text) {
        let line = Some(@app.LineName::LineName(branch_text)) catch {
          _ => None
        }
        line.map(l => UnbornBranch(line=l))
      } else {
        let line = Some(@app.LineName::LineName(branch_text)) catch {
          _ => None
        }
        let rev = Some(@app.RevisionId::RevisionId(rev_text)) catch {
          _ => None
        }
        match (line, rev) {
          (Some(l), Some(r)) => Some(OnBranch(line=l, revision=r))
          _ => None
        }
      }
    (Some(branch_text), None, false) => {
      let line = Some(@app.LineName::LineName(branch_text)) catch { _ => None }
      line.map(l => UnbornBranch(line=l))
    }
    (_, Some(rev_text), _) =>
      if is_all_zero_hex(rev_text) {
        None
      } else {
        let rev = Some(@app.RevisionId::RevisionId(rev_text)) catch {
          _ => None
        }
        rev.map(r => DetachedHead(revision=r))
      }
    _ => None
  }
  match head {
    Some(h) => Some(Tree(root=worktree_root, head=h, prunable~, locked~))
    None => None
  }
}

///|
/// Parses NUL-delimited `git worktree list --porcelain -z` output into typed
/// working trees. Bare repository stanzas are recognized and excluded from the
/// returned list, and malformed individual stanzas are isolated without
/// panicking.
pub fn parse_worktree_list(
  stdout : String,
  platform : @core.Platform,
) -> ReadOnlyArray[ParsedWorktree] {
  let result : Array[ParsedWorktree] = []
  let stanza_tokens : Array[String] = []
  let current = StringBuilder()
  fn flush_stanza() -> Unit {
    if !stanza_tokens.is_empty() {
      match parse_stanza(stanza_tokens, platform) {
        Some(Tree(root~, head~, prunable~, locked~)) => {
          let position : @app.Position = match head {
            OnBranch(line~, revision~) => OnLine(line~, revision~)
            UnbornBranch(line~) => Unborn(line~)
            DetachedHead(revision~) => Detached(revision~)
          }
          result.push({ root, position, prunable, locked, })
        }
        Some(BareStore) | None => ()
      }
      stanza_tokens.clear()
    }
  }
  for c in stdout {
    if c == '\u{0}' {
      let token = current.to_string()
      current.reset()
      if token.is_empty() {
        flush_stanza()
      } else {
        stanza_tokens.push(token)
      }
    } else {
      current.write_char(c)
    }
  }
  if !current.is_empty() {
    stanza_tokens.push(current.to_string())
  }
  flush_stanza()
  ReadOnlyArray::from_array(result)
}

///|
pub impl @core.VcsBackend for GitBackend with fn id(_) {
  @app.BackendId::git()
}

///|
pub impl @core.VcsBackend for GitBackend with fn locate(_, folder) {
  let platform = folder.platform()
  let rev_parse = @core.ToolCall(
    program=@core.ToolName::git(),
    args=[
      "-C",
      folder.to_string(),
      "rev-parse",
      "--path-format=absolute",
      "--git-common-dir",
      "--is-bare-repository",
    ],
    cwd=folder,
  )
  @core.Inquiry::Run(rev_parse, answer => {
    match answer {
      Exited(code=0, stdout~, ..) => {
        let lines = split_lines(stdout)
        guard lines.length() >= 2 else { return Done(None) }
        let store = @core.FolderPath::FolderPath(lines[0], platform) catch {
          _ => return Done(None)
        }
        match lines[1] {
          "true" => Done(Some(BareStore(backend=@app.BackendId::git(), store~)))
          "false" => {
            let toplevel_call = @core.ToolCall(
              program=@core.ToolName::git(),
              args=[
                "-C",
                folder.to_string(),
                "rev-parse",
                "--path-format=absolute",
                "--show-toplevel",
              ],
              cwd=folder,
            )
            Run(toplevel_call, top_answer => {
              match top_answer {
                Exited(code=0, stdout=top_out, ..) => {
                  let top_lines = split_lines(top_out)
                  guard top_lines.get(0) is Some(top_raw) else {
                    return Done(None)
                  }
                  let root = @core.FolderPath::FolderPath(top_raw, platform) catch {
                    _ => return Done(None)
                  }
                  Done(
                    Some(Checkout(backend=@app.BackendId::git(), store~, root~)),
                  )
                }
                _ => Done(None)
              }
            })
          }
          _ => Done(None)
        }
      }
      _ => Done(None)
    }
  })
}

///|
pub impl @core.VcsBackend for GitBackend with fn observe(_, store) {
  let call = @core.ToolCall(
    program=@core.ToolName::git(),
    args=["-C", store.to_string(), "worktree", "list", "--porcelain", "-z"],
    cwd=store,
  )
  @core.Inquiry::Run(call, answer => {
    match answer {
      NotInstalled => Done(NoAnswer(ToolMissing))
      TimedOut => Done(NoAnswer(TimedOut))
      Failed(msg) => Done(NoAnswer(Failed(msg)))
      ExitedBytes(code~, stderr~, ..) => {
        let detail = trim_ascii_whitespace(stderr)
        let msg = if detail.is_empty() {
          "git worktree list exited with code \{code}"
        } else {
          detail
        }
        Done(NoAnswer(Failed(msg)))
      }
      Exited(code~, stdout~, stderr~) =>
        if code != 0 {
          let detail = trim_ascii_whitespace(stderr)
          let msg = if detail.is_empty() {
            "git worktree list exited with code \{code}"
          } else {
            detail
          }
          Done(NoAnswer(Failed(msg)))
        } else {
          let trees = parse_worktree_list(stdout, store.platform())
          fn collect(
            index : Int32,
            acc : Array[@core.Checkout],
          ) -> @core.Inquiry[@core.Observation] {
            match trees.get(index) {
              None => Done(Checkouts(ReadOnlyArray::from_array(acc)))
              Some(tree) =>
                if tree.prunable {
                  let next = acc.copy()
                  next.push({
                    root: tree.root,
                    folder: Missing,
                    position: tree.position,
                  })
                  collect(index + 1, next)
                } else {
                  Look(tree.root, looked => {
                    let folder : @app.FolderState = match looked {
                      Folder => Present
                      File | Missing | TimedOut | Failed(_) => Missing
                    }
                    let next = acc.copy()
                    next.push({
                      root: tree.root,
                      folder,
                      position: tree.position,
                    })
                    collect(index + 1, next)
                  })
                }
            }
          }
          collect(0, [])
        }
    }
  })
}

///|
/// Extracts a human-readable `owner/repo` caption from a Git remote URL
/// (SSH SCP syntax, `ssh://`, `https://`, or `http://`), stripping any
/// credentials and trailing `.git`.
pub fn parse_git_remote_caption(url : String) -> @app.ProjectCaption? {
  let trimmed = trim_ascii_whitespace(url)
  guard !trimmed.is_empty() else { return None }
  let path_part = match trimmed.find("://") {
    Some(scheme_idx) => {
      let after_scheme = trimmed[scheme_idx + 3:].to_owned()
      match after_scheme.find("/") {
        Some(slash_idx) => after_scheme[slash_idx + 1:].to_owned()
        None => ""
      }
    }
    None =>
      // SCP-like syntax: git@github.com:owner/repo.git
      match trimmed.find(":") {
        Some(colon_idx) => trimmed[colon_idx + 1:].to_owned()
        None => trimmed
      }
  }
  let raw_segments : Array[String] = []
  for seg in path_part.split("/") {
    let s = seg.to_owned()
    if !s.is_empty() {
      raw_segments.push(s)
    }
  }
  guard !raw_segments.is_empty() else { return None }
  let last_idx = raw_segments.length() - 1
  let last_seg = raw_segments[last_idx]
  raw_segments[last_idx] = match last_seg.strip_suffix(".git") {
    Some(stem) if stem.length() > 0 => stem.to_owned()
    _ => last_seg
  }
  let candidate = if raw_segments.length() >= 2 {
    "\{raw_segments[last_idx - 1]}/\{raw_segments[last_idx]}"
  } else {
    raw_segments[last_idx]
  }
  Some(@app.ProjectCaption::ProjectCaption(candidate)) catch {
    _ => None
  }
}

///|
/// Built-in Git metadata deriver implementing `@core.MetadataDeriver`.
/// Queries `remote.origin.url` for Git repositories and derives an `owner/repo`
/// caption when available; leaves `title` to the folder/repository name.
pub struct GitMetadataDeriver {}

///|
/// Creates a `GitMetadataDeriver` instance.
pub fn GitMetadataDeriver::GitMetadataDeriver() -> GitMetadataDeriver {
  GitMetadataDeriver::{ }
}

///|
pub impl @core.MetadataDeriver for GitMetadataDeriver with fn infer(_, located) {
  let store : @core.FolderPath? = match located {
    Checkout(backend~, store~, ..) | BareStore(backend~, store~) =>
      if backend == @app.BackendId::git() {
        Some(store)
      } else {
        None
      }
    PlainFolder(_) => None
  }
  match store {
    None => Done(@core.DerivedMetadata::empty())
    Some(store_path) => {
      let call = @core.ToolCall(
        program=@core.ToolName::git(),
        args=[
          "-C",
          store_path.to_string(),
          "config",
          "--get",
          "remote.origin.url",
        ],
        cwd=store_path,
      )
      Run(call, answer => {
        match answer {
          Exited(code=0, stdout~, ..) =>
            Done({ title: None, caption: parse_git_remote_caption(stdout), })
          _ => Done(@core.DerivedMetadata::empty())
        }
      })
    }
  }
}

///|
pub extend ParsedWorktree with Eq::{not_equal, equal}

///|
pub extend ParsedWorktree with @debug.Debug::{to_repr}

///|
pub extend GitBackend with @core.VcsBackend::{id, locate, observe}

///|
pub extend GitMetadataDeriver with @core.MetadataDeriver::{infer}
