///|
struct DeviceIO {
  writes : Array[String]
  opened : Array[String]
  clipboard : @command.ClipboardOutcome
  browser : @command.BrowserOutcome
}

///|
async fn account_answers(
  answers : Array[String],
  actions : Array[@app.GitHubIntent],
  linked~ : Bool = false,
  approve_device~ : Bool = false,
  device_io? : DeviceIO,
  key~ : @command.DevicePromptAction = Cancel,
  expire~ : Bool = false,
  records~ : ReadOnlyArray[@app.PartyLink] = [],
) -> String {
  let identity : @app.GitHubIdentity = { id: "123", login: "sample", }
  let session : @command.GitHubSession = {
    prompt: (code, ms) => {
      guard code.display() == "DEMO-TEST" && ms == 60000 else { return Cancel }
      if approve_device {
        Poll
      } else if actions.length() == 1 {
        key
      } else {
        Cancel
      }
    },
    send: fn(action) raise @command.LaunchFailure {
      actions.push(action)
      match action {
        Poll if expire => raise Refused("Approval expired.")
        Device | Poll if !approve_device || action is Device =>
          @app.GitHubAnswer::parse({
            "state": "pending",
            "user_code": "DEMO-TEST",
            "remaining_ms": 60000,
            "verification_uri": "https://github.com/login/device",
          }) catch {
            _ => raise Refused("Invalid prompt fixture.")
          }
        Token | Poll | Cli | Reselect =>
          Select({
            identity,
            account: None,
            records,
            can_remember: !(action is Cli),
          })
        Select(person, existing~, remember~) =>
          Review({
            identity,
            person: Some(person),
            relationships: [],
            existing,
            remember,
            disconnect: false,
          })
        SelectAccount(remember~) =>
          Review({
            identity,
            person: None,
            relationships: [],
            existing: false,
            remember,
            disconnect: false,
          })
        PrepareReads(plan) => ReadReview(identity, plan)
        CheckReads => {
          guard actions[0] is PrepareReads(plan) else {
            raise Refused("No review")
          }
          ReadResult({
            identity,
            repository: plan.repository,
            checked: @app.UnixMillis::zero(),
            issues: Readable,
            discussions: Disabled,
            pulls: Omitted,
          })
        }
        Confirm(..) => Finished("Identity linked.")
        Cancel => Cancelled
        _ => raise Refused("Unexpected fixture request.")
      }
    },
  }
  let (base, _, _) = host_of(
    {
      files: [],
      folders: [],
      env_vars: [],
      stdin: "",
      runs: None,
      products: None,
      workflows_unavailable: None,
      server_version: None,
      server_workflow_version: None,
      intent_replies: [],
      now: 0L,
      args: [],
      machine: Machine::linux(),
    },
    github_session=session,
    device_io?,
    linked_account?=if linked {
      Some({
        person: Some({ kind: Individual, name: "Sam", identifier: None, }),
        identities: [identity],
      })
    } else {
      None
    },
  )
  let output : Array[String] = []
  let lines = answers.iter()
  let host : @command.Host = {
    ..base,
    read_stdin_line: Some(fn() { lines.next().map(line => Line(line)) }),
    write: fn(out) noraise {
      match out {
        Stdout(text) | Stderr(text) | StdoutText(text) | StderrText(text) =>
          output.push(text)
      }
    },
  }
  let result = @command.execute(["setup"], host)
  output.append(stdout_lines(result))
  output.push(stderr_text(result))
  output.join("\n")
}

