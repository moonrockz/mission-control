///|
fn configure_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  file_steps(world, setup)
  server_steps(world, setup)
  command_steps(world, setup)
  desktop_steps(world, setup)
  output_steps(world, setup)
  project_steps(world, setup)
  repository_setup_steps(world, setup)
  access_steps(world, setup)
  agent_steps(world, setup)
  extension_steps(world, setup)
  analysis_worker_steps(world, setup)
  trigger_budget_steps(world, setup)
  improvement_steps(world, setup)
  dry_steps(world, setup)
}

///|
/// The module of a guest of `tests/extension-guests`, from the generated file.
fn guest_module(name : String) -> Bytes raise {
  for entry in @guests.guest_modules {
    if entry.0 == name {
      return @base64.decode(entry.1, ignore_whitespace=true) catch {
        _ => fail("the module of the guest \{name} is not Base64")
      }
    }
  }
  fail("no guest has the name \{name}")
}

///|
/// The last resource view of the scenario.
fn Place::the_resource_view(self : Place) -> @app.ResourceViewReply raise {
  guard self.resource_view is Some(reply) else {
    fail("no view read a resource view")
  }
  reply
}

///|
/// The kind and the title of each part of a resource view, such as
/// `Section 1 Fixes; Paragraph`.
fn parts_text(reply : @app.ResourceViewReply) -> String {
  reply.parts
  .iter()
  .map(part => {
    let kind = match part.kind {
      Section(level~) => "Section \{level}"
      Heading(level~) => "Heading \{level}"
      Paragraph => "Paragraph"
      _ => "Other"
    }
    match part.title {
      Some(title) => "\{kind} \{title}"
      None => kind
    }
  })
  .collect()
  .join("; ")
}

///|
/// The reason of the one problem of a resource view, which must be of the kind no outline.
fn no_outline_reason(reply : @app.ResourceViewReply) -> String raise {
  guard reply.problems.iter().collect() is [NoOutline(reason~)] else {
    fail(
      "the resource view has the problems \{reply.problems.iter().map(problem => problem.to_json().stringify()).collect().join(" | ")}",
    )
  }
  reason
}

///|
/// The last scorecard of the scenario.
fn Place::the_scorecard(self : Place) -> @app.ScorecardReply raise {
  guard self.scorecard is Some(reply) else { fail("no view read a scorecard") }
  reply
}

///|
fn Place::the_rule_plan(self : Place) -> @app.WireRulePlanReply raise {
  guard self.rule_plan is Some(reply) else { fail("no view read a rule plan") }
  reply
}

///|
/// The test results of a pack file of the policy root in a rule plan, such as
/// `1 passed, 0 failed, 0 errors`, with the problems that name a fixture.
fn pack_tests_text(reply : @app.WireRulePlanReply, path : String) -> String {
  guard reply is Plan(plan) else {
    return "no plan: \{reply.to_json().stringify()}"
  }
  guard plan.policies.iter().find_first(policy => policy.name == path)
    is Some(policy) else {
    return "no pack \{path} in \{plan.policies.iter().map(policy => policy.name).collect().join(", ")}"
  }
  let problems = plan.problems
    .iter()
    .filter_map(problem => {
      match problem {
        File(path~, reason~) if path.has_prefix("fixtures/") =>
          Some("\{path}: \{reason}")
        _ => None
      }
    })
    .collect()
  let text = match policy.file {
    Some(Read(tests=Ran(passed~, failed~, errors~, ..), ..)) =>
      "\{passed} passed, \{failed} failed, \{errors} errors"
    Some(file) => "tests: \{file.to_json().stringify()}"
    None => "no file"
  }
  if problems.is_empty() {
    text
  } else {
    text + "; " + problems.join("; ")
  }
}

///|
/// The score of each entry of a scorecard, such as `98, 92`.
fn scores_text(reply : @app.ScorecardReply) -> String {
  reply.entries
  .iter()
  .map(entry => {
    match entry.outcome {
      Scored(score~, ..) => "\{score}"
      Unscored => "unscored"
    }
  })
  .collect()
  .join(", ")
}

///|
/// The findings of a rule in the entries of a scorecard, such as
/// `PAY-1042 is still open with 2 points; the fix names no ticket with 8 points`.
fn rule_findings_text(reply : @app.ScorecardReply, rule : String) -> String {
  let found = []
  for entry in reply.entries {
    for finding in entry.findings {
      if finding.rule == rule {
        found.push("\{finding.message} with \{finding.points} points")
      }
    }
  }
  found.join("; ")
}

///|
/// The workspace of a project that is no repository: it has one workspace, which is the
/// folder.
fn Place::workspace_of(
  self : Place,
  view : View,
  project : String,
) -> @app.WorkspaceRef raise {
  let folder = self.path(project)
  guard view.projects is Some(projects) &&
    projects.iter().find_first(found => found.path == folder) is Some(found) else {
    fail("the view does not list \{folder}")
  }
  {
    project: found.id,
    workspace: @core.workspace_id_of(@core.FolderPath(found.path, platform())),
  }
}

