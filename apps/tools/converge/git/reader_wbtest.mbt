///|
test "output that is not UTF-8 names the Git call" {
  let args = ["log", "--numstat"]
  let error = try {
    ignore(output_text(args, b"ok\xff\n"))
    None
  } catch {
    error => Some(error)
  }
  guard error is Some(UnreadableOutput(text)) else {
    fail(
      "no UnreadableOutput: \{error.map(e => e.message()).unwrap_or("none")}",
    )
  }
  assert_eq(text, "git log --numstat: the output is not UTF-8")
  assert_eq(output_text(args, b"ok\n"), "ok\n")
}

///|
async test "resolve_git on POSIX skips empty and relative PATH entries" {
  let env : Map[String, String] = Map([
    ("PATH", ":.:./bin:relative:/no-git:/usr/local/bin/:/usr/bin:"),
  ])
  let probed : Array[String] = []
  let found = resolve_git(Linux, env, path => {
    probed.push(path)
    path == "/usr/local/bin/git" || path == "/usr/bin/git" || path == "./git"
  })
  assert_eq(found, "/usr/local/bin/git")
  assert_eq(probed, ["/no-git/git", "/usr/local/bin/git"])
}

///|
async test "resolve_git on Windows handles mixed-case Path, quotes, ignores git.cmd/git.bat, and skips relative entries" {
  let env : Map[String, String] = Map([
    (
      "Path", ";;.;.\\bin;C:relative;C:\\cmd-only;\"C:\\Program Files\\Git\\cmd\";D:/tools/git;\\\\server\\share\\bin",
    ),
    ("pathext", ".CMD;.BAT;.EXE"),
  ])
  let probed : Array[String] = []
  let found = resolve_git(Windows, env, path => {
    probed.push(path)
    path == ".\\git.exe" ||
    path == "git.exe" ||
    path == "C:\\cmd-only\\git.cmd" ||
    path == "C:\\cmd-only\\git.bat" ||
    path == "C:\\Program Files\\Git\\cmd\\git.exe"
  })
  assert_eq(found, "C:\\Program Files\\Git\\cmd\\git.exe")
  assert_eq(probed, [
    "C:\\cmd-only\\git.exe", "C:\\Program Files\\Git\\cmd\\git.exe",
  ])
}

///|
async test "resolve_git on Windows supports UNC and forward-slash roots and searches only git.exe" {
  let env : Map[String, String] = Map([
    ("PATH", "relative;\"D:/tools/\";\\\\server\\share\\git"),
  ])
  let probed : Array[String] = []
  let found = resolve_git(Windows, env, path => {
    probed.push(path)
    path == "\\\\server\\share\\git\\git.exe"
  })
  assert_eq(found, "\\\\server\\share\\git\\git.exe")
  assert_eq(probed, ["D:/tools/git.exe", "\\\\server\\share\\git\\git.exe"])
}

///|
async test "resolve_git raises GitNotStarted when git is absent from absolute PATH folders" {
  for
    case in [
      (@types.Platform::Linux, Map([("PATH", ":.:./bin:")])),
      (@types.Platform::Linux, Map([])),
      (@types.Platform::Windows, Map([("Path", ";.;C:relative;\"\"")])),
      (@types.Platform::Windows, Map([])),
    ] {
    let (platform, env) = case
    let error = try {
      ignore(resolve_git(platform, env, _ => true))
      None
    } catch {
      err => Some(err)
    }
    guard error is Some(GitNotStarted(text)) else {
      fail("expected GitNotStarted")
    }
    assert_eq(text, "git was not found on PATH")
  }
}

///|
async test "is_git_executable skips directories and non-executable files on POSIX" {
  let dir = @fs.tmpdir(prefix="mc-converge-git-probe-")
  defer @fs.rmdir(dir, recursive=true)
  let subdir = "\{dir}/git-dir"
  @fs.mkdir(subdir)
  assert_false(is_git_executable(@async.platform, subdir))
  // Windows has no POSIX execute permission bit; executable checks on Windows
  // match `git.exe` by regular-file existence only.
  if !(@async.platform is Windows) {
    let plain = "\{dir}/git"
    @fs.write_file(plain, "#!/bin/sh\n", create_mode=CreateOrTruncate)
    assert_false(is_git_executable(@async.platform, plain))
  }
}
