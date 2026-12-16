///|
/// A folder check that a test can hold. The check of a held folder does not
/// answer until the test releases it.
priv struct Checks {
  held : Set[String]
  /// The folders of the checks that started, in their order.
  started : Array[String]
  mut running : Int32
  /// The largest number of checks that ran at the same time.
  mut most : Int32
}

///|
fn Checks::Checks() -> Checks {
  { held: Set([]), started: [], running: 0, most: 0, }
}

///|
/// The check for `FolderStates`.
async fn Checks::check(
  self : Checks,
  folder : @core.FolderPath,
) -> @app.FolderState noraise {
  let path = folder.to_string()
  self.started.push(path)
  self.running += 1
  self.most = self.most.max(self.running)
  defer {
    self.running -= 1
  }
  while self.held.contains(path) {
    @async.sleep(2)
  }
  folder_state(folder)
}

///|
/// Runs a test with a new folder. The test defaults to 60 seconds, because a call
/// that waits for a held folder without a limit does not end. Matches `with_case`'s
/// 60-second folder-state limit so heavy wasm suites on emulated Windows do not
/// hit a tighter outer deadline.
async fn with_limited_folder(
  prefix : String,
  run : async (String) -> Unit,
  fixture_timeout_ms~ : Int32 = 60_000,
) -> Unit {
  with_folder(prefix, async fn(folder) {
    @async.with_timeout(fixture_timeout_ms, () => run(folder))
  })
}

///|
/// Runs a test with folder states that have a short limit, and with three
/// folders: `a`, `b` and `c`.
async fn with_states(
  limit : Duration,
  run : async (FolderStates, Checks, Array[@core.FolderPath]) -> Unit,
) -> Unit {
  with_limited_folder("mc-states-", async fn(folder) {
    let folders = []
    for name in ["a", "b", "c"] {
      let path = below(folder, name)
      @fs.mkdir(path)
      folders.push(@core.FolderPath(path, test_platform()))
    }
    let checks = Checks()
    @async.with_task_group(async fn(group) {
      let states = FolderStates(
        group,
        check=folder => checks.check(folder),
        limit~,
      )
      run(states, checks, folders)
    })
  })
}

///|
async test "the states of many folders are read at the same time" {
  with_states(Duration(2000), async fn(states, checks, folders) {
    for folder in folders {
      assert_false(states.is_known(folder))
      checks.held.insert(folder.to_string())
    }
    @async.with_task_group(async fn(group) {
      group.spawn_bg(() => states.refresh(folders))
      while checks.running < 3 {
        @async.sleep(1)
      }
      checks.held.clear()
    })
    assert_eq(checks.most, 3)
    assert_eq(folders.map(folder => states.state_of(folder)), [
      Present,
      Present,
      Present,
    ])
  })
}

///|
async test "a folder that does not answer in the limit is missing" {
  with_states(Duration(200), async fn(states, checks, folders) {
    checks.held.insert(folders[1].to_string())
    let start = @async.now()
    states.refresh(folders)
    let time = @async.now() - start
    assert_true(time >= 150L && time < 5000L, msg="\{time} ms")
    assert_eq(folders.map(folder => states.state_of(folder)), [
      Present,
      Missing,
      Present,
    ])
  })
}

///|
async test "each folder has one read, and a late read does not make a call wait again" {
  with_states(Duration(2000), async fn(states, checks, folders) {
    let held = folders[0]
    checks.held.insert(held.to_string())
    @async.with_task_group(group => {
      for _ in 0..<10 {
        group.spawn_bg(() => states.refresh([held]))
      }
    })
    assert_eq(checks.started, [held.to_string()])
    let start = @async.now()
    // The other folders have new reads, and the late one does not delay them.
    for _ in 0..<10 {
      states.refresh(folders)
    }
    let time = @async.now() - start
    assert_true(time < 1500L, msg="\{time} ms")
    assert_eq(
      checks.started.filter(path => path == held.to_string()).length(),
      1,
    )
    // The late answer counts, and the next call reads again.
    checks.held.clear()
    while checks.running > 0 {
      @async.sleep(1)
    }
    assert_eq(states.state_of(held), Present)
    checks.started.clear()
    states.refresh([held])
    assert_eq(checks.started, [held.to_string()])
  })
}