///|
/// The extensions of a project: the resource view that a structure provider gives, and the
/// scorecard with the findings of an extension check.
fn extension_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given2("the module of the guest {string} in the file {string}", (
    guest : String,
    path : String,
  ) => {
    world.step(place => {
      let real = place.path(path)
      guard real.rev_split_once(separator) is Some((folder, _)) else {
        fail("no folder")
      }
      @fs.mkdir(folder, recursive=true, allow_exist=true)
      @fs.write_file(real, guest_module(guest))
    })
  })
  setup.when3(
    "the view {string} reads the resource view of {string} in the project {string}",
    (name : String, path : String, project : String) => {
      world.step(place => {
        let view = place.views[name]
        let workspace = place.workspace_of(view, project)
        let request : @app.ReadResourceView = { workspace, path, }
        place.resource_view = Some(
          @json.from_json(
            view.ask(@app.read_resource_view.name(), request.to_json()),
          ),
        )
      })
    },
  )
  setup.then1("the resource view has the parts {string}", (parts : String) => {
    world.step(place => {
      @expect.expect(parts_text(place.the_resource_view())).to_equal(parts)
    })
  })
  setup.then0("the resource view has no part", () => {
    world.step(place => {
      @expect.expect(parts_text(place.the_resource_view())).to_equal("")
    })
  })
  setup.then0("the resource view has no problem", () => {
    world.step(place => {
      @expect.expect(place.the_resource_view().problems.length()).to_equal(0)
    })
  })
  setup.then1(
    "the one problem of the resource view is of the kind no outline and has {string}",
    (text : String) => {
      world.step(place => {
        let reason = no_outline_reason(place.the_resource_view())
        @expect.expect((reason, reason.contains(text))).to_equal((reason, true))
      })
    },
  )
  setup.when3(
    "the view {string} reads the scorecard of {string} in the project {string}",
    (name : String, path : String, project : String) => {
      world.step(place => {
        let view = place.views[name]
        let workspace = place.workspace_of(view, project)
        let request : @app.ReadScorecardRequest = {
          workspace,
          target: Document(path~),
        }
        place.scorecard = Some(
          @json.from_json(
            view.ask(@app.read_scorecard.name(), request.to_json()),
          ),
        )
      })
    },
  )
  setup.when2("the view {string} reads the rule plan of the project {string}", (
    name : String,
    project : String,
  ) => {
    world.step(place => {
      let view = place.views[name]
      let workspace = place.workspace_of(view, project)
      let request : @app.ReadRulePlan = { workspace, scope: PolicyRoot, }
      place.rule_plan = Some(
        @json.from_json(view.ask(@app.read_rule_plan.name(), request.to_json())),
      )
    })
  })
  setup.then2("the rule plan gives the pack {string} the tests {string}", (
    path : String,
    tests : String,
  ) => {
    world.step(place => {
      @expect.expect(pack_tests_text(place.the_rule_plan(), path)).to_equal(
        tests,
      )
    })
  })
  setup.then1("the scorecard has parts with the scores {string}", (
    scores : String,
  ) => {
    world.step(place => {
      @expect.expect(scores_text(place.the_scorecard())).to_equal(scores)
    })
  })
  setup.then2(
    "the findings of the rule {string} in the scorecard are {string}",
    (rule : String, findings : String) => {
      world.step(place => {
        @expect.expect(rule_findings_text(place.the_scorecard(), rule)).to_equal(
          findings,
        )
      })
    },
  )
  setup.then1("the scorecard has no finding of the rule {string}", (
    rule : String,
  ) => {
    world.step(place => {
      let card = place.the_scorecard()
      // The findings of the document itself, and then the findings of its parts.
      let of_document = card.findings
        .iter()
        .filter(finding => finding.rule == rule)
        .map(finding => finding.message)
        .collect()
      @expect.expect((of_document, rule_findings_text(card, rule))).to_equal(
        ([], ""),
      )
    })
  })
  setup.then0("the scorecard has no rule problem", () => {
    world.step(place => {
      @expect.expect(
        place.the_scorecard().rule_problems
        .iter()
        .map(problem => problem.message)
        .collect(),
      ).to_equal([])
    })
  })
  setup.then1("a rule problem of the scorecard has {string}", (text : String) => {
    world.step(place => {
      let messages = place.the_scorecard().rule_problems
        .iter()
        .map(problem => problem.message)
        .collect()
      @expect.expect(
        (messages, messages.any(message => message.contains(text))),
      ).to_equal((messages, true))
    })
  })
}

///|
/// The items of a list such as `a, b`.
fn items(text : String) -> Array[String] {
  if text.is_empty() {
    []
  } else {
    text.split(", ").map(item => item.to_owned()).collect()
  }
}

