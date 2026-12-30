///|
fn refusal(path : String) -> CommandError? {
  try Command::Command(path) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
test "single commands, aliases and Proton IDs" {
  for text in ["version", "--version", "-V"] {
    assert_eq(Command::Command(text), Command::Version)
  }
  for text in ["help", "--help", "-h"] {
    assert_eq(Command::Command(text), Command::Help)
  }
  assert_eq(refusal("nope"), Some(UnknownCommand("nope")))
  inspect(Command::Version.path_text(), content="version")
  inspect(Command::Version.proton_id(), content="mission-control.version")
  inspect(Command::Help.proton_id(), content="mission-control.help")
}

///|
test "every command parses from its own path" {
  for command in commands {
    assert_eq(Command::Command(command.path_text()), command)
  }
}

///|
test "noun and verb paths" {
  let validate = Command::Command("kb validate")
  assert_eq(validate, Kb(Validate))
  inspect(validate.path_text(), content="kb validate")
  inspect(validate.proton_id(), content="mission-control.kb.validate")
  inspect(
    Command::Kb(Rules(List)).proton_id(),
    content="mission-control.kb.rules.list",
  )
  assert_eq(Command::Command("config show"), Config(Show))
  assert_eq(Command::Command("  kb   rules  test "), Kb(Rules(Test)))
}

///|
test "the launch commands are single words" {
  let launch : Array[Command] = [Web, Desktop(Open), Status, Stop, Serve]
  assert_eq(launch.map(command => command.path_text()), [
    "web", "desktop", "status", "stop", "serve",
  ])
  for command in launch {
    assert_true(commands.contains(command))
    assert_true(command.noun() is None)
  }
  inspect(Command::Web.proton_id(), content="mission-control.web")
  let (command, rest) = Command::parse(["web", "docs", "--no-open"])
  assert_eq(command, Web)
  assert_eq(rest.iter().collect(), ["docs", "--no-open"])
  assert_eq(refusal("web docs"), Some(UnknownCommand("web docs")))
}

///|
test "project is a noun with four verbs" {
  let verbs : Array[Command] = [
    Project(Add),
    Project(Remove),
    Project(List),
    Project(Show),
  ]
  assert_eq(Noun::Project.commands(), verbs)
  assert_eq(verbs.map(command => command.path_text()), [
    "project add", "project remove", "project list", "project show",
  ])
  inspect(
    Command::Command("project add").proton_id(),
    content="mission-control.project.add",
  )
  let (command, rest) = Command::parse(["project", "show", "docs"])
  assert_eq(command, Project(Show))
  assert_eq(rest.iter().collect(), ["docs"])
}

///|
test "workspace is a noun with nine verbs" {
  let verbs : Array[Command] = [
    Workspace(List),
    Workspace(Show),
    Workspace(Sources),
    Workspace(Add),
    Workspace(Forget),
    Workspace(Create),
    Workspace(Rename),
    Workspace(Reset),
    Workspace(Delete),
  ]
  assert_eq(Noun::Workspace.commands(), verbs)
  assert_eq(verbs.map(command => command.path_text()), [
    "workspace list", "workspace show", "workspace sources", "workspace add", "workspace forget",
    "workspace create", "workspace rename", "workspace reset", "workspace delete",
  ])
  inspect(
    Command::Command("workspace list").proton_id(),
    content="mission-control.workspace.list",
  )
  inspect(
    Command::Command("workspace show").proton_id(),
    content="mission-control.workspace.show",
  )
  inspect(
    Command::Command("workspace sources").proton_id(),
    content="mission-control.workspace.sources",
  )
  inspect(
    Command::Command("workspace create").proton_id(),
    content="mission-control.workspace.create",
  )
  inspect(
    Command::Command("workspace rename").proton_id(),
    content="mission-control.workspace.rename",
  )
  inspect(
    Command::Command("workspace reset").proton_id(),
    content="mission-control.workspace.reset",
  )
  inspect(
    Command::Command("workspace delete").proton_id(),
    content="mission-control.workspace.delete",
  )
  let (command, rest) = Command::parse(["workspace", "show", "billing"])
  assert_eq(command, Workspace(Show))
  assert_eq(rest.iter().collect(), ["billing"])
  let (src_cmd, src_rest) = Command::parse(["workspace", "sources", "billing"])
  assert_eq(src_cmd, Workspace(Sources))
  assert_eq(src_rest.iter().collect(), ["billing"])
}

///|
test "the dictionary noun has six commands" {
  let paths = [
    "dictionary show", "dictionary add", "dictionary alias", "dictionary deprecate",
    "dictionary audit", "dictionary format",
  ]
  assert_eq(paths.map(path => Command::Command(path).proton_id()), [
    "mission-control.dictionary.show", "mission-control.dictionary.add", "mission-control.dictionary.alias",
    "mission-control.dictionary.deprecate", "mission-control.dictionary.audit", "mission-control.dictionary.format",
  ])
  assert_eq(paths.map(path => Command::Command(path).path_text()), paths)
  assert_eq(Noun::Dictionary.commands(), [
    Dictionary(Show),
    Dictionary(Add),
    Dictionary(Alias),
    Dictionary(Deprecate),
    Dictionary(Audit),
    Dictionary(Format),
  ])
  let (command, rest) = Command::parse(["dictionary", "audit", "docs", "--root"])
  assert_eq(command, Dictionary(Audit))
  assert_eq(rest.iter().collect(), ["docs", "--root"])
  assert_eq(refusal("dictionary nope"), Some(UnknownCommand("dictionary nope")))
}

///|
test "the token command has its own Proton ID" {
  let token = Command::Command("token")
  assert_eq(token.path_text(), "token")
  assert_eq(token.proton_id(), "mission-control.token")
}

///|
test "the help lists each noun and each command without a noun" {
  let listed : Array[String] = nouns
    .iter()
    .map(noun => noun.path_text())
    .collect()
  for command in commands {
    if command.noun() is None && command.path().length() == 1 {
      listed.push(command.path_text())
    }
  }
  assert_eq(listed, [
    "kb", "config", "project", "workspace", "run", "trigger", "approval", "action",
    "product", "planning", "workflow", "intent", "work", "ledger", "dictionary",
    "agent", "tool", "decision", "attest", "release", "flag", "campaign", "improve",
    "web", "token", "desktop", "status", "stop", "serve", "mcp", "doctor", "setup",
    "dry", "help", "version",
  ])
}

///|
test "the commands without a noun end the help" {
  assert_eq(
    commands
    .iter()
    .filter(command => command.noun() is None)
    .map(command => command.path_text())
    .collect(),
    [
      "improve", "web", "token", "desktop", "desktop install", "desktop update",
      "status", "stop", "serve", "mcp", "doctor", "setup", "dry", "help", "version",
    ],
  )
}

///|
test "unknown verbs name the words that were read" {
  assert_eq(refusal("kb nope"), Some(UnknownCommand("kb nope")))
  assert_eq(refusal("kb rules nope"), Some(UnknownCommand("kb rules nope")))
  assert_eq(
    refusal("kb profiles nope"),
    Some(UnknownCommand("kb profiles nope")),
  )
  assert_eq(refusal("config nope"), Some(UnknownCommand("config nope")))
  assert_eq(refusal("project nope"), Some(UnknownCommand("project nope")))
  assert_eq(refusal("workspace nope"), Some(UnknownCommand("workspace nope")))
  assert_eq(refusal("version extra"), Some(UnknownCommand("version extra")))
}

///|
test "a noun without a verb is a missing verb" {
  assert_eq(refusal("kb"), Some(MissingVerb(Kb)))
  assert_eq(refusal("kb rules"), Some(MissingVerb(KbRules)))
  assert_eq(refusal("kb profiles"), Some(MissingVerb(KbProfiles)))
  assert_eq(refusal("config"), Some(MissingVerb(Config)))
  assert_eq(refusal("project"), Some(MissingVerb(Project)))
  assert_eq(refusal("workspace"), Some(MissingVerb(Workspace)))
  assert_eq(refusal("dictionary"), Some(MissingVerb(Dictionary)))
  assert_eq(refusal("intent"), Some(MissingVerb(Intent)))
}

///|
test "parse returns the arguments after the command" {
  let (command, rest) = Command::parse(["kb", "validate", "docs", "--strict"])
  assert_eq(command, Kb(Validate))
  assert_eq(rest.iter().collect(), ["docs", "--strict"])
  let (help, none) = Command::parse([])
  assert_eq(help, Help)
  assert_eq(none.length(), 0)
  // An option is not a verb.
  let refused = try Command::parse(["kb", "--help"]) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(MissingVerb(Kb)))
}

