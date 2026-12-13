///|
/// A temporary working directory and an explicit environment for one source.
priv struct Transfer {
  program : ProgramPath
  folder : String
  env : Map[String, String]
}

///|
async fn transfer_program(
  name : String,
  folder : String,
  env : Map[String, String],
) -> Transfer {
  guard resolve_executable(ProgramName(name), env~) is Some(program) else {
    raise CannotInspect("missing \{name} on the executable search path")
  }
  let isolated : Map[String, String] = {
    "HOME": folder,
    "XDG_CONFIG_HOME": folder,
    "GIT_CONFIG_NOSYSTEM": "1",
    "GIT_CONFIG_GLOBAL": join_segment(
      @async.platform, folder, "no-global-settings",
    ),
    "GIT_ATTR_NOSYSTEM": "1",
    "GIT_TERMINAL_PROMPT": "0",
  }
  for key in ["PATH", "SystemRoot", "WINDIR", "TEMP", "TMP", "TMPDIR"] {
    if lookup_env_var(@async.platform, env, key) is Some(value) {
      isolated[key] = value
    }
  }
  { program, folder, env: isolated, }
}

///|
/// Join the reader before closing its handle. A cancelled Windows read still
/// needs its completion notification. No shell interprets the selected values.
async fn Transfer::run(
  self : Transfer,
  args : Array[String],
  limit : Int32,
) -> Bytes {
  let (reader, output) = @process.read_from_process()
  defer reader.close()
  defer output.close()
  @async.with_task_group(group => {
    let child = group.spawn(() => {
      @process.run(
        self.program.text(),
        args,
        cwd=self.folder,
        extra_env=self.env,
        inherit_env=false,
        stdout=output,
        no_console_window=true,
        cancel_handler=@process.hard_cancel(),
      )
    })
    let data = Buffer()
    while reader.read_some(max_len=8192) is Some(chunk) {
      guard data.length() + chunk.length() <= limit else {
        raise CannotInspect("source output exceeds \{limit} bytes")
      }
      data.write_bytesview(chunk)
    }
    let code = child.wait()
    guard code == 0 else {
      raise CannotInspect(
        "\{self.program.text()} exited with \{code} during \{args[0]}",
      )
    }
    data.to_bytes()
  })
}

///|
async fn download_package(url : @standards.ArtifactUrl) -> Bytes {
  let folder = @fs.tmpdir(prefix="standards-asset")
  defer @fs.rmdir(folder, recursive=true)
  let transfer = transfer_program("curl", folder, @env.get_env_vars())
  let limit = @package_data.max_package_bytes
  transfer.run(
    [
      "--disable",
      "--fail",
      "--silent",
      "--globoff",
      "--location",
      "--proto",
      "=https",
      "--proto-redir",
      "=https",
      "--max-redirs",
      "5",
      "--connect-timeout",
      "15",
      "--max-time",
      "120",
      "--max-filesize",
      limit.to_string(),
      "--url",
      url.text(),
    ],
    limit,
  )
}

///|
/// Fetch one immutable commit into a fresh bare repository. Reading blobs
/// preserves line endings and avoids checkout filters and export attributes.
async fn committed_standards(
  root : String,
  repo : @standards.GitSource,
  directory : @standards.Path,
) -> @standards.Snapshot {
  let (location, protocol) = match repo.location {
    Local(path) => (selected_path(root, path, directory=true), "file")
    Https(url) => (url.text(), "https")
  }
  let folder = @fs.tmpdir(prefix="standards-git")
  defer remove_tree(@extension.RepositoryPath(folder))
  let git = transfer_program("git", folder, @env.get_env_vars())
  git.env["GIT_ALLOW_PROTOCOL"] = protocol
  let result = @async.with_timeout_opt(120000, () => {
    ignore(git.run(["init", "--bare", "--quiet", "--template=", "."], 4096))
    let revision = match repo.tag {
      None => repo.commit.text()
      Some(tag) => "refs/tags/" + tag.text()
    }
    ignore(
      git.run(
        [
          "fetch", "--quiet", "--no-tags", "--no-recurse-submodules", "--no-auto-maintenance",
          "--depth=1", "--", location, revision,
        ],
        4096,
      ),
    )
    let actual = @utf8.decode(
      git.run(["rev-parse", "--verify", "FETCH_HEAD^{commit}"], 128),
    )
    guard actual.trim() == repo.commit.text() else {
      raise CannotInspect(
        "expected commit \{repo.commit.text()}, resolved \{actual.trim()}",
      )
    }
    git.snapshot(repo.commit, directory)
  })
  guard result is Some(snapshot) else {
    raise CannotInspect("Git transfer timed out")
  }
  snapshot
}

///|
async fn Transfer::snapshot(
  self : Transfer,
  commit : @standards.GitCommit,
  directory : @standards.Path,
) -> @standards.Snapshot {
  let tree = commit.text() + ":" + directory.text()
  let records = @utf8.decode(self.run(["ls-tree", "-rz", tree], 128 * 1024))
  let files : Array[@standards.File] = []
  let mut remaining = @standards.max_bytes
  for record in records.split("\u0000") {
    if record.is_empty() {
      continue
    }
    guard files.length() < @standards.max_files else {
      raise CannotInspect("too many Git files")
    }
    guard record.split("\t").collect() is [meta, name] &&
      meta.split(" ").collect() is ["100644" | "100755", "blob", hash] else {
      raise CannotInspect("expected a regular Git blob")
    }
    let path = @standards.Path(name.to_owned())
    let bytes = self.run(
      ["cat-file", "blob", hash.to_owned()],
      remaining.min(@standards.max_file_bytes),
    )
    remaining -= bytes.length()
    files.push({ path, bytes, })
  }
  @standards.Snapshot(ReadOnlyArray::from_array(files))
}