///|
/// Files, folders and the environment.
fn file_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given2("the environment variable {string} is {string}", (
    name : String,
    value : String,
  ) => world.step(place => place.variables[name] = value))
  setup.given1("the folder {string}", (path : String) => {
    world.step(place => place.make_folder(path))
  })
  // On Windows this is a junction, which needs no administrator rights.
  setup.given2("the link {string} to the folder {string}", (
    path : String,
    target : String,
  ) => {
    world.step(place => @fs.symlink(target=place.path(target), place.path(path)))
  })
  setup.given2("the file {string} with the text {string}", (
    path : String,
    text : String,
  ) => {
    world.step(place => {
      let real = place.path(path)
      guard real.rev_split_once(separator) is Some((folder, _)) else {
        fail("no folder")
      }
      @fs.mkdir(folder, recursive=true, allow_exist=true)
      @fs.write_file(real, text)
    })
  })
  setup.given2("the file {string} with the lines:", (
    path : String,
    text : @moonspec.DocString,
  ) => {
    world.step(place => {
      let real = place.path(path)
      guard real.rev_split_once(separator) is Some((folder, _)) else {
        fail("no folder")
      }
      @fs.mkdir(folder, recursive=true, allow_exist=true)
      @fs.write_file(real, text.content + "\n")
    })
  })
  setup.then2("the text of the file {string} is {string}", (
    path : String,
    text : String,
  ) => {
    world.step(place => {
      @expect.expect(@fs.read_file(place.path(path)).text()).to_equal(text)
    })
  })
  setup.then1("the log has {string}", (text : String) => {
    world.step(place => {
      let log = place.plain(place.command_log())
      let text = place.fill(text)
      @expect.expect(log.contains(text), label=text).to_equal(true)
    })
  })
  setup.then0("the log is empty", () => {
    world.step(place => @expect.expect(place.command_log()).to_equal(""))
  })
  setup.then1("a folder is at {string}", (path : String) => {
    world.step(place => assert_true(@fs.kind(place.path(path)) is Directory))
  })
  setup.then1("nothing is at {string}", (path : String) => {
    world.step(place => {
      @expect.expect(@fs.exists(place.path(path))).to_equal(false)
    })
  })
  setup.then2("the rights of {string} are {string}", (
    path : String,
    rights : String,
  ) => {
    world.step(place => {
      // `ls` has the same output on Linux and macOS, and `stat` has not.
      let (_, out) = @process.collect_stdout("ls", ["-ld", place.path(path)])
      @expect.expect(out.text()[1:10].to_owned()).to_equal(rights)
    })
  })
  setup.then1("the user can delete the folder {string}", (path : String) => {
    world.step(place => {
      let path = place.path(path)
      @fs.rmdir(path)
      @expect.expect(@fs.exists(path)).to_equal(false)
    })
  })
  setup.when2("a user moves the folder {string} to {string}", (
    from : String,
    to : String,
  ) => world.step(place => @fs.rename(place.path(from), place.path(to))))
}

///|
/// The text of all log files of the command.
async fn Place::command_log(self : Place) -> String {
  let folder = self.path("/base/logs")
  let text = StringBuilder()
  for name in @fs.readdir(folder, sort=true) {
    if name.has_suffix(".log") {
      text.write_string(@fs.read_file("\{folder}\{separator}\{name}").text())
    }
  }
  text.to_string()
}

///|
async fn Place::make_folder(self : Place, path : String) -> Unit {
  @fs.mkdir(self.path(path), recursive=true, allow_exist=true)
}

