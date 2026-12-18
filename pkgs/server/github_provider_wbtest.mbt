///|
/// The fake provider runs inside the initiating client's private request.
fn Case::github_site(self : Case, attempts : GitHubAttempts) -> Site raise {
  self.app.test_github_site(attempts)
}

///|
fn App::test_github_site(app : App, attempts : GitHubAttempts) -> Site raise {
  {
    app,
    github: attempts,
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
}

///|
let example_challenge : Bytes = b"{\"user_code\":\"SAM-1234\",\"verification_uri\":\"https://github.com/login/device\",\"device_code\":\"synthetic-grant\",\"expires_in\":90}"

///|
let example_approval : Bytes = b"{\"token_type\":\"bearer\",\"access_token\":\"synthetic-approved\",\"refresh_token\":\"synthetic-ignore\"}"

///|
fn assert_private_github_reply(reply : Reply) -> Json raise {
  let text = @utf8.decode(reply.body)
  assert_false(text.contains("synthetic"))
  @json.parse(text)
}

///|
fn github_select_person() -> Json {
  let person : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  {
    "operation": "select",
    "person": ToJson::to_json(person),
    "existing": false,
  }
}

///|
async test "Replacing reviews cannot start unbounded work or reuse late challenges" {
  with_case(async fn(case) {
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let attempts = GitHubAttempts(send=wire => {
      guard wire is Challenge else { fail("unexpected verification") }
      entered.put(())
      release.get()
      (200, example_challenge)
    })
    let site = case.github_site(attempts)
    let verify : Json = { "operation": "verify", "method": "device" }
    @async.with_task_group(group => {
      for _ in 0..<github_attempt_limit {
        let handle = site.test_start()
        group.spawn_bg(() => {
          let late = site.account_test_call(verify, handle~)
          assert_true(late.status is Forbidden)
        })
        entered.get()
      }
      let latest = site.test_start()
      assert_eq(attempts.live.length(), 1)
      assert_eq(attempts.in_flight, github_attempt_limit)
      let blocked = site.account_test_call(verify, handle=latest)
      assert_true(blocked.status is Unavailable)
      for _ in 0..<github_attempt_limit {
        release.put(())
      }
    })
    assert_eq(attempts.in_flight, 0)
    assert_eq(attempts.live.length(), 1)
    assert_true(attempts.live.values().to_array()[0].phase is Opened)
  })
}

///|
async test "GitHub challenges must contain an exact verification address and unambiguous timing" {
  let text = @utf8.decode(example_challenge)
  for
    bad in [
      text.replace_all(old="github.com", new="other.example"),
      text.replace_all(old="90}", new="90,\"interval\":0}"),
      text.replace_all(old="90}", new="90,\"interval\":null}"),
      text.replace_all(old="90}", new="90,\"expires_in\":30}"),
      text.replace_all(old="90}", new="90.5}"),
      text.replace_all(old="90}", new="0}"),
      text.replace_all(old="SAM-1234", new="synthetic-grant"),
    ] {
    let transport = GitHubTransport::{
      now: () => 0L,
      send: _ => (200, @utf8.encode(bad)),
    }
    assert_true(
      (Some(transport.challenge(10_000L)) catch { _ => None }) is None,
    )
  }
  for
    bad in [
      "{\"error\":\"access_denied\"}", "{\"error\":\"expired_token\"}", "{\"error\":\"unknown\"}",
      "{\"error\":\"authorization_pending\",\"access_token\":\"synthetic\"}", "{\"token_type\":\"basic\",\"access_token\":\"synthetic\"}",
      "{\"token_type\":\"bearer\",\"access_token\":\"a\",\"access_token\":\"b\"}",
    ] {
    assert_true((github_poll_reply(bad) catch { _ => Refused }) is Refused)
  }
}

///|
async test "A denied or expired device attempt stops without selecting a local identity" {
  with_case(async fn(case) {
    let clock = Ref(0L)
    let polls = Ref(0)
    let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
      match wire {
        Challenge => (200, example_challenge)
        Exchange(_) => {
          polls.val += 1
          (
            200, b"{\"error\":\"access_denied\",\"error_description\":\"synthetic-reply\"}",
          )
        }
        ReadList(_, _, _) => fail("unexpected list request")
        AuthenticatedUser(_) => fail("refused grant reached the user endpoint")
      }
    })
    let site = case.github_site(attempts)
    for delay in [5000L, 90000L] {
      let handle = site.test_start()
      let opened = site.account_test_call(
        { "operation": "verify", "method": "device" },
        handle~,
      )
      assert_true(opened.status is Success)
      clock.val += delay
      let denied = site.account_test_call({ "operation": "poll" }, handle~)
      if delay == 5000L {
        assert_true(denied.status is Refused)
      } else {
        assert_true(denied.status is Forbidden)
      }
      assert_false(@utf8.decode(denied.body).contains("synthetic"))
      assert_eq(attempts.live.length(), 0)
    }
    assert_eq(polls.val, 1)
    assert_false(@fs.exists(case.app.folder.file("setup.json")))
  })
}

