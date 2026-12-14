///|
test "resolve_path_folders drops relative and empty segments on POSIX and Windows" {
  let posix_env : Map[String, String] = {
    "PATH": ":/usr/local/bin:.:./bin:/usr/bin/:",
  }
  let posix_dirs = @common.resolve_path_folders(posix_env, Linux)
  let win_env : Map[String, String] = {
    "Path": ";C:\\Tools\\;.;relative\\bin;\\\\server\\share\\bin;D:/Apps/",
  }
  let win_dirs = @common.resolve_path_folders(win_env, Windows)
  @expect.expect_all(s => {
    s.expect(posix_dirs).to_equal(["/usr/local/bin", "/usr/bin"])
    s
    .expect(win_dirs)
    .to_equal(["C:\\Tools", "\\\\server\\share\\bin", "D:/Apps"])
  })
}

///|
test "build_child_env enforces explicit allowlist and strips MISSION_CONTROL secrets" {
  let parent : Map[String, String] = {
    "PATH": "/usr/bin",
    "HOME": "/Users/dev",
    "LC_MESSAGES": "en_US.UTF-8",
    "ANTHROPIC_API_KEY": "sk-ant-ok",
    "MISSION_CONTROL_HOME": "/secret/home",
    "MISSION_CONTROL_TOKEN": "tok-secret",
    "MC_INTERNAL_SECRET": "topsecret",
    "CUSTOM_ALLOWED": "yes",
  }
  let child = @common.build_child_env(
    parent,
    ["CUSTOM_ALLOWED", "MISSION_CONTROL_TOKEN"],
    MacOs,
  )
  @expect.expect_all(s => {
    s.expect(child.get("PATH")).to_equal(Some("/usr/bin"))
    s.expect(child.get("LC_MESSAGES")).to_equal(Some("en_US.UTF-8"))
    s.expect(child.get("ANTHROPIC_API_KEY")).to_equal(Some("sk-ant-ok"))
    s.expect(child.get("CUSTOM_ALLOWED")).to_equal(Some("yes"))
    s.expect(child.get("MC_INTERNAL_SECRET")).to_equal(None)
    s.expect(child.get("MISSION_CONTROL_HOME")).to_equal(None)
    s.expect(child.get("MISSION_CONTROL_TOKEN")).to_equal(None)
  })
}

///|
test "build_child_env passes OS account identifiers per platform for credential stores" {
  let parent : Map[String, String] = {
    "USER": "damian",
    "LOGNAME": "damian",
    "user": "lowercase-non-os-secret",
    "logname": "lowercase-logname-secret",
    "lc_secret": "lowercase-lc-secret",
    "http_proxy": "http://proxy.local:8080",
    "USERNAME": "DamianWin",
    "UNRELATED_SECRET": "do-not-leak",
    "MISSION_CONTROL_USER": "strip-me",
    "mission_control_token": "strip-lowercase-secret",
  }
  let mac_env = @common.build_child_env(parent, [], MacOs)
  let linux_env = @common.build_child_env(parent, [], Linux)
  let win_env = @common.build_child_env(parent, [], Windows)
  let win_mixed_case = @common.build_child_env(
    { "Username": "MixedCaseWin", "USER": "unix-user" },
    [],
    Windows,
  )
  @expect.expect_all(s => {
    // macOS & Linux: uppercase USER/LOGNAME & standard lowercase http_proxy allowed;
    // Windows USERNAME and lowercase POSIX lookalikes (`user`, `logname`, `lc_secret`) stripped.
    s.expect(mac_env.get("USER")).to_equal(Some("damian"))
    s.expect(mac_env.get("LOGNAME")).to_equal(Some("damian"))
    s
    .expect(mac_env.get("http_proxy"))
    .to_equal(Some("http://proxy.local:8080"))
    s.expect(mac_env.get("user")).to_equal(None)
    s.expect(mac_env.get("logname")).to_equal(None)
    s.expect(mac_env.get("lc_secret")).to_equal(None)
    s.expect(mac_env.get("USERNAME")).to_equal(None)
    s.expect(mac_env.get("UNRELATED_SECRET")).to_equal(None)
    s.expect(mac_env.get("MISSION_CONTROL_USER")).to_equal(None)
    s.expect(mac_env.get("mission_control_token")).to_equal(None)
    s.expect(linux_env.get("USER")).to_equal(Some("damian"))
    s.expect(linux_env.get("LOGNAME")).to_equal(Some("damian"))
    s.expect(linux_env.get("user")).to_equal(None)
    s.expect(linux_env.get("logname")).to_equal(None)
    s.expect(linux_env.get("lc_secret")).to_equal(None)
    s.expect(linux_env.get("USERNAME")).to_equal(None)
    // Windows: USERNAME (case-insensitive) allowed; POSIX USER/LOGNAME & MISSION_CONTROL_* stripped.
    s.expect(win_env.get("USERNAME")).to_equal(Some("DamianWin"))
    s.expect(win_env.get("USER")).to_equal(None)
    s.expect(win_env.get("LOGNAME")).to_equal(None)
    s.expect(win_env.get("UNRELATED_SECRET")).to_equal(None)
    s.expect(win_env.get("MISSION_CONTROL_USER")).to_equal(None)
    s.expect(win_env.get("mission_control_token")).to_equal(None)
    s.expect(win_mixed_case.get("Username")).to_equal(Some("MixedCaseWin"))
    s.expect(win_mixed_case.get("USER")).to_equal(None)
  })
}

