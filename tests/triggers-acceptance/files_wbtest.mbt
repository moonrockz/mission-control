///|
async test "bounded physical scans keep old files across interruptions and scope saves to one worktree" {
  let root = temp_folder()
  defer @server.remove_tree(root)
  let state = root.child("instance")
  let first = root.child("first")
  let second = root.child("second")
  for folder in [first, second] {
    @fs.mkdir(folder.to_string())
    @fs.mkdir(folder.child("reports").to_string())
    @fs.write_file(
      folder.child("reports").child("a.txt").to_string(),
      "baseline",
    )
  }
  let filter = @sources.Filter(Worktree, ["reports/**"], [], 0)
  let a : @server.TriggerBinding = {
    subscription: subscription(Files(filter), id="first"),
    worktree: first,
    fresh: true,
  }
  let b : @server.TriggerBinding = {
    subscription: subscription(Files(filter), id="second"),
    worktree: second,
    fresh: true,
  }
  let allowed = Ref(true)
  let deliveries = []
  let coverage = []
  let ports = @server.TriggerSourcePorts(
    bindings=() => [a, b],
    permit=(binding, _) => {
      if allowed.val {
        Some(binding.worktree)
      } else {
        None
      }
    },
    accept=h => {
      deliveries.push(h.observation)
      true
    },
    report=(_, result) => coverage.push(result),
  )
  let now = @app.UnixMillis::zero()
  let store = @server.InMemoryLiveRunStore(now=() => now)
  let observer = fn() {
    @server.TriggerObserver(ports, store, state, @server.FakeMachine(), roots=() => {
      [first, second]
    })
  }
  let original = observer()
  original.poll(now)
  @expect.expect(coverage).to_equal([Current(Some(now)), Current(Some(now))])
  @expect.expect(deliveries.length()).to_equal(0)
  try @server.scan_trigger_files(a, ports, state, max_entries=1) catch {
    Incomplete => ()
    e => raise e
  } noraise {
    _ => fail("truncated scan")
  }
  let file = first.child("reports").child("a.txt")
  @fs.write_file(file.to_string(), "new content", create_mode=CreateOrTruncate)
  allowed.val = false
  original.poll(@app.UnixMillis(2000))
  @expect.expect(coverage[2] is ScanFailed(Refused, _, _)).to_equal(true)
  allowed.val = true
  @fs.rename(first.to_string(), root.child("offline").to_string())
  original.poll(@app.UnixMillis(12000))
  @expect.expect(deliveries.length()).to_equal(0)
  @fs.rename(root.child("offline").to_string(), first.to_string())
  let restarted = observer()
  restarted.poll(@app.UnixMillis(40000))
  restarted.poll(@app.UnixMillis(45000))
  @expect.expect(deliveries.length()).to_equal(1)
  @expect.expect_all(s => {
    s.expect(deliveries[0].run).to_equal(a.subscription.run)
    s
    .expect(deliveries[0].fingerprint)
    .to_equal(Some(@runs.sha256_hex(b"new content")))
    s
    .expect(deliveries[0].event)
    .to_equal(FileChanged(Worktree, Modified("reports/a.txt")))
  })
}

///|
async test "external roots require a live permit and cannot redirect into other folders" {
  let root = temp_folder()
  defer @server.remove_tree(root)
  let approved = root.child("approved")
  let outside = root.child("outside")
  let state = root.child("private")
  @fs.mkdir(approved.to_string())
  @fs.mkdir(outside.to_string())
  @fs.write_file(outside.child("result.txt").to_string(), "private")
  let filter = @sources.Filter(External("reports"), ["**/*.txt"], [], 0)
  let b : @server.TriggerBinding = {
    subscription: subscription(Files(filter)),
    worktree: outside,
    fresh: true,
  }
  try @server.scan_trigger_files(b, @server.TriggerSourcePorts(), state) catch {
    Refused => ()
    err => raise err
  } noraise {
    _ => fail("implicit permit")
  }
  let ports = @server.TriggerSourcePorts(permit=(_, _) => Some(approved))
  let before = @server.scan_trigger_files(b, ports, state)
  @fs.write_file(approved.child("result.txt").to_string(), "public")
  let after = @server.scan_trigger_files(b, ports, state, max_entries=1)
  let changes = @sources.FileState(before).observe(
      filter,
      after,
      @app.UnixMillis::zero(),
    ).1
  @expect.expect(changes).to_equal([Created("result.txt")])
  let baseline = @sources.Checkpoint(b.subscription).advance(
    b.subscription,
    Complete(after),
    @app.UnixMillis::zero(),
  )
  let switched = @server.TriggerSourcePorts(permit=(_, _) => Some(outside))
  let elsewhere = @server.scan_trigger_files(b, switched, state)
  try
    baseline.advance(
      b.subscription,
      Complete(elsewhere),
      @app.UnixMillis::zero(),
    )
  catch {
    InvalidCheckpoint => ()
    err => raise err
  } noraise {
    _ => fail("a remap must not compare two different roots")
  }
  let restored = @sources.Checkpoint::restore(b.subscription, baseline.encode())
  let same = restored.advance(
    b.subscription,
    Complete(after),
    @app.UnixMillis::zero(),
  )
  @expect.expect(same.pending()).to_equal(None)
  let count = Ref(0)
  let revoked = @server.TriggerSourcePorts(permit=(_, _) => {
    count.val += 1
    if count.val < 4 {
      Some(approved)
    } else {
      None
    }
  })
  try @server.scan_trigger_files(b, revoked, state) catch {
    Refused => ()
    err => raise err
  } noraise {
    _ => fail("permit loss")
  }
  let redirect = approved.child("redirect")
  @fs.symlink(target=outside.to_string(), redirect.to_string())
  try @server.scan_trigger_files(b, ports, state) catch {
    Refused => ()
    err => raise err
  } noraise {
    _ => fail("link traversal")
  }
  let redirected = @server.TriggerSourcePorts(permit=(_, _) => Some(redirect))
  try @server.scan_trigger_files(b, redirected, state) catch {
    Refused => ()
    err => raise err
  } noraise {
    _ => fail("redirected root")
  }
}