///|
/// The servers of the base folder of the scenario.
fn server_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("the instance {string} runs", (name : String) => {
    world.step(place => {
      ignore(
        place.given("mission-control web --no-open --port 0 --instance \{name}"),
      )
      if name == default_instance {
        place.record = place.read_record()
      }
    })
  })
  setup.given0("the server runs on port PORT", () => {
    world.step(place => {
      ignore(place.given("mission-control web --no-open --port PORT"))
      place.record = place.read_record()
      @expect.expect(place.server().port().to_int()).to_equal(
        place.port("PORT"),
      )
    })
  })
  setup.given1("a server with the version {string} runs", (version : String) => {
    world.step(place => {
      let options : @server.ServeOptions = {
        folder: place.instance(default_instance),
        port: Free,
        version: @contracts.Version::Version(version),
      }
      let is_ready = Ref(false)
      place.group.spawn_bg(no_wait=true, () => {
        @server.serve(options, reads=place.group, _ => is_ready.val = true)
      })
      wait_until("the server starts", () => is_ready.val)
      place.record = place.read_record()
    })
  })
  // A server in the background is the command `serve` with this variable. Here it is a
  // process of the test, so the test knows which process to end.
  setup.given0("the server runs in a process that the system can kill", () => {
    world.step(place => {
      ignore(
        place.start("mission-control serve", variables={
          "MISSION_CONTROL_BACKGROUND": "1",
        }),
      )
      wait_until("the server starts", () => {
        @server.find(place.instance(default_instance)) is Some(Answers(_))
      })
      place.record = place.read_record()
    })
  })
  setup.when0("the operating system kills the server", () => {
    world.step(place => {
      guard place.started is Some(started) else { fail("no process") }
      (@process.hard_cancel().0)(started.process.pid)
      ignore(started.process.wait())
      // The server had no time to remove its record. The record has the secret, so an
      // assertion must not print it.
      assert_true(place.read_record() == place.record)
    })
  })
  setup.given0("another program listens on port PORT", () => {
    world.step(place => {
      let port = place.port("PORT")
      let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:\{port}"))
      place.group.add_defer(() => server.close())
    })
  })
  setup.then0("a program can listen on port PORT", () => {
    world.step(place => {
      let port = place.port("PORT")
      @socket.TcpServer(@socket.Addr::parse("127.0.0.1:\{port}")).close()
    })
  })
  // A server on all addresses of the machine also has this one. On Linux and Windows, it
  // is an address of the machine that is not `127.0.0.1`.
  setup.then1("no program listens on the port of the server at {string}", (
    address : String,
  ) => {
    world.step(place => {
      let port = place.server().port().to_int()
      let connected = @async.with_timeout_opt(3000, () => {
        @socket.Tcp::connect(@socket.Addr::parse("\{address}:\{port}")).close()
      }) catch {
        _ => None
      }
      @expect.expect(connected).to_equal(None)
    })
  })
  setup.then1("the instances that run are {string}", (names : String) => {
    world.step(place => {
      let found = @server.find_all(place.base()).map(found => {
        found.server().instance().to_string()
      })
      @expect.expect(found).to_equal(items(names))
    })
  })
  setup.then0("the server is the same", () => {
    world.step(place => {
      // The record has the secret, so an assertion must not print it.
      assert_true(place.read_record() == place.record)
      ignore(place.server().views())
    })
  })
}

///|
/// The commands of the user.
fn command_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.when1("a user runs {string}", (line : String) => {
    world.step(place => ignore(place.run(line)))
  })
  setup.when2("a user runs {string} in {string}", (
    line : String,
    folder : String,
  ) => world.step(place => ignore(place.run(line, folder~))))
  setup.when2("a user runs {string} with standard input:", (
    line : String,
    doc : @moonspec.DocString,
  ) => {
    world.step(place => ignore(place.run(line, stdin_text=Some(doc.content))))
  })
  setup.when3("a user runs {string} in {string} with standard input:", (
    line : String,
    folder : String,
    doc : @moonspec.DocString,
  ) => {
    world.step(place => {
      ignore(place.run(line, folder~, stdin_text=Some(doc.content)))
    })
  })
  setup.when1("two commands {string} run at the same time", (line : String) => {
    world.step(place => {
      ignore(@async.all([() => place.run(line), () => place.run(line)]))
    })
  })
  setup.then0("both commands exit with 0 and have the same address", () => {
    world.step(place => {
      guard place.runs is [first, second] else { fail("not two commands") }
      @expect.expect((first.exit, second.exit)).to_equal((0, 0))
      @expect.expect(first.link().port).to_equal(second.link().port)
    })
  })
  setup.when1("a user runs {string} in a terminal and the terminal closes", (
    line : String,
  ) => world.step(place => place.run_in_terminal(line)))
  setup.given1("the command {string} runs and prints a link", (line : String) => {
    world.step(place => {
      let started = place.start(line)
      wait_until("a link", () => {
        lines(started.stdout.to_string()) is [link] &&
        Link::parse(link) is Some(_)
      })
    })
  })
  setup.when0("the user stops this command with Ctrl+C", () => {
    world.step(place => {
      guard place.started is Some(started) else { fail("no command") }
      let code = @process.run("kill", ["-INT", "\{started.process.pid}"])
      @expect.expect(code).to_equal(0)
    })
  })
  setup.then1("this command exits with {int}", (exit : Int32) => {
    world.step(place => {
      guard place.started is Some(started) else { fail("no command") }
      let code = @async.with_timeout(wait_limit, () => started.process.wait())
      @expect.expect(code).to_equal(exit)
    })
  })
  setup.then0("no browser opens", () => {
    world.step(place => {
      // A browser that the command started can need a moment.
      @async.sleep(200)
      @expect.expect(@fs.exists(place.opened())).to_equal(false)
    })
  })
  setup.then0("the browser opens the link", () => {
    world.step(place => {
      let opened = place.opened()
      wait_until("the browser opens", () => {
        @fs.exists(opened) && @fs.read_file(opened).text().has_suffix("\n")
      })
      // The link is a secret, so an assertion must not print it.
      assert_true(
        lines(@fs.read_file(opened).text()) == lines(place.last().stdout),
      )
    })
  })
}

