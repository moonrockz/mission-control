///|
test "MachineTimeout rejects zero and accepts positive durations" {
  let zero : Result[MachineTimeout, MachineTimeoutError] = Ok(
    MachineTimeout::MachineTimeout(0),
  ) catch {
    err => Err(err)
  }
  assert_eq(zero, Err(ZeroTimeout))
  let ok = MachineTimeout::MachineTimeout(250)
  assert_eq(ok.millis(), 250)
  assert_eq(MachineTimeout::default().millis(), 5000)
}

///|
async test "RealMachine::run rejects tools outside the allow-list" {
  with_limited_folder("mc-machine-allow-", async fn(folder) {
    let cwd = @core.FolderPath::FolderPath(folder, test_platform())
    @async.with_task_group(async fn(reads) {
      let machine = RealMachine::RealMachine(reads)
      let disallowed = @core.ToolName::ToolName("sh")
      let answer = machine.run(
        @core.ToolCall(program=disallowed, args=["-c", "true"], cwd~),
      )
      assert_eq(
        answer,
        @core.ToolAnswer::Failed("tool \"sh\" is not in the allowed tool list"),
      )
    })
  })
}

///|
async test "RealMachine::look classifies folders, files, and missing paths" {
  with_limited_folder("mc-machine-look-", async fn(folder) {
    let platform = test_platform()
    let sub = below(folder, "sub")
    @fs.mkdir(sub)
    let file = below(folder, "note.txt")
    @fs.write_file(file, "hello")
    let missing = below(folder, "nope")
    @async.with_task_group(async fn(reads) {
      let machine = RealMachine::RealMachine(reads)
      assert_eq(
        machine.look(@core.FolderPath::FolderPath(sub, platform)),
        @core.Looked::Folder,
      )
      assert_eq(
        machine.look(@core.FolderPath::FolderPath(file, platform)),
        @core.Looked::File,
      )
      assert_eq(
        machine.look(@core.FolderPath::FolderPath(missing, platform)),
        @core.Looked::Missing,
      )
    })
  })
}

///|
async test "RealMachine::look and names time out without stalling on hung reads" {
  with_limited_folder("mc-machine-timeout-", async fn(folder) {
    let path = @core.FolderPath::FolderPath(folder, test_platform())
    let release = @cond_var.Cond()
    let done = Ref(false)
    @async.with_task_group(async fn(reads) {
      let machine : RealMachine = {
        spawn: run => reads.spawn_bg(run, no_wait=true),
        timeout: MachineTimeout::MachineTimeout(50),
        tool_env: Map([]),
        read_kind: async fn(_) -> @core.Looked noraise {
          while !done.val {
            release.wait()
          }
          @core.Looked::Folder
        },
        read_names: async fn(_) -> @core.Listing noraise {
          while !done.val {
            release.wait()
          }
          @core.Listing::Entries([])
        },
        read_text: async fn(_, _) -> @core.FileText noraise {
          while !done.val {
            release.wait()
          }
          @core.FileText::Found("")
        },
        resolve_real: async fn(p) -> @core.RealPathAnswer noraise {
          while !done.val {
            release.wait()
          }
          @core.RealPathAnswer::Resolved(p)
        },
      }
      assert_eq(machine.look(path), @core.Looked::TimedOut)
      assert_eq(machine.names(path), @core.Listing::Failed("listing timed out"))
      assert_eq(
        machine.read_file(path, @core.ReadLimit::standard()),
        @core.FileText::TimedOut,
      )
      assert_eq(machine.real_path(path), @core.RealPathAnswer::TimedOut)
      done.val = true
      release.broadcast()
    })
  })
}