///|
test "parse_help recognizes group and command help forms" {
  assert_eq(Command::parse_help([]), Some(TopLevel))
  assert_eq(Command::parse_help(["help"]), Some(TopLevel))
  assert_eq(Command::parse_help(["--help"]), Some(TopLevel))
  assert_eq(Command::parse_help(["-h"]), Some(TopLevel))
  assert_eq(Command::parse_help(["kb", "help"]), Some(Group(Kb)))
  assert_eq(Command::parse_help(["kb", "--help"]), Some(Group(Kb)))
  assert_eq(Command::parse_help(["kb", "-h"]), Some(Group(Kb)))
  assert_eq(Command::parse_help(["kb", "rules", "help"]), Some(Group(KbRules)))
  assert_eq(
    Command::parse_help(["kb", "rules", "--help"]),
    Some(Group(KbRules)),
  )
  assert_eq(
    Command::parse_help(["kb", "profiles", "-h"]),
    Some(Group(KbProfiles)),
  )
  assert_eq(Command::parse_help(["config", "help"]), Some(Group(Config)))
  assert_eq(Command::parse_help(["project", "help"]), Some(Group(Project)))
  assert_eq(Command::parse_help(["workspace", "help"]), Some(Group(Workspace)))
  assert_eq(Command::parse_help(["run", "help"]), Some(Group(Run)))
  assert_eq(Command::parse_help(["product", "help"]), Some(Group(Product)))
  assert_eq(
    Command::parse_help(["dictionary", "help"]),
    Some(Group(Dictionary)),
  )
  assert_eq(Command::parse_help(["agent", "help"]), Some(Group(Agent)))
  assert_eq(Command::parse_help(["help", "kb"]), Some(Group(Kb)))
  assert_eq(Command::parse_help(["help", "kb", "rules"]), Some(Group(KbRules)))
  assert_eq(
    Command::parse_help(["help", "kb", "validate"]),
    Some(CommandHelp(Kb(Validate))),
  )
  assert_eq(
    Command::parse_help(["help", "desktop"]),
    Some(CommandHelp(Desktop(Open))),
  )
  assert_eq(
    Command::parse_help(["help", "desktop", "install"]),
    Some(CommandHelp(Desktop(Install))),
  )
  // Bare nouns and `desktop help` (folder argument) are not intercepted.
  assert_eq(Command::parse_help(["kb"]), None)
  assert_eq(Command::parse_help(["kb", "rules"]), None)
  assert_eq(Command::parse_help(["desktop", "help"]), None)
  assert_eq(Command::parse_help(["kb", "validate", "--help"]), None)
  // Unknown help targets raise UnknownCommand.
  let bad = try Command::parse_help(["help", "nope"]) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(bad, Some(UnknownCommand("nope")))
  let bad_trailing = try
    Command::parse_help(["help", "desktop", "nope"])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(bad_trailing, Some(UnknownCommand("desktop nope")))
}