///|
async test "Device copy is explicit and only opens GitHub after a fresh pending reply" {
  for
    (key, success, expire, opens) in [
      (@command.DevicePromptAction::Copy, true, false, false),
      (CopyAndOpen, true, false, true),
      (CopyAndOpen, false, false, false),
      (CopyAndOpen, true, true, false),
    ] {
    let io : DeviceIO = {
      writes: [],
      opened: [],
      clipboard: if success {
        Copied
      } else {
        Skipped("SSH")
      },
      browser: NotOpened("headless"),
    }
    let actions = []
    let output = account_answers(
      ["6", "1", ""],
      actions,
      device_io=io,
      key~,
      expire~,
    )
    assert_eq(io.writes, ["DEMO-TEST"])
    assert_eq(
      io.opened,
      if opens {
        ["https://github.com/login/device"]
      } else {
        []
      },
    )
    assert_eq(output.contains("Copied."), success)
    assert_eq(output.contains("Could not copy"), !success)
    assert_eq(
      output.contains("Open https://github.com/login/device in your browser"),
      opens,
    )
    assert_false(output.contains("DEMO-TEST"))
    assert_eq(actions, [Device, Poll, Cancel])
  }
}

///|
async test "CLI Account checks only the two selected lists after review and supports cancellation" {
  let answers = ["6", "7", "org/demo", "y", "y", "", "1"]
  let calls = []
  let output = account_answers([..answers, "y", ""], calls, linked=true)
  assert_true(output.contains("Check selected reads?"))
  assert_true(output.contains("Issues · Readable"))
  assert_true(output.contains("Discussions · Disabled"))
  assert_true(output.contains("Pull requests · Not checked"))
  let plan = @app.GitHubReadPlan("123", "org/demo", [Issues, Discussions], Pat)
  assert_eq(calls, [PrepareReads(plan), CheckReads])
  let cancelled = []
  ignore(account_answers([..answers, "", ""], cancelled, linked=true))
  assert_eq(cancelled, [PrepareReads(plan), Cancel])
}

///|
async test "CLI Account cancels device verification without saving or selecting another method" {
  let actions = []
  let output = account_answers(["6", "1", ""], actions)
  assert_false(output.contains("DEMO-TEST"))
  assert_true(output.contains("https://github.com/login/device"))
  assert_true(output.contains("Moonrockz Mission Control"))
  assert_true(output.contains("Press Q to cancel"))
  assert_true(output.contains("Device approval cancelled"))
  assert_eq(actions, [Device, Cancel])
}

///|
async test "CLI device approval returns to the terminal for a separate link decision" {
  for confirm in [false, true] {
    let actions = []
    let output = account_answers(
      ["6", "1", "1", "Sam", "", "", if confirm { "y" } else { "" }, ""],
      actions,
      approve_device=true,
    )
    assert_true(output.contains("Return to this terminal"))
    assert_true(output.contains("Wrong GitHub account?"))
    assert_true(output.contains("@sample · ID 123 · Sam"))
    assert_false(output.contains("DEMO-TEST"))
    assert_eq(output.contains("Identity linked."), confirm)
    assert_eq(actions.length(), 4)
    assert_true(actions[0] is Device && actions[1] is Poll)
    assert_true(actions[2] is Select(_, existing=false, remember=false))
    if confirm {
      assert_true(actions[3] is Confirm(existing=false, remember=false))
    } else {
      assert_true(actions[3] is Cancel)
    }
  }
}

///|
async test "CLI Account requests protected input outside ordinary lines and defaults to temporary" {
  let actions = []
  let output = account_answers(["6", "2", "1", "Sam", "", "", "y", ""], actions)
  assert_true(output.contains("No repository access is needed"))
  assert_true(output.contains("@sample"))
  assert_true(output.contains("Identity linked."))
  assert_true(actions[0] is Token)
  assert_true(
    actions[1] is Select({ name: "Sam", .. }, existing=false, remember=false),
  )
  assert_true(actions[2] is Confirm(existing=false, remember=false))
  assert_eq(actions.length(), 3)
}

///|
async test "CLI can decline a PAT identity at review without linking or saving" {
  let actions = []
  let output = account_answers(["6", "2", "1", "Sam", "", "y", "", ""], actions)
  assert_true(output.contains("Instance · stable"))
  assert_true(output.contains("@sample · ID 123 · Sam"))
  assert_true(output.contains("Wrong GitHub account?"))
  assert_false(output.contains("Identity linked."))
  assert_true(actions[0] is Token)
  assert_true(actions[1] is Select(_, existing=false, remember=true))
  assert_true(actions[2] is Cancel)
  assert_eq(actions.length(), 3)
}