///|
async test "RealMachine::read_file reads UTF-8 text, reports Missing, and rejects files over 1 MiB" {
  with_limited_folder("mc-machine-read-", async fn(folder) {
    let platform = test_platform()
    let small = below(folder, "small.toml")
    @fs.write_file(small, "key = 'value'\n")
    let big = below(folder, "big.toml")
    let buf = StringBuilder()
    for _ in 0..<(1024 * 1024 + 16) {
      buf.write_char('a')
    }
    @fs.write_file(big, buf.to_string())
    let missing = below(folder, "missing.toml")
    @async.with_task_group(async fn(reads) {
      let machine = RealMachine::RealMachine(reads)
      assert_eq(
        machine.read_file(
          @core.FolderPath::FolderPath(small, platform),
          @core.ReadLimit::standard(),
        ),
        @core.FileText::Found("key = 'value'\n"),
      )
      assert_eq(
        machine.read_file(
          @core.FolderPath::FolderPath(missing, platform),
          @core.ReadLimit::standard(),
        ),
        @core.FileText::Missing,
      )
      assert_eq(
        machine.read_file(
          @core.FolderPath::FolderPath(big, platform),
          @core.ReadLimit::standard(),
        ),
        @core.FileText::TooLarge,
      )
    })
  })
}

///|
async test "RealMachine::read_file honors the read limit" {
  with_limited_folder("mc-machine-limit-", async fn(folder) {
    let file = below(folder, "two-mib.ttl")
    let buf = StringBuilder()
    for _ in 0..<(2 * 1024 * 1024) {
      buf.write_char('a')
    }
    @fs.write_file(file, buf.to_string())
    let path = @core.FolderPath::FolderPath(file, test_platform())
    @async.with_task_group(async fn(reads) {
      let machine = RealMachine::RealMachine(
        reads,
        timeout=MachineTimeout::MachineTimeout(20000),
      )
      match machine.read_file(path, @core.ReadLimit::dictionary()) {
        Found(text) => assert_eq(text.length(), 2 * 1024 * 1024)
        _ => fail("expected Found")
      }
      assert_eq(
        machine.read_file(path, @core.ReadLimit::standard()),
        @core.FileText::TooLarge,
      )
    })
  })
}

///|
async test "RealMachine::real_path resolves canonical folders and reports Missing" {
  with_limited_folder("mc-machine-real-", async fn(folder) {
    let platform = test_platform()
    let sub = below(folder, "sub")
    @fs.mkdir(sub)
    let missing = below(folder, "missing")
    @async.with_task_group(async fn(reads) {
      let machine = RealMachine::RealMachine(reads)
      guard machine.real_path(@core.FolderPath::FolderPath(sub, platform))
        is @core.RealPathAnswer::Resolved(resolved) else {
        fail("expected Resolved real path")
      }
      assert_true(resolved.to_string().has_suffix("sub"))
      assert_eq(
        machine.real_path(@core.FolderPath::FolderPath(missing, platform)),
        @core.RealPathAnswer::Missing,
      )
    })
  })
}

///|
/// A call of `program` with `args` in a folder of the test.
fn tool_call(program : String, args : Array[String]) -> @core.ToolCall raise {
  @core.ToolCall(
    program=@core.ToolName::ToolName(program),
    args=ReadOnlyArray::from_array(args),
    cwd=@core.FolderPath::FolderPath("/repo", Linux),
  )
}

///|
test "the machine refuses gh calls that can write or show a token, and unknown tools" {
  let refused = [
    ("gh", ["pr", "merge", "12"]),
    ("gh", ["api", "repos/o/r"]),
    ("gh", ["auth", "token"]),
    ("gh", ["auth", "status", "--show-token"]),
    ("gh", ["auth", "status", "--show-token=true"]),
    ("gh", ["auth", "status", "-t"]),
    ("gh", ["auth", "status", "-at"]),
    ("gh", ["--repo", "o/r", "pr", "list"]),
    ("gh", []),
    ("sh", ["-c", "true"]),
    ("curl", ["https://example.com"]),
  ]
  for item in refused {
    let call = tool_call(item.0, item.1)
    assert_true(
      tool_refusal(call) is Some(_),
      msg="\{item.0} \{item.1.join(" ")} is refused",
    )
  }
  assert_eq(
    tool_refusal(tool_call("sh", ["-c", "true"])),
    Some("tool \"sh\" is not in the allowed tool list"),
  )
}