///|
test "desktop is a command that also has verbs" {
  let parse = (args : Array[String]) => {
    let (command, rest) = Command::parse(args)
    (command, rest.iter().collect())
  }
  assert_eq(parse(["desktop"]), (Desktop(Open), []))
  assert_eq(parse(["desktop", "install", "--a"]), (Desktop(Install), ["--a"]))
  assert_eq(parse(["desktop", "update"]), (Desktop(Update), []))
  assert_eq(parse(["desktop", "upgrade"]), (Desktop(Update), []))
  assert_eq(Command::Command("desktop upgrade").path_text(), "desktop update")
  // A folder with the name of a verb needs a path, and each other word is a folder.
  for folder in ["./install", "Install", "docs", "--instance"] {
    assert_eq(parse(["desktop", folder]), (Desktop(Open), [folder]))
  }
}

///|
test "nouns list their commands in help order" {
  assert_eq(nouns.iter().collect(), [
    Noun::Kb,
    Noun::Config,
    Noun::Project,
    Noun::Workspace,
    Noun::Run,
    Noun::Trigger,
    Noun::Approval,
    Noun::Action,
    Noun::Product,
    Noun::Planning,
    Noun::Workflow,
    Noun::Intent,
    Noun::Work,
    Noun::Ledger,
    Noun::Dictionary,
    Noun::Agent,
    Noun::Tool,
    Noun::Decision,
    Noun::Attest,
    Noun::Release,
    Noun::Flag,
    Noun::Campaign,
  ])
  assert_eq(Noun::Kb.commands().length(), 7)
  assert_eq(Noun::KbRules.commands(), [
    Kb(Rules(List)),
    Kb(Rules(Show)),
    Kb(Rules(Check)),
    Kb(Rules(Test)),
  ])
  assert_eq(Noun::Config.commands(), [Config(Show), Config(Claude)])
  for command in commands {
    match command.noun() {
      Some(noun) => assert_true(noun.commands().contains(command))
      None => assert_true(command.path().length() == 1 || command is Desktop(_))
    }
  }
  inspect(Noun::KbProfiles.path_text(), content="kb profiles")
}