///|
test "validate_extra_args blocks security-sensitive and wire-format flags" {
  let blocked_cases : Array[Array[String]] = [
    ["--permission-mode", "bypassPermissions"],
    ["--permission-mode=bypassPermissions"],
    ["--dangerously-skip-permissions"],
    ["--dangerously-custom"],
    ["-s", "danger-full-access"],
    ["--sandbox=danger-full-access"],
    ["--tools", "Bash"],
    ["--output-format", "text"],
    ["-c", "sandbox_mode=danger-full-access"],
    ["--config=approval_policy=never"],
    ["--worktree"],
    ["-C", "/etc"],
    ["-C/etc"],
    ["-sworkspace-write"],
    ["-csandbox_mode=danger-full-access"],
    ["--full-auto"],
    ["--yolo"],
    ["-a", "never"],
    ["-anever"],
    ["--ask-for-approval", "never"],
    ["--add-dir", "/tmp"],
    ["-r", "sess-1"],
    ["-rsess-1"],
    ["-wfeat"],
    ["-p"],
    ["--"],
  ]
  for args in blocked_cases {
    let rejected = try {
      @common.validate_extra_args(ReadOnlyArray::from_array(args))
      false
    } catch {
      @common.DisallowedExtraArg(..) => true
      _ => false
    }
    @expect.expect(rejected).to_be_true()
  }
  let ok = try {
    @common.validate_extra_args(["--max-turns", "4"])
    true
  } catch {
    _ => false
  }
  @expect.expect(ok).to_be_true()
}

///|
test "BoundedLineFramer enforces byte cap before UTF-8 decode and rejects invalid UTF-8" {
  let framer = @common.BoundedLineFramer(max_bytes=16)
  let lines = framer.push_chunk(b"{\"a\":1}\r\n{\"b\":2}"[:])
  let tail = framer.finish()
  let oversized = try {
    let f2 = @common.BoundedLineFramer(max_bytes=8)
    let _ = f2.push_chunk(b"123456789"[:])
    false
  } catch {
    @common.StreamLineTooLarge(limit=8) => true
    _ => false
  }
  let bad_utf8 = try {
    let f3 = @common.BoundedLineFramer(max_bytes=64)
    let _ = f3.push_chunk(b"\xff\xfe\n"[:])
    false
  } catch {
    @common.StreamInvalidUtf8 => true
    _ => false
  }
  let bad_json = try {
    @common.validate_jsonl_line("{not json")
    false
  } catch {
    @common.StreamMalformedJson(_) => true
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(lines).to_equal(["{\"a\":1}"])
    s.expect(tail).to_equal(Some("{\"b\":2}"))
    s.expect(oversized).to_be_true()
    s.expect(bad_utf8).to_be_true()
    s.expect(bad_json).to_be_true()
  })
}

///|
test "collect_descendant_pids walks multi-level process trees deepest-first" {
  let ps_out = "  100    1\n  200  100\n  300  200\n  201  100\n  999    1\n"
  let desc = @common.collect_descendant_pids(ps_out, 100)
  @expect.expect(desc).to_equal([300, 201, 200])
}

///|
test "is_windows_spawnable_executable accepts .exe/.com and rejects .cmd/.bat/bare" {
  @expect.expect_all(s => {
    s
    .expect(@common.is_windows_spawnable_executable("C:\\bin\\claude.exe"))
    .to_be_true()
    s
    .expect(@common.is_windows_spawnable_executable("C:\\bin\\TOOL.COM"))
    .to_be_true()
    s
    .expect(@common.is_windows_spawnable_executable("C:\\bin\\claude.cmd"))
    .to_be_false()
    s
    .expect(@common.is_windows_spawnable_executable("C:\\bin\\claude.bat"))
    .to_be_false()
    s
    .expect(@common.is_windows_spawnable_executable("C:\\bin\\claude"))
    .to_be_false()
  })
}