///|
/// The desktop app. It shows no window here.
fn desktop_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("the desktop app is in {string}", (folder : String) => {
    world.step(place => place.install_app(folder))
  })
  setup.given1(
    "the variable MISSION_CONTROL_DESKTOP names the app in {string}",
    (folder : String) => {
      world.step(place => {
        place.variables["MISSION_CONTROL_DESKTOP"] = place.app(folder)
      })
    },
  )
  setup.given0("the desktop app does not start the server", () => {
    world.step(place => place.variables["MISSION_CONTROL_TEST_APP_FAILS"] = "1")
  })
  // The command starts the app, and the app writes its line before it starts the server.
  // So the line is there when the command has success.
  setup.then2("the app in {string} gets the arguments {string}", (
    folder : String,
    args : String,
  ) => {
    world.step(place => {
      // A text of a scenario is in double quotes, so a path with spaces is in single ones.
      let args = words(args.replace_all(old="'", new="\"")).map(arg => {
        place.path(arg)
      })
      let line = [place.app(folder), ..args].join(" ")
      wait_until("the app starts", () => !place.started_apps().is_empty())
      @expect.expect(place.started_apps()).to_equal([line])
    })
  })
  setup.then0("no desktop app starts", () => {
    world.step(place => {
      // An app that the command started can need a moment.
      @async.sleep(200)
      @expect.expect(place.started_apps()).to_equal([])
    })
  })
}

///|
/// Runs a command as the first program of a new terminal, and waits until the terminal
/// closes. The system then sends SIGHUP to the processes of the terminal.
async fn Place::run_in_terminal(self : Place, line : String) -> Unit {
  let (program, args) = self.command(line)
  let args = match @async.platform {
    MacOS => ["-q", "/dev/null", program, ..args]
    _ => {
      let quote = (text : String) => {
        "'" + text.replace_all(old="'", new="'\\''") + "'"
      }
      let command = [program, ..args].map(quote).join(" ")
      ["-q", "-e", "-c", command, "/dev/null"]
    }
  }
  // `script` of macOS does not accept each file as its input. It accepts a pipe.
  let (input, write) = @process.write_to_process()
  defer write.close()
  self.transcript.push("$ \{line}   (in a terminal)")
  let (exit, out) = @async.with_timeout(command_limit, () => {
    @process.collect_output_merged(
      "script",
      args,
      extra_env=self.variables,
      stdin=input,
      cwd=self.root,
    )
  })
  let text = out.text()
  self.transcript.push(hide_secrets("\{text}exit \{exit}"))
  @expect.expect(exit).to_equal(0)
  assert_true(lines(text).iter().any(line => Link::parse(line) is Some(_)))
  // The server has a moment to end, if it wrongly does.
  @async.sleep(1000)
}

///|
/// What the last command printed.
fn output_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.then1("the command exits with {int}", (exit : Int32) => {
    world.step(place => @expect.expect(place.last().exit).to_equal(exit))
  })
  setup.then1("standard error has {string}", (text : String) => {
    world.step(place => {
      let stderr = place.plain(place.last().stderr)
      let text = place.fill(text)
      @expect.expect(stderr.contains(text), label=text).to_equal(true)
    })
  })
  setup.then1("standard output has {string}", (text : String) => {
    world.step(place => {
      let stdout = place.plain(place.last().stdout)
      let text = place.fill(text)
      @expect.expect(stdout.contains(text), label=text).to_equal(true)
    })
  })
  // `plain` changes `\` to `/` on Windows, so a step about the form of a path of Windows
  // reads the output as the command wrote it.
  setup.then1("standard output has the raw text {string}", (text : String) => {
    world.step(place => {
      let stdout = place.last().stdout
      @expect.expect(stdout.contains(text), label=stdout).to_equal(true)
    })
  })
  setup.then1("standard output does not have the raw text {string}", (
    text : String,
  ) => {
    world.step(place => {
      let stdout = place.last().stdout
      @expect.expect(stdout.contains(text), label=stdout).to_equal(false)
    })
  })
  setup.then1("standard output does not have {string}", (text : String) => {
    world.step(place => {
      let stdout = place.plain(place.last().stdout)
      @expect.expect(stdout.contains(text), label=stdout).to_equal(false)
    })
  })
  setup.then1("standard error does not have {string}", (text : String) => {
    world.step(place => {
      let stderr = place.plain(place.last().stderr)
      @expect.expect(stderr.contains(text), label=stderr).to_equal(false)
    })
  })
  setup.then1("standard output is the line {string}", (line : String) => {
    world.step(place => {
      let stdout = hide_secrets(place.plain(place.last().stdout))
      @expect.expect(lines(stdout)).to_equal([place.fill(line)])
    })
  })
  setup.then1("the lines of standard output are:", (text : @moonspec.DocString) => {
    world.step(place => {
      let stdout = hide_secrets(place.plain(place.last().stdout))
      @expect.expect(lines(stdout)).to_equal(lines(text.content))
    })
  })
  setup.then0("standard output is empty", () => {
    world.step(place => {
      @expect.expect(hide_secrets(place.last().stdout)).to_equal("")
    })
  })
  setup.then0("standard output is one line that has only the link", () => {
    world.step(place => {
      guard lines(place.last().stdout) is [line] &&
        Link::parse(line) is Some(link) else {
        fail("another output")
      }
      @expect.expect(link.port).to_equal(place.server().port().to_int())
    })
  })
  setup.then1(
    "each line of standard output starts with the instances {string}",
    (names : String) => {
      world.step(place => {
        let found = lines(place.last().stdout).map(line => words(line)[0])
        @expect.expect(found).to_equal(items(names))
      })
    },
  )
  setup.then2("the last record is {string} of the instance {string}", (
    kind : String,
    name : String,
  ) => {
    world.step(place => {
      let record = place.last().last_record()
      @expect.expect(record.record_type().key()).to_equal(kind)
      let instance = match record {
        WebReady(ready) => ready.instance
        DesktopStarted(started) => started.instance
        ServerStopped(stopped) => stopped.instance
        _ => fail("the record has no instance")
      }
      @expect.expect(instance.to_string()).to_equal(name)
    })
  })
  setup.then0("the last record has the version, the address and the link", () => {
    world.step(place => {
      guard place.last().last_record() is WebReady(ready) else {
        fail("another record")
      }
      let server = place.server()
      @expect.expect(ready.version).to_equal(@contracts.version())
      @expect.expect(ready.address.to_string()).to_equal(server.address())
      guard Link::parse(ready.link) is Some(link) else { fail("no link") }
      @expect.expect(link.port).to_equal(server.port().to_int())
    })
  })
  setup.then0("the last record says that no server ran", () => {
    world.step(place => {
      guard place.last().last_record() is ServerStopped(stopped) else {
        fail("another record")
      }
      @expect.expect(stopped.was_running).to_equal(false)
    })
  })
  setup.then2(
    "the last record is the project {string} with the path {string}",
    (name : String, path : String) => {
      world.step(place => {
        guard place.last().last_record() is Project(project) else {
          fail("another record")
        }
        @expect.expect((project.name, project.path)).to_equal(
          (name, place.path(path)),
        )
      })
    },
  )
  setup.then0(
    "the last record has the time when the user added it and no time of the last open",
    () => {
      world.step(place => {
        guard place.last().last_record() is Project(project) else {
          fail("another record")
        }
        let age = @env.now().reinterpret_as_int64() - project.added.to_int64()
        assert_true(age >= 0L && age < 600_000L, msg="\{age} ms")
        assert_true(project.opened is None)
      })
    },
  )
  setup.then2(
    "standard output has {int} lines, and each is a {string} record",
    (count : Int32, kind : String) => {
      world.step(place => {
        let found = place.last().records().map(r => r.record_type().key())
        @expect.expect(found).to_equal(Array::make(count, kind))
      })
    },
  )
}