///|
test "the machine accepts gh pr list, gh auth status and git" {
  let accepted = [
    (
      "gh",
      [
        "pr", "list", "--state", "open", "--limit", "100", "--json", "number,title",
      ],
    ),
    ("gh", ["auth", "status"]),
    (
      "gh",
      [
        "auth", "status", "--active", "--hostname", "github.com", "--json", "hosts",
      ],
    ),
    ("git", ["status"]),
  ]
  for item in accepted {
    assert_eq(tool_refusal(tool_call(item.0, item.1)), None)
  }
}

///|
async test "RealMachine::run gives a tool an empty standard input" {
  with_limited_folder("mc-machine-stdin-", async fn(folder) {
    let cwd = @core.FolderPath::FolderPath(folder, test_platform())
    @async.with_task_group(async fn(reads) {
      let machine = RealMachine::RealMachine(reads)
      // `git hash-object --stdin` reads the standard input to its end. With
      // the input of a terminal it would wait, and the call would time out.
      let answer = machine.run(
        @core.ToolCall(
          program=@core.ToolName::git(),
          args=["hash-object", "--stdin"],
          cwd~,
        ),
      )
      assert_eq(
        answer,
        Exited(
          code=0,
          stdout="e69de29bb2d1d6434b8b29ae775ad8c2e48c5391\n",
          stderr="",
        ),
      )
    })
  })
}

///|
async test "RealMachine::run delivers standard input and returns raw bytes when requested" {
  with_limited_folder("mc-machine-stdin-bytes-", async fn(folder) {
    let cwd = @core.FolderPath::FolderPath(folder, test_platform())
    @async.with_task_group(async fn(reads) {
      let machine = RealMachine::RealMachine(reads)
      let text_answer = machine.run(
        @core.ToolCall(
          program=@core.ToolName::git(),
          args=["hash-object", "--stdin"],
          cwd~,
          stdin="hello\n",
        ),
      )
      assert_eq(
        text_answer,
        Exited(
          code=0,
          stdout="ce013625030ba8dba906f756967f9e9ca394464a\n",
          stderr="",
        ),
      )
      let bytes_answer = machine.run(
        @core.ToolCall(
          program=@core.ToolName::git(),
          args=["hash-object", "--stdin"],
          cwd~,
          stdin="hello\n",
          output=RawBytes,
        ),
      )
      assert_eq(
        bytes_answer,
        ExitedBytes(
          code=0,
          stdout=@utf8.encode("ce013625030ba8dba906f756967f9e9ca394464a\n"),
          stderr="",
        ),
      )
    })
  })
}

///|
async test "RealMachine reads only the requested raw prefix and distinguishes exact EOF" {
  with_limited_folder("mc-machine-prefix-", async fn(folder) {
    let file = below(folder, "source.md")
    let path = @core.FolderPath(file, test_platform())
    let limit = @core.ReadLimit(4)
    @async.with_task_group(async fn(reads) {
      let machine : &Machine = RealMachine::RealMachine(reads)
      @fs.write_file(file, "abcd" + "x".repeat(1_048_576))
      guard machine.read_prefix(path, limit) is Prefix(prefix, truncated=true) else {
        fail("expected a partial read")
      }
      assert_eq(prefix, b"abcd")
      @fs.write_file(file, "abcd", create_mode=CreateOrTruncate)
      guard machine.read_prefix(path, limit) is Prefix(exact, truncated=false) else {
        fail("expected exact EOF")
      }
      assert_eq(exact, b"abcd")
    })
  })
}

///|
test "the GitHub identity query is fixed and cannot select another user" {
  assert_eq(
    tool_refusal(tool_call("gh", github_user_args.iter().to_array())),
    None,
  )
  for
    args in [
      ["api", "user"],
      ["api", "users/sam"],
      [..github_user_args, "--include"],
    ] {
    assert_true(tool_refusal(tool_call("gh", args)) is Some(_))
  }
}