///|
test "version is the workspace version" {
  inspect(version(), content="0.20.0")
}

///|
test "versions: three parts without leading zeros" {
  let v = Version::Version("1.20.3")
  assert_eq((v.major(), v.minor(), v.patch()), (1, 20, 3))
  assert_eq(v.to_string(), "1.20.3")
  assert_eq(Version::Version("0.0.0").to_string(), "0.0.0")
  assert_true(Version::Version("0.0.9") < Version::Version("0.0.10"))
  for
    text in [
      "", "1", "1.2", "1.2.3.4", "01.2.3", "1.02.3", "1.2.-3", "1.2.x", "1..3", "1234567890.0.0",
    ] {
    let refused = try Version::Version(text) catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(InvalidVersion(text)), msg=text)
  }
}

///|
test "the channel of a build from the repository is stable" {
  assert_eq(Channel::current(), Stable)
}

///|
test "channel names, grades, and their JSON" {
  for
    item in [
      (Channel::Dev, "dev", "Dev", ChannelGrade::NonProduction, "NonProduction"),
      (Nightly, "nightly", "Nightly", NonProduction, "NonProduction"),
      (Insiders, "insiders", "Insiders", NonProduction, "NonProduction"),
      (Preview, "preview", "Preview", NonProduction, "NonProduction"),
      (Stable, "stable", "Stable", Production, "Production"),
    ] {
    let (channel, name, ctor, grade, grade_ctor) = item
    assert_eq(channel.name(), name)
    assert_eq(channel.grade(), grade)
    assert_eq(channel.to_json(), Json::string(ctor))
    let read : Channel = @json.from_json(Json::string(ctor))
    assert_eq(read, channel)
    assert_eq(grade.to_json(), Json::string(grade_ctor))
    let read_grade : ChannelGrade = @json.from_json(Json::string(grade_ctor))
    assert_eq(read_grade, grade)
  }
  for legacy in ["dev", "preview", "stable", "insiders", "nightly", "other"] {
    let refused = try {
      let _ : Channel = @json.from_json(Json::string(legacy))
    } catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(refused)
  }
}