///|
/// The project list of an instance, as a script reads it.
async fn Place::projects(
  self : Place,
  instance~ : String = default_instance,
) -> Array[@output.ProjectRecord] {
  let run = self.given(
    "mission-control project list --format jsonl --instance \{instance}",
  )
  // This command is a check. The next steps look at the command of the scenario.
  ignore(self.runs.pop())
  run
  .records()
  .map(record => {
    guard record is Project(project) else { fail("another record") }
    project
  })
}

///|
fn Place::legacy_registration(self : Place, path : String) -> String {
  let root = self.path(path)
  let store = root + separator + ".git"
  [
    "format = 1",
    "[[projects]]",
    "added = 2025-12-03T00:00:00Z",
    "[projects.repository]",
    "backend = \"git\"",
    "store = " + Json::string(store).stringify(),
    "[[projects.repository.workspaces]]",
    "root = " + Json::string(root).stringify(),
    "",
  ].join("\n")
}

///|
/// Git must not write into the MoonBit test driver's result stream while
/// another launch scenario finishes. Keep its output in this scenario's log.
async fn Place::fixture_git(
  self : Place,
  cwd : String,
  args : Array[String],
) -> Unit {
  let env = @env.get_env_vars()
  for key in env.keys().collect() {
    if key.to_upper().has_prefix("GIT_") {
      env.remove(key)
    }
  }
  for name, value in self.variables {
    env[name] = value
  }
  env["GIT_CONFIG_NOSYSTEM"] = "1"
  env["GIT_ATTR_NOSYSTEM"] = "1"
  env["GIT_CONFIG_GLOBAL"] = self.path("/home/.gitconfig")
  let (code, output) = @process.collect_output_merged(
    "git",
    args,
    cwd~,
    inherit_env=false,
    extra_env=env,
  )
  self.transcript.push(hide_secrets(output.text()))
  @expect.expect(code, label=args.join(" ")).to_equal(0)
}

///|
async test "Git fixture output stays in the launch scenario transcript" {
  let transcript = []
  with_place(Programs::of_env(), transcript, place => {
    place.fixture_git(place.root, [
      "-c", "fixture.message=scenario output", "config", "--get", "fixture.message",
    ])
    @expect.expect(lines(transcript.join("\n"))).to_equal(["scenario output"])
  })
}

