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
      let answer = machine.run({
        program: disallowed,
        args: ["-c", "true"],
        cwd,
      })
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