///|
test "attest, release, and flag commands parse with canonical Proton IDs" {
  for
    item in [
      (
        "attest record",
        Command::Attest(Record),
        "mission-control.attest.record",
      ),
      (
        "attest verify",
        Command::Attest(Verify),
        "mission-control.attest.verify",
      ),
      (
        "attest publish preview",
        Command::Attest(Publish(Preview)),
        "mission-control.attest.publish.preview",
      ),
      (
        "release promote",
        Command::Release(Promote),
        "mission-control.release.promote",
      ),
      (
        "release verify-post-release",
        Command::Release(VerifyPostRelease),
        "mission-control.release.verify-post-release",
      ),
      (
        "flag evaluate",
        Command::Flag(Evaluate),
        "mission-control.flag.evaluate",
      ),
      (
        "flag publish status",
        Command::Flag(Publish(Status)),
        "mission-control.flag.publish.status",
      ),
    ] {
    let (path, expected, proton) = item
    let cmd = Command::Command(path)
    assert_eq(cmd, expected)
    assert_eq(cmd.proton_id(), proton)
  }
  assert_eq(refusal("attest"), Some(MissingVerb(Attest)))
  assert_eq(refusal("attest publish"), Some(MissingVerb(AttestPublish)))
  assert_eq(refusal("release"), Some(MissingVerb(Release)))
  assert_eq(refusal("flag"), Some(MissingVerb(Flag)))
  assert_eq(refusal("flag publish"), Some(MissingVerb(FlagPublish)))
}

///|
test "the JSON of a version is its text" {
  let version = Version::Version("1.20.3")
  assert_eq(version.to_json(), Json::string("1.20.3"))
  let read : Version = @json.from_json(Json::string("1.20.3"))
  assert_eq(read, version)
  for json in [Json::string("1.2"), Json::number(1)] {
    let refused = try {
      let _ : Version = @json.from_json(json)
    } catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(refused, msg=json.stringify())
  }
}

///|
test "agent is a noun with eight verbs" {
  let verbs : Array[Command] = [
    Agent(Providers),
    Agent(Actions),
    Agent(Start),
    Agent(Send),
    Agent(Sessions),
    Agent(Show),
    Agent(Cancel),
    Agent(Apply),
  ]
  assert_eq(Noun::Agent.commands(), verbs)
  assert_eq(verbs.map(command => command.path_text()), [
    "agent providers", "agent actions", "agent start", "agent send", "agent sessions",
    "agent show", "agent cancel", "agent apply",
  ])
  for verb in verbs {
    assert_eq(verb.noun(), Some(Agent))
  }
  inspect(
    Command::Command("agent providers").proton_id(),
    content="mission-control.agent.providers",
  )
  inspect(
    Command::Command("agent actions").proton_id(),
    content="mission-control.agent.actions",
  )
  inspect(
    Command::Command("agent start").proton_id(),
    content="mission-control.agent.start",
  )
  inspect(
    Command::Command("agent send").proton_id(),
    content="mission-control.agent.send",
  )
  inspect(
    Command::Command("agent sessions").proton_id(),
    content="mission-control.agent.sessions",
  )
  inspect(
    Command::Command("agent show").proton_id(),
    content="mission-control.agent.show",
  )
  inspect(
    Command::Command("agent cancel").proton_id(),
    content="mission-control.agent.cancel",
  )
  inspect(
    Command::Command("agent apply").proton_id(),
    content="mission-control.agent.apply",
  )
  assert_eq(refusal("agent"), Some(MissingVerb(Agent)))
}

///|
test "run is a noun with live-run verbs" {
  // Scenario "Run command" of the requirement "Command tree".
  let list = Command::Command("run list")
  assert_eq(list, Run(List))
  inspect(list.path_text(), content="run list")
  inspect(list.proton_id(), content="mission-control.run.list")
  assert_eq(list.noun(), Some(Noun::Run))
  assert_eq(Noun::Run.commands(), [
    Run(List),
    Run(Start),
    Run(Advance),
    Run(RecordStep),
    Run(Show),
    Run(Audit),
  ])
  inspect(Noun::Run.path_text(), content="run")
  let (command, rest) = Command::parse(["run", "list", "payments"])
  assert_eq(command, Run(List))
  assert_eq(rest.iter().collect(), ["payments"])
  assert_eq(Command::Command("run start"), Run(Start))
  assert_eq(Command::Command("run advance"), Run(Advance))
  assert_eq(Command::Command("run record-step"), Run(RecordStep))
  assert_eq(Command::Command("run show"), Run(Show))
  assert_eq(Command::Command("run audit"), Run(Audit))
  assert_eq(refusal("run"), Some(MissingVerb(Run)))
  assert_eq(refusal("run nope"), Some(UnknownCommand("run nope")))
}

