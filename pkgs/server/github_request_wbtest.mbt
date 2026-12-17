///|
async fn Site::account_test_call(
  self : Site,
  body : Json,
  handle? : String,
) -> Reply {
  let headers = [
    ("X-Mission-Control-Secret", self.login.secret.to_text()),
    ("X-Mission-Control-Client", "1".repeat(64)),
  ]
  if handle is Some(value) {
    headers.push(("X-Mission-Control-Review", value))
  }
  let req = parse_raw_http_request(
    request_text(self.login.port, "POST /api/account/github", headers),
  ).unwrap()
  self.github_request(req, () => Ok(@utf8.encode(body.stringify())))
}

///|
async fn Site::test_start(self : Site) -> String {
  let reply = self.account_test_call({ "operation": "start" })
  guard @json.parse(@utf8.decode(reply.body)) is { "handle": String(token), .. } else {
    fail("could not start review")
  }
  token
}

///|
async test "Account rechecks the active login, honors cancellation before commit and refuses replay" {
  with_case(async fn(case) {
    let identity : @app.GitHubIdentity = { id: "123", login: "sam", }
    let active = Ref(identity)
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let machine = FakeMachine::FakeMachine(on_run=call => {
      guard call.program == @core.ToolName::gh() &&
        call.args == github_user_args else {
        return NotInstalled
      }
      ignore(entered.try_put(()) catch { _ => false })
      Exited(
        code=0,
        stdout=ToJson::to_json(active.val).stringify(),
        stderr="synthetic-diagnostic",
      )
    })
    let app = { ..case.app, machine: machine as &Machine, }
    let site = Site::{
      app,
      github: GitHubAttempts(),
      triggers: None,
      login: Login(
        app.folder.name(),
        port=@core.Port(3543),
        secret=new_secret(),
        now=app.now,
      ),
      views: Views(),
      stop: StopRequest(),
      log: _ => (),
      calls: 0,
      idle: Cond(),
    }
    let person = @app.Party::{
      kind: Individual,
      name: "Sam",
      identifier: None,
    }
    let path = app.folder.file("setup.json")
    ignore(
      app.guided_setup({
        action: Record({ party: person, relation: None, }),
        project: None,
        workspace: None,
      }),
    )
    let initial = @fs.read_file(path).text()
    let attempts = site.github
    // An Account without an Individual can link a GitHub user by itself.
    let handle = site.test_start()
    let verified = site.account_test_call(
      { "operation": "verify", "method": "gh" },
      handle~,
    )
    entered.get()
    assert_true(
      @json.parse(@utf8.decode(verified.body))
      is { "state": "select", "account": Null, .. },
    )
    let choose = request => site.account_test_call(request, handle~).status
    assert_true(
      choose({ "operation": "select", "person": null, "existing": true })
      is BadInput,
    )
    assert_true(choose({ "operation": "select" }) is BadInput)
    assert_true(choose({ "operation": "select", "person": null }) is Success)
    let prepare = async fn() -> String {
      let handle = site.test_start()
      let verified = site.account_test_call(
        { "operation": "verify", "method": "gh" },
        handle~,
      )
      assert_true(verified.status is Success)
      entered.get()
      let selected = site.account_test_call(
        {
          "operation": "select",
          "person": ToJson::to_json(person),
          "existing": true,
        },
        handle~,
      )
      assert_true(selected.status is Success)
      assert_false(@utf8.decode(selected.body).contains("synthetic-diagnostic"))
      handle
    }
    let confirm : Json = { "operation": "confirm", "this_is_me": true }
    let changed = prepare()
    active.val = { ..identity, id: "124", }
    assert_true(
      site.account_test_call(confirm, handle=changed).status is Refused,
    )
    entered.get()
    assert_eq(@fs.read_file(path).text(), initial)
    active.val = identity
    let cancelled = prepare()
    @async.with_task_group(group => {
      app.config_write_lock.acquire()
      let pending = group.spawn(() => {
        site.account_test_call(confirm, handle=cancelled)
      })
      entered.get()
      let replay = site.account_test_call(confirm, handle=cancelled)
      let cancel = site.account_test_call(
        { "operation": "cancel" },
        handle=cancelled,
      )
      app.config_write_lock.release()
      assert_true(replay.status is BadInput)
      assert_true(cancel.status is NoContent)
      assert_true(pending.wait().status is Forbidden)
    })
    assert_eq(@fs.read_file(path).text(), initial)
    let handle = prepare()
    assert_true(
      site.account_test_call({ "operation": "confirm" }, handle~).status
      is Refused,
    )
    assert_eq(@fs.read_file(path).text(), initial)
    assert_true(site.account_test_call(confirm, handle~).status is Success)
    assert_true(site.account_test_call(confirm, handle~).status is Forbidden)
    let saved = read_stored_setup(path)
    assert_eq(saved.data.account.unwrap().identities, [identity])
    assert_eq(saved.history.length(), 1)
    let removal = site.test_start()
    let review = site.account_test_call(
      { "operation": "disconnect", "id": "123" },
      handle=removal,
    )
    assert_true(review.status is Success)
    assert_true(
      site.account_test_call(confirm, handle=removal).status is Success,
    )
    let after = read_stored_setup(path)
    assert_eq(after.data.account.unwrap().identities, [])
    assert_eq(after.data.records, saved.data.records)
    assert_eq(after.history.length(), 2)
    assert_eq(site.calls, 0)
    assert_eq(attempts.live.length(), 0)
  })
}