///|
async test "a GitHub environment override refuses verification before running a tool" {
  for
    key in [
      "GH_TOKEN", "github_token", "GH_ENTERPRISE_TOKEN", "GITHUB_ENTERPRISE_TOKEN",
      "GH_DEBUG",
    ] {
    assert_true(github_override(key))
  }
  assert_false(github_override("GH_CONFIG_DIR"))
  @async.with_task_group(async fn(reads) {
    let machine : &Machine = RealMachine::RealMachine(
      reads,
      tool_env=Map([("GH_TOKEN", "synthetic")]),
    )
    assert_eq(
      machine.run(tool_call("gh", github_user_args.iter().to_array())),
      @core.ToolAnswer::Failed("Use a personal GitHub CLI login."),
    )
  })
}

///|
test "only the fixed single GitHub issue projection is admitted" {
  let issue = @core.IssueLocator::parse(
    "https://github.com/a/calendar/issues/42",
  ).unwrap()
  let args = issue.args()
  let valid = tool_call("gh", args)
  assert_eq(tool_refusal(valid), None)
  for i in 0..<args.length() {
    let altered = args.copy()
    altered[i] = if i == 4 { "POST" } else { "x" }
    assert_true(tool_refusal(tool_call("gh", altered)) is Some(_))
  }
  assert_true(tool_refusal(tool_call("gh", [..args, "--include"])) is Some(_))
  assert_true(tool_refusal({ ..valid, stdin: "extra", }) is Some(_))
  assert_true(tool_refusal({ ..valid, output: RawBytes, }) is Some(_))
}

///|
test "the Discussion reader accepts only the fixed operation, variables and empty stdin" {
  let args = @core.DiscussionLocator::parse(
      "https://github.com/true/123/discussions/73",
    )
    .unwrap()
    .args()
  let valid = tool_call("gh", args)
  assert_eq(tool_refusal(valid), None)
  for i in 0..<args.length() {
    let altered = args.copy()
    altered[i] = if i == 7 { "query=mutation {}" } else { "x" }
    assert_true(tool_refusal(tool_call("gh", altered)) is Some(_))
  }
  assert_true(tool_refusal(tool_call("gh", [..args, "--paginate"])) is Some(_))
  assert_true(tool_refusal({ ..valid, stdin: "extra", }) is Some(_))
  assert_true(tool_refusal({ ..valid, output: RawBytes, }) is Some(_))
}

///|
test "project lookup admits only the fixed query and one literal issue ID" {
  let args = @core.ProjectLookup("true").args()
  assert_eq(args[8], "-f")
  assert_eq(args[9], "issue=true")
  let call = tool_call("gh", args)
  assert_eq(tool_refusal(call), None)
  for i in 0..<args.length() {
    let bad = args.copy()
    bad[i] = if i == 7 { "query=mutation {}" } else { "x" }
    assert_true(tool_refusal(tool_call("gh", bad)) is Some(_))
  }
  assert_true(tool_refusal(tool_call("gh", [..args, "--paginate"])) is Some(_))
  assert_true(tool_refusal({ ..call, stdin: "x", }) is Some(_))
  assert_true(tool_refusal({ ..call, output: RawBytes, }) is Some(_))
}

///|
test "Actions reads allow one exact raw GET for the run or a specific attempt" {
  for suffix in ["", "/attempts/1"] {
    let path = "example/calendar/actions/runs/9001" + suffix
    let args = @core.ActionLocator::parse("https://github.com/" + path)
      .unwrap()
      .args()
    assert_eq(args, [
      "api",
      "--hostname",
      "github.com",
      "--method",
      "GET",
      "repos/" + path,
    ])
    let call = tool_call("gh", args)
    assert_eq(tool_refusal(call), None)
    for i in 0..<args.length() {
      let bad = args.copy()
      bad[i] = if i == 4 { "POST" } else { "changed" }
      assert_true(tool_refusal(tool_call("gh", bad)) is Some(_))
    }
    assert_true(
      tool_refusal(tool_call("gh", [..args, "--jq", ".id"])) is Some(_),
    )
    assert_true(tool_refusal({ ..call, stdin: "x", }) is Some(_))
    assert_true(tool_refusal({ ..call, output: RawBytes, }) is Some(_))
  }
}