///|
test "the help nouns and single commands include run" {
  // Scenario "Help lists the nouns" of the requirement "Command tree": the
  // help text lists each noun of `nouns` and each command without a noun.
  let words = nouns.iter().map(noun => noun.path_text()).collect()
  for command in commands {
    if command.noun() is None && command.path().length() == 1 {
      words.push(command.path_text())
    }
  }
  for
    word in [
      "kb", "config", "project", "workspace", "run", "trigger", "approval", "action",
      "product", "web", "desktop", "status", "stop", "serve", "doctor", "help", "version",
    ] {
    assert_true(words.contains(word), msg=word)
  }
}

///|
test "product is a noun with eight verbs" {
  let verbs : Array[Command] = [
    Product(List),
    Product(Create),
    Product(Update),
    Product(Archive),
    Product(Restore),
    Product(Bin),
    Product(Trash),
    Product(Purge),
  ]
  assert_eq(Noun::Product.commands(), verbs)
  assert_eq(verbs.map(command => command.path_text()), [
    "product list", "product create", "product update", "product archive", "product restore",
    "product bin", "product trash", "product purge",
  ])
  for verb in verbs {
    assert_eq(verb.noun(), Some(Noun::Product))
  }
  inspect(
    Command::Command("product list").proton_id(),
    content="mission-control.product.list",
  )
  inspect(
    Command::Command("product create").proton_id(),
    content="mission-control.product.create",
  )
  inspect(
    Command::Command("product update").proton_id(),
    content="mission-control.product.update",
  )
  inspect(
    Command::Command("product archive").proton_id(),
    content="mission-control.product.archive",
  )
  inspect(
    Command::Command("product restore").proton_id(),
    content="mission-control.product.restore",
  )
  inspect(
    Command::Command("product bin").proton_id(),
    content="mission-control.product.bin",
  )
  inspect(
    Command::Command("product trash").proton_id(),
    content="mission-control.product.trash",
  )
  inspect(
    Command::Command("product purge").proton_id(),
    content="mission-control.product.purge",
  )
  inspect(Noun::Product.path_text(), content="product")
  let (command, rest) = Command::parse(["product", "list", "billing"])
  assert_eq(command, Product(List))
  assert_eq(rest.iter().collect(), ["billing"])
  assert_eq(refusal("product"), Some(MissingVerb(Product)))
  assert_eq(refusal("product nope"), Some(UnknownCommand("product nope")))
}

///|
test "planning is a noun with five verbs" {
  let verbs : Array[Command] = [
    Planning(List),
    Planning(Map),
    Planning(Unmap),
    Planning(Counterparts),
    Planning(CreateGitHub),
  ]
  assert_eq(Noun::Planning.commands(), verbs)
  let (command, rest) = Command::parse(["planning", "list", "billing"])
  assert_eq(command, Planning(List))
  assert_eq(rest.iter().collect(), ["billing"])
  assert_eq(command.noun(), Some(Noun::Planning))
  inspect(command.path_text(), content="planning list")
  inspect(command.proton_id(), content="mission-control.planning.list")
  let (map_cmd, map_rest) = Command::parse([
    "planning", "map", "beta", "https://github.com/acme/billing/milestone/7",
  ])
  assert_eq(map_cmd, Planning(Map))
  assert_eq(map_rest.iter().collect(), [
    "beta", "https://github.com/acme/billing/milestone/7",
  ])
  let (unmap_cmd, _) = Command::parse([
    "planning", "unmap", "beta", "https://github.com/acme/billing/milestone/7",
  ])
  assert_eq(unmap_cmd, Planning(Unmap))
  let (cp_cmd, _) = Command::parse(["planning", "counterparts"])
  assert_eq(cp_cmd, Planning(Counterparts))
  assert_eq(refusal("planning"), Some(MissingVerb(Planning)))
  assert_eq(refusal("planning nope"), Some(UnknownCommand("planning nope")))
}

