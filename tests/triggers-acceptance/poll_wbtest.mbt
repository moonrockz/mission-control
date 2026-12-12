///|
async test "missing tools back off and a reply from the previous head cannot replace a known result" {
  let root = temp_folder()
  defer @server.remove_tree(root)
  let state = root.child("state")
  let worktree = root.child("checkout")
  @fs.mkdir(worktree.to_string())
  let sub = subscription(PullRequest(@app.LineName("feat/a")))
  let binding : @server.TriggerBinding = {
    subscription: sub,
    worktree,
    fresh: true,
  }
  let head = Ref("0123456789abcdef0123456789abcdef01234567")
  let calls = Ref(0)
  let machine = @server.FakeMachine(on_run=call => {
    if call.program == @core.ToolName::git() {
      return Exited(code=0, stdout=head.val, stderr="")
    }
    calls.val += 1
    if calls.val == 2 {
      return NotInstalled
    }
    let oid = head.val
    if calls.val == 4 {
      head.val = "123456789abcdef0123456789abcdef012345678"
    }
    let state = if calls.val >= 4 { "FAILURE" } else { "SUCCESS" }
    let json : Json = {
      "headRefOid": oid,
      "statusCheckRollup": [{ "status": "COMPLETED", "conclusion": state }],
    }
    Exited(code=0, stdout=json.stringify(), stderr="")
  })
  let observed = []
  let coverage = []
  let ports = @server.TriggerSourcePorts(
    bindings=() => [binding],
    accept=h => {
      observed.push(h.observation)
      true
    },
    report=(_, c) => coverage.push(c),
  )
  let store = @server.InMemoryLiveRunStore(now=() => @app.UnixMillis::zero())
  let observer = @server.TriggerObserver(ports, store, state, machine, roots=() => {
    [worktree]
  })
  for t in [0L, 60000L, 65000L, 70000L, 130000L] {
    observer.poll(@app.UnixMillis(t))
  }
  @expect.expect_all(s => {
    s.expect(calls.val).to_equal(4)
    s.expect(observed.length()).to_equal(0)
    s.expect(coverage[1] is Interrupted(_, 70000L)).to_equal(true)
    s.expect(coverage[4] is Interrupted(_, 140000L)).to_equal(true)
  })
  observer.poll(@app.UnixMillis(140000))
  observer.poll(@app.UnixMillis(200000))
  @expect.expect(observed.map(o => o.event)).to_equal([
    ChecksChanged(Passed, Failed, @app.RevisionId(head.val)),
  ])
}