///|
test "windows_taskkill_path resolves strictly under SystemRoot\\System32\\taskkill.exe" {
  let env_ok : Map[String, String] = { "SystemRoot": "C:\\Windows\\" }
  let env_missing : Map[String, String] = Map([])
  let env_rel : Map[String, String] = { "SYSTEMROOT": "relative\\win" }
  @expect.expect_all(s => {
    s
    .expect(@common.windows_taskkill_path(env_ok).map(p => p.as_string()))
    .to_equal(Some("C:\\Windows\\System32\\taskkill.exe"))
    s.expect(@common.windows_taskkill_path(env_missing)).to_equal(None)
    s.expect(@common.windows_taskkill_path(env_rel)).to_equal(None)
    s
    .expect(@common.windows_taskkill_env(env_ok))
    .to_equal(
      Map([
        ("SystemRoot", "C:\\Windows"),
        ("WINDIR", "C:\\Windows"),
        ("PATH", "C:\\Windows\\System32;C:\\Windows"),
      ]),
    )
    s.expect(@common.windows_taskkill_env(env_missing)).to_equal(Map([]))
    s.expect(@common.windows_taskkill_env(env_rel)).to_equal(Map([]))
  })
}

///|
async test "cancellation kills surviving POSIX helper even when parent exits promptly on SIGTERM" {
  let platform = @common.HostPlatform::current()
  guard !(platform is Windows) else { return }
  let root = @fs.tmpdir(prefix="mc-agents-descendant-kill-")
  defer (@async.protect_from_cancel(() => @fs.rmdir(root, recursive=true)) catch {
    _ => ()
  })
  let helper_pid_file = "\{root}/helper.pid"
  let script_path = "\{root}/parent.sh"
  @fs.write_file(
    script_path,
    @utf8.encode(
      "sh -c 'trap \"\" TERM; sleep 60' </dev/null >/dev/null 2>&1 &\n" +
      "HPID=$!\n" +
      "echo $HPID > \"\{helper_pid_file}\"\n" +
      "trap 'exit 0' TERM\n" +
      "echo '{\"ready\":true}'\n" +
      "while true; do sleep 1; done\n",
    ),
    create_mode=CreateOrTruncate,
    permission=0o644,
  )
  let exe = @common.AbsoluteExecutable("/bin/sh", platform)
  let ready_cond = @cond_var.Cond()
  let ready = Ref(false)
  let env : Map[String, String] = { "PATH": "/usr/bin:/bin" }
  let lifecycle : Array[Int32] = []
  let result = @common.run_streaming_cli(
    exe,
    [script_path],
    working_dir=@core.WorkingDir(root),
    env~,
    platform~,
    grace_ms=250,
    on_spawn=pid => {
      lifecycle.push(pid)
      () => lifecycle.push(-pid)
    },
    on_line=_ => {
      ready.val = true
      ready_cond.broadcast()
    },
    cancel_signal=async fn() {
      while !ready.val {
        ready_cond.wait()
      }
      @async.sleep(40)
    },
  )
  let diag = match result {
    Exited(exit_code~, stderr_summary~) =>
      "Exited(\{exit_code}, \{stderr_summary})"
    FramingFailed(stderr_summary~, ..) => "FramingFailed(\{stderr_summary})"
    Cancelled(stderr_summary~) => "Cancelled(\{stderr_summary})"
  }
  assert_true(ready.val, msg="parent script never became ready: \{diag}")
  assert_true(result is Cancelled(..))
  guard lifecycle is [started, stopped] else {
    fail("expected spawn and cleanup")
  }
  @expect.expect(started > 0 && stopped == -started).to_be_true()
  // Give the init process time to collect the SIGKILLed helper, then assert it is gone!
  let helper = @testkit.ProcessId::read(helper_pid_file)
  let alive = !helper.ends_within()
  // Best-effort cleanup if the assertion fails so we never leak a test process.
  if alive {
    helper.kill()
  }
  @expect.expect(alive).to_be_false()
}

///|
async test "run_streaming_cli pipes 36 KiB prompt payload over child stdin cleanly" {
  let platform = @common.HostPlatform::current()
  guard !(platform is Windows) else { return }
  let root = @fs.tmpdir(prefix="mc-agents-stdin-pipe-")
  defer (@async.protect_from_cancel(() => @fs.rmdir(root, recursive=true)) catch {
    _ => ()
  })
  let script_path = "\{root}/echo_len.sh"
  @fs.write_file(
    script_path,
    @utf8.encode(
      "LEN=$(wc -c | tr -cd '0-9')\n" +
      "printf '{\"stdin_bytes\":%s}\\n' \"${LEN:-0}\"\n",
    ),
    create_mode=CreateOrTruncate,
    permission=0o644,
  )
  let payload = String::make(36_864, 'A')
  let exe = @common.AbsoluteExecutable("/bin/sh", platform)
  let lines : Array[String] = []
  let res = @common.run_streaming_cli(
    exe,
    [script_path],
    working_dir=@core.WorkingDir(root),
    env={ "PATH": "/usr/bin:/bin" },
    platform~,
    stdin_text=Some(payload),
    on_line=l => lines.push(l),
  )
  assert_eq(res, Exited(exit_code=0, stderr_summary=""))
  assert_eq(lines, ["{\"stdin_bytes\":36864}"])
}
