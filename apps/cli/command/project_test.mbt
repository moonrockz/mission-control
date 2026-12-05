///|
/// The call that starts the server of the instance of this build.
let started : String = "start \{channel.to_string()} \{choice_text(@core.PortChoice::for_command(channel))}"

///|
/// A list with two projects of one name.
fn same_names() -> Array[@app.Project] {
  [
    project("docs-00000003", "/work/docs", parent="work"),
    project("research-00000004", "/code/research"),
    project("docs-00000012", "/home/docs", parent="home", folder=Missing),
  ]
}

///|
async test "project add adds the folder and opens no view" {
  for item in [("docs", "/code/docs"), (".", "/code"), ("/abs/x/", "/abs/x")] {
    let (folder, path) = item
    let fake = launcher()
    let outcome = @command.execute(
      ["project", "add", folder],
      fake.host(working_dir="/code"),
    )
    let name = path.split("/").last().unwrap()
    assert_eq(outcome.lines, [
      Stdout("Added \{name} (urn:mc:proj:added-00000007) \{path}"),
    ])
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(fake.calls, [started, "add_project {\"path\":\"\{path}\"}"])
  }
}

///|
async test "project add passes --title and --caption to the server" {
  let fake = launcher()
  let outcome = @command.execute(
    [
      "project", "add", "/code/payments", "--title", "Payments Platform", "--caption",
      "Billing services",
    ],
    fake.host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(outcome.lines, [
    Stdout(
      "Added Payments Platform (urn:mc:proj:added-00000007) /code/payments",
    ),
  ])
  assert_eq(fake.calls, [
    started, "add_project {\"path\":\"/code/payments\",\"title\":\"Payments Platform\",\"caption\":\"Billing services\"}",
  ])
}

///|
async test "project add says that the folder is in the list" {
  let fake = launcher(projects=[project("docs-00000003", "/code/docs")])
  let outcome = @command.execute(["project", "add", "/code/docs"], fake.host())
  assert_eq(outcome.lines, [
    Stdout("Already in the list: docs (urn:mc:proj:docs-00000003) /code/docs"),
  ])
  assert_eq(outcome.exit.to_int(), 0)
  let outcome = @command.execute(
    ["project", "add", "/code/docs", "--format", "jsonl"],
    fake.host(),
  )
  assert_eq(stderr(outcome), [
    "Already in the list: docs (urn:mc:proj:docs-00000003) /code/docs",
  ])
  assert_eq(records(outcome).length(), 1)
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "project list shows each project in the order of the list" {
  let fake = launcher(projects=same_names())
  let outcome = @command.execute(["project", "list"], fake.host())
  assert_eq(stdout(outcome), [
    "docs-00000003      docs (work)  /work/docs", "research-00000004  research     /code/research",
    "docs-00000012      docs (home)  /home/docs      Folder not found",
  ])
  assert_eq(stderr(outcome), [])
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(fake.calls, [started, "list_projects {}"])
}

///|
async test "project list says that there are no projects" {
  for args in [["project", "list"], ["project", "list", "--format", "jsonl"]] {
    let outcome = @command.execute(args, launcher().host())
    assert_eq(outcome.lines, [
      Stderr("No projects. Add one: mission-control project add <folder>"),
    ])
    assert_eq(outcome.exit.to_int(), 0)
  }
}

///|
/// The lines of the details, which are one text.
fn detail_lines(outcome : @command.Outcome) -> Array[String] raise {
  guard stdout(outcome) is [text] else { fail("not one text") }
  text.split("\n").map(line => line.to_owned()).collect()
}

///|
async test "project show finds a URN, a short ID, a title, a name, a path and the current folder" {
  let projects = [
    project(
      "docs-00000003",
      "/work/docs",
      title="Docs Hub",
      caption="Team docs",
      backend=@app.BackendId::git(),
      added=1764756672345L,
      opened=1764756673000L,
    ),
    project("api-00000004", "/work/docs/api"),
  ]
  for
    item in [
      ("/", Some("docs")),
      ("/", Some("Docs Hub")),
      ("/", Some("urn:mc:proj:docs-00000003")),
      ("/", Some("docs-00000003")),
      ("/work", Some("./docs")),
      ("/work/docs/a", Some("..")),
      ("/work/docs", Some(".")),
      ("/", Some("/work/x/../docs/")),
      ("/work/docs/a/b", None),
    ] {
    let (working_dir, argument) = item
    let args = ["project", "show"]
    args.push_iter(argument.iter())
    let fake = launcher(projects~)
    let outcome = @command.execute(args, fake.host(working_dir~))
    assert_eq(detail_lines(outcome), [
      "ID           urn:mc:proj:docs-00000003", "Title        Docs Hub", "Caption      Team docs",
      "Name         docs", "Backend      git", "Path         /work/docs", "State        Folder found",
      "Added        2025-12-03T10:11:12.345Z", "Last opened  2025-12-03T10:11:13.000Z",
    ])
    assert_eq(outcome.exit.to_int(), 0)
    // It opens no project, so the time of the last open stays.
    let expected_calls = match argument {
      Some(_) => [started, "list_projects {}"]
      None =>
        [
          started, "list_projects {}", "list_workspaces \"urn:mc:proj:docs-00000003\"",
        ]
    }
    assert_eq(fake.calls, expected_calls)
  }
}

///|
async test "project show says that a folder is missing and was never opened" {
  let projects = [project("old-00000003", "/work/old", folder=Missing)]
  let outcome = @command.execute(
    ["project", "show", "old"],
    launcher(projects~).host(),
  )
  assert_eq(detail_lines(outcome)[5:].to_owned(), [
    "State        Folder not found", "Added        1970-01-01T00:00:00.001Z", "Last opened  never",
  ])
}

///|
async test "project show in a folder of no project names the folder" {
  for item in [([], ""), (["--instance", "review-42"], " --instance review-42")] {
    let (options, option) = item
    let args = ["project", "show"]
    args.append(options)
    let outcome = @command.execute(
      args,
      launcher(projects=same_names()).host(working_dir="/code/other"),
    )
    assert_eq(outcome.lines, [
      Stderr(
        "mission-control: no project contains /code/other. To add a project: mission-control project add\{option} <folder>",
      ),
    ])
    assert_eq(outcome.exit.to_int(), 1)
  }
}

///|
async test "project remove removes one project" {
  let projects = [
    project("docs-00000003", "/work/docs"),
    project("old-00000004", "/old", folder=Missing),
  ]
  for
    item in [
      (
        "docs", "urn:mc:proj:docs-00000003", "Removed docs (urn:mc:proj:docs-00000003) /work/docs. Its files are still there.",
      ),
      (
        "urn:mc:proj:docs-00000003", "urn:mc:proj:docs-00000003", "Removed docs (urn:mc:proj:docs-00000003) /work/docs. Its files are still there.",
      ),
      (
        "docs-00000003", "urn:mc:proj:docs-00000003", "Removed docs (urn:mc:proj:docs-00000003) /work/docs. Its files are still there.",
      ),
      // The folder does not exist, so it has no files.
      (
        "/old", "urn:mc:proj:old-00000004", "Removed old (urn:mc:proj:old-00000004) /old",
      ),
    ] {
    let (argument, id, text) = item
    let fake = launcher(projects~)
    let outcome = @command.execute(["project", "remove", argument], fake.host())
    assert_eq(outcome.lines, [Stdout(text)])
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(fake.calls, [
      started,
      "list_projects {}",
      "remove_project \"\{id}\"",
    ])
  }
}

///|
async test "project add and project remove need an argument" {
  for item in [("add", "FOLDER"), ("remove", "PROJECT")] {
    let fake = launcher()
    let outcome = @command.execute(["project", item.0], fake.host())
    assert_eq(outcome.lines, [
      Stderr("mission-control: the argument \{item.1} is missing"),
      Stderr("Run 'mission-control project \{item.0} --help' for help."),
    ])
    assert_eq(outcome.exit.to_int(), 2)
    assert_eq(fake.calls, [])
  }
}

///|
async test "a name of two projects changes nothing and shows both" {
  for verb in ["remove", "show"] {
    let fake = launcher(projects=same_names())
    let outcome = @command.execute(["project", verb, "docs"], fake.host())
    assert_eq(outcome.lines, [
      Stderr(
        "mission-control: 2 projects match 'docs'. Use the ID or the path:\n  urn:mc:proj:docs-00000003  /work/docs\n  urn:mc:proj:docs-00000012  /home/docs",
      ),
    ])
    assert_eq(outcome.exit.to_int(), 1)
    assert_eq(fake.calls, [started, "list_projects {}"])
  }
}

///|
async test "an argument without a project is named as the user typed it" {
  for verb in ["show", "remove"] {
    for
      argument in ["nope", "urn:mc:proj:nope-00000099", "0", "./docs", "..", ""] {
      let fake = launcher(projects=same_names())
      let outcome = @command.execute(["project", verb, argument], fake.host())
      assert_eq(outcome.lines, [
        Stderr(
          "mission-control: no project matches '\{argument}'. To see the projects: mission-control project list",
        ),
      ])
      assert_eq(outcome.exit.to_int(), 1)
      assert_eq(fake.calls, [started, "list_projects {}"])
    }
  }
}

///|
async test "a project command shows the refusal of the server" {
  for args in [["add", "/nope"], ["list"], ["show", "docs"], ["remove", "docs"]] {
    let fake = launcher(refusal="/nope does not exist")
    let outcome = @command.execute(["project", ..args], fake.host())
    assert_eq(outcome.lines, [Stderr("mission-control: /nope does not exist")])
    assert_eq(outcome.exit.to_int(), 1)
  }
}

///|
async test "a project command uses the instance and says each failure of a start" {
  let failure = @command.LaunchFailure::PortInUse(@core.Port(3090))
  for args in [["add", "/a"], ["list"], ["show"], ["remove", "docs"]] {
    let fake = launcher(failure~)
    let outcome = @command.execute(
      ["project", ..args, "--instance", "review-42"],
      fake.host(),
    )
    assert_eq(fake.calls, ["start review-42 free"])
    assert_eq(outcome.lines, [
      Stderr(
        "mission-control: another program uses port 3090. To use a free port: mission-control web --instance review-42 --port 0",
      ),
    ])
    assert_eq(outcome.exit.to_int(), 1)
    let wrong = Map([("MISSION_CONTROL_INSTANCE", "../x")])
    let fake = launcher()
    let outcome = @command.execute(
      ["project", ..args],
      fake.host(env_vars=wrong),
    )
    assert_eq(outcome.exit.to_int(), 2)
    assert_eq(fake.calls, [])
  }
}

///|
async test "a project command says that the server has another version" {
  let fake = launcher(server=info(version="0.0.9"), projects=[
    project("a-00000003", "/a"),
  ])
  let outcome = @command.execute(["project", "list"], fake.host())
  assert_eq(stdout(outcome), ["a-00000003  a  /a"])
  assert_eq(stderr(outcome), [
    "0.0.9 is running. To use \{own}: mission-control stop, then mission-control web.",
  ])
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "the project commands write records" {
  let projects = [
    project(
      "docs-00000003",
      "/work/docs",
      caption="Team docs",
      added=5L,
      opened=6L,
    ),
    project("old-00000004", "/old", folder=Missing),
  ]
  let run = async fn(args : Array[String]) -> Array[@output.Record] {
    let outcome = @command.execute(
      ["project", ..args, "--format", "jsonl"],
      launcher(projects~).host(),
    )
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(stderr(outcome), [])
    records(outcome)
  }
  let docs : @output.Record = Project({
    id: pid("docs-00000003"),
    title: @app.ProjectTitle("docs"),
    caption: Some(@app.ProjectCaption("Team docs")),
    name: "docs",
    backend: @app.BackendId::folder(),
    path: "/work/docs",
    folder: Present,
    added: @app.UnixMillis(5L),
    opened: Some(@app.UnixMillis(6L)),
  })
  let old : @output.Record = Project({
    id: pid("old-00000004"),
    title: @app.ProjectTitle("old"),
    caption: None,
    name: "old",
    backend: @app.BackendId::folder(),
    path: "/old",
    folder: Missing,
    added: @app.UnixMillis(1L),
    opened: None,
  })
  assert_eq(run(["list"]), [docs, old])
  assert_eq(run(["show", "docs"]), [docs])
  assert_eq(run(["remove", "docs"]), [
    ProjectRemoved({
      id: pid("docs-00000003"),
      name: "docs",
      path: "/work/docs",
    }),
  ])
  guard run(["add", "/new"]) is [Project(added)] else { fail("no project") }
  assert_eq((added.id, added.path), (pid("added-00000007"), "/new"))
}

///|
async test "the error record of an ambiguous name has each match" {
  let outcome = @command.execute(
    ["project", "remove", "docs", "--format", "jsonl"],
    launcher(projects=same_names()).host(),
  )
  guard records(outcome) is [Error(error)] else { fail("no error record") }
  for
    text in [
      "urn:mc:proj:docs-00000003", "/work/docs", "urn:mc:proj:docs-00000012", "/home/docs",
    ] {
    assert_true(error.message.contains(text))
  }
}

///|
async test "the project commands run on Windows with Windows paths" {
  let projects = [project("docs-00000003", "C:\\code\\docs")]
  let run = async fn(
    args : Array[String],
    working_dir : String,
  ) -> Array[String] {
    let fake = launcher(projects~)
    let outcome = @command.execute(
      ["project", ..args],
      fake.host(platform=Windows, working_dir~),
    )
    assert_eq(outcome.exit.to_int(), 0)
    fake.calls[1:].to_owned()
  }
  assert_eq(run(["add", "C:\\code\\new"], "C:\\"), [
    "add_project {\"path\":\"C:\\\\code\\\\new\"}",
  ])
  for
    item in [
      (["show", ".\\DOCS"], "C:\\code"),
      (["show", "c:/code/docs"], "D:\\"),
      (["show", "Docs"], "D:\\"),
      (["show"], "c:\\code\\docs\\a"),
      // The current folder is not a path that a project can have.
      (["show", "urn:mc:proj:docs-00000003"], "/"),
      (["show", "docs-00000003"], "/"),
      (["show", "docs"], "/"),
      (["show", "C:\\code\\docs"], "/"),
    ] {
    assert_eq(run(item.0, item.1), ["list_projects {}"])
  }
  // A path from a folder that is not known has no meaning.
  for args in [["show", ".\\code\\docs"], ["show"]] {
    let outcome = @command.execute(
      ["project", ..args],
      launcher(projects~).host(platform=Windows, working_dir="/"),
    )
    assert_eq(outcome.exit.to_int(), 1)
  }
}

///|
async test "project alone prints the help of the noun" {
  let outcome = @command.execute(["project"], launcher().host())
  assert_eq(outcome.exit.to_int(), 2)
  assert_eq(outcome.lines, [
    Stderr(
      "Usage: mission-control project <command>\n\nAdd, remove, list and show projects\n\nCommands:\n  project add       Add a folder to the project list\n  project remove    Remove a project from the list and keep its files\n  project list      List the projects\n  project show      Show the details of one project",
    ),
  ])
}

///|
async test "the help of each project command has its arguments and options" {
  for
    item in [
      ("add", " FOLDER\n"),
      ("remove", " PROJECT\n"),
      ("list", " list\n"),
      ("show", " [PROJECT]\n"),
    ] {
    let fake = launcher()
    let outcome = @command.execute(["project", item.0, "--help"], fake.host())
    let text = stdout(outcome).join("\n")
    for word in [item.1, "--instance", "--format"] {
      assert_true(text.contains(word), msg="\{item.0}: \{word}")
    }
    if item.0 == "add" {
      assert_true(text.contains("--title"))
      assert_true(text.contains("--caption"))
    }
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(fake.calls, [])
  }
}

///|
/// A host in which `/link` is a link to `/code`.
fn FakeLauncher::linked_host(
  self : FakeLauncher,
  working_dir : String,
  asked~ : Array[String] = [],
) -> @command.Host {
  {
    ..self.host(working_dir~),
    real_folder: fn(folder) noraise {
      let text = folder.to_string()
      asked.push(text)
      match text {
        [.. "/link", .. rest] =>
          @core.FolderPath("/code\{rest}", Linux) catch {
            _ => folder
          }
        _ => folder
      }
    },
  }
}

///|
async test "a command finds a project through a link" {
  let projects = [
    project("docs-00000003", "/code/docs"),
    project("old-00000004", "/link/old"),
    project("other-00000005", "/other", opened=9L),
  ]
  for
    item in [
      (["show", "/link/docs"], "/", "urn:mc:proj:docs-00000003"),
      (["show", "docs/a/.."], "/link", "urn:mc:proj:docs-00000003"),
      (["show", "."], "/link/docs", "urn:mc:proj:docs-00000003"),
      (["show"], "/link/docs/a", "urn:mc:proj:docs-00000003"),
      // The path as the list shows it wins, also when a link is there now.
      (["show", "/link/old"], "/", "urn:mc:proj:old-00000004"),
    ] {
    let (args, working_dir, id) = item
    let outcome = @command.execute(
      ["project", ..args],
      launcher(projects~).linked_host(working_dir),
    )
    assert_eq(outcome.exit.to_int(), 0, msg="project \{id} in \{working_dir}")
    assert_eq(detail_lines(outcome)[0], "ID           \{id}")
  }
  let fake = launcher(projects~)
  let outcome = @command.execute(
    ["project", "remove", "/link/docs"],
    fake.linked_host("/"),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(
    fake.calls.last(),
    Some("remove_project \"urn:mc:proj:docs-00000003\""),
  )
  let fake = launcher(projects~)
  @command.execute(["web", "--no-open"], fake.linked_host("/link/docs"))
  |> ignore
  assert_eq(fake.calls[2], "open_project \"urn:mc:proj:docs-00000003\"")
}

///|
async test "a message has the path of the user and not the real one" {
  for
    item in [
      (
        ["show", "/link/no"],
        "no project matches '/link/no'. To see the projects: mission-control project list",
      ),
      (
        ["show"],
        "no project contains /link/no. To add a project: mission-control project add <folder>",
      ),
    ] {
    let outcome = @command.execute(
      ["project", ..item.0],
      launcher(projects=[project("docs-00000003", "/code/docs")]).linked_host(
        "/link/no",
      ),
    )
    assert_eq(outcome.lines, [Stderr("mission-control: \{item.1}")])
  }
}

///|
/// The folder can be on a network share that is off, so a command reads it only when it
/// must.
async test "a command asks for a real path only for a path that is not in the list" {
  let projects = [project("docs-00000003", "/code/docs")]
  for
    item in [
      (["list"], []),
      (["add", "/link/docs"], []),
      (["show", "urn:mc:proj:docs-00000003"], []),
      (["show", "docs-00000003"], []),
      (["show", "docs"], []),
      (["show", "/code/docs"], []),
      (["show", "/nope"], ["/nope"]),
      (["show"], ["/w"]),
    ] {
    let asked = []
    @command.execute(
      ["project", ..item.0],
      launcher(projects~).linked_host("/w", asked~),
    )
    |> ignore
    assert_eq(asked, item.1)
  }
}