///|
/// Exercise the real loopback listener, independent of any GitHub login.
async fn github_http(
  running : RunningServer,
  headers : Array[(String, String)],
  operation : String,
  review? : String,
) -> Answer {
  let tcp = connect_to(running.port)
  defer tcp.close()
  let body = @utf8.encode(
    ({ "operation": Json::string(operation) } : Json).stringify(),
  )
  let fields = [
    ..headers,
    ("Content-Type", "application/json"),
    ("Content-Length", body.length().to_string()),
  ]
  if review is Some(handle) {
    fields.push(("X-Mission-Control-Review", handle))
  }
  tcp.write(
    request_text(running.port, "POST /api/account/github", fields) +
    @utf8.decode(body),
  )
  read_answer(tcp)
}

///|
async test "Account CLI can check storage and cancel while public setup refuses identity operations" {
  with_place(async fn(place) {
    place.serve(place.options(), (running, _) => {
      let review = running.github_review()
      assert_true(review.send(Storage) is Storage(_))
      assert_true(review.send(Cancel) is Cancelled)
      let stale = Some(review.send(Storage)) catch { _ => None }
      assert_true(stale is None)
      let link : @app.IdentityLink = {
        identity: { id: "123", login: "sample", },
        person: { kind: Individual, name: "Sam", identifier: None, },
      }
      let retired : Array[@app.SetupAction] = [
        VerifyGitHub,
        LinkNew(link),
        ConfirmExisting(link),
        Unlink(link.identity),
      ]
      for action in retired {
        let rejected = try {
          ignore(
            running.call(@app.guided_setup, {
              action,
              project: None,
              workspace: None,
            }),
          )
          false
        } catch {
          Refused(message) => message.contains("updated client")
          _ => false
        }
        assert_true(rejected)
      }
    })
  })
}

///|
async test "Account endpoint requires a matching login and private review before reading or confirming" {
  with_place(async fn(place) {
    place.serve(place.options(), (running, _) => {
      let a = ("X-Mission-Control-Client", "a".repeat(64))
      let b = ("X-Mission-Control-Client", "b".repeat(64))
      let secret = secret_of(running)
      let program = [secret, a]
      let browser = open_session(running)
      let second = open_session(running)
      let view = [browser.cookie_header(), bearer(browser.key), a]
      let other = [second.cookie_header(), bearer(second.key), a]
      for
        denied in [
          [a],
          [secret],
          [browser.cookie_header(), a],
          [bearer(browser.key), a],
          [browser.cookie_header(), bearer(second.key), a],
          [secret, a, ("X-Mission-Control-Tool-Token", "synthetic")],
          [secret, a, ("Host", "other.example")],
          [..view, ("Origin", "https://other.example")],
        ] {
        // No body follows. A handler that reads it before authenticating
        // would return a body error instead of rejecting the caller.
        let answer = send(
          running.port,
          "POST /api/account/github",
          headers=[
            ..denied,
            ("Content-Type", "application/json"),
            ("Content-Length", "42"),
          ],
        )
        assert_eq(answer.status, 403)
      }
      let opened = github_http(running, program, "start")
      assert_eq(opened.status, 200)
      assert_eq(opened.headers.get("cache-control"), Some("no-store"))
      guard opened.json() is { "handle": String(handle), .. } else {
        fail("missing review")
      }
      assert_eq(github_http(running, program, "status").status, 403)
      for wrong in [[secret, b], view, other] {
        assert_eq(
          github_http(running, wrong, "cancel", review=handle).status,
          403,
        )
      }
      assert_eq(
        github_http(running, program, "status", review=handle).status,
        200,
      )
      let next = github_http(running, program, "start")
      assert_eq(next.status, 200)
      assert_eq(
        github_http(running, program, "status", review=handle).status,
        403,
      )
      guard github_http(running, view, "start").json()
        is { "handle": String(tab), .. } else {
        fail("no view review")
      }
      assert_eq(github_http(running, other, "status", review=tab).status, 403)
      assert_eq(github_http(running, view, "cancel", review=tab).status, 204)
      assert_eq(github_http(running, view, "status", review=tab).status, 403)
    })
  })
}

///|
test "Account handles expire on time, clock reversal and restart, with bounded admission" {
  let now = Ref(25L)
  let attempts = GitHubAttempts(now=() => now.val)
  for i in 0..<16 {
    let opened = attempts.start({ digest: i.to_string(), view: None, })
    assert_true(opened.status is Success)
  }
  let extra : GitHubClient = { digest: "extra", view: None, }
  assert_true(attempts.start(extra).status is Unavailable)
  let first : GitHubClient = { digest: "0", view: None, }
  let handle = attempts.live[first].handle.to_text()
  assert_true(GitHubAttempts().current(first, handle) is None)
  now.val += 299_999L
  assert_true(attempts.current(first, handle) is Some(_))
  now.val += 1L
  assert_true(attempts.current(first, handle) is None)
  assert_true(attempts.start(extra).status is Success)
  assert_eq(attempts.live.length(), 1)
  now.val -= 1L
  assert_true(
    attempts.current(extra, attempts.live[extra].handle.to_text()) is None,
  )
}
