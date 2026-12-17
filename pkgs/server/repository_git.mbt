///|
/// Keep setup reads and writes independent of ambient repository selection,
/// index files, config, credentials and templates. Never fetch missing objects.
async fn setup_git_output(
  root : @core.FolderPath,
  args : Array[String],
) -> (Int32, String) raise Refusal {
  let null_device = if root.platform() is Windows { "NUL" } else { "/dev/null" }
  let env = Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_ATTR_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", null_device),
    ("GIT_TERMINAL_PROMPT", "0"),
    ("GIT_ALLOW_PROTOCOL", ""),
    ("GIT_NO_LAZY_FETCH", "1"),
    ("GIT_NO_REPLACE_OBJECTS", "1"),
    ("GIT_OPTIONAL_LOCKS", "0"),
    ("GIT_AUTHOR_DATE", "2026-01-12T12:00:00Z"),
    ("GIT_COMMITTER_DATE", "2026-01-12T12:00:00Z"),
  ])
  for key in ["PATH", "SystemRoot", "WINDIR", "PATHEXT"] {
    if @env.get_env_var(key) is Some(value) {
      env[key] = value
    }
  }
  let command = [
    "-c",
    "user.name=Orbit Calendar Demo",
    "-c",
    "user.email=demo@example.invalid",
    "-c",
    "core.hooksPath=" + null_device,
    "-c",
    "core.autocrlf=false",
    "-c",
    "core.fsmonitor=false",
    "-c",
    "protocol.allow=never",
    "-c",
    "commit.gpgSign=false",
    "-c",
    "maintenance.auto=false",
    "-c",
    "gc.auto=0",
    ..args,
  ]
  @async.with_timeout(10000, () => {
    let (input, writer) = @process.write_to_process()
    writer.close()
    let (out, output) = @process.read_from_process()
    let (err, errors) = @process.read_from_process()
    @async.with_task_group(group => {
      let child = group.spawn(() => {
        @process.run(
          "git",
          command,
          cwd=root.to_string(),
          inherit_env=false,
          extra_env=env,
          stdin=input,
          stdout=output,
          stderr=errors,
          no_console_window=true,
        )
      })
      // Drain both bounded pipes. No diagnostics from the checkout enter a reply.
      let stdout = group.spawn(() => read_work_pipe(out))
      let stderr = group.spawn(() => read_work_pipe(err))
      let code = child.wait()
      ignore(stderr.wait())
      (code, @utf8.decode(stdout.wait()))
    })
  }) catch {
    _ => raise Refusal("Cannot run Git. Check the installation and repository.")
  }
}

///|
async fn setup_git(
  root : @core.FolderPath,
  args : Array[String],
) -> Unit raise Refusal {
  let (code, _) = setup_git_output(root, args)
  guard code == 0 else {
    raise Refusal("Git could not prepare this repository.")
  }
}

///|
/// Answer only the checkout role inquiry, using the isolated Git environment
/// for both existing registrations and new admissions.
async fn verify_setup_checkout(
  root : @core.FolderPath,
  store : @core.FolderPath,
) -> Unit raise Refusal {
  let refused = Refusal(
    "Select the root of a local Git repository or a registered workspace.",
  )
  let marker = repository_kind(root.child(".git"))
  guard marker is (Some(Directory) | Some(Regular)) else { raise refused }
  let actual = real_path(root) catch { _ => raise refused }
  guard @core.checkout_role(root, store) is RealPath(_, resolved) &&
    resolved(Resolved(actual)) is Run(call, answer) &&
    call.program == @core.ToolName::git() else {
    raise refused
  }
  let (code, stdout) = setup_git_output(root, call.args.iter().collect())
  guard answer(Exited(code~, stdout~, stderr="")) is Done(Some(primary)) &&
    (if primary { marker is Some(Directory) } else { marker is Some(Regular) }) else {
    raise refused
  }
}

///|
/// The index protects unstaged deletions and new staged files. Overlay the
/// committed tree to include staged deletions as well.
async fn setup_tracked_paths(
  root : @core.FolderPath,
  candidates : Array[String],
) -> Array[String] raise Refusal {
  if candidates.is_empty() {
    return []
  }
  let refused = Refusal(
    "Cannot check tracked files. Check the repository and index.",
  )
  let (status, _) = setup_git_output(root, [
    "rev-parse", "--verify", "--quiet", "HEAD",
  ])
  let args = ["ls-files", "--cached", "-z"]
  match status {
    0 => args.push("--with-tree=HEAD")
    1 => {
      let (symbol, branch) = setup_git_output(root, [
        "symbolic-ref", "-q", "HEAD",
      ])
      guard symbol == 0 && branch.has_prefix("refs/heads/") else {
        raise refused
      }
      let (exists, _) = setup_git_output(root, [
        "show-ref",
        "--verify",
        "--quiet",
        branch.trim().to_owned(),
      ])
      guard exists == 1 else { raise refused }
    }
    _ => raise refused
  }
  args.push("--")
  for path in candidates {
    args.push(":(literal,icase)" + path)
    // A deleted file can also occupy an ancestor of a template. Match
    // the ancestor itself: a literal directory would enumerate the entire
    // bundle. The glob's character class matches just the first character.
    let mut rest = path[:]
    while rest.rev_split_once("/") is Some((parent, _)) {
      guard !parent.is_empty() else { raise refused }
      args.push(
        ":(glob,icase)[" + parent[:1].to_owned() + "]" + parent[1:].to_owned(),
      )
      rest = parent
    }
  }
  let (code, files) = setup_git_output(root, args)
  guard code == 0 else { raise refused }
  let names = files
    .to_lower()
    .split("\u{0}")
    .filter(name => !name.is_empty())
    .collect()
  candidates.filter(path => {
    let key = path.to_lower()
    names
    .iter()
    .any(name => {
      name == key[:] ||
      name.has_prefix(key + "/") ||
      key.has_prefix(name.to_owned() + "/")
    })
  })
}
