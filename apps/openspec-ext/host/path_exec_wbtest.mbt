///|
test "ProgramName accepts bare executable names and rejects separators or traversal" {
  for
    valid in [
      "git", "openspec", "Git-2_49.exe", "MORE.COM", "node22", "tool_v1.0",
    ] {
    assert_eq(ProgramName(valid).text(), valid)
  }
  let empty : Result[ProgramName, ProgramNameError] = Ok(ProgramName("")) catch {
    err => Err(err)
  }
  assert_eq(empty, Err(EmptyName))
  assert_eq(
    ProgramNameError::EmptyName.message(),
    "executable name must not be empty",
  )
  for
    bad in [
      ".", "..", "a/b", "a\\b", "C:git", "git exe", "git\u{0}exe", "/usr/bin/git",
      "café", "git;cmd",
    ] {
    let parsed : Result[ProgramName, ProgramNameError] = Ok(ProgramName(bad)) catch {
      err => Err(err)
    }
    assert_eq(parsed, Err(InvalidProgramName(bad)))
    assert_true(
      ProgramNameError::InvalidProgramName(bad).message().contains(bad),
    )
  }
}

///|
async test "resolve_executable_with on POSIX skips empty and relative PATH entries" {
  let env : Map[String, String] = Map([
    ("PATH", ":.:./bin:relative:/no-openspec:/usr/local/bin/:/usr/bin:"),
  ])
  let probed : Array[String] = []
  let found = resolve_executable_with(Linux, env, ProgramName("openspec"), path => {
    probed.push(path)
    path == "/usr/local/bin/openspec" ||
    path == "/usr/bin/openspec" ||
    path == "./openspec"
  })
  assert_eq(found.map(p => p.text()), Some("/usr/local/bin/openspec"))
  assert_eq(probed, ["/no-openspec/openspec", "/usr/local/bin/openspec"])
}

///|
async test "resolve_executable_with on Windows ignores relative, drive-relative, malformed UNC/device, and .cmd/.bat entries" {
  let env : Map[String, String] = Map([
    (
      "Path", ";;.;.\\bin;C:relative;\\root-rel;\\\\;\\\\\\;\\\\server;\\\\.\\pipe;\\\\?\\C:\\dev;\"C:\\Tools;v2\\bin\";C:\\cmd-only;\"C:\\Tools\\openspec\";D:/bin/;\\\\server\\share\\bin",
    ),
    ("PATHEXT", ".CMD;.BAT;.EXE"),
  ])
  let probed : Array[String] = []
  let found = resolve_executable_with(Windows, env, ProgramName("openspec"), path => {
    probed.push(path)
    path == ".\\openspec.exe" ||
    path == "openspec.exe" ||
    path == "C:\\cmd-only\\openspec.cmd" ||
    path == "C:\\cmd-only\\openspec.bat" ||
    path == "C:\\Tools\\openspec\\openspec.exe"
  })
  assert_eq(found.map(p => p.text()), Some("C:\\Tools\\openspec\\openspec.exe"))
  assert_eq(probed, [
    "C:\\Tools;v2\\bin\\openspec.exe", "C:\\cmd-only\\openspec.exe", "C:\\Tools\\openspec\\openspec.exe",
  ])
  // Quoted `;` directory resolves when the binary is located there.
  let semicolon_found = resolve_executable_with(
    Windows,
    env,
    ProgramName("openspec"),
    path => path == "C:\\Tools;v2\\bin\\openspec.exe",
  )
  assert_eq(
    semicolon_found.map(p => p.text()),
    Some("C:\\Tools;v2\\bin\\openspec.exe"),
  )
  // Valid UNC `\\server\share\bin` resolves; malformed UNC/device prefixes were skipped.
  let unc_found = resolve_executable_with(
    Windows,
    env,
    ProgramName("openspec"),
    path => path == "\\\\server\\share\\bin\\openspec.exe",
  )
  assert_eq(
    unc_found.map(p => p.text()),
    Some("\\\\server\\share\\bin\\openspec.exe"),
  )
  // Explicit `.com` executable names are preserved on Windows.
  let com_probed : Array[String] = []
  let com_found = resolve_executable_with(
    Windows,
    Map([("PATH", "C:\\Windows\\System32")]),
    ProgramName("more.com"),
    path => {
      com_probed.push(path)
      path == "C:\\Windows\\System32\\more.com"
    },
  )
  assert_eq(
    com_found.map(p => p.text()),
    Some("C:\\Windows\\System32\\more.com"),
  )
  assert_eq(com_probed, ["C:\\Windows\\System32\\more.com"])
}

