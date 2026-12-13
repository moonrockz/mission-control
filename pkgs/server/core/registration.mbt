///|
/// Verify a checkout in a single Git process without enumerating peers.
/// The third path is the per-worktree Git directory.
pub fn checkout_role(root : FolderPath, store : FolderPath) -> Inquiry[Bool?] {
  RealPath(root, physical => {
    guard physical is Resolved(actual) && actual.same_folder(root) else {
      return Done(None)
    }
    git_answer(root, [
      "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir",
      "--absolute-git-dir",
    ]).map(answer => {
      guard answer is Exited(code=0, stdout~, ..) &&
        lines_of(stdout) is [top, common, directory] else {
        return None
      }
      try {
        let platform = root.platform()
        guard FolderPath(top, platform).same_folder(root) &&
          FolderPath(common, platform).same_folder(store) else {
          return None
        }
        Some(FolderPath(directory, platform).same_folder(store))
      } catch {
        _ => None
      }
    })
  })
}

///|
pub fn inspect_registration(
  root : FolderPath,
  store : FolderPath,
) -> Inquiry[(Checkout, Bool)] {
  let missing : (Checkout, Bool) = (
    { root, folder: Missing, position: Unversioned, },
    false,
  )
  RealPath(root, physical => {
    guard physical is Resolved(actual) && actual.same_folder(root) else {
      return Done(missing)
    }
    git_answer(root, [
      "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir",
      "--absolute-git-dir", "HEAD", "--symbolic-full-name", "HEAD",
    ]).then(result => {
      guard result is Exited(code~, stdout~, ..) &&
        lines_of(stdout) is [top, common, git_dir, .. head] else {
        return Done(missing)
      }
      let platform = root.platform()
      let linked = try {
        guard FolderPath(top, platform).same_folder(root) &&
          FolderPath(common, platform).same_folder(store) else {
          return Done(missing)
        }
        !FolderPath(git_dir, platform).same_folder(store)
      } catch {
        _ => return Done(missing)
      }
      let present = (position : @app.Position) => {
        ({ root, folder: Present, position, }, linked)
      }
      if code != 0 {
        // HEAD has no revision on an unborn branch.
        return git_answer(root, ["symbolic-ref", "--quiet", "HEAD"]).map(symbol => {
          guard symbol is Exited(code=0, stdout~, ..) &&
            stdout.trim().strip_prefix("refs/heads/") is Some(name) &&
            parse_git_branch_name(name.to_owned()) is Some(line) else {
            return missing
          }
          present(Unborn(line~))
        })
      }
      guard head is [hash, symbol] else { return Done(missing) }
      let revision = @app.RevisionId(hash) catch { _ => return Done(missing) }
      if symbol == "HEAD" {
        return Done(present(Detached(revision~)))
      }
      guard symbol.strip_prefix("refs/heads/") is Some(name) &&
        parse_git_branch_name(name.to_owned()) is Some(line) else {
        return Done(missing)
      }
      Done(present(OnLine(line~, revision~)))
    })
  })
}

///|
pub fn registered_checkout(
  root : FolderPath,
  store : FolderPath,
) -> Inquiry[Checkout] {
  inspect_registration(root, store).map(result => result.0)
}

///|
pub fn local_branches(
  store : FolderPath,
) -> Inquiry[ReadOnlyArray[@app.LocalBranch]?] {
  git_answer(store, [
    "for-each-ref", "--format=%(refname)%09%(objectname)%09%(committerdate:unix)",
    "refs/heads",
  ]).map(answer => {
    guard answer is Exited(code=0, stdout~, ..) else { return None }
    let refs = parse_branches(stdout) catch { _ => return None }
    Some(
      refs.map(item => @app.LocalBranch::{
        name: item.name.to_string(),
        tip: item.tip.to_string(),
      }),
    )
  })
}

///|
pub fn git_bind_branch(
  store : FolderPath,
  path : FolderPath,
  branch : String,
  tip : String,
) -> Inquiry[LifecycleOutcome] {
  guard parse_git_branch_name(branch) is Some(line) &&
    line.to_string() == branch else {
    return Done(Refused("Invalid local branch."))
  }
  git_answer(store, ["show-ref", "--verify", "--hash", "refs/heads/\{branch}"]).then(result => {
      guard result is Exited(code=0, stdout~, ..) && stdout.trim() == tip[:] else {
        return Done(
          Refused(
            "The selected branch changed or disappeared. Choose it again.",
          ),
        )
      }
      git_answer(store, [
        "-c",
        "checkout.guess=false",
        "worktree",
        "add",
        "--detach",
        "--no-guess-remote",
        "--",
        path.to_string(),
        "refs/heads/\{branch}",
      ]).then(outcome => {
        guard outcome is Exited(code=0, ..) else {
          return Done(
            Refused(git_error_text(outcome, "check out the selected branch")),
          )
        }
        git_answer(path, ["switch", "--no-guess", branch]).map(switched => {
          match switched {
            Exited(code=0, ..) => Succeeded("Checked out \{branch}.")
            _ =>
              Refused(
                "Created \{path.to_string()} but could not attach the selected branch. Inspect the checkout before binding it.",
              )
          }
        })
      })
    },
  )
}

///|
pub fn Entry::with_registrations(
  self : Entry,
  registrations : SeenWorkspaces,
) -> Entry {
  match self.anchor {
    Repository(backend~, store~, ..) =>
      { ..self, anchor: Repository(backend~, store~, seen=registrations), }
    Folder(_) => self
  }
}

///|
pub fn Entry::membership_revision(self : Entry) -> String {
  let records : Array[String] = [
    self.id.to_string(),
    format_utc_timestamp(self.added),
  ]
  if self.anchor is Repository(seen~, ..) {
    records.push(seen.store_identity.unwrap_or(""))
    records.push(seen.version.to_string())
    records.push(seen.pending().to_string())
    for ws in seen.items() {
      records.push(ws.root.to_string())
    }
    records.push("")
    for ws in seen.history() {
      records.push(ws.root.to_string())
    }
  }
  raw_byte_fingerprint(@utf8.encode(ToJson::to_json(records).stringify()))
}

///|
pub fn ProjectList::registered_roots(
  self : ProjectList,
) -> ReadOnlyArray[FolderPath] {
  let roots = []
  for entry in self.entries() {
    for root in entry.known_roots() {
      roots.push(root)
    }
  }
  ReadOnlyArray::from_array(roots)
}

///|
pub fn is_legacy_project_file(text : String) -> Bool raise ProjectFileError {
  let doc = @toml.parse(text) catch {
    _ => raise Damaged("Invalid project list.")
  }
  decode_format(expect_table(doc, "projects.toml")) == 1
}

///|
/// When no checkout can vouch for the store, distinguish a missing checkout
/// from a broken backend. Do not discover the enclosing repository by mistake.
pub fn check_registered_store(
  store : FolderPath,
) -> Inquiry[@app.UnavailableReason?] {
  git_answer(store, ["rev-parse", "--path-format=absolute", "--git-common-dir"]).map(result => {
      match result {
        NotInstalled => Some(ToolMissing)
        TimedOut => Some(TimedOut)
        Failed(msg) => Some(Failed(msg))
        Exited(code=0, stdout~, ..) => {
          let common = FolderPath(stdout.trim().to_owned(), store.platform()) catch {
            _ => return Some(Failed("Invalid Git directory."))
          }
          if common.same_folder(store) {
            None
          } else {
            Some(StoreMissing)
          }
        }
        _ => Some(Failed("Cannot read the Git repository."))
      }
    },
  )
}