///|
/// The projects and the views.
fn project_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("a format one registration for {string}", (path : String) => {
    world.step(place => {
      let instance = place.instance(default_instance)
      @fs.mkdir(instance.path(), recursive=true, allow_exist=true)
      @fs.write_file(instance.projects(), place.legacy_registration(path))
    })
  })
  setup.then1("the backup matches the old registration for {string}", (
    path : String,
  ) => {
    world.step(place => {
      let file = place.instance(default_instance).projects()
      assert_eq(
        @fs.read_file(file + ".v1").text(),
        place.legacy_registration(path),
      )
      assert_true(@fs.read_file(file).text().contains("format = 2"))
    })
  })
  setup.when0("the owner restores the project list backup", () => {
    world.step(place => {
      let file = place.instance(default_instance).projects()
      @fs.rename(file, file + ".v2")
      @fs.rename(file + ".v1", file)
    })
  })
  setup.given1("the project {string}", (path : String) => {
    world.step(place => {
      place.make_folder(path)
      ignore(place.given("mission-control project add \{path}"))
    })
  })
  setup.then1("the project list is {string}", (paths : String) => {
    world.step(place => {
      let found = place.projects().map(project => project.path)
      @expect.expect(found).to_equal(items(paths).map(path => place.path(path)))
    })
  })
  setup.then2("the project list of the instance {string} is {string}", (
    instance : String,
    paths : String,
  ) => {
    world.step(place => {
      let found = place.projects(instance~).map(project => project.path)
      @expect.expect(found).to_equal(items(paths).map(path => place.path(path)))
    })
  })
  setup.then1("the link opens Home with {string} in context", (path : String) => {
    world.step(place => {
      let target = place.last().link().open().target
      let projects = place.projects()
      let path = place.path(path)
      guard projects.iter().find_first(p => p.path == path) is Some(project) &&
        project.opened is Some(stamp) else {
        fail("The project was not opened")
      }
      @expect.expect_all(s => {
        s.expect(target, label="Home address").to_equal("/")
        s
        .expect(
          projects
          .iter()
          .all(p => {
            p.opened.map(t => t.to_int64() <= stamp.to_int64()).unwrap_or(true)
          }),
          label="last project",
        )
        .to_equal(true)
      })
    })
  })
  setup.then1("the link opens {string}", (path : String) => {
    world.step(place => {
      let target = place.last().link().open().target
      let path = place.path(path)
      guard place.projects().iter().find_first(project => project.path == path)
        is Some(project) else {
        fail("\{path} is not in the list")
      }
      @expect.expect(target).to_equal("/#/projects/\{project.id}")
    })
  })
  setup.given1("the git repository {string}", (path : String) => {
    world.step(place => {
      let real = place.path(path)
      @fs.mkdir(real, recursive=true, allow_exist=true)
      place.fixture_git(real, ["init", "-b", "main"])
      // The settings of the machine do not change the scenario.
      for setting in @core.isolated_git_settings() {
        place.fixture_git(real, ["config", setting.name, setting.value])
      }
      @fs.write_file("\{real}\{separator}README.md", "# Test\n")
      place.fixture_git(real, ["add", "README.md"])
      place.fixture_git(real, ["commit", "-m", "initial"])
    })
  })
  setup.given3("the git worktree {string} for {string} on branch {string}", (
    worktree : String,
    repo : String,
    branch : String,
  ) => {
    world.step(place => {
      let repo_real = place.path(repo)
      let wt_real = place.path(worktree)
      place.fixture_git(repo_real, ["worktree", "add", "-b", branch, wt_real])
    })
  })
  setup.given1("the bare git repository {string}", (path : String) => {
    world.step(place => {
      let real = place.path(path)
      @fs.mkdir(real, recursive=true, allow_exist=true)
      place.fixture_git(real, ["init", "--bare"])
    })
  })
  setup.when1("a user removes project {string} by its URN", (path : String) => {
    world.step(place => {
      let full = place.path(path)
      guard place.projects().iter().find_first(project => project.path == full)
        is Some(project) else {
        fail("\{full} is not in the list")
      }
      ignore(place.run("mission-control project remove \{project.id}"))
    })
  })
  setup.then1("re-adding {string} produces the same project URN", (
    path : String,
  ) => {
    world.step(place => {
      let full = place.path(path)
      guard place.projects().iter().find_first(project => project.path == full)
        is Some(before) else {
        fail("\{full} is not in the list")
      }
      ignore(place.run("mission-control project remove \{before.id}"))
      @expect.expect(place.last().exit).to_equal(0)
      let added = place.run(
        "mission-control project add \{path} --format jsonl",
      )
      @expect.expect(added.exit).to_equal(0)
      guard added.last_record() is Project(after) else {
        fail("not a project record")
      }
      @expect.expect(after.id).to_equal(before.id)
    })
  })
  setup.when1("the view {string} connects", (name : String) => {
    world.step(place => {
      let link = place.given("mission-control web --no-open").link()
      place.views[name] = place.connect_view(link.open())
    })
  })
  setup.when2("the view {string} adds the project {string}", (
    name : String,
    path : String,
  ) => {
    world.step(place => {
      place.views[name].call(@app.add_project.name(), {
        "path": Json::string(place.path(path)),
      })
    })
  })
  setup.then2("the view {string} lists {string}", (name : String, path : String) => {
    world.step(place => place.views[name].wait_for(place.path(path), Present))
  })
  setup.then2("the view {string} lists {string} as missing", (
    name : String,
    path : String,
  ) => {
    world.step(place => place.views[name].wait_for(place.path(path), Missing))
  })
  setup.then1("the view {string} gets no other project to open", (name : String) => {
    world.step(place => {
      @async.sleep(200)
      @expect.expect(place.views[name].shown).to_equal(0)
    })
  })
}