///|
async test "CLI Back changes the namesake and drops storage consent without another PAT" {
  let actions = []
  let first : @app.Party = {
    kind: Individual,
    name: "Sam",
    identifier: Some("alpha"),
  }
  let second = { ..first, identifier: Some("beta"), }
  let output = account_answers(
    ["6", "2", "2", "y", "B", "3", "", "y", ""],
    actions,
    records=[
      { party: first, relation: None, },
      { party: second, relation: None, },
    ],
  )
  assert_true(output.contains("Enter B to go back"))
  assert_true(output.contains("Identity linked."))
  assert_eq(actions, [
    Token,
    Select(first, existing=true, remember=true),
    Reselect,
    Select(second, existing=true, remember=false),
    Confirm(existing=true, remember=false),
  ])
}

///|
async test "CLI Account continues locally without opening a verification" {
  let actions = []
  ignore(account_answers(["6", "4", ""], actions))
  assert_true(actions.is_empty())
}

///|
async test "CLI can choose an existing Individual after a duplicate without reauthorizing" {
  let actions = []
  let person : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let output = account_answers(
    ["6", "2", "1", "Sam", "", "2", "", "y", ""],
    actions,
    records=[{ party: person, relation: None, }],
  )
  assert_true(output.contains("distinct identifier"))
  assert_true(output.contains("Identity linked."))
  assert_eq(actions, [
    Token,
    Select(person, existing=true, remember=false),
    Confirm(existing=true, remember=false),
  ])
}

///|
async test "CLI links a GitHub user without an Individual" {
  let actions = []
  let output = account_answers(["6", "2", "2", "", "y", ""], actions)
  assert_true(output.contains("Link without a directory record"))
  assert_true(output.contains("@sample · ID 123\n"))
  assert_true(output.contains("Link GitHub to my Account"))
  assert_true(output.contains("Identity linked."))
  assert_eq(actions, [
    Token,
    SelectAccount(remember=false),
    Confirm(existing=false, remember=false),
  ])
}

///|
async test "CLI selects and changes the Individual only after its own confirmation" {
  let person = (name : String) => @app.Party::{
    kind: Individual,
    name,
    identifier: None,
  }
  let (sam, lee) = (person("Sam"), person("Lee"))
  let fixture = SetupFixture()
  let report = fixture.offer.report
  let research : @app.Party = {
    kind: Team,
    name: "Research",
    identifier: None,
  }
  fixture.offer = {
    ..fixture.offer,
    report: {
      ..report,
      data: {
        ..report.data,
        persona: Some("engineer"),
        records: [
          { party: research, relation: None, },
          { party: lee, relation: Some(MemberOf(research)), },
        ],
      },
    },
  }
  // My profile, Choose my Individual, a new record, and no confirmation.
  let create = ["6", "6", "1", "Sam", ""]
  let is_saved = (action : @app.SetupAction) => {
    action is (Record(_) | ChooseIndividual(_))
  }
  fixture.run([..create, "", ""])
  assert_false(fixture.actions.iter().any(is_saved))
  fixture.run([..create, "y", ""])
  assert_eq(fixture.actions.filter(is_saved), [
    Record({ party: sam, relation: None, }),
    ChooseIndividual({ person: sam, before: None, }),
  ])
  fixture.actions.clear()
  fixture.run(["6", "6", "2", "y", ""])
  assert_eq(fixture.actions.filter(is_saved), [
    ChooseIndividual({ person: lee, before: Some(sam), }),
  ])
  assert_true(fixture.output.contains("Change my Individual"))
  assert_true(fixture.output.contains("Lee belongs to Research"))
  assert_true(fixture.output.contains("Replaces · Sam"))
  assert_true(fixture.output.contains("Account · Individual · Lee"))
}