///|
async test "resolve_executable_with returns None when no absolute PATH directory matches" {
  let openspec = ProgramName("openspec")
  for
    sample in [
      (@types.Platform::Linux, Map([("PATH", ":.:./bin:")])),
      (@types.Platform::Linux, Map([])),
      (
        @types.Platform::Windows,
        Map([("Path", ";.;.\\bin;C:rel;\\root;\\\\;\"\"")]),
      ),
      (@types.Platform::Windows, Map([])),
    ] {
    let (platform, env) = sample
    let found = resolve_executable_with(platform, env, openspec, _ => true)
    assert_true(found is None)
  }
}

///|
async test "openspec_version_in_env never executes a decoy binary planted in the repository working directory" {
  let work = @fs.tmpdir(prefix="mc-openspec-cwd-guard-")
  defer @fs.rmdir(work, recursive=true)
  let repo = join_segment(@async.platform, work, "repo")
  let good_bin_dir = join_segment(@async.platform, work, "bin")
  @fs.mkdir(repo)
  @fs.mkdir(good_bin_dir)
  if @async.platform is Windows {
    // Copy the standalone Windows `curl.exe` (which exits 0 on `--version`
    // regardless of filename or directory) as a planted decoy `openspec.exe`
    // inside `repo`, and also into an absolute `PATH` directory `good_bin_dir`.
    guard resolve_executable(ProgramName("curl")) is Some(real_curl) else {
      fail("expected curl.exe on PATH during Windows regression test")
    }
    let exe_bytes = @fs.read_file(real_curl.text()).binary()
    let decoy = join_segment(Windows, repo, "openspec.exe")
    @fs.write_file(decoy, exe_bytes, create_mode=CreateOrTruncate)
    // Verify the planted decoy itself is a working executable so the test is live.
    let (decoy_code, decoy_out, _) = @process.collect_output(
      decoy,
      ["--version"],
      cwd=repo,
    )
    assert_eq(decoy_code, 0)
    assert_true(decoy_out.text().contains("curl"))
    // 1. With only relative/empty PATH entries, the decoy in `repo` (cwd) MUST
    //    NOT be executed even though it exits 0 on `--version`.
    let relative_env : Map[String, String] = Map([("PATH", ";.;.\\bin;")])
    assert_eq(openspec_version_in_env(repo, relative_env).1, None)
    // 2. Replace the repo decoy with a non-executable stub and place the valid
    //    executable in an absolute PATH directory: resolution MUST execute
    //    the absolute PATH binary rather than the repo CWD file.
    @fs.write_file(decoy, b"not-a-valid-pe", create_mode=CreateOrTruncate)
    let good_exe = join_segment(Windows, good_bin_dir, "openspec.exe")
    @fs.write_file(good_exe, exe_bytes, create_mode=CreateOrTruncate)
    let abs_env : Map[String, String] = Map([("PATH", ".;\{good_bin_dir}")])
    let (_, version) = openspec_version_in_env(repo, abs_env)
    guard version is Some(text) else {
      fail("expected resolved absolute PATH binary to run")
    }
    assert_true(text.contains("curl"))
  } else {
    // On POSIX, plant an executable `openspec` script in `repo` and verify
    // that relative PATH entries never resolve or execute it.
    let decoy = join_segment(@async.platform, repo, "openspec")
    @fs.write_file(
      decoy,
      "#!/bin/sh\necho 2.3.0\n",
      create_mode=CreateOrTruncate,
      permission=0o755,
    )
    let relative_env : Map[String, String] = Map([("PATH", ":.:./bin:")])
    assert_eq(openspec_version_in_env(repo, relative_env).1, None)
    let good_bin = join_segment(@async.platform, good_bin_dir, "openspec")
    @fs.write_file(
      good_bin,
      "#!/bin/sh\necho 2.3.0\n",
      create_mode=CreateOrTruncate,
      permission=0o755,
    )
    let abs_env : Map[String, String] = Map([("PATH", ".:\{good_bin_dir}")])
    assert_eq(openspec_version_in_env(repo, abs_env).1, Some("2.3.0"))
  }
}