///|
/// Opens a new link of an instance in a browser.
async fn Place::open_in(
  self : Place,
  browser : String,
  instance : String,
) -> Unit {
  let run = self.given("mission-control web --no-open --instance \{instance}")
  let sessions = self.browsers.get_or_init(browser, () => Map([]))
  sessions[instance] = run.link().open()
}

///|
/// The session of a browser for the default instance.
fn Place::session(self : Place, browser : String) -> Session {
  self.browsers[browser][default_instance]
}

///|
/// The headers of a view in a browser.
fn Place::login(self : Place, browser : String) -> Array[(String, String)] {
  let session = self.session(browser)
  [cookie_header(session.cookie), key_header(session.key)]
}

///|
/// Sends a request to the default instance.
async fn Place::request(
  self : Place,
  line : String,
  headers : ArrayView[(String, String)],
) -> Unit {
  self.answer = Some(send(self.server().port().to_int(), line, headers))
}

///|
/// The sessions of browsers, and the requests of other programs.
fn access_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.when1("the browser {string} opens the link", (browser : String) => {
    world.step(place => place.open_in(browser, default_instance))
  })
  setup.when1("the browser {string} opens the same link", (browser : String) => {
    world.step(place => {
      place.browsers[browser] = Map([
        (default_instance, place.last().link().open()),
      ])
    })
  })
  setup.when2("the browser {string} opens the link of the instance {string}", (
    browser : String,
    instance : String,
  ) => world.step(place => place.open_in(browser, instance)))
  setup.then2("the browser {string} can use the instance {string}", (
    browser : String,
    instance : String,
  ) => {
    world.step(place => {
      let sessions = place.browsers[browser]
      let session = sessions[instance]
      let cookie = cookie_header(cookies(sessions))
      let page = send(session.port, "GET /", [cookie])
      @expect.expect(page.status).to_equal(200)
      let check = send(session.port, "GET /session", [
        cookie,
        key_header(session.key),
      ])
      @expect.expect(check.status).to_equal(204)
    })
  })
  setup.then3("the instance {string} refuses the browser {string} with {int}", (
    instance : String,
    browser : String,
    status : Int32,
  ) => {
    world.step(place => {
      let port = place.server(instance~).port().to_int()
      let sessions = place.browsers[browser]
      let cookie = cookie_header(cookies(sessions))
      @expect.expect(send(port, "GET /", [cookie]).status).to_equal(status)
      for session in sessions.values() {
        let headers = [cookie, key_header(session.key)]
        let check = send(port, "GET /session", headers)
        @expect.expect(check.status).to_equal(status)
      }
    })
  })
  setup.when1("a program sends {string}", (line : String) => {
    world.step(place => place.request(line, []))
  })
  setup.when2("a program sends {string} with the cookie of {string}", (
    line : String,
    browser : String,
  ) => {
    world.step(place => {
      place.request(line, [cookie_header(place.session(browser).cookie)])
    })
  })
  setup.when3(
    "a program sends {string} with the cookie of {string} and the key of {string}",
    (line : String, browser : String, other : String) => {
      world.step(place => {
        place.request(line, [
          cookie_header(place.session(browser).cookie),
          key_header(place.session(other).key),
        ])
      })
    },
  )
  setup.when2("a program sends {string} as {string}", (
    line : String,
    browser : String,
  ) => world.step(place => place.request(line, place.login(browser))))
  setup.when4(
    "a program sends {string} as {string} with the {string} {string}",
    (line : String, browser : String, header : String, value : String) => {
      world.step(place => {
        let login = place.login(browser)
        // The same request without this header has success.
        place.request(line, login)
        @expect.expect(place.status()).to_equal(200)
        place.request(line, [..login, (header, place.fill(value))])
      })
    },
  )
  setup.then1("the status is {int}", (status : Int32) => {
    world.step(place => @expect.expect(place.status()).to_equal(status))
  })
  setup.then1("the page has {string}", (text : String) => {
    world.step(place => {
      guard place.answer is Some(answer) else { fail("no request") }
      @expect.expect(answer.body.contains(text), label=text).to_equal(true)
    })
  })
}

///|
/// The status of the last reply.
fn Place::status(self : Place) -> Int32 raise {
  guard self.answer is Some(answer) else { fail("no request") }
  answer.status
}