///|
test "workflow is a noun with four verbs" {
  let verbs : Array[Command] = [
    Workflow(List),
    Workflow(Show),
    Workflow(Validate),
    Workflow(Effective),
  ]
  assert_eq(Noun::Workflow.commands(), verbs)
  assert_eq(verbs.map(command => command.path_text()), [
    "workflow list", "workflow show", "workflow validate", "workflow effective",
  ])
  for verb in verbs {
    assert_eq(verb.noun(), Some(Workflow))
  }
  inspect(
    Command::Command("workflow list").proton_id(),
    content="mission-control.workflow.list",
  )
  inspect(
    Command::Command("workflow show").proton_id(),
    content="mission-control.workflow.show",
  )
  inspect(
    Command::Command("workflow validate").proton_id(),
    content="mission-control.workflow.validate",
  )
  inspect(
    Command::Command("workflow effective").proton_id(),
    content="mission-control.workflow.effective",
  )
  assert_eq(refusal("workflow"), Some(MissingVerb(Workflow)))
  assert_eq(refusal("workflow nope"), Some(UnknownCommand("workflow nope")))
}

///|
test "tool is a noun with three verbs" {
  let verbs : Array[Command] = [Tool(List), Tool(Describe), Tool(Call)]
  assert_eq(Noun::Tool.commands(), verbs)
  assert_eq(verbs.map(command => command.path_text()), [
    "tool list", "tool describe", "tool call",
  ])
  for verb in verbs {
    assert_eq(verb.noun(), Some(Tool))
  }
  inspect(
    Command::Command("tool list").proton_id(),
    content="mission-control.tool.list",
  )
  inspect(
    Command::Command("tool describe").proton_id(),
    content="mission-control.tool.describe",
  )
  inspect(
    Command::Command("tool call").proton_id(),
    content="mission-control.tool.call",
  )
  inspect(Noun::Tool.path_text(), content="tool")
  let (command, rest) = Command::parse(["tool", "describe", "read_scorecard"])
  assert_eq(command, Tool(Describe))
  assert_eq(rest.iter().collect(), ["read_scorecard"])
  assert_eq(refusal("tool"), Some(MissingVerb(Tool)))
  assert_eq(refusal("tool nope"), Some(UnknownCommand("tool nope")))
}

///|
test "mcp is a single command with canonical Proton ID" {
  assert_eq(Command::Command("mcp"), Mcp)
  assert_eq(Command::Mcp.noun(), None)
  inspect(Command::Mcp.path_text(), content="mcp")
  inspect(Command::Mcp.proton_id(), content="mission-control.mcp")
  let (command, rest) = Command::parse(["mcp", "--progressive", "--read-only"])
  assert_eq(command, Mcp)
  assert_eq(rest.iter().collect(), ["--progressive", "--read-only"])
  assert_eq(refusal("mcp extra"), Some(UnknownCommand("mcp extra")))
}

///|
test "decision is a noun with evaluate and replay verbs" {
  let verbs : Array[Command] = [Decision(Evaluate), Decision(Replay)]
  assert_eq(Noun::Decision.commands(), verbs)
  assert_eq(verbs.map(command => command.path_text()), [
    "decision evaluate", "decision replay",
  ])
  for verb in verbs {
    assert_eq(verb.noun(), Some(Decision))
  }
  inspect(
    Command::Command("decision evaluate").proton_id(),
    content="mission-control.decision.evaluate",
  )
  inspect(
    Command::Command("decision replay").proton_id(),
    content="mission-control.decision.replay",
  )
  inspect(Noun::Decision.path_text(), content="decision")
  let (command, rest) = Command::parse(["decision", "evaluate", "--stdin"])
  assert_eq(command, Decision(Evaluate))
  assert_eq(rest.iter().collect(), ["--stdin"])
  assert_eq(refusal("decision"), Some(MissingVerb(Decision)))
  assert_eq(refusal("decision nope"), Some(UnknownCommand("decision nope")))
}