///|
async test "a cancelled call leaves the read for the next call" {
  with_states(Duration(2000), async fn(states, checks, folders) {
    let held = folders[0]
    checks.held.insert(held.to_string())
    let done = @async.with_timeout_opt(30, () => states.refresh([held]))
    assert_true(done is None)
    assert_eq(checks.running, 1)
    @async.with_task_group(async fn(group) {
      group.spawn_bg(() => states.refresh([held]))
      @async.sleep(10)
      checks.held.clear()
    })
    assert_eq(checks.started.length(), 1)
    assert_eq(states.state_of(held), Present)
  })
}

///|
async test "a folder that a call checked is present without a read" {
  with_states(Duration(200), (states, checks, folders) => {
    states.record_present(folders[0])
    assert_true(states.is_known(folders[0]))
    assert_eq(states.state_of(folders[0]), Present)
    assert_eq(checks.started.length(), 0)
  })
}

///|
async test "a read that ends while a call starts to wait is not missed" {
  with_states(Duration(2000), async fn(_, _, folders) {
    // One of these numbers ends the read between two steps of the call.
    for pauses in 0..<10 {
      @async.with_task_group(async fn(group) {
        let check = async fn(_ : @core.FolderPath) -> @app.FolderState noraise {
          for _ in 0..<pauses {
            @async.pause()
          }
          Present
        }
        let states = FolderStates(group, check~, limit=Duration(2000))
        let start = @async.now()
        states.refresh(folders[:1])
        let time = @async.now() - start
        assert_true(time < 1500L, msg="\{pauses} pauses, \{time} ms")
        assert_eq(states.state_of(folders[0]), Present)
      })
    }
  })
}

///|
async test "an old read does not replace a newer state" {
  with_limited_folder("mc-states-old-", async fn(folder) {
    let item = @core.FolderPath(folder, test_platform())
    let release = Ref(false)
    let answered = Ref(false)
    let started = Ref(0)
    let check = async fn(_ : @core.FolderPath) -> @app.FolderState noraise {
      started.val += 1
      while !release.val {
        @async.sleep(1)
      }
      answered.val = true
      Missing
    }
    @async.with_task_group(async fn(group) {
      let states = FolderStates(group, check~, limit=Duration(100))
      // The read starts, and then a call finds the folder.
      group.spawn_bg(() => states.refresh([item]))
      while started.val == 0 {
        @async.sleep(1)
      }
      states.record_present(item)
      // The limit of the first call, and then the late answer.
      @async.sleep(200)
      assert_eq(states.state_of(item), Present)
      release.val = true
      while !answered.val {
        @async.sleep(1)
      }
      @async.sleep(1)
      assert_eq(states.state_of(item), Present)
      // The next call does not share the old read.
      states.refresh([item])
      assert_eq(started.val, 2)
      assert_eq(states.state_of(item), Missing)
    })
  })
}

///|
async test "an old read does not end the read that follows it" {
  with_limited_folder("mc-states-next-", async fn(folder) {
    let item = @core.FolderPath(folder, test_platform())
    // The number of the checks that can answer, and their answers in order.
    let released = Ref(0)
    let started = Ref(0)
    let check = async fn(_ : @core.FolderPath) -> @app.FolderState noraise {
      started.val += 1
      let number = started.val
      while released.val < number {
        @async.sleep(1)
      }
      if number == 1 {
        Missing
      } else {
        Present
      }
    }
    @async.with_task_group(async fn(group) {
      let states = FolderStates(group, check~, limit=Duration(2000))
      group.spawn_bg(() => states.refresh([item]))
      while started.val < 1 {
        @async.sleep(1)
      }
      states.record_present(item)
      group.spawn_bg(() => states.refresh([item]))
      while started.val < 2 {
        @async.sleep(1)
      }
      released.val = 1
      @async.sleep(20)
      // The second read still runs, so a call shares it.
      group.spawn_bg(() => states.refresh([item]))
      @async.sleep(20)
      assert_eq(started.val, 2)
      released.val = 2
      @async.sleep(20)
      assert_eq(states.state_of(item), Present)
    })
  })
}
