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
      }
      assert_eq(machine.look(path), @core.Looked::TimedOut)
      assert_eq(machine.names(path), @core.Listing::Failed("listing timed out"))
      done.val = true
      release.broadcast()
    })
  })
}