///|
async test "Device approval respects polling, requires review and rechecks the exact subject" {
  with_case(async fn(case) {
    let clock = Ref(0L)
    let polls = Ref(0)
    let reads = Ref(0)
    let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
      match wire {
        Challenge => (200, example_challenge)
        Exchange(code) => {
          assert_true(code == "synthetic-grant")
          polls.val += 1
          match polls.val {
            1 => (200, b"{\"error\":\"authorization_pending\"}")
            2 | 3 => (200, b"{\"error\":\"slow_down\"}")
            _ => (200, example_approval)
          }
        }
        ReadList(_, _, _) => fail("unexpected list request")
        AuthenticatedUser(token) => {
          assert_true(token == "synthetic-approved")
          reads.val += 1
          (
            200, b"{\"id\":9007199254740993,\"login\":\"sam\",\"extra\":\"synthetic-ignore\"}",
          )
        }
      }
    })
    let site = case.github_site(attempts)
    let handle = site.test_start()
    let call = async fn(body : Json) -> Json {
      let reply = site.account_test_call(body, handle~)
      assert_true(reply.status is Success)
      assert_private_github_reply(reply)
    }
    let pending = call({ "operation": "verify", "method": "device" })
    assert_true(
      pending
      is {
        "state": "pending",
        "user_code": "SAM-1234",
        "verification_uri": "https://github.com/login/device",
        "remaining_ms": 90000,
        ..
      },
    )
    let poll : Json = { "operation": "poll" }
    for i, due in [5000L, 10000L, 20000L, 35000L] {
      clock.val = due - 1L
      assert_true(call(poll) is { "state": "pending", .. })
      assert_eq(polls.val, i)
      clock.val = due
      let answer = call(poll)
      if i < 3 {
        assert_true(answer is { "state": "pending", .. })
      } else {
        assert_true(
          answer
          is {
            "state": "select",
            "identity": { "id": "9007199254740993", "login": "sam", .. },
            ..
          },
        )
        assert_false(answer.stringify().contains("SAM-1234"))
      }
    }
    assert_eq(reads.val, 1)
    let path = case.app.folder.file("setup.json")
    assert_true(call(github_select_person()) is { "state": "review", .. })
    assert_false(@fs.exists(path))
    assert_true(call({ "operation": "confirm" }) is { "state": "saved", .. })
    assert_eq(reads.val, 2)
    assert_eq(attempts.live.length(), 0)
    let saved = @fs.read_file(path).text()
    assert_false(saved.contains("synthetic"))
    assert_false(saved.contains("SAM-1234"))
    assert_eq(decode_setup(saved).history[0].subject, "9007199254740993")
  })
}

///|
async test "Temporary PAT confirmation refuses a changed subject, retries privately and expires" {
  with_case(async fn(case) {
    let clock = Ref(0L)
    let calls = Ref(0)
    let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
      guard wire is AuthenticatedUser(token) && token == "synthetic-pat" else {
        fail("wrong provider")
      }
      calls.val += 1
      if calls.val == 2 {
        (200, b"{\"id\":9007199254740992,\"login\":\"sam\"}")
      } else {
        (200, b"{\"id\":9007199254740993,\"login\":\"sam\"}")
      }
    })
    let site = case.github_site(attempts)
    let prepare = async fn() -> String {
      let handle = site.test_start()
      let verified = site.account_test_call(
        { "operation": "verify", "method": "pat", "token": "synthetic-pat" },
        handle~,
      )
      assert_true(
        assert_private_github_reply(verified) is { "state": "select", .. },
      )
      let selected = site.account_test_call(github_select_person(), handle~)
      assert_true(
        assert_private_github_reply(selected) is { "state": "review", .. },
      )
      handle
    }
    let path = case.app.folder.file("setup.json")
    let confirm : Json = { "operation": "confirm" }
    let changed = prepare()
    let failed = site.account_test_call(confirm, handle=changed)
    assert_true(failed.status is Refused)
    assert_false(@utf8.decode(failed.body).contains("synthetic"))
    assert_false(@fs.exists(path))
    assert_true(
      site.account_test_call(confirm, handle=changed).status is Forbidden,
    )
    let expired = prepare()
    clock.val = 300_000L
    attempts.expire()
    assert_eq(attempts.live.length(), 0)
    assert_true(
      site.account_test_call(confirm, handle=expired).status is Forbidden,
    )
    assert_false(@fs.exists(path))
    let latest = prepare()
    assert_true(
      site.account_test_call(confirm, handle=latest).status is Success,
    )
    assert_eq(calls.val, 5)
    assert_false(@fs.read_file(path).text().contains("synthetic-pat"))
  })
}

///|
async test "Device cancellation during a poll prevents a late approval from reading the user" {
  with_case(async fn(case) {
    let clock = Ref(0L)
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let calls = Ref(0)
    let attempts = GitHubAttempts(now=() => clock.val, send=wire => {
      calls.val += 1
      match wire {
        Challenge => (200, example_challenge)
        Exchange(_) => {
          entered.put(())
          release.get()
          (200, example_approval)
        }
        ReadList(_, _, _) => fail("unexpected list request")
        AuthenticatedUser(_) => fail("late approval")
      }
    })
    let site = case.github_site(attempts)
    let handle = site.test_start()
    let call = async fn(operation : String) -> Reply {
      site.account_test_call(
        { "operation": Json::string(operation), "method": "device" },
        handle~,
      )
    }
    assert_true(call("verify").status is Success)
    clock.val = 5000L
    @async.with_task_group(group => {
      let pending = group.spawn(() => call("poll"))
      entered.get()
      assert_true(call("poll").status is BadInput)
      assert_true(call("cancel").status is NoContent)
      release.put(())
      assert_true(pending.wait().status is Forbidden)
    })
    assert_eq(calls.val, 2)
    assert_eq(attempts.live.length(), 0)
    assert_false(@fs.exists(case.app.folder.file("setup.json")))
  })
}
