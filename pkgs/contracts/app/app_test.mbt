///|
/// The rule that a text breaks, or `None` for a valid instance name.
fn broken_rule(text : String) -> @app.InstanceNameRule? {
  try @app.InstanceName::InstanceName(text) catch {
    InvalidInstanceName(text=refused, rule~) => {
      guard refused == text else { abort("the error names \{refused}") }
      Some(rule)
    }
  } noraise {
    _ => None
  }
}

///|
/// Checks the exact JSON text of a value, and that the text gives the value
/// again, as it does when the server writes it and the UI reads it.
fn[T : Eq + Debug + ToJson + @json.FromJson] assert_json(
  value : T,
  text : String,
) -> Unit raise {
  assert_eq(@json.to_json(value).stringify(), text)
  let read : T = @json.from_json(@json.parse(text))
  assert_eq(read, value)
}

///|
/// True when the JSON text is not a value of the type.
fn[T : @json.FromJson] refuses(
  text : String,
  _type_of : (T) -> Unit,
) -> Bool raise {
  let json = @json.parse(text)
  try {
    let _ : T = @json.from_json(json)
  } catch {
    _ => true
  } noraise {
    _ => false
  }
}

///|
let rev40 : String = "0123456789abcdef0123456789abcdef01234567"

///|
let rev64 : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
fn research_id() -> @app.ProjectId raise {
  @app.ProjectId::ProjectId("urn:mc:proj:research-11223344")
}

///|
fn docs_id() -> @app.ProjectId raise {
  @app.ProjectId::ProjectId("urn:mc:proj:docs-aabbccdd")
}

///|
fn main_ws_id() -> @app.WorkspaceId raise {
  @app.WorkspaceId::WorkspaceId("urn:mc:ws:payments-11223344")
}

///|
fn billing_ws_id() -> @app.WorkspaceId raise {
  @app.WorkspaceId::WorkspaceId("urn:mc:ws:payments-billing-aabbccdd")
}

///|
fn research() -> @app.Project raise {
  {
    id: research_id(),
    name: "research",
    title: @app.ProjectTitle::ProjectTitle("research"),
    caption: None,
    demo: false,
    registration: None,
    parent: None,
    path: "/code/research",
    backend: @app.BackendId::folder(),
    folder: Present,
    added: @app.UnixMillis::UnixMillis(1764720000000L),
    opened: None,
  }
}

///|
/// A project with each optional field.
fn docs() -> @app.Project raise {
  {
    id: docs_id(),
    name: "docs",
    title: @app.ProjectTitle::ProjectTitle("Work Docs"),
    caption: Some(@app.ProjectCaption::ProjectCaption("Architecture comments")),
    demo: false,
    registration: None,
    parent: Some("work"),
    path: "/work/docs",
    backend: @app.BackendId::git(),
    folder: Missing,
    added: @app.UnixMillis::UnixMillis(0L),
    opened: Some(@app.UnixMillis::UnixMillis(1764720000001L)),
  }
}

///|
fn sample_workspace(
  id : @app.WorkspaceId,
  name : String,
  path : String,
  position : @app.Position,
  opened : @app.UnixMillis?,
) -> @app.Workspace raise {
  {
    id,
    name: @app.WorkspaceName::WorkspaceName(name),
    path,
    backend: @app.BackendId::git(),
    folder: Present,
    position,
    opened,
  }
}

///|
let research_json : String =
  #|{"demo":false,"id":"urn:mc:proj:research-11223344","name":"research","title":"research","path":"/code/research","backend":"folder","folder":"Present","added":"1764720000000"}

///|
let docs_json : String =
  #|{"demo":false,"id":"urn:mc:proj:docs-aabbccdd","name":"docs","title":"Work Docs","caption":"Architecture comments","parent":"work","path":"/work/docs","backend":"git","folder":"Missing","added":"0","opened":"1764720000001"}

///|
test "instance name rules" {
  for good in ["a", "z9", "a-", "review-42", "a".repeat(32)] {
    assert_eq(@app.InstanceName::InstanceName(good).to_string(), good)
  }
  for text in ["", "a".repeat(33)] {
    assert_eq(broken_rule(text), Some(Length), msg=text)
  }
  for text in ["4a", "-a", "Stable", "../stable", "é", "{a"] {
    assert_eq(broken_rule(text), Some(FirstCharacter), msg=text)
  }
  for text in ["a_b", "aB", "a b", "a/b", "a.b", "aé", "a{", "a:"] {
    assert_eq(broken_rule(text), Some(Characters), msg=text)
  }
}

///|
test "the length of an instance name is a number of characters" {
  // 20 characters, 40 UTF-16 code units.
  assert_eq(broken_rule("😀".repeat(20)), Some(FirstCharacter))
}

///|
test "instance names that are always valid" {
  for
    item in [
      (@contracts.Channel::Dev, "dev"),
      (Nightly, "nightly"),
      (Insiders, "insiders"),
      (Preview, "preview"),
      (Stable, "stable"),
    ] {
    let (channel, text) = item
    let name = @app.InstanceName::of_channel(channel)
    assert_eq(name.to_string(), text)
    assert_eq(@app.InstanceName::InstanceName(text), name)
  }
  assert_eq(@app.InstanceName::InstanceName("dev"), @app.InstanceName::dev())
}

///|
test "the command that opens a view names each instance that is not stable" {
  let stable = @app.InstanceName("stable")
  let other = @app.InstanceName("review-42")
  inspect(
    @app.Surface::Browser.open_command(stable),
    content="mission-control web",
  )
  inspect(
    @app.Surface::Desktop.open_command(stable),
    content="mission-control desktop",
  )
  inspect(
    @app.Surface::Browser.open_command(other),
    content="mission-control web --instance review-42",
  )
  inspect(
    @app.Surface::Desktop.open_command(other),
    content="mission-control desktop --instance review-42",
  )
}

///|
test "project ID URN rules and short_id" {
  let id = @app.ProjectId::ProjectId("urn:mc:proj:payments-a1b2c3d4")
  assert_eq(id.to_string(), "urn:mc:proj:payments-a1b2c3d4")
  assert_eq(id.short_id(), "payments-a1b2c3d4")
  assert_eq(
    @app.ProjectId::ProjectId("urn:mc:proj:" + "a".repeat(128)).short_id(),
    "a".repeat(128),
  )
  assert_eq(@app.ProjectId::ProjectId("urn:mc:proj:0").short_id(), "0")
  let rule_of = (text : String) => {
    try @app.ProjectId::ProjectId(text) catch {
      InvalidProjectId(text=refused, rule~) => {
        guard refused == text else { abort("wrong text") }
        Some(rule)
      }
    } noraise {
      _ => None
    }
  }
  for text in ["", "1", "urn:mc:ws:a", "urn:other:proj:a"] {
    assert_eq(rule_of(text), Some(Prefix), msg=text)
  }
  for text in ["urn:mc:proj:", "urn:mc:proj:" + "a".repeat(129)] {
    assert_eq(rule_of(text), Some(Length), msg=text)
  }
  for text in ["urn:mc:proj:-a", "urn:mc:proj:A", "urn:mc:proj:_a"] {
    assert_eq(rule_of(text), Some(FirstCharacter), msg=text)
  }
  for text in ["urn:mc:proj:a_b", "urn:mc:proj:aB", "urn:mc:proj:a:b"] {
    assert_eq(rule_of(text), Some(Characters), msg=text)
  }
}

///|
test "workspace ID URN rules and short_id" {
  let id = @app.WorkspaceId::WorkspaceId("urn:mc:ws:payments-billing-e5f60718")
  assert_eq(id.to_string(), "urn:mc:ws:payments-billing-e5f60718")
  assert_eq(id.short_id(), "payments-billing-e5f60718")
  assert_eq(
    @app.WorkspaceId::WorkspaceId("urn:mc:ws:" + "z".repeat(128)).short_id(),
    "z".repeat(128),
  )
  let rule_of = (text : String) => {
    try @app.WorkspaceId::WorkspaceId(text) catch {
      InvalidWorkspaceId(text=refused, rule~) => {
        guard refused == text else { abort("wrong text") }
        Some(rule)
      }
    } noraise {
      _ => None
    }
  }
  for text in ["", "urn:mc:proj:a", "ws:a"] {
    assert_eq(rule_of(text), Some(Prefix), msg=text)
  }
  for text in ["urn:mc:ws:", "urn:mc:ws:" + "a".repeat(129)] {
    assert_eq(rule_of(text), Some(Length), msg=text)
  }
  for text in ["urn:mc:ws:-a", "urn:mc:ws:A"] {
    assert_eq(rule_of(text), Some(FirstCharacter), msg=text)
  }
  for text in ["urn:mc:ws:a/b", "urn:mc:ws:a.b", "urn:mc:ws:a b"] {
    assert_eq(rule_of(text), Some(Characters), msg=text)
  }
}

///|
test "backend ID rules and built-in constructors" {
  assert_eq(@app.BackendId::folder().to_string(), "folder")
  assert_eq(@app.BackendId::git().to_string(), "git")
  assert_eq(@app.BackendId::BackendId("jj").to_string(), "jj")
  assert_eq(@app.BackendId::BackendId("0-git").to_string(), "0-git")
  assert_eq(
    @app.BackendId::BackendId("a".repeat(64)).to_string(),
    "a".repeat(64),
  )
  let rule_of = (text : String) => {
    try @app.BackendId::BackendId(text) catch {
      InvalidBackendId(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(rule_of(""), Some(Length))
  assert_eq(rule_of("a".repeat(65)), Some(Length))
  assert_eq(rule_of("-git"), Some(FirstCharacter))
  assert_eq(rule_of("Git"), Some(FirstCharacter))
  assert_eq(rule_of("git_2"), Some(Characters))
  assert_eq(rule_of("git/2"), Some(Characters))
}

///|
test "project title, caption and workspace name boundary rules" {
  assert_eq(
    @app.ProjectTitle::ProjectTitle("Payments Platform").to_string(),
    "Payments Platform",
  )
  assert_eq(
    @app.ProjectTitle::ProjectTitle("a".repeat(120)).to_string(),
    "a".repeat(120),
  )
  assert_eq(
    @app.ProjectCaption::ProjectCaption("a".repeat(240)).to_string(),
    "a".repeat(240),
  )
  assert_eq(
    @app.WorkspaceName::WorkspaceName("a".repeat(120)).to_string(),
    "a".repeat(120),
  )
  let title_rule = (text : String) => {
    try @app.ProjectTitle::ProjectTitle(text) catch {
      InvalidProjectTitle(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(title_rule(""), Some(Empty))
  assert_eq(title_rule(" padded"), Some(Padding))
  assert_eq(title_rule("padded "), Some(Padding))
  assert_eq(title_rule("line\nbreak"), Some(ControlCharacter))
  assert_eq(title_rule("tab\there"), Some(ControlCharacter))
  assert_eq(title_rule("a".repeat(121)), Some(TooLong))
  let caption_rule = (text : String) => {
    try @app.ProjectCaption::ProjectCaption(text) catch {
      InvalidProjectCaption(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(caption_rule(""), Some(Empty))
  assert_eq(caption_rule(" x"), Some(Padding))
  assert_eq(caption_rule("x\r\n"), Some(ControlCharacter))
  assert_eq(caption_rule("a".repeat(241)), Some(TooLong))
  let ws_name_rule = (text : String) => {
    try @app.WorkspaceName::WorkspaceName(text) catch {
      InvalidWorkspaceName(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(ws_name_rule(""), Some(Empty))
  assert_eq(ws_name_rule(" main"), Some(Padding))
  assert_eq(ws_name_rule("main\u{0}"), Some(ControlCharacter))
  assert_eq(ws_name_rule("a".repeat(121)), Some(TooLong))
}

///|
test "line name and revision ID boundary rules" {
  assert_eq(@app.LineName::LineName("main").to_string(), "main")
  assert_eq(
    @app.LineName::LineName("feat/billing-v2").to_string(),
    "feat/billing-v2",
  )
  assert_eq(
    @app.LineName::LineName("a".repeat(255)).to_string(),
    "a".repeat(255),
  )
  let line_rule = (text : String) => {
    try @app.LineName::LineName(text) catch {
      InvalidLineName(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(line_rule(""), Some(Empty))
  assert_eq(line_rule("a".repeat(256)), Some(TooLong))
  assert_eq(line_rule("feat branch"), Some(WhitespaceOrControl))
  assert_eq(line_rule("feat\nbranch"), Some(WhitespaceOrControl))
  let r40 = @app.RevisionId::RevisionId(rev40)
  let r64 = @app.RevisionId::RevisionId(rev64)
  assert_eq(r40.to_string(), rev40)
  assert_eq(r40.short(), "01234567")
  assert_eq(r64.to_string(), rev64)
  let rev_rule = (text : String) => {
    try @app.RevisionId::RevisionId(text) catch {
      InvalidRevisionId(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(rev_rule("0".repeat(39)), Some(Length))
  assert_eq(rev_rule("0".repeat(41)), Some(Length))
  assert_eq(rev_rule("0".repeat(63)), Some(Length))
  assert_eq(rev_rule("0".repeat(65)), Some(Length))
  assert_eq(rev_rule("A" + "0".repeat(39)), Some(Characters))
  assert_eq(rev_rule("g" + "0".repeat(39)), Some(Characters))
}

///|
test "workspace set enforces non-empty unique membership of default_id" {
  let ws1 = sample_workspace(
    main_ws_id(),
    "payments",
    "/code/payments",
    OnLine(
      line=@app.LineName::LineName("main"),
      revision=@app.RevisionId::RevisionId(rev40),
    ),
    Some(@app.UnixMillis::UnixMillis(100L)),
  )
  let ws2 = sample_workspace(
    billing_ws_id(),
    "payments-billing",
    "/worktrees/payments-billing",
    Detached(revision=@app.RevisionId::RevisionId(rev40)),
    None,
  )
  let set = @app.WorkspaceSet::WorkspaceSet([ws1, ws2], default_id=ws2.id)
  assert_eq(set.length(), 2)
  assert_eq(set.default_id(), ws2.id)
  assert_eq(set.default_workspace(), ws2)
  assert_eq(set.get(ws1.id), Some(ws1))
  let empty_err = try
    @app.WorkspaceSet::WorkspaceSet([], default_id=ws1.id)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(empty_err, Some(NoWorkspace))
  let dup_err = try
    @app.WorkspaceSet::WorkspaceSet([ws1, ws1], default_id=ws1.id)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(dup_err, Some(DuplicateWorkspace(ws1.id)))
  let missing_default = @app.WorkspaceId::WorkspaceId(
    "urn:mc:ws:other-12345678",
  )
  let member_err = try
    @app.WorkspaceSet::WorkspaceSet([ws1], default_id=missing_default)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(member_err, Some(DefaultNotMember(missing_default)))
}

///|
test "times start at 0" {
  assert_eq(@app.UnixMillis::UnixMillis(0L).to_int64(), 0L)
  let refused = try @app.UnixMillis::UnixMillis(-1L) catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(BelowZero(-1L)))
}

///|
test "JSON of values with rules" {
  assert_json(@app.InstanceName::InstanceName("review-42"), "\"review-42\"")
  assert_json(research_id(), "\"urn:mc:proj:research-11223344\"")
  assert_json(main_ws_id(), "\"urn:mc:ws:payments-11223344\"")
  assert_json(@app.BackendId::git(), "\"git\"")
  assert_json(@app.ProjectTitle::ProjectTitle("Comments"), "\"Comments\"")
  assert_json(@app.ProjectCaption::ProjectCaption("Daily"), "\"Daily\"")
  assert_json(@app.WorkspaceName::WorkspaceName("main"), "\"main\"")
  assert_json(@app.LineName::LineName("main"), "\"main\"")
  assert_json(@app.RevisionId::RevisionId(rev40), "\"\{rev40}\"")
  // A JSON number cannot hold each time without a change, so a time is a text.
  assert_json(
    @app.UnixMillis::UnixMillis(9223372036854775807L),
    "\"9223372036854775807\"",
  )
  for text in ["\"../x\"", "\"\"", "1", "null"] {
    assert_true(refuses(text, (_ : @app.InstanceName) => ()), msg=text)
  }
  for text in ["0", "3", "\"\"", "\"urn:mc:ws:a\"", "\"urn:mc:proj:\""] {
    assert_true(refuses(text, (_ : @app.ProjectId) => ()), msg=text)
  }
  for text in ["\"\"", "\"urn:mc:proj:a\"", "\"urn:mc:ws:-a\""] {
    assert_true(refuses(text, (_ : @app.WorkspaceId) => ()), msg=text)
  }
  for text in ["\"-1\"", "\"x\"", "0"] {
    assert_true(refuses(text, (_ : @app.UnixMillis) => ()), msg=text)
  }
}

///|
test "the JSON error names the place, the input and the rule" {
  let json = @json.parse("{\"instance\":\"../x\",\"version\":\"1.2.3\"}")
  let message = try {
    let _ : @app.AppInfo = @json.from_json(json)
  } catch {
    @json.JsonDecodeError((path, message)) => "\{path}: \{message}"
  } noraise {
    _ => "no error"
  }
  inspect(
    message,
    content="/instance: the instance name \"../x\" does not start with a lower-case letter",
  )
}

///|
test "JSON of fixed sets of cases and workspace discriminated unions" {
  assert_json(@app.Surface::Browser, "\"Browser\"")
  assert_json(@app.Surface::Desktop, "\"Desktop\"")
  assert_json(@app.FolderState::Present, "\"Present\"")
  assert_json(@app.FolderState::Missing, "\"Missing\"")
  assert_json(@app.Addition::New, "\"New\"")
  assert_json(@app.Addition::AlreadyListed, "\"AlreadyListed\"")
  assert_json(@app.InstanceNameRule::Length, "\"Length\"")
  assert_json(@app.InstanceNameRule::FirstCharacter, "\"FirstCharacter\"")
  assert_json(@app.InstanceNameRule::Characters, "\"Characters\"")
  assert_json(@app.Position::Unversioned, "\"Unversioned\"")
  assert_json(
    @app.Position::Unborn(line=@app.LineName::LineName("main")),
    "{\"Unborn\":{\"line\":\"main\"}}",
  )
  assert_json(
    @app.Position::OnLine(
      line=@app.LineName::LineName("main"),
      revision=@app.RevisionId::RevisionId(rev40),
    ),
    "{\"OnLine\":{\"line\":\"main\",\"revision\":\"\{rev40}\"}}",
  )
  assert_json(
    @app.Position::Detached(revision=@app.RevisionId::RevisionId(rev40)),
    "{\"Detached\":{\"revision\":\"\{rev40}\"}}",
  )
  assert_json(
    @app.AddedTarget::WorkspaceRoot(main_ws_id()),
    "{\"WorkspaceRoot\":\"urn:mc:ws:payments-11223344\"}",
  )
  assert_json(@app.AddedTarget::RepositoryOnly, "\"RepositoryOnly\"")
  assert_json(@app.UnavailableReason::StoreMissing, "\"StoreMissing\"")
  assert_json(
    @app.UnavailableReason::BackendNotKnown(@app.BackendId::BackendId("jj")),
    "{\"BackendNotKnown\":\"jj\"}",
  )
  assert_json(@app.UnavailableReason::ToolMissing, "\"ToolMissing\"")
  assert_json(@app.UnavailableReason::TimedOut, "\"TimedOut\"")
  assert_json(@app.UnavailableReason::Failed("boom"), "{\"Failed\":\"boom\"}")
  assert_json(@app.ProjectWorkspaces::Empty, "\"Empty\"")
  let ws = sample_workspace(
    main_ws_id(),
    "payments",
    "/code/payments",
    Unversioned,
    None,
  )
  let set = @app.WorkspaceSet::WorkspaceSet([ws], default_id=ws.id)
  let populated = @app.ProjectWorkspaces::Populated(set)
  let encoded = @json.to_json(populated).stringify()
  let decoded : @app.ProjectWorkspaces = @json.from_json(@json.parse(encoded))
  assert_eq(decoded, populated)
  let unavailable = @app.ProjectWorkspaces::Unavailable(reason=StoreMissing, remembered=[
    {
      id: main_ws_id(),
      name: @app.WorkspaceName::WorkspaceName("payments"),
      path: "/code/payments",
      opened: None,
    },
  ])
  let u_text = @json.to_json(unavailable).stringify()
  let u_decoded : @app.ProjectWorkspaces = @json.from_json(@json.parse(u_text))
  assert_eq(u_decoded, unavailable)
  // Invalid WorkspaceSet payloads must be rejected on JSON decode.
  assert_true(
    refuses(
      "{\"workspaces\":[],\"default_id\":\"urn:mc:ws:payments-11223344\"}",
      (_ : @app.WorkspaceSet) => (),
    ),
  )
  let bad_default =
    #|{"Populated":{"workspaces":[{"id":"urn:mc:ws:payments-11223344","name":"payments","path":"/code/payments","backend":"git","folder":"Present","position":"Unversioned"}],"default_id":"urn:mc:ws:other-00000000"}}
  assert_true(refuses(bad_default, (_ : @app.ProjectWorkspaces) => ()))
  for text in ["\"desktop\"", "\"browser\"", "\"phone\"", "0"] {
    assert_true(refuses(text, (_ : @app.Surface) => ()), msg=text)
  }
}

///|
test "JSON of each request, reply and payload" {
  assert_json(@proton_contract.EmptyRequest::{ }, "{}")
  assert_json(
    @app.AppInfo::{
      instance: @app.InstanceName::of_channel(Nightly),
      version: @contracts.Version::Version("1.20.3"),
      workflow_contract_version: None,
    },
    "{\"instance\":\"nightly\",\"version\":\"1.20.3\"}",
  )
  assert_json(
    @app.AppInfo::{
      instance: @app.InstanceName::of_channel(Nightly),
      version: @contracts.Version::Version("1.20.3"),
      workflow_contract_version: Some(@app.workflow_contract_version),
    },
    "{\"instance\":\"nightly\",\"version\":\"1.20.3\",\"workflow_contract_version\":2}",
  )
  assert_json(
    @app.AddProject::{ path: "../a b&c#é", title: None, caption: None, },
    "{\"path\":\"../a b&c#é\"}",
  )
  assert_json(
    @app.AddProject::{
      path: "/code/payments",
      title: Some(@app.ProjectTitle::ProjectTitle("Payments")),
      caption: Some(@app.ProjectCaption::ProjectCaption("Core billing")),
    },
    "{\"path\":\"/code/payments\",\"title\":\"Payments\",\"caption\":\"Core billing\"}",
  )
  assert_json(research(), research_json)
  assert_json(docs(), docs_json)
  assert_json([research(), docs()], "[\{research_json},\{docs_json}]")
  assert_json(
    @app.AddedProject::{
      project: research(),
      addition: AlreadyListed,
      target: WorkspaceRoot(main_ws_id()),
    },
    "{\"project\":\{research_json},\"addition\":\"AlreadyListed\",\"target\":{\"WorkspaceRoot\":\"urn:mc:ws:payments-11223344\"}}",
  )
  assert_json(
    @app.ShownProject::{ project: docs_id(), surface: Desktop, },
    "{\"project\":\"urn:mc:proj:docs-aabbccdd\",\"surface\":\"Desktop\"}",
  )
  assert_json(
    @app.WorkspaceRef::{ project: docs_id(), workspace: main_ws_id(), },
    "{\"project\":\"urn:mc:proj:docs-aabbccdd\",\"workspace\":\"urn:mc:ws:payments-11223344\"}",
  )
  assert_json(
    @app.WorkspacesChanged::{ project: docs_id(), workspaces: Empty, },
    "{\"project\":\"urn:mc:proj:docs-aabbccdd\",\"workspaces\":\"Empty\"}",
  )
  assert_json(@app.Stopping::{ }, "{}")
  assert_json(
    @app.ChosenFolder::{ path: Some("/code"), },
    "{\"path\":\"/code\"}",
  )
  assert_json(@app.ChosenFolder::{ path: None, }, "{}")
}

///|
test "JSON of errors" {
  assert_json(
    @app.InstanceNameError::InvalidInstanceName(text="4a", rule=FirstCharacter),
    "{\"InvalidInstanceName\":{\"text\":\"4a\",\"rule\":\"FirstCharacter\"}}",
  )
  assert_json(
    @app.ProjectIdError::InvalidProjectId(text="0", rule=Prefix),
    "{\"InvalidProjectId\":{\"text\":\"0\",\"rule\":\"Prefix\"}}",
  )
  assert_json(@app.UnixMillisError::BelowZero(-1L), "{\"BelowZero\":\"-1\"}")
  assert_json(
    @app.MountRefusalReason::InvalidPath(
      InvalidTreePath(text="../secrets", rule=PathTraversal),
    ),
    "{\"InvalidPath\":{\"InvalidTreePath\":{\"text\":\"../secrets\",\"rule\":\"PathTraversal\"}}}",
  )
}

///|
test "an optional field can be null" {
  let chosen : @app.ChosenFolder = @json.from_json(
    @json.parse("{\"path\":null}"),
  )
  assert_eq(chosen, { path: None, })
  let add_req : @app.AddProject = @json.from_json(
    @json.parse("{\"path\":\"/code\",\"title\":null,\"caption\":null}"),
  )
  assert_eq(add_req, { path: "/code", title: None, caption: None, })
  let project : @app.Project = @json.from_json(
    @json.parse(
      (
        #|{"id":"urn:mc:proj:research-11223344","name":"research","title":"research","caption":null,"parent":null,"path":"/code/research","backend":"folder","folder":"Present","added":"1764720000000","opened":null}
      ),
    ),
  )
  assert_eq(project, research())
}

///|
test "a field that is not optional must have a value" {
  for
    text in [
      "{\"name\":\"a\",\"title\":\"a\",\"path\":\"/a\",\"backend\":\"folder\",\"folder\":\"Present\",\"added\":\"0\"}",
      "{\"id\":null,\"name\":\"a\",\"title\":\"a\",\"path\":\"/a\",\"backend\":\"folder\",\"folder\":\"Present\",\"added\":\"0\"}",
      "{\"id\":\"0\",\"name\":\"a\",\"title\":\"a\",\"path\":\"/a\",\"backend\":\"folder\",\"folder\":\"Present\",\"added\":\"0\"}",
      "{\"id\":\"urn:mc:proj:a-00000000\",\"name\":\"a\",\"title\":\"a\",\"path\":\"/a\",\"backend\":\"folder\",\"folder\":\"Present\",\"added\":\"0\",\"opened\":\"-1\"}",
      "[]",
    ] {
    assert_true(refuses(text, (_ : @app.Project) => ()), msg=text)
  }
  assert_true(refuses("[]", (_ : @app.ChosenFolder) => ()))
  assert_true(refuses("{}", (_ : @app.AddProject) => ()))
}

///|
test "names of the commands and events" {
  assert_eq(@app.server_commands.iter().collect(), [
    "app_info", "list_projects", "guided_setup", "repository_setup", "setup_assist",
    "issue_plan", "claude_preferences", "add_project", "open_project", "remove_project",
    "show_project", "list_workspaces", "resolve_launch_target", "read_workspace_choices",
    "bind_workspace", "bind_existing_branch", "confirm_workspaces", "forget_workspace",
    "list_tracked_runs", "list_runs", "start_live_run", "advance_live_run", "record_run_step",
    "show_live_run", "list_run_audit", "improvements", "contribute_feedback", "read_triggers",
    "preview_trigger_edit", "save_trigger_edit", "preview_adoption", "simulate_trigger",
    "evaluate_trigger", "control_trigger", "list_products", "list_planning", "read_milestone_work",
    "change_milestone_work", "record_milestone_result", "refresh_counterparts", "list_counterpart_choices",
    "preview_milestone_mapping", "save_milestone_mapping", "create_github_milestone",
    "preview_product_draft", "save_product_resource", "archive_product_resource",
    "restore_product_resource", "bin_product_resource", "purge_product_trash", "list_profiles",
    "open_workspace", "list_workspace_sources", "list_workspace_intent", "intent_sync_status",
    "adopt_intent", "materialize_intent", "plan_intent_reconcile", "apply_intent_reconcile",
    "list_workspace_dictionary", "list_workspace_knowledge", "add_dictionary_concept",
    "evaluate_workspace_sdlc", "save_workspace_workflow", "list_workflows", "show_workflow",
    "validate_workflows", "inspect_effective_workflow", "list_workspace_comments",
    "read_workspace_source", "read_document_text", "read_review_files", "read_resource_view",
    "read_scorecard", "read_rule_plan", "read_rule_definition", "list_workspace_problems",
    "add_comment", "set_thread_state", "attach_resource", "convert_notes_log", "create_workspace",
    "rename_workspace", "reset_workspace", "delete_workspace", "list_diagnostics",
    "list_activity", "list_process_activity", "stop_instance", "instance_launch_link",
    "get_ui_config", "save_ui_config", "list_config_files", "save_config_file", "list_agent_providers",
    "list_agent_actions", "list_agent_sessions", "read_agent_session", "start_agent_session",
    "send_agent_turn", "cancel_agent_session", "apply_agent_proposal", "stop_app",
    "list_workspace_work", "list_workspace_reviews", "submit_review_response", "read_workspace_decision",
    "record_ledger_discovery", "record_ledger_revision", "defer_ledger_discovery",
    "withdraw_ledger_discovery", "record_ledger_handoff", "show_ledger_discovery",
    "list_ledger_discoveries", "check_ledger_records", "preview_ledger_repair", "confirm_ledger_repair",
    "undo_ledger_repair", "prepare_repair_records_prompt", "apply_repair_suggestion",
    "register_ledger_effort", "add_ledger_link", "remove_ledger_link", "record_ledger_observation",
    "correct_ledger_fact", "show_ledger_links", "preview_ledger_publication", "confirm_ledger_publication",
    "sync_ledger_publication", "show_ledger_publication_status", "query_ledger_handoffs_report",
    "query_ledger_progress_report", "query_ledger_outcomes_report", "query_ledger_history_report",
    "rebuild_ledger_report_index", "record_ledger_completion", "manage_ledger_retention_hold",
    "preview_ledger_retention", "confirm_ledger_archive", "compact_ledger_detail",
    "show_ledger_archive_detail", "restore_ledger_detail", "state_store_status",
    "attest_list", "attest_show", "attest_verify", "attest_record", "attest_revoke",
    "attest_publish", "release_status", "release_channels", "release_promote", "release_verify_post_release",
    "flag_list", "flag_show", "flag_evaluate", "flag_set", "flag_enable", "flag_disable",
    "flag_publish", "query_intake", "change_intake", "query_work", "change_work",
    "query_mixed_work", "change_mixed_work", "query_work_projects", "link_work_project",
  ])
  assert_eq(@app.app_info.name(), "app_info")
  assert_eq(@app.list_projects.name(), "list_projects")
  assert_eq(@app.add_project.name(), "add_project")
  assert_eq(@app.open_project.name(), "open_project")
  assert_eq(@app.remove_project.name(), "remove_project")
  assert_eq(@app.show_project.name(), "show_project")
  assert_eq(@app.list_workspaces.name(), "list_workspaces")
  assert_eq(@app.list_runs.name(), "list_runs")
  assert_eq(@app.list_products.name(), "list_products")
  assert_eq(@app.preview_product_draft.name(), "preview_product_draft")
  assert_eq(@app.save_product_resource.name(), "save_product_resource")
  assert_eq(@app.archive_product_resource.name(), "archive_product_resource")
  assert_eq(@app.restore_product_resource.name(), "restore_product_resource")
  assert_eq(@app.bin_product_resource.name(), "bin_product_resource")
  assert_eq(@app.purge_product_trash.name(), "purge_product_trash")
  assert_eq(@app.list_profiles.name(), "list_profiles")
  assert_eq(@app.open_workspace.name(), "open_workspace")
  assert_eq(@app.list_workspace_sources.name(), "list_workspace_sources")
  assert_eq(@app.list_workspace_intent.name(), "list_workspace_intent")
  assert_eq(@app.list_workspace_dictionary.name(), "list_workspace_dictionary")
  assert_eq(@app.list_workspace_knowledge.name(), "list_workspace_knowledge")
  assert_eq(@app.add_dictionary_concept.name(), "add_dictionary_concept")
  assert_eq(@app.evaluate_workspace_sdlc.name(), "evaluate_workspace_sdlc")
  assert_eq(@app.save_workspace_workflow.name(), "save_workspace_workflow")
  assert_eq(@app.create_workspace.name(), "create_workspace")
  assert_eq(@app.rename_workspace.name(), "rename_workspace")
  assert_eq(@app.reset_workspace.name(), "reset_workspace")
  assert_eq(@app.delete_workspace.name(), "delete_workspace")
  assert_eq(@app.stop_app.name(), "stop_app")
  assert_eq(@app.choose_folder.name(), "choose_folder")
  assert_eq(@app.projects_changed.name(), "projects_changed")
  assert_eq(@app.workspaces_changed.name(), "workspaces_changed")
  assert_eq(@app.project_shown.name(), "project_shown")
  assert_eq(@app.app_stopping.name(), "app_stopping")
}

///|
test "the wire name is the name that Proton uses" {
  assert_eq(@app.wire_name("add_project"), "app:add_project")
  assert_eq(
    @app.wire_name(@app.add_project.name()),
    @app.add_project.contract_route().operation_name(),
  )
  assert_eq(
    @app.wire_name(@app.projects_changed.name()),
    @app.projects_changed.contract_route().operation_name(),
  )
  assert_eq(
    @app.wire_name(@app.workspaces_changed.name()),
    @app.workspaces_changed.contract_route().operation_name(),
  )
}

///|
test "workspace source identifiers and TreePath enforce all boundary rules" {
  // SourceId URN rules
  let sid = @app.SourceId::SourceId("urn:mc:src:openspec-1a2b3c4d")
  assert_eq(sid.to_string(), "urn:mc:src:openspec-1a2b3c4d")
  assert_eq(sid.short_id(), "openspec-1a2b3c4d")
  let sid_rule = (text : String) => {
    try @app.SourceId::SourceId(text) catch {
      InvalidSourceId(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(sid_rule("urn:mc:ws:openspec-1a2b3c4d"), Some(Prefix))
  assert_eq(sid_rule("urn:mc:src:"), Some(Length))
  assert_eq(sid_rule("urn:mc:src:" + "a".repeat(129)), Some(Length))
  assert_eq(sid_rule("urn:mc:src:-bad"), Some(FirstCharacter))
  assert_eq(sid_rule("urn:mc:src:good_bad"), Some(Characters))

  // SourceName rules (1..64 of a-z, 0-9, '.', '_', '-', starting with a-z/0-9)
  assert_eq(@app.SourceName::SourceName("a").to_string(), "a")
  assert_eq(
    @app.SourceName::SourceName("org_kb.v2-main").to_string(),
    "org_kb.v2-main",
  )
  assert_eq(
    @app.SourceName::SourceName("a".repeat(64)).to_string(),
    "a".repeat(64),
  )
  let name_rule = (text : String) => {
    try @app.SourceName::SourceName(text) catch {
      InvalidSourceName(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(name_rule(""), Some(Empty))
  assert_eq(name_rule("a".repeat(65)), Some(TooLong))
  assert_eq(name_rule("-bad"), Some(InvalidStart))
  assert_eq(name_rule(".bad"), Some(InvalidStart))
  assert_eq(name_rule("Bad Name"), Some(InvalidStart))
  assert_eq(name_rule("bad Name"), Some(InvalidChar))

  // AdapterId and MountKind rules
  assert_eq(@app.AdapterId::openspec().to_string(), "openspec")
  assert_eq(@app.AdapterId::dictionary().to_string(), "dictionary")
  assert_eq(@app.MountKind::folder().to_string(), "folder")
  let kind_rule = (text : String) => {
    try @app.MountKind::MountKind(text) catch {
      InvalidMountKind(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(kind_rule(""), Some(Length))
  assert_eq(kind_rule("a".repeat(65)), Some(Length))
  assert_eq(kind_rule("-s3"), Some(FirstCharacter))
  assert_eq(kind_rule("s3_bucket"), Some(Characters))

  // TreePath rules: 1..256 Unicode scalar values, no \, :, leading /, ., .., //, control chars
  let tp = @app.TreePath::TreePath("shared/glossary")
  assert_eq(tp.to_string(), "shared/glossary")
  assert_eq(tp.segments().iter().collect(), ["shared", "glossary"])
  // Exactly 256 Unicode scalar values (multi-byte UTF-8) passes; 257 fails.
  let tp_256 = "é".repeat(256)
  assert_eq(@app.TreePath::TreePath(tp_256).to_string(), tp_256)
  let tp_rule = (text : String) => {
    try @app.TreePath::TreePath(text) catch {
      InvalidTreePath(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(tp_rule(""), Some(Empty))
  assert_eq(tp_rule("é".repeat(257)), Some(TooLong))
  assert_eq(tp_rule("a\nb"), Some(ControlChar))
  assert_eq(tp_rule("shared\\..\\..\\secrets"), Some(BackslashNotAllowed))
  assert_eq(tp_rule("\\etc\\passwd"), Some(BackslashNotAllowed))
  assert_eq(tp_rule("C:shared"), Some(ColonNotAllowed))
  assert_eq(tp_rule("foo:bar"), Some(ColonNotAllowed))
  assert_eq(tp_rule("/etc/passwd"), Some(AbsolutePath))
  assert_eq(tp_rule("shared//glossary"), Some(EmptySegment))
  assert_eq(tp_rule("shared/"), Some(EmptySegment))
  assert_eq(tp_rule("."), Some(DotSegment))
  assert_eq(tp_rule("shared/./glossary"), Some(DotSegment))
  assert_eq(tp_rule(".."), Some(PathTraversal))
  assert_eq(tp_rule("shared/../secrets"), Some(PathTraversal))

  // ConfigOrigin rules (1..512 Unicode scalar values)
  let origin = @app.ConfigOrigin::ConfigOrigin(
    "/code/payments/mission-control.toml",
  )
  assert_eq(origin.to_string(), "/code/payments/mission-control.toml")
  assert_eq(
    @app.ConfigOrigin::ConfigOrigin("a".repeat(512)).to_string(),
    "a".repeat(512),
  )
  let origin_rule = (text : String) => {
    try @app.ConfigOrigin::ConfigOrigin(text) catch {
      InvalidConfigOrigin(rule~, ..) => Some(rule)
    } noraise {
      _ => None
    }
  }
  assert_eq(origin_rule(""), Some(Empty))
  assert_eq(origin_rule(" /etc"), Some(Padding))
  assert_eq(origin_rule("a\nb"), Some(ControlCharacter))
  assert_eq(origin_rule("a".repeat(513)), Some(TooLong))
}

///|
test "WorkspaceSources JSON round-trip preserves in-tree, resolved, refused, and problems" {
  let origin = @app.ConfigOrigin::ConfigOrigin(
    "/code/payments/mission-control.toml",
  )
  let user_origin = @app.ConfigOrigin::ConfigOrigin(
    "/home/ada/.config/mission-control/mission-control.toml",
  )
  let reply : @app.WorkspaceSources = {
    workspace: main_ws_id(),
    sources: [
      InTree({
        id: @app.SourceId::SourceId("urn:mc:src:openspec-11111111"),
        name: @app.SourceName::SourceName("openspec"),
        adapter: @app.AdapterId::openspec(),
        role: Intent,
        location: Subpath(@app.TreePath::TreePath("openspec")),
        path: "/code/payments/openspec",
        access: ReadWrite,
        status: Available,
      }),
      InTree({
        id: @app.SourceId::SourceId("urn:mc:src:root-okf-22222222"),
        name: @app.SourceName::SourceName("root-okf"),
        adapter: @app.AdapterId::AdapterId("comments"),
        role: KnowledgeBase,
        location: WorkspaceRoot,
        path: "/code/payments",
        access: ReadWrite,
        status: EscapesWorkspace,
      }),
      Mounted(
        Resolved({
          id: @app.SourceId::SourceId("urn:mc:src:org-kb-33333333"),
          name: @app.SourceName::SourceName("org-kb"),
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/pci-kb",
          resolved_path: "/org/pci-kb",
          access: ReadOnly,
          trust: UserMount,
          origin: user_origin,
          status: Available,
        }),
      ),
      Mounted(
        Refused({
          id: @app.SourceId::SourceId("urn:mc:src:escape-44444444"),
          name: @app.SourceName::SourceName("escape"),
          kind: Some(@app.MountKind::folder()),
          role: Some(Policy),
          target: Some("../secrets"),
          trust: ProjectMount,
          origin,
          reason: InvalidPath(
            InvalidTreePath(text="../secrets", rule=PathTraversal),
          ),
        }),
      ),
      Mounted(
        Refused({
          id: @app.SourceId::SourceId("urn:mc:src:org-kb-55555555"),
          name: @app.SourceName::SourceName("org-kb"),
          kind: None,
          role: None,
          target: None,
          trust: ProjectMount,
          origin,
          reason: ShadowsTrustedMount,
        }),
      ),
    ],
    problems: [
      ConfigParseFailed(origin~, reason="unexpected token"),
      ConfigTooLarge(origin=user_origin),
      InvalidMountName(origin~, name="Bad Name", rule=InvalidStart),
    ],
  }
  let encoded = reply.to_json().stringify()
  let decoded : @app.WorkspaceSources = @json.from_json(@json.parse(encoded))
  assert_eq(decoded, reply)
}

///|
test "workspace intent reply round-trips through JSON" {
  let reply : @app.WorkspaceIntent = {
    workspace: main_ws_id(),
    items: [
      {
        id: "urn:mc:intent:add-audit-1a2b3c4d",
        slug: "add-audit",
        title: "Add Audit Trail",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/add-audit",
        task_progress: { completed: 1, total: 2, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Add Audit Trail",
              path: "openspec/changes/add-audit/proposal.md",
              summary: "Record audit events.",
              review: None,
              source_lines: ["# Add Audit Trail", "Record audit events."],
              requirements: [],
              tasks: [],
            },
            {
              step: 2,
              role: RequirementsSpecification(Proposed),
              title: "Audit",
              path: "openspec/changes/add-audit/specs/audit/spec.md",
              summary: "Adds audit log requirements.",
              review: None,
              source_lines: ["## ADDED Requirements"],
              requirements: [
                {
                  change: Some(Added),
                  title: "Audit logging",
                  text: "The system SHALL log writes.",
                  scenarios: [
                    {
                      title: "Write logged",
                      when_text: "a write succeeds",
                      then_text: "an audit entry is emitted",
                    },
                  ],
                },
                {
                  change: Some(Renamed(from="Audit store")),
                  title: "Audit log store",
                  text: "",
                  scenarios: [],
                },
              ],
              tasks: [],
            },
            {
              step: 3,
              role: Tasks,
              title: "Tasks",
              path: "openspec/changes/add-audit/tasks.md",
              summary: "2 tasks",
              review: None,
              source_lines: ["- [x] 1.1 Wire logger", "- [ ] 1.2 Add tests"],
              requirements: [],
              tasks: [
                { code: "1.1", label: "Wire logger", completed: true, },
                { code: "1.2", label: "Add tests", completed: false, },
              ],
            },
          ],
        },
      },
    ],
    specs: [
      {
        step: 1,
        role: RequirementsSpecification(Current),
        title: "CLI Version",
        path: "openspec/specs/cli/version/spec.md",
        summary: "Version printing.",
        review: None,
        source_lines: ["# CLI Version"],
        requirements: [
          {
            change: None,
            title: "Version output",
            text: "The CLI SHALL print its version.",
            scenarios: [],
          },
        ],
        tasks: [],
      },
    ],
    diagnostics: [
      {
        kind: "missing_artifact",
        path: Some("openspec/changes/add-audit/design.md"),
        message: "Missing Design artifact",
      },
    ],
  }
  assert_eq(reply.items[0].task_progress.percent(), 50)
  let encoded = reply.to_json().stringify()
  let decoded : @app.WorkspaceIntent = @json.from_json(@json.parse(encoded))
  assert_eq(decoded, reply)
}

///|
test "workspace dictionary reply and add request round-trip through JSON" {
  let reply : @app.WorkspaceDictionary = {
    workspace: main_ws_id(),
    graphs: [
      {
        id: "urn:mc:dict:local",
        name: "Local Dictionary",
        origin: Local,
        access: ReadWrite,
        origin_path: ".mission-control/dictionary",
        concept_count: 1,
      },
    ],
    concepts: [
      {
        iri: "https://mission-control.local/dict/merchant-account",
        kind: Concept,
        source_graph: None,
        graph_id: "urn:mc:dict:local",
        graph_name: "Local Dictionary",
        origin: Local,
        access: ReadWrite,
        pref_label: "Merchant Account",
        definition: "Settlement account for a merchant.",
        alt_labels: ["Merchant ID"],
        deprecated: false,
        broader: [],
        narrower: [],
        related: [],
        exact_matches: [
          "https://moonrockz.github.io/standards/governance#capability",
        ],
        different_from: [],
        builtin_ancestor: None,
        constraints: ["minLength >= 8"],
        turtle: "@prefix skos: <http://www.w3.org/2004/02/skos/core#> .",
        jsonld: "{\"@graph\":[]}",
      },
    ],
    findings: [
      {
        id: "finding-1",
        kind: "deprecated_synonym",
        term: "CC#",
        suggested_label: "Credit Card Number (PAN)",
        suggested_iri: "https://org.example/dict/pan",
        document_path: "openspec/changes/x/proposal.md",
        excerpt: "Never log CC# values.",
      },
    ],
    ambiguities: [],
    problems: [],
  }
  let encoded = reply.to_json().stringify()
  let decoded : @app.WorkspaceDictionary = @json.from_json(@json.parse(encoded))
  assert_eq(decoded, reply)
  let req : @app.AddDictionaryConcept = {
    workspace: { project: research_id(), workspace: main_ws_id(), },
    pref_label: "Merchant Account",
    definition: "Settlement account for a merchant.",
    alt_labels: ["MA"],
  }
  let req_decoded : @app.AddDictionaryConcept = @json.from_json(
    @json.parse(req.to_json().stringify()),
  )
  assert_eq(req_decoded, req)
}

///|
fn dictionary_term(
  kind : @app.DictionaryTermKind,
  source_graph : String?,
) -> @app.WireDictionaryConcept {
  {
    iri: "https://example.org/lending#Loan",
    kind,
    source_graph,
    graph_id: "urn:mc:dict:lending",
    graph_name: "kb/lending",
    origin: Bundle,
    access: ReadOnly,
    pref_label: "Loan",
    definition: "",
    alt_labels: [],
    deprecated: false,
    broader: [],
    narrower: [],
    related: [],
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    constraints: [],
    turtle: "",
    jsonld: "{}",
  }
}

///|
test "dictionary term with a kind and a source graph round-trips through JSON" {
  let term = dictionary_term(Class, Some("https://example.org/lending"))
  let json = term.to_json()
  let text = json.stringify()
  assert_true(text.contains("\"kind\":\"Class\""))
  assert_true(text.contains("\"source_graph\":\"https://example.org/lending\""))
  let decoded : @app.WireDictionaryConcept = @json.from_json(json)
  assert_eq(decoded, term)
  for
    kind in [
      @app.DictionaryTermKind::Concept,
      @app.DictionaryTermKind::Class,
      @app.DictionaryTermKind::Property,
    ] {
    let decoded : @app.DictionaryTermKind = @json.from_json(kind.to_json())
    assert_eq(decoded, kind)
  }
  inspect(
    @app.DictionaryTermKind::Property.to_json().stringify(),
    content="\"Property\"",
  )
}

///|
test "dictionary term without a source graph writes no source_graph key" {
  let term = dictionary_term(Property, None)
  let text = term.to_json().stringify()
  assert_false(text.contains("source_graph"))
  let decoded : @app.WireDictionaryConcept = @json.from_json(@json.parse(text))
  assert_eq(decoded, term)
}

///|
test "dictionary term refuses an unknown or a missing kind" {
  let text = dictionary_term(Concept, None).to_json().stringify()
  let widget = text.replace(
    old="\"kind\":\"Concept\"",
    new="\"kind\":\"widget\"",
  )
  assert_true(refuses(widget, (_ : @app.WireDictionaryConcept) => ()))
  let legacy = text.replace(
    old="\"kind\":\"Concept\"",
    new="\"kind\":\"concept\"",
  )
  assert_true(refuses(legacy, (_ : @app.WireDictionaryConcept) => ()))
  let missing = text.replace(old="\"kind\":\"Concept\",", new="")
  assert_false(missing == text)
  assert_true(refuses(missing, (_ : @app.WireDictionaryConcept) => ()))
}

///|
test "workspace sdlc reply and save workflow request round-trip through JSON" {
  let d = (s : String) => @numerics.Decimal(s) catch { _ => panic() }
  let reply : @app.WorkspaceSdlc = {
    workspace: main_ws_id(),
    rollup_outcome: Scored(score=d("95.54"), grade=A),
    workflow: {
      preset: "openspec-sdlc-v1",
      min_scorecard: 85,
      require_security_gate: false,
      source_origin: ".mission-control/workflow.toml",
    },
    effective_workflow: regulated_wire_workflow([]),
    evaluations: [
      {
        item_id: "urn:mc:intent:audit-11111111",
        slug: "audit",
        stage: "implement",
        outcome: Scored(score=d("95.54"), grade=A),
        lowest_member_score: Some(d("85")),
        member_count: 4,
        error_findings: 1,
        rule_problems: 0,
        rubric_digest: "fnv1a64:5d0c9a1b7e3f2a44",
        next_stage: Some("verify"),
        gates_passed: false,
        gates: [
          {
            name: "Scorecard Floor",
            source: "Rego",
            passed: true,
            detail: "95.54 >= 85",
          },
        ],
        documents: [
          {
            document_path: "openspec/changes/audit/proposal.md",
            outcome: Scored(score=d("85"), grade=B),
            findings: [
              {
                rule: "openspec-document-too-short",
                severity: Warning,
                points: d("15"),
                line: Some(1),
                message: "Document has fewer than 3 lines of content.",
                document_path: Some("openspec/changes/audit/proposal.md"),
              },
            ],
          },
        ],
        contract: StageNotInWorkflow,
        gate_facts: None,
      },
    ],
    policy_notes: ["Evaluated with Rego v1 package mc.gates"],
  }
  let decoded : @app.WorkspaceSdlc = @json.from_json(
    @json.parse(reply.to_json().stringify()),
  )
  assert_eq(decoded, reply)
  let save_req : @app.SaveWorkspaceWorkflow = {
    workspace: { project: research_id(), workspace: main_ws_id(), },
    preset: "regulated-bpmn-v1",
    min_scorecard: 90,
    require_security_gate: true,
  }
  let save_decoded : @app.SaveWorkspaceWorkflow = @json.from_json(
    @json.parse(save_req.to_json().stringify()),
  )
  assert_eq(save_decoded, save_req)
}

///|
test "workspace lifecycle requests and mutation reply round-trip through JSON" {
  let ws = sample_workspace(
    main_ws_id(),
    "main",
    "/code/payments",
    Unversioned,
    None,
  )
  let set = @app.WorkspaceSet([ws], default_id=ws.id)
  let mutation : @app.WorkspaceMutation = {
    project: research_id(),
    workspace: Some(ws.id),
    action: "create",
    detail: "Created worktree at /code/payments-wt on feat/demo",
    workspaces: Populated(set),
  }
  let decoded : @app.WorkspaceMutation = @json.from_json(
    @json.parse(mutation.to_json().stringify()),
  )
  assert_eq(decoded, mutation)
}

///|
fn strategy_rule_of(text : String) -> @app.StrategyIdRule? {
  try {
    ignore(@app.StrategyId::StrategyId(text))
    None
  } catch {
    InvalidStrategyId(rule~, ..) => Some(rule)
  }
}

///|
fn union_wrapper_key(json : Json) -> String? {
  match json {
    Object(fields) if fields.length() == 1 => {
      for key, _ in fields {
        return Some(key)
      }
      None
    }
    _ => None
  }
}

///|
test "StrategyId accepts kebab case and refuses bad text" {
  assert_eq(@app.StrategyId::StrategyId("okf-scan").to_string(), "okf-scan")
  assert_eq(
    @app.StrategyId::okf_scan(),
    @app.StrategyId::StrategyId("okf-scan"),
  )
  assert_eq(@app.StrategyId::declared().to_string(), "declared")
  assert_eq(@app.StrategyId::legacy().to_string(), "legacy")
  assert_eq(strategy_rule_of(""), Some(Empty))
  assert_eq(strategy_rule_of("Okf"), Some(InvalidChar))
  assert_eq(strategy_rule_of("-a"), Some(InvalidDash))
  assert_eq(strategy_rule_of("a-"), Some(InvalidDash))
  assert_eq(strategy_rule_of("a--b"), Some(InvalidDash))
  assert_eq(strategy_rule_of("a".repeat(65)), Some(TooLong))
  assert_eq(strategy_rule_of("a".repeat(64)), None)
}

///|
test "BundleSource JSON round trip" {
  let source : @app.WorkspaceSource = Bundle({
    id: @app.SourceId::SourceId("urn:mc:src:fx-0a1b2c3d"),
    name: @app.SourceName::SourceName("fx"),
    kind: Okf(version="0.3"),
    container: Mount(@app.SourceId::SourceId("urn:mc:src:org-kb-33333333")),
    location: Subpath(@app.TreePath::TreePath("bundles/fx")),
    path: "/org/pci-kb/bundles/fx",
    access: ReadOnly,
    status: Unavailable("folder missing"),
    found_by: [@app.StrategyId::okf_scan(), @app.StrategyId::legacy()],
  })
  let json = source.to_json()
  assert_eq(union_wrapper_key(json), Some("Bundle"))
  let decoded : @app.WorkspaceSource = @json.from_json(
    @json.parse(json.stringify()),
  )
  assert_eq(decoded, source)
  let folder : @app.WorkspaceSource = Bundle({
    id: @app.SourceId::SourceId("urn:mc:src:kb-0a1b2c3d"),
    name: @app.SourceName::SourceName("kb"),
    kind: Folder,
    container: Workspace,
    location: Root,
    path: "/code",
    access: ReadWrite,
    status: EscapesContainer,
    found_by: [@app.StrategyId::declared()],
  })
  let decoded : @app.WorkspaceSource = @json.from_json(
    @json.parse(folder.to_json().stringify()),
  )
  assert_eq(decoded, folder)
  assert_eq(@app.BundleContainer::Workspace.key(), "in-tree")
  assert_eq(@app.BundleLocation::Root.key(), ".")
}

///|
test "new SourceProblem cases JSON round trip" {
  let origin = @app.ConfigOrigin::ConfigOrigin("/code/mission-control.toml")
  let strategy = @app.StrategyId::okf_scan()
  let cases : Array[(@app.SourceProblem, String)] = [
    (
      InvalidBundleEntry(origin~, name="a", reason="path is not relative"),
      "InvalidBundleEntry",
    ),
    (
      InvalidDiscoverySetting(origin~, key="okf-scan", reason="not a boolean"),
      "InvalidDiscoverySetting",
    ),
    (
      DiscoveryLimitReached(strategy~, container=Workspace, limit=Folders(8192)),
      "DiscoveryLimitReached",
    ),
    (
      DiscoveryLimitReached(strategy~, container=Workspace, limit=Depth(32)),
      "DiscoveryLimitReached",
    ),
    (
      DiscoveryLimitReached(
        strategy=@app.StrategyId::legacy(),
        container=Workspace,
        limit=Names(64),
      ),
      "DiscoveryLimitReached",
    ),
    (
      DiscoveryScopeUnreadable(
        strategy~,
        container=Mount(@app.SourceId::SourceId("urn:mc:src:org-kb-33333333")),
        reason="denied",
      ),
      "DiscoveryScopeUnreadable",
    ),
  ]
  for pair in cases {
    let (problem, ctor) = pair
    let json = problem.to_json()
    assert_eq(union_wrapper_key(json), Some(ctor))
    let decoded : @app.SourceProblem = @json.from_json(
      @json.parse(json.stringify()),
    )
    assert_eq(decoded, problem)
  }
}

///|
test "DiscoveryLimitReached JSON encodes limit in wrapper form" {
  let problem : @app.SourceProblem = DiscoveryLimitReached(
    strategy=@app.StrategyId::okf_scan(),
    container=Workspace,
    limit=Depth(32),
  )
  assert_json(
    problem, "{\"DiscoveryLimitReached\":{\"strategy\":\"okf-scan\",\"container\":\"Workspace\",\"limit\":{\"Depth\":32}}}",
  )
  assert_json(@app.DiscoveryLimit::Folders(8192), "{\"Folders\":8192}")
  assert_json(@app.DiscoveryLimit::Depth(32), "{\"Depth\":32}")
  assert_json(@app.DiscoveryLimit::Names(64), "{\"Names\":64}")
  let kinds = [@app.DiscoveryLimit::Folders(8192), Depth(32), Names(64)].map(limit => {
    limit.kind_name()
  })
  assert_eq(kinds, ["folders", "depth", "names"])
  assert_eq(@app.DiscoveryLimit::Names(64).value(), 64)
}

///|
test "DiscoveryLimitReached refuses legacy kind and limit_kind JSON" {
  for
    text in [
      "{\"kind\":\"discovery_limit_reached\",\"strategy\":\"okf-scan\",\"container\":\"workspace\",\"limit\":32}",
      "{\"kind\":\"discovery_limit_reached\",\"strategy\":\"okf-scan\",\"container\":{\"kind\":\"workspace\"},\"limit\":32,\"limit_kind\":\"depth\"}",
      "{\"DiscoveryLimitReached\":{\"strategy\":\"okf-scan\",\"container\":\"Workspace\",\"limit\":{\"Files\":32}}}",
    ] {
    assert_true(refuses(text, (_ : @app.SourceProblem) => ()), msg=text)
  }
}

///|
test "diagnostics snapshot and entries round-trip and reject invalid values" {
  let snapshot : @app.DiagnosticsSnapshot = {
    instance: @app.InstanceName("stable"),
    version: @contracts.version(),
    active_views: @app.ViewCount(2),
    capacity: @app.DiagnosticCapacity::default(),
    entries: [
      {
        id: @app.DiagnosticId(1L),
        timestamp_ms: @app.UnixMillis(1_700_000_000_000L),
        source: RpcCommand,
        severity: Info,
        name: @app.DiagnosticName("list_projects"),
        summary: "ok",
        duration_ms: Some(@app.DiagnosticDuration(4)),
        ok: true,
      },
      {
        id: @app.DiagnosticId(2L),
        timestamp_ms: @app.UnixMillis(1_700_000_000_120L),
        source: AuthSession,
        severity: Error,
        name: @app.DiagnosticName("session_rejected"),
        summary: "Invalid or expired access code or token",
        duration_ms: None,
        ok: false,
      },
      {
        id: @app.DiagnosticId(3L),
        timestamp_ms: @app.UnixMillis(1_700_000_000_250L),
        source: ServerEvent,
        severity: Warn,
        name: @app.DiagnosticName("workspaces_changed"),
        summary: "Published workspaces_changed",
        duration_ms: None,
        ok: true,
      },
    ],
  }
  let decoded : @app.DiagnosticsSnapshot = @json.from_json(
    @json.parse(snapshot.to_json().stringify()),
  )
  assert_eq(decoded, snapshot)
  assert_true(@app.server_commands.contains("list_diagnostics"))
  assert_eq(@app.diagnostic_recorded.name(), "diagnostic_recorded")
  // Boundary checks for smart constructors.
  assert_eq(@app.DiagnosticId(1L).to_int64(), 1L)
  let bad_id_ctor : @app.DiagnosticIdError? = try {
    ignore(@app.DiagnosticId(0L))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(bad_id_ctor, Some(@app.NonPositiveId(0L)))
  assert_eq(@app.DiagnosticDuration(0).to_int(), 0)
  let bad_dur_ctor : @app.DiagnosticDurationError? = try {
    ignore(@app.DiagnosticDuration(-1))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(bad_dur_ctor, Some(@app.NegativeDuration(-1)))
  assert_eq(@app.DiagnosticCapacity(1).to_int(), 1)
  let bad_cap_ctor : @app.DiagnosticCapacityError? = try {
    ignore(@app.DiagnosticCapacity(0))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(bad_cap_ctor, Some(@app.NonPositiveCapacity(0)))
  assert_eq(@app.ViewCount(0).to_int(), 0)
  let bad_views_ctor : @app.ViewCountError? = try {
    ignore(@app.ViewCount(-1))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(bad_views_ctor, Some(@app.NegativeViewCount(-1)))
  assert_eq(@app.DiagnosticName("  list_projects  ").as_str(), "list_projects")
  let bad_name_empty : @app.DiagnosticNameError? = try {
    ignore(@app.DiagnosticName("   "))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(bad_name_empty, Some(@app.EmptyName))
  let bad_name_ctrl : @app.DiagnosticNameError? = try {
    ignore(@app.DiagnosticName("bad\nname"))
    None
  } catch {
    e => Some(e)
  }
  assert_true(bad_name_ctrl is Some(@app.NameContainsControlChar(_)))
  let bad_name_long : @app.DiagnosticNameError? = try {
    ignore(@app.DiagnosticName("a".repeat(121)))
    None
  } catch {
    e => Some(e)
  }
  assert_eq(bad_name_long, Some(@app.NameTooLong(121)))
  assert_eq(
    @app.DiagnosticName::sanitized("bad\nname\t1").as_str(),
    "bad name 1",
  )
  assert_eq(@app.DiagnosticName::sanitized("   ").as_str(), "unknown")
  // Reject invalid capacity (<= 0), negative active_views, non-positive id, negative duration, and multiline name via JSON.
  let bad_cap : @app.DiagnosticsSnapshot? = Some(
    @json.from_json(
      @json.parse(
        "{\"instance\":\"stable\",\"version\":\"0.7.0\",\"active_views\":0,\"capacity\":0,\"entries\":[]}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_true(bad_cap is None)
  let bad_views : @app.DiagnosticsSnapshot? = Some(
    @json.from_json(
      @json.parse(
        "{\"instance\":\"stable\",\"version\":\"0.7.0\",\"active_views\":-1,\"capacity\":10,\"entries\":[]}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_true(bad_views is None)
  let bad_id : @app.DiagnosticEntry? = Some(
    @json.from_json(
      @json.parse(
        "{\"id\":0,\"timestamp_ms\":1000,\"source\":\"rpc_command\",\"severity\":\"info\",\"name\":\"x\",\"summary\":\"y\",\"ok\":true}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_true(bad_id is None)
  let bad_dur : @app.DiagnosticEntry? = Some(
    @json.from_json(
      @json.parse(
        "{\"id\":1,\"timestamp_ms\":1000,\"source\":\"rpc_command\",\"severity\":\"info\",\"name\":\"x\",\"summary\":\"y\",\"duration_ms\":-5,\"ok\":true}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_true(bad_dur is None)
  let bad_name_json : @app.DiagnosticEntry? = Some(
    @json.from_json(
      @json.parse(
        "{\"id\":1,\"timestamp_ms\":1000,\"source\":\"rpc_command\",\"severity\":\"info\",\"name\":\"a\\nb\",\"summary\":\"y\",\"ok\":true}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_true(bad_name_json is None)
}

///|
test "Activity Monitor wire DTOs round-trip through JSON and reject invalid runtime states" {
  let cur = @app.InstanceName("preview-pr72")
  let peer = @app.InstanceName("dev")
  let newer = @app.InstanceName("canary")
  let ver = @contracts.Version::Version("0.7.0")
  let v2 = @app.ViewCount(2)
  let v1 = @app.ViewCount(1)
  let v0 = @app.ViewCount::zero()
  let snap : @app.ActivityMonitorSnapshot = {
    current_instance: cur,
    servers: [
      {
        instance: cur,
        is_current: true,
        state: Running(
          version=ver,
          address="http://127.0.0.1:49360",
          total_views=v2,
          browser_views=v1,
          desktop_views=v1,
        ),
      },
      { instance: peer, is_current: false, state: Silent, },
      { instance: newer, is_current: false, state: NewerFormat(9), },
    ],
    clients: [
      { id: "v-1", surface: Browser, },
      { id: "v-2", surface: Desktop, },
    ],
  }
  let decoded_snap : @app.ActivityMonitorSnapshot = @json.from_json(
    @json.parse(snap.to_json().stringify()),
  )
  assert_eq(decoded_snap, snap)

  let stop_req : @app.StopInstanceRequest = { instance: peer, }
  let decoded_stop_req : @app.StopInstanceRequest = @json.from_json(
    stop_req.to_json(),
  )
  assert_eq(decoded_stop_req, stop_req)

  let stop_res : @app.StopInstanceResult = {
    instance: peer,
    stopped: true,
    message: "Stopped server instance dev.",
  }
  let decoded_stop_res : @app.StopInstanceResult = @json.from_json(
    stop_res.to_json(),
  )
  assert_eq(decoded_stop_res, stop_res)

  let launch_req : @app.LaunchInstanceLinkRequest = { instance: peer, }
  let decoded_launch_req : @app.LaunchInstanceLinkRequest = @json.from_json(
    launch_req.to_json(),
  )
  assert_eq(decoded_launch_req, launch_req)

  let launch_res : @app.LaunchInstanceLinkResult = {
    instance: peer,
    url: "http://127.0.0.1:3093/?access_token=tok",
  }
  let decoded_launch_res : @app.LaunchInstanceLinkResult = @json.from_json(
    launch_res.to_json(),
  )
  assert_eq(decoded_launch_res, launch_res)

  let bad_state : @app.InstanceRuntimeState? = Some(
    @json.from_json(@json.parse("{\"state\":\"unknown\"}")),
  ) catch {
    _ => None
  }
  assert_true(bad_state is None)

  let missing_addr : @app.InstanceRuntimeState? = Some(
    @json.from_json(@json.parse("{\"Running\":{\"version\":\"0.7.0\"}}")),
  ) catch {
    _ => None
  }
  assert_true(missing_addr is None)
  let _ = v0
}

///|
test "UI layout config contracts round-trip JSON cleanly" {
  for placement in @app.NavPanelPlacement::all() {
    assert_eq(
      @app.NavPanelPlacement::of_wire_name(placement.wire_name()),
      Some(placement),
    )
    let round_trip : @app.NavPanelPlacement = @json.from_json(
      placement.to_json(),
    )
    assert_eq(round_trip, placement)
  }
  assert_true(refuses("\"invalid-pos\"", (_ : @app.NavPanelPlacement) => ()))

  for scope in @app.UiConfigScope::all() {
    assert_eq(@app.UiConfigScope::of_wire_name(scope.wire_name()), Some(scope))
    let round_trip : @app.UiConfigScope = @json.from_json(scope.to_json())
    assert_eq(round_trip, scope)
  }
  assert_true(refuses("\"team\"", (_ : @app.UiConfigScope) => ()))

  let req : @app.UiConfigRequest = {
    workspace: Some({ project: research_id(), workspace: main_ws_id(), }),
  }
  let decoded_req : @app.UiConfigRequest = @json.from_json(req.to_json())
  assert_eq(decoded_req, req)

  let empty_req : @app.UiConfigRequest = { workspace: None, }
  let decoded_empty : @app.UiConfigRequest = @json.from_json(@json.parse("{}"))
  assert_eq(decoded_empty, empty_req)

  for slot in @app.DockSlot::all() {
    assert_eq(@app.DockSlot::of_wire_name(slot.wire_name()), Some(slot))
    assert_eq(slot.to_nav_panel().to_dock_slot(), slot)
    let round_trip : @app.DockSlot = @json.from_json(slot.to_json())
    assert_eq(round_trip, slot)
  }
  assert_true(refuses("\"floating\"", (_ : @app.DockSlot) => ()))

  let default_panels = @app.PanelDockConfig::default()
  assert_eq(default_panels, {
    navigation: Navigation,
    inspector: Inspector,
    project: Secondary,
  })
  let custom_panels : @app.PanelDockConfig = {
    navigation: Secondary,
    inspector: Secondary,
    project: Navigation,
  }
  let decoded_panels : @app.PanelDockConfig = @json.from_json(
    custom_panels.to_json(),
  )
  assert_eq(decoded_panels, custom_panels)

  let partial_panels : @app.PartialPanelDockConfig = {
    navigation: Some(Inspector),
    inspector: None,
    project: Some(Navigation),
  }
  let decoded_partial : @app.PartialPanelDockConfig = @json.from_json(
    partial_panels.to_json(),
  )
  assert_eq(decoded_partial, partial_panels)
  assert_eq(partial_panels.apply_to(default_panels), {
    navigation: Inspector,
    inspector: Inspector,
    project: Navigation,
  })

  let save_req : @app.SaveUiConfigRequest = {
    workspace: Some({ project: research_id(), workspace: main_ws_id(), }),
    scope: LocalProject,
    nav_panel: Some(RightNav),
    panels: Some(custom_panels),
    dictionary: None,
  }
  let decoded_save : @app.SaveUiConfigRequest = @json.from_json(
    save_req.to_json(),
  )
  assert_eq(decoded_save, save_req)

  let origin = @app.ConfigOrigin::ConfigOrigin(
    "/code/research/mission-control.local.toml",
  )
  let cfg : @app.WorkspaceUiConfig = {
    nav_panel: RightNav,
    panels: { navigation: Inspector, inspector: Secondary, project: Secondary, },
    source_kind: LocalProjectFile,
    source_origin: Some(origin),
    dictionary: { show_intrinsic: true, },
    dictionary_source_kind: UserFile,
    dictionary_source_origin: None,
    scopes: [
      {
        scope: LocalProject,
        target_path: Some("/code/research/mission-control.local.toml"),
        configured_nav_panel: Some(RightNav),
        configured_panels: Some(partial_panels),
        configured_dictionary: None,
        active_origin: Some(origin),
        writable: true,
      },
      {
        scope: User,
        target_path: Some(
          "/home/dev/.config/mission-control/mission-control.toml",
        ),
        configured_nav_panel: None,
        configured_panels: None,
        configured_dictionary: Some({ show_intrinsic: Some(true), }),
        active_origin: None,
        writable: true,
      },
      {
        scope: Global,
        target_path: Some("/etc/mission-control/mission-control.toml"),
        configured_nav_panel: Some(RightSecondary),
        configured_panels: None,
        configured_dictionary: None,
        active_origin: Some(
          @app.ConfigOrigin::ConfigOrigin(
            "/etc/mission-control/mission-control.toml",
          ),
        ),
        writable: true,
      },
    ],
    problems: [],
  }
  let decoded_cfg : @app.WorkspaceUiConfig = @json.from_json(
    @json.parse(cfg.to_json().stringify()),
  )
  assert_eq(decoded_cfg, cfg)
  // Wire JSON without `panels` derives `panels.navigation` from `nav_panel`.
  let legacy_cfg : @app.WorkspaceUiConfig = @json.from_json(
    @json.parse(
      (
        #|{"nav_panel":"RightSecondary","source_kind":"UserFile","scopes":[],"problems":[]}
      ),
    ),
  )
  assert_eq(legacy_cfg.panels, {
    navigation: Secondary,
    inspector: Inspector,
    project: Secondary,
  })
  assert_eq(@app.get_ui_config.name(), "get_ui_config")
  assert_eq(@app.save_ui_config.name(), "save_ui_config")
  assert_eq(@app.list_config_files.name(), "list_config_files")
  assert_eq(@app.save_config_file.name(), "save_config_file")
  for scope in @app.ConfigFileScope::all() {
    assert_eq(
      @app.ConfigFileScope::of_wire_name(scope.wire_name()),
      Some(scope),
    )
    let rt : @app.ConfigFileScope = @json.from_json(scope.to_json())
    assert_eq(rt, scope)
  }
  let cf_entry : @app.ConfigFileEntry = {
    scope: Project,
    path: Some("/code/research/mission-control.toml"),
    format: Toml,
    exists: true,
    content: "[ui]\nnav_panel = \"left-nav\"\n",
    writable: true,
    active_in_loader: true,
    parse_error: None,
  }
  let cf_snap : @app.WorkspaceConfigFiles = {
    entries: [cf_entry],
    effective_ui: cfg,
  }
  let decoded_snap : @app.WorkspaceConfigFiles = @json.from_json(
    @json.parse(cf_snap.to_json().stringify()),
  )
  assert_eq(decoded_snap, cf_snap)
}

///|
let archived_proposal : String = "openspec/changes/archive/2026-12-06-add-thing/proposal.md"

///|
let active_proposal : String = "openspec/changes/add-thing/proposal.md"

///|
fn comment_id(last : String) -> @app.CommentId raise {
  @app.CommentId::CommentId("urn:mc:comment:01jf2m0000000000000000000\{last}")
}

///|
fn resource_id(last : String) -> @app.ResourceId raise {
  @app.ResourceId::ResourceId("urn:mc:res:01jf2k0000000000000000000\{last}")
}

///|
fn sample_comment(last : String, text : String) -> @app.WireComment raise {
  {
    id: comment_id(last),
    by: "human:ana@example.org",
    at: "2026-12-06T14:03:11.250Z",
    text,
  }
}

///|
fn comments_ref() -> @app.WorkspaceRef raise {
  { project: docs_id(), workspace: main_ws_id(), }
}

///|
let comments_ref_json : String =
  #|{"project":"urn:mc:proj:docs-aabbccdd","workspace":"urn:mc:ws:payments-11223344"}

///|
test "the comments commands and their request and reply types" {
  assert_eq(@app.list_workspace_comments.name(), "list_workspace_comments")
  assert_eq(@app.read_document_text.name(), "read_document_text")
  assert_eq(@app.add_comment.name(), "add_comment")
  assert_eq(@app.set_thread_state.name(), "set_thread_state")
  assert_eq(@app.attach_resource.name(), "attach_resource")
  assert_eq(@app.convert_notes_log.name(), "convert_notes_log")
  // Each command has the request and the reply that the design gives.
  let _ : @proton_contract.Command[@app.WorkspaceRef, @app.WorkspaceComments] = @app.list_workspace_comments
  let _ : @proton_contract.Command[@app.ReadDocumentText, @app.DocumentText] = @app.read_document_text
  let _ : @proton_contract.Command[@app.AddComment, @app.WorkspaceComments] = @app.add_comment
  let _ : @proton_contract.Command[@app.SetThreadState, @app.WorkspaceComments] = @app.set_thread_state
  let _ : @proton_contract.Command[@app.AttachResource, @app.WorkspaceComments] = @app.attach_resource
  let _ : @proton_contract.Command[@app.WorkspaceRef, @app.WorkspaceComments] = @app.convert_notes_log
}

///|
test "JSON of the comments requests and unions" {
  assert_json(@app.ThreadState::Open, "\"Open\"")
  assert_json(@app.ThreadState::Resolved, "\"Resolved\"")
  assert_json(
    @app.CommentTarget::Document(path=active_proposal),
    "{\"Document\":{\"path\":\"\{active_proposal}\"}}",
  )
  assert_json(
    @app.CommentTarget::Range(
      path=active_proposal,
      start=412,
      end=432,
      exact="SHALL be at least 80",
    ),
    "{\"Range\":{\"path\":\"\{active_proposal}\",\"start\":412,\"end\":432,\"exact\":\"SHALL be at least 80\"}}",
  )
  assert_json(
    @app.CommentTarget::Reply(comment=comment_id("3")),
    "{\"Reply\":{\"comment\":\"urn:mc:comment:01jf2m00000000000000000003\"}}",
  )
  assert_json(
    @app.ReadDocumentText::{ workspace: comments_ref(), path: active_proposal, },
    "{\"workspace\":\{comments_ref_json},\"path\":\"\{active_proposal}\"}",
  )
  assert_json(
    @app.DocumentText::{
      text: "# Proposal\n\nFloor 🌕\n",
      fingerprint: "fnv1a64:9f3c0a17b2d44e01",
    },
    "{\"text\":\"# Proposal\\n\\nFloor 🌕\\n\",\"fingerprint\":\"fnv1a64:9f3c0a17b2d44e01\"}",
  )
  assert_json(
    @app.AddComment::{
      workspace: comments_ref(),
      target: Document(path="docs/guide.md"),
      text: "Is this floor too strict?",
    },
    "{\"workspace\":\{comments_ref_json},\"target\":{\"Document\":{\"path\":\"docs/guide.md\"}},\"text\":\"Is this floor too strict?\"}",
  )
  let states : Array[(@app.ThreadState, String)] = [
    (Open, "Open"),
    (Resolved, "Resolved"),
  ]
  for pair in states {
    let (state, text) = pair
    assert_json(
      @app.SetThreadState::{
        workspace: comments_ref(),
        thread: comment_id("3"),
        state,
      },
      "{\"workspace\":\{comments_ref_json},\"thread\":\"urn:mc:comment:01jf2m00000000000000000003\",\"state\":\"\{text}\"}",
    )
  }
  assert_json(
    @app.AttachResource::{
      workspace: comments_ref(),
      resource: resource_id("1"),
      path: archived_proposal,
    },
    "{\"workspace\":\{comments_ref_json},\"resource\":\"urn:mc:res:01jf2k00000000000000000001\",\"path\":\"\{archived_proposal}\"}",
  )
}

///|
test "WorkspaceComments round-trips and gives the counts of the UI" {
  let resolved : @app.WireCommentThread = {
    state: Resolved,
    range: Some({
      exact: "SHALL be at least 80",
      prefix: "The score of a proposal ",
      suffix: " before the gate passes.",
      position: Some({ start: 412, end: 432, }),
    }),
    root: sample_comment("3", "Is this floor too strict?"),
    preview: None,
    replies: [sample_comment("4", "No. It is the **floor**.")],
  }
  let open : @app.WireCommentThread = {
    state: Open,
    range: None,
    root: sample_comment("5", "A comment on the full document"),
    preview: None,
    replies: [],
  }
  let without_position : @app.WireCommentThread = {
    state: Open,
    range: Some({ exact: "floor", prefix: "", suffix: "", position: None, }),
    root: sample_comment("6", "At the start and the end"),
    preview: None,
    replies: [],
  }
  let comments : @app.WorkspaceComments = {
    workspace: main_ws_id(),
    documents: [{ path: archived_proposal, threads: [resolved], }],
    detached: [
      {
        resource: resource_id("1"),
        last_path: Some(active_proposal),
        candidates: [active_proposal, archived_proposal],
        threads: [open],
      },
      {
        resource: resource_id("2"),
        last_path: None,
        candidates: [],
        threads: [without_position],
      },
    ],
    problems: ["comments.jsonl line 3 is not valid JSON"],
    notes_log: NoNotesLog,
  }
  let read : @app.WorkspaceComments = @json.from_json(
    @json.parse(@json.to_json(comments).stringify()),
  )
  assert_eq(read, comments)
  assert_eq(comments.threads().iter().map(thread => thread.id()).collect(), [
    comment_id("3"),
    comment_id("5"),
    comment_id("6"),
  ])
  assert_eq(comments.threads().length(), 3)
  assert_eq(comments.open_thread_count(), 2)
  assert_eq(resolved.comments().iter().map(comment => comment.id).collect(), [
    comment_id("3"),
    comment_id("4"),
  ])
  assert_json(
    without_position, "{\"state\":\"Open\",\"root\":{\"id\":\"urn:mc:comment:01jf2m00000000000000000006\",\"by\":\"human:ana@example.org\",\"at\":\"2026-12-06T14:03:11.250Z\",\"text\":\"At the start and the end\"},\"replies\":[],\"range\":{\"exact\":\"floor\",\"prefix\":\"\",\"suffix\":\"\"}}",
  )
  assert_json(
    @app.WireDetachedResource::{
      resource: resource_id("2"),
      last_path: None,
      candidates: [],
      threads: [],
    },
    "{\"resource\":\"urn:mc:res:01jf2k00000000000000000002\",\"candidates\":[],\"threads\":[]}",
  )
  assert_json(
    @app.WorkspaceComments::{
      workspace: main_ws_id(),
      documents: [],
      detached: [],
      problems: [],
      notes_log: NoNotesLog,
    },
    "{\"workspace\":\"urn:mc:ws:payments-11223344\",\"documents\":[],\"detached\":[],\"problems\":[],\"notes_log\":\"NoNotesLog\"}",
  )
}

///|
test "the state of the old notes log is a bare string in WorkspaceComments" {
  for
    case in [
      (@app.NoNotesLog, "\"NoNotesLog\""),
      (@app.NotesLogFound, "\"NotesLogFound\""),
      (@app.NotesLogBlocked, "\"NotesLogBlocked\""),
    ] {
    let (notes_log, text) = case
    assert_json(notes_log, text)
    let reply : @app.WorkspaceComments = {
      workspace: main_ws_id(),
      documents: [],
      detached: [],
      problems: [
        "Comments in .mission-control/notes.jsonl are not shown until it is converted.",
      ],
      notes_log,
    }
    assert_json(
      reply,
      "{\"workspace\":\"urn:mc:ws:payments-11223344\",\"documents\":[],\"detached\":[],\"problems\":[\"Comments in .mission-control/notes.jsonl are not shown until it is converted.\"],\"notes_log\":\{text}}",
    )
  }
  // The request of `convert_notes_log` is the reference of the workspace.
  assert_json(comments_ref(), comments_ref_json)
  for
    text in [
      "\"notesLogFound\"", "\"Found\"", "{\"NotesLogFound\":{}}", "{\"kind\":\"NotesLogFound\"}",
      "true", "null",
    ] {
    assert_true(refuses(text, (_ : @app.NotesLog) => ()), msg=text)
  }
  // A reply without the field is refused: a v0.9.0 server does not send it.
  assert_true(
    refuses(
      "{\"workspace\":\"urn:mc:ws:payments-11223344\",\"documents\":[],\"detached\":[],\"problems\":[]}",
      (_ : @app.WorkspaceComments) => (),
    ),
  )
}

///|
test "comment and resource identifiers have the URN rules" {
  assert_eq(
    comment_id("3").to_string(),
    "urn:mc:comment:01jf2m00000000000000000003",
  )
  assert_eq(
    resource_id("1").to_string(),
    "urn:mc:res:01jf2k00000000000000000001",
  )
  for
    text in [
      "\"\"", "\"urn:mc:comment:\"", "\"urn:mc:res:01jf2k\"", "\"urn:mc:comment:01JF2M\"",
      "\"urn:mc:comment:-a\"", "1", "null",
    ] {
    assert_true(refuses(text, (_ : @app.CommentId) => ()), msg=text)
  }
  for
    text in [
      "\"\"", "\"urn:mc:res:\"", "\"urn:mc:comment:01jf2m\"", "\"urn:mc:res:a b\"",
      "1", "null",
    ] {
    assert_true(refuses(text, (_ : @app.ResourceId) => ()), msg=text)
  }
  assert_json(
    @app.CommentIdError::InvalidCommentId(text="x", rule=Prefix),
    "{\"InvalidCommentId\":{\"text\":\"x\",\"rule\":\"Prefix\"}}",
  )
  assert_json(
    @app.ResourceIdError::InvalidResourceId(text="x", rule=Prefix),
    "{\"InvalidResourceId\":{\"text\":\"x\",\"rule\":\"Prefix\"}}",
  )
  // The derived array form of the old encoding is refused.
  assert_true(
    refuses("[\"InvalidCommentId\",{\"text\":\"x\",\"rule\":\"Prefix\"}]", (
      _ : @app.CommentIdError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidResourceId\",{\"text\":\"x\",\"rule\":\"Prefix\"}]", (
      _ : @app.ResourceIdError,
    ) => ()),
  )
}

///|
test "the comments types refuse input that is not valid" {
  for
    text in [
      "\"open\"", "\"resolved\"", "\"Closed\"", "{\"Open\":{}}", "{\"kind\":\"Open\"}",
      "null",
    ] {
    assert_true(refuses(text, (_ : @app.ThreadState) => ()), msg=text)
  }
  for
    text in [
      "\"Document\"", "{}", "[]", "{\"document\":{\"path\":\"a.md\"}}", "{\"kind\":\"Document\",\"path\":\"a.md\"}",
      "{\"Document\":{\"path\":\"a.md\"},\"Reply\":{\"comment\":\"urn:mc:comment:a\"}}",
      "{\"Document\":\"a.md\"}", "{\"Document\":{}}", "{\"Range\":{\"path\":\"a.md\",\"start\":0,\"end\":1}}",
      "{\"Range\":{\"path\":\"a.md\",\"end\":1,\"exact\":\"a\"}}", "{\"Range\":{\"path\":\"a.md\",\"start\":\"0\",\"end\":1,\"exact\":\"a\"}}",
      "{\"Reply\":{\"comment\":\"urn:mc:res:a\"}}", "{\"Range\":{\"path\":\"a.md\",\"start\":0.5,\"end\":1,\"exact\":\"a\"}}",
      "{\"Range\":{\"path\":\"a.md\",\"start\":0,\"end\":4294967296,\"exact\":\"a\"}}",
    ] {
    assert_true(refuses(text, (_ : @app.CommentTarget) => ()), msg=text)
  }
  assert_true(refuses("{\"start\":1}", (_ : @app.WireTextPosition) => ()))
  assert_true(
    refuses("{\"exact\":\"a\",\"suffix\":\"\"}", (_ : @app.WireRangeSelectors) => {
      ()
    }),
  )
  // A thread always has its first comment.
  assert_true(
    refuses("{\"state\":\"Open\",\"replies\":[]}", (_ : @app.WireCommentThread) => {
      ()
    }),
  )
  assert_true(
    refuses(
      "{\"workspace\":\"urn:mc:ws:a\",\"documents\":[],\"problems\":[]}",
      (_ : @app.WorkspaceComments) => (),
    ),
  )
  assert_true(refuses("{\"text\":\"a\"}", (_ : @app.DocumentText) => ()))
  assert_true(
    refuses("{\"workspace\":\{comments_ref_json}}", (_ : @app.ReadDocumentText) => {
      ()
    }),
  )
  assert_true(
    refuses(
      "{\"workspace\":\{comments_ref_json},\"target\":{\"Document\":{\"path\":\"a.md\"}}}",
      (_ : @app.AddComment) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"workspace\":\{comments_ref_json},\"thread\":\"urn:mc:res:a\",\"state\":\"Open\"}",
      (_ : @app.SetThreadState) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"workspace\":\{comments_ref_json},\"resource\":\"urn:mc:comment:a\",\"path\":\"a.md\"}",
      (_ : @app.AttachResource) => (),
    ),
  )
}

///|
test "read_resource_view command is listed in server_commands" {
  assert_eq(@app.read_resource_view.name(), "read_resource_view")
  assert_true(@app.server_commands.contains("read_resource_view"))
}

///|
test "resource view DTO round-trips with bound subject, parts, multi-origin facts, and problems" {
  let req : @app.ReadResourceView = {
    workspace: { project: research_id(), workspace: main_ws_id(), },
    path: "openspec/changes/add-thing/specs/app/gates/spec.md",
  }
  let req_json = @json.to_json(req).stringify()
  let req_decoded : @app.ReadResourceView = @json.from_json(
    @json.parse(req_json),
  )
  assert_eq(req_decoded, req)

  let res_id = @app.ResourceId::ResourceId(
    "urn:mc:res:01jf2k00000000000000000001",
  )
  let reply : @app.ResourceViewReply = {
    subject: Bound(
      id=res_id,
      at=InWorkspace(path="openspec/changes/add-thing/specs/app/gates/spec.md"),
    ),
    fingerprint: "fnv1a64:4e1809f53124bf07",
    parts: [
      {
        key: "0",
        kind: Section(level=1),
        title: Some("Gates"),
        selector: TextSpan(start=0, end=217),
      },
      {
        key: "0.0",
        kind: Section(level=2),
        title: Some("ADDED Requirements"),
        selector: TextSpan(start=14, end=217),
      },
      {
        key: "0.0.0",
        kind: Paragraph,
        title: None,
        selector: TextSpan(start=66, end=119),
      },
    ],
    facts: [
      {
        target: Whole,
        key: "type",
        value: "Requirements Specification",
        origins: [BuiltIn],
        asserted: [],
      },
      {
        target: Part(key="0.0"),
        key: "type",
        value: "Delta Section",
        origins: [PolicyRoot, BundleLayer(label="team-x")],
        asserted: [],
      },
      {
        target: Within(key="0.0.0", start=66, end=97),
        key: "ears-role",
        value: "trigger",
        origins: [BuiltIn],
        asserted: [],
      },
    ],
    problems: [],
  }
  let text = @json.to_json(reply).stringify()
  let decoded : @app.ResourceViewReply = @json.from_json(@json.parse(text))
  assert_eq(decoded, reply)
  // Verify exact union encoding of key shapes.
  assert_true(
    text.contains("\"Bound\":{\"id\":\"urn:mc:res:01jf2k00000000000000000001\""),
  )
  assert_true(text.contains("\"Section\":{\"level\":1}"))
  assert_true(text.contains("\"Paragraph\""))
  assert_true(text.contains("\"target\":\"Whole\""))
  assert_true(text.contains("\"asserted\":[]"))
  assert_true(
    text.contains(
      "\"origins\":[\"PolicyRoot\",{\"BundleLayer\":{\"label\":\"team-x\"}}]",
    ),
  )
}

///|
test "resource view problems round-trip for NoOutline and InputNotUsed" {
  let no_outline : @app.WireViewProblem = NoOutline(
    reason="invalid frontmatter YAML",
  )
  assert_json(
    no_outline, "{\"NoOutline\":{\"reason\":\"invalid frontmatter YAML\"}}",
  )
  let input_not_used : @app.WireViewProblem = InputNotUsed(
    path="openspec/ears.yaml",
    reason="invalid lexicon YAML",
  )
  assert_json(
    input_not_used, "{\"InputNotUsed\":{\"path\":\"openspec/ears.yaml\",\"reason\":\"invalid lexicon YAML\"}}",
  )
}

///|
test "resource view DTO distinguishes metadata-only derived field from equal caller assertion across round-trip" {
  let derived_only : @app.WireFact = {
    target: Whole,
    key: "bundle",
    value: "design",
    origins: [BuiltIn],
    asserted: [],
  }
  let derived_and_asserted : @app.WireFact = {
    target: Whole,
    key: "bundle",
    value: "design",
    origins: [BuiltIn],
    asserted: [BuiltIn],
  }
  let d1 : @app.WireFact = @json.from_json(
    @json.parse(@json.to_json(derived_only).stringify()),
  )
  let d2 : @app.WireFact = @json.from_json(
    @json.parse(@json.to_json(derived_and_asserted).stringify()),
  )
  assert_eq(d1, derived_only)
  assert_eq(d2, derived_and_asserted)
  // Under PolicyRoot trust (OfResource, BuiltIn, PolicyRoot):
  let policy_root_trusts = (o : @app.WireFactOrigin) => {
    match o {
      OfResource | BuiltIn | PolicyRoot => true
      BundleLayer(_) | CommandLine => false
    }
  }
  let asserted_values = (f : @app.WireFact) => {
    if f.asserted.iter().any(policy_root_trusts) {
      [f.value]
    } else {
      []
    }
  }
  assert_eq(asserted_values(d1), [])
  assert_eq(asserted_values(d2), ["design"])
}

///|
test "resource view DTO refuses invalid part keys, empty origins, invalid asserted origins, and unknown problem kinds" {
  // Invalid part key `0..1`
  assert_true(
    refuses(
      "{\"key\":\"0..1\",\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":0,\"end\":1}}}",
      (_ : @app.WirePart) => (),
    ),
  )
  // Empty origins list
  assert_true(
    refuses(
      "{\"target\":\"Whole\",\"key\":\"type\",\"value\":\"Guide\",\"origins\":[],\"asserted\":[]}",
      (_ : @app.WireFact) => (),
    ),
  )
  // Asserted origin not in origins
  assert_true(
    refuses(
      "{\"target\":\"Whole\",\"key\":\"bundle\",\"value\":\"design\",\"origins\":[\"BuiltIn\"],\"asserted\":[\"PolicyRoot\"]}",
      (_ : @app.WireFact) => (),
    ),
  )
  // Asserted list on non-Whole target
  assert_true(
    refuses(
      "{\"target\":{\"Part\":{\"key\":\"0\"}},\"key\":\"type\",\"value\":\"Purpose\",\"origins\":[\"BuiltIn\"],\"asserted\":[]}",
      (_ : @app.WireFact) => (),
    ),
  )
  // Unknown problem kind `Other`
  assert_true(
    refuses("{\"Other\":{\"reason\":\"bad\"}}", (_ : @app.WireViewProblem) => ()),
  )
  assert_true(refuses("\"Other\"", (_ : @app.WireViewProblem) => ()))
}

///|
test "read_scorecard command and request targets round-trip" {
  assert_true(@app.server_commands.contains("read_scorecard"))
  assert_eq(@app.read_scorecard.name(), "read_scorecard")
  let ws : @app.WorkspaceRef = {
    project: research_id(),
    workspace: main_ws_id(),
  }
  let targets : Array[@app.ScorecardTarget] = [
    Document(path="openspec/changes/add-status/proposal.md"),
    Item(item_id="urn:mc:intent:add-status-11111111"),
    Workspace,
  ]
  for t in targets {
    let req : @app.ReadScorecardRequest = { workspace: ws, target: t, }
    let raw = req.to_json().stringify()
    let decoded : @app.ReadScorecardRequest = @json.from_json(@json.parse(raw))
    assert_eq(decoded, req)
  }
  assert_eq(
    @app.ScorecardTarget::Workspace.to_json().stringify(),
    "\"Workspace\"",
  )
}

///|
test "scorecard outcome union encoding, smallest score 0.000001, and no-exponent check" {
  let d = (s : String) => @numerics.Decimal(s) catch { _ => panic() }
  let scored : @app.WireScoreOutcome = Scored(score=d("97.17"), grade=A)
  assert_eq(
    scored.to_json().stringify(),
    "{\"Scored\":{\"score\":\"97.17\",\"grade\":\"A\"}}",
  )
  let unscored : @app.WireScoreOutcome = Unscored
  assert_eq(unscored.to_json().stringify(), "\"Unscored\"")
  let smallest : @app.WireScoreOutcome = Scored(score=d("0.000001"), grade=F)
  let smallest_json = smallest.to_json().stringify()
  assert_eq(
    smallest_json, "{\"Scored\":{\"score\":\"0.000001\",\"grade\":\"F\"}}",
  )
  assert_false(
    smallest_json.contains("e") && smallest_json.contains("0.000001e"),
  )
  let decoded_smallest : @app.WireScoreOutcome = @json.from_json(
    @json.parse(smallest_json),
  )
  assert_eq(decoded_smallest, smallest)
  // Trailing zeros are tested numerically, not by spelling: "97.170" decodes to 97.17.
  let trailing : @app.WireScoreOutcome = @json.from_json(
    @json.parse("{\"Scored\":{\"score\":\"97.170\",\"grade\":\"A\"}}"),
  )
  assert_eq(trailing, scored)
  // Every encoded decimal value in 0..100 with <=6 decimal places has no exponent.
  for s in ["0", "0.000001", "0.0001", "0.125", "97.17", "99.999999", "100"] {
    let out = @app.WireScoreOutcome::Scored(score=d(s), grade=A)
      .to_json()
      .stringify()
    assert_true(out.contains("\"score\":\"\{s}\""))
    assert_false(out.contains("E") || out.contains("e-") || out.contains("e+"))
  }
}

///|
test "scorecard reply round-trip with entries, missing line, rule problem without rule, and rubric" {
  let d = (s : String) => @numerics.Decimal(s) catch { _ => panic() }
  let reply : @app.ScorecardReply = {
    target: Document(
      path="openspec/changes/add-status/specs/app/status/spec.md",
    ),
    fingerprint: Some("fnv1a64:0123456789abcdef"),
    outcome: Scored(score=d("97.17"), grade=A),
    lowest: Some({ label: "Requirement: Hide status", score: d("92"), }),
    scored_count: 3,
    error_findings: 2,
    entries: [
      {
        label: "Requirement: Show status",
        line: Some(5),
        outcome: Scored(score=d("100"), grade=A),
        findings: [],
      },
      {
        label: "Requirement: Hide status",
        line: Some(14),
        outcome: Scored(score=d("92"), grade=A),
        findings: [
          {
            rule: "openspec-requirement-no-scenario",
            severity: Error,
            points: d("8"),
            line: Some(14),
            message: "the requirement `Hide status` has no scenario",
            document_path: None,
          },
        ],
      },
      {
        label: "Scheme part without line",
        line: None,
        outcome: Scored(score=d("99.5"), grade=A),
        findings: [],
      },
    ],
    findings: [],
    container: Some({
      item_id: "urn:mc:intent:add-status-11111111",
      label: "add-status",
      outcome: Scored(score=d("95.54"), grade=A),
      member_count: 4,
      lowest_member_score: Some(d("85")),
    }),
    rule_problems: [
      {
        rule: None,
        subject: "rules/broken.rego",
        message: "syntax error on line 1",
        count: 1,
      },
    ],
    problems: ["bundle docs: weight change refused"],
    rubric: {
      digest: "fnv1a64:5d0c9a1b7e3f2a44",
      base: d("100"),
      bands: [
        { grade: A, min_score: d("90"), },
        { grade: B, min_score: d("80"), },
        { grade: C, min_score: d("70"), },
        { grade: D, min_score: d("60"), },
        { grade: F, min_score: d("0"), },
      ],
      formula: [
        {
          level: "Part",
          text: "100 minus the points of its findings, not below 0",
        },
      ],
      rules: [
        {
          rule: "openspec-requirement-no-scenario",
          weight: d("8"),
          default_weight: d("8"),
          source: "openspec",
          defined_in: "the configuration",
          weight_layer: None,
        },
      ],
    },
  }
  let raw = reply.to_json().stringify()
  let decoded : @app.ScorecardReply = @json.from_json(@json.parse(raw))
  assert_eq(decoded, reply)
  assert_eq(decoded.entries[2].line, None)
  assert_eq(decoded.rule_problems[0].rule, None)
}

///|
test "scorecard contracts refuse invalid decimals, 10000001 digits, and previous-release integer WorkspaceSdlc" {
  // Out of range: 120 and -1
  assert_true(
    refuses("{\"Scored\":{\"score\":\"120\",\"grade\":\"A\"}}", (
      _ : @app.WireScoreOutcome,
    ) => ()),
  )
  // Invalid wire grades outside A..F
  assert_true(
    refuses("{\"Scored\":{\"score\":\"97.17\",\"grade\":\"Z\"}}", (
      _ : @app.WireScoreOutcome,
    ) => ()),
  )
  assert_true(
    refuses("{\"grade\":\"\",\"min_score\":\"90\"}", (_ : @app.WireGradeBand) => {
      ()
    }),
  )
  assert_true(
    refuses("{\"Scored\":{\"score\":\"-1\",\"grade\":\"F\"}}", (
      _ : @app.WireScoreOutcome,
    ) => ()),
  )
  // Seven decimal places: 97.1234567
  assert_true(
    refuses("{\"Scored\":{\"score\":\"97.1234567\",\"grade\":\"A\"}}", (
      _ : @app.WireScoreOutcome,
    ) => ()),
  )
  // Too many digits: 10000001 digits `9`
  let huge = String::make(10_000_001, '9')
  assert_true(
    refuses("{\"Scored\":{\"score\":\"\{huge}\",\"grade\":\"A\"}}", (
      _ : @app.WireScoreOutcome,
    ) => ()),
  )
  // Points out of range or >6 decimal places
  assert_true(
    refuses(
      "{\"rule\":\"r\",\"severity\":\"Error\",\"points\":\"101\",\"message\":\"m\"}",
      (_ : @app.WireScoreFinding) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"rule\":\"r\",\"severity\":\"Error\",\"points\":\"0.1234567\",\"message\":\"m\"}",
      (_ : @app.WireScoreFinding) => (),
    ),
  )
  // Previous release WorkspaceSdlc with integer score 94 and no outcome
  let old_release_sdlc =
    #|{
    #|  "workspace": "urn:mc:ws:11111111",
    #|  "rollup_score": 94,
    #|  "rollup_grade": "A",
    #|  "workflow": {
    #|    "preset": "openspec-sdlc-v1",
    #|    "min_scorecard": 85,
    #|    "require_security_gate": false,
    #|    "source_origin": "default"
    #|  },
    #|  "evaluations": [
    #|    {
    #|      "item_id": "urn:mc:intent:a",
    #|      "slug": "a",
    #|      "stage": "implement",
    #|      "score": 94,
    #|      "grade": "A",
    #|      "gates_passed": true,
    #|      "gates": [],
    #|      "documents": []
    #|    }
    #|  ],
    #|  "policy_notes": []
    #|}
  assert_true(refuses(old_release_sdlc, (_ : @app.WorkspaceSdlc) => ()))
}

///|
fn rule_plan_dec(text : String) -> @numerics.Decimal {
  @numerics.Decimal(text) catch {
    _ => panic()
  }
}

///|
fn rule_plan_sample_finding(
  subject : @app.WireFindingSubject,
  line : Int32?,
  scope : @app.WireRuleScope,
  points : String,
) -> @app.WireRuleFinding {
  {
    subject,
    line,
    evaluated_in: scope,
    severity: Info,
    message: "sample finding",
    points: rule_plan_dec(points),
  }
}

///|
fn rule_plan_minimal_policy(
  key : String,
  bundles : ReadOnlyArray[@app.SourceId],
) -> @app.WirePolicy {
  {
    key,
    name: "rules/decisions.yaml",
    kind: RulePack,
    layer: PolicyRoot,
    declared_rule_count: 1,
    change_count: None,
    files: None,
    rules_can_have_weight: true,
    replaces_scoring: [],
    in_root_plan: true,
    in_bundle_plans: bundles,
    file: None,
  }
}

///|
fn rule_plan_minimal_rule(
  policy : String,
  finding_count : Int32,
  findings : ReadOnlyArray[@app.WireRuleFinding],
) -> @app.WirePlannedRule {
  {
    name: "requirement-scenario-limit",
    description: None,
    policy,
    defined_in: PolicyRoot,
    default_severity: Info,
    severity: Info,
    severity_layer: None,
    default_weight: rule_plan_dec("0.25"),
    weight: rule_plan_dec("0.5"),
    weight_layer: Some(PolicyRoot),
    state: Active,
    overridable: false,
    counted: TrustedBy(PolicyRoot),
    scope_history: [],
    selector_text: Some(
      "{ type: Requirements Specification, baseline: proposed, part: { type: Requirement } }",
    ),
    check_text: "parts: { of: { type: Scenario }, min: 0, max: 3 }",
    definition_kind: Some(YamlRulePack),
    steps: [],
    finding_count,
    findings,
  }
}

///|
test "read_rule_plan command registration and request scopes round-trip" {
  assert_eq(@app.read_rule_plan.name(), "read_rule_plan")
  assert_true(@app.server_commands.contains("read_rule_plan"))
  let _ : @proton_contract.Command[@app.ReadRulePlan, @app.WireRulePlanReply] = @app.read_rule_plan
  assert_eq(@app.read_rule_definition.name(), "read_rule_definition")
  assert_true(@app.server_commands.contains("read_rule_definition"))
  let _ : @proton_contract.Command[
    @app.ReadRuleDefinition,
    @app.WireRuleDefinitionReply,
  ] = @app.read_rule_definition

  let def_rule_req : @app.ReadRuleDefinition = {
    workspace: {
      project: @app.ProjectId::ProjectId("urn:mc:proj:acme-00000001"),
      workspace: @app.WorkspaceId::WorkspaceId("urn:mc:ws:main-00000001"),
    },
    target: @app.WireRuleDefinitionTarget::rule(
      policy="root:pack:rules/decisions.yaml",
      name="decision-needs-owner",
    ),
  }
  let def_rule_rt : @app.ReadRuleDefinition = @json.from_json(
    def_rule_req.to_json(),
  )
  assert_eq(def_rule_rt, def_rule_req)

  let def_gate_req : @app.ReadRuleDefinition = {
    workspace: def_rule_req.workspace,
    target: @app.WireRuleDefinitionTarget::gate(name="Scorecard Floor"),
  }
  let def_gate_rt : @app.ReadRuleDefinition = @json.from_json(
    def_gate_req.to_json(),
  )
  assert_eq(def_gate_rt, def_gate_req)

  // Smart constructor boundary checks for WireLineSpan, WirePolicyKey, and WireRuleTargetName.
  assert_true(
    (Ok(@app.WireLineSpan(start_line=0, end_line=1)) catch { e => Err(e) })
    is Err(NonPositiveStart(0)),
  )
  assert_true(
    (Ok(@app.WireLineSpan(start_line=5, end_line=4)) catch { e => Err(e) })
    is Err(EndBeforeStart(start=5, end=4)),
  )
  let single_line_span = @app.WireLineSpan(start_line=1, end_line=1)
  assert_eq(single_line_span.start_line(), 1)
  assert_eq(single_line_span.end_line(), 1)
  assert_true(
    (Ok(@app.WirePolicyKey("   ")) catch { e => Err(e) })
    is Err(BlankPolicyKey(_)),
  )
  assert_true(
    (Ok(@app.WirePolicyKey("root:pack:\nfoo")) catch { e => Err(e) })
    is Err(ControlCharInPolicyKey(_)),
  )
  assert_true(
    (Ok(@app.WireRuleTargetName("")) catch { e => Err(e) })
    is Err(BlankTargetName(_)),
  )
  assert_true(
    (Ok(@app.WireRuleTargetName("bad\u{0007}name")) catch { e => Err(e) })
    is Err(ControlCharInTargetName(_)),
  )

  let replies : Array[@app.WireRuleDefinitionReply] = [
    Source(
      kind=YamlRulePack,
      language=Yaml,
      source="- name: decision-needs-owner\n  severity: error",
      path=Some("rules/decisions.yaml"),
      span=Some(@app.WireLineSpan(start_line=8, end_line=11)),
      digest=Some("fnv1a64:0123456789abcdef"),
      note=None,
    ),
    Source(
      kind=BuiltInRego,
      language=Rego,
      source="default score_floor_ok := false",
      path=None,
      span=Some(@app.WireLineSpan(start_line=3, end_line=10)),
      digest=Some("fnv1a64:fedcba9876543210"),
      note=Some("Built-in mc.gates policy"),
    ),
    BuiltInEngine(
      policy="root:profile:openspec",
      name="openspec-requirement-no-shall",
      summary="Implemented in the built-in engine (profile openspec).",
    ),
    NotFound(reason="Rule not found."),
    Unavailable(path=Some("rules/huge.yaml"), reason="File exceeds limit."),
  ]
  for reply in replies {
    let rt : @app.WireRuleDefinitionReply = @json.from_json(reply.to_json())
    assert_eq(rt, reply)
  }

  // Blank target fields and inverted line spans are rejected on decode.
  let blank_target : Result[
    @app.WireRuleDefinitionTarget,
    @json.JsonDecodeError,
  ] = Ok(
    @json.from_json(
      Json::object({
        "Rule": Json::object({
          "policy": Json::string("  "),
          "name": Json::string("r"),
        }),
      }),
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(blank_target is Err(_))
  let bad_span : Result[@app.WireLineSpan, @json.JsonDecodeError] = Ok(
    @json.from_json(
      Json::object({
        "start_line": Json::number(10.0),
        "end_line": Json::number(5.0),
      }),
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_span is Err(_))

  let design_id = @app.SourceId::SourceId("urn:mc:src:design-3f9a12c0")
  assert_json(@app.WireRuleScope::PolicyRoot, "\"PolicyRoot\"")
  assert_json(
    @app.WireRuleScope::Bundle(source=design_id),
    "{\"Bundle\":{\"source\":\"urn:mc:src:design-3f9a12c0\"}}",
  )

  let ws : @app.WorkspaceRef = {
    project: research_id(),
    workspace: main_ws_id(),
  }
  for scope in [@app.WireRuleScope::PolicyRoot, Bundle(source=design_id)] {
    let req : @app.ReadRulePlan = { workspace: ws, scope, }
    let text = req.to_json().stringify()
    let decoded : @app.ReadRulePlan = @json.from_json(@json.parse(text))
    assert_eq(decoded, req)
  }
}

///|
test "rule plan reply round-trip covers every union case, partial tests, TooLarge, and Unreadable" {
  let design_id = @app.SourceId::SourceId("urn:mc:src:design-3f9a12c0")
  let ops_id = @app.SourceId::SourceId("urn:mc:src:ops-99887766")

  let policies : ReadOnlyArray[@app.WirePolicy] = [
    {
      key: "root:config",
      name: "mission-control.toml",
      kind: Configuration,
      layer: PolicyRoot,
      declared_rule_count: 0,
      change_count: Some(4),
      files: Some(["mission-control.toml", "mission-control.yaml"]),
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_id, ops_id],
      file: None,
    },
    {
      key: "root:profile:openspec",
      name: "openspec",
      kind: Profile,
      layer: PolicyRoot,
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_id],
      file: None,
    },
    {
      key: "root:builtin:advisory",
      name: "advisory",
      kind: BuiltInRuleSet,
      layer: PolicyRoot,
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_id, ops_id],
      file: None,
    },
    {
      key: "root:merge",
      name: "merge",
      kind: MergeRules,
      layer: PolicyRoot,
      declared_rule_count: 4,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_id, ops_id],
      file: None,
    },
    {
      key: "root:rules/decisions.yaml",
      name: "rules/decisions.yaml",
      kind: RulePack,
      layer: PolicyRoot,
      declared_rule_count: 2,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_id],
      file: Some(
        Read(
          check=Passed,
          tests=Ran(
            passed=1,
            failed=0,
            skipped=0,
            errors=0,
            not_run=Some({ count: 1, reason: LimitReached, }),
          ),
          digest="fnv1a64:0123456789abcdef",
        ),
      ),
    },
    {
      key: "root:policies/review.rego",
      name: "policies/review.rego",
      kind: RegoPolicy,
      layer: PolicyRoot,
      declared_rule_count: 1,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [design_id],
      file: Some(
        Read(
          check=Failed(line=12, message="parse error"),
          tests=NotRun(CheckFailed),
          digest="fnv1a64:fedcba9876543210",
        ),
      ),
    },
    {
      key: "bundle:urn:mc:src:design-3f9a12c0:settings",
      name: "design/index.md",
      kind: BundleSettings,
      layer: BundleLayer(label="design"),
      declared_rule_count: 0,
      change_count: Some(1),
      files: Some(["design/index.md"]),
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: false,
      in_bundle_plans: [design_id],
      file: None,
    },
    {
      key: "bundle:urn:mc:src:design-3f9a12c0:rules/team-design.yaml",
      name: "rules/team-design.yaml",
      kind: RulePack,
      layer: BundleLayer(label="design"),
      declared_rule_count: 3,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [
        { rule: "decision-needs-owner", weight: rule_plan_dec("5"), },
      ],
      in_root_plan: false,
      in_bundle_plans: [design_id],
      file: Some(
        Read(
          check=Passed,
          tests=Ran(passed=2, failed=1, skipped=1, errors=0, not_run=None),
          digest="fnv1a64:1122334455667788",
        ),
      ),
    },
    {
      key: "root:rules/huge.yaml",
      name: "rules/huge.yaml",
      kind: RulePack,
      layer: PolicyRoot,
      declared_rule_count: 0,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [],
      file: Some(
        TooLarge(
          path="rules/huge.yaml",
          size_bytes=262145L,
          limit_bytes=262144L,
        ),
      ),
    },
    {
      key: "root:rules/missing.yaml",
      name: "rules/missing.yaml",
      kind: RulePack,
      layer: PolicyRoot,
      declared_rule_count: 0,
      change_count: None,
      files: None,
      rules_can_have_weight: true,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [],
      file: Some(
        Unreadable(path="rules/missing.yaml", reason="file does not exist"),
      ),
    },
    {
      key: "root:gates",
      name: "mc.gates",
      kind: GatePolicy,
      layer: PolicyRoot,
      declared_rule_count: 0,
      change_count: None,
      files: None,
      rules_can_have_weight: false,
      replaces_scoring: [],
      in_root_plan: true,
      in_bundle_plans: [],
      file: None,
    },
  ]

  let rules : ReadOnlyArray[@app.WirePlannedRule] = [
    {
      name: "openspec-requirement-no-shall",
      description: Some("Every requirement must use SHALL."),
      policy: "root:profile:openspec",
      defined_in: PolicyRoot,
      default_severity: Error,
      severity: Error,
      severity_layer: None,
      default_weight: rule_plan_dec("12"),
      weight: rule_plan_dec("12"),
      weight_layer: None,
      state: Active,
      overridable: false,
      counted: TrustedBy(PolicyRoot),
      scope_history: [],
      selector_text: None,
      check_text: "Check in the code of the profile openspec",
      definition_kind: None,
      steps: [
        { layer: PolicyRoot, changes: [], },
        {
          layer: BundleLayer(label="design"),
          changes: [
            {
              change: ReplacedBy(rule="design-requirement-wording"),
              source: RuleDefinition(source="rules/team-design.yaml"),
              result: Refused(NotOverridable),
            },
          ],
        },
      ],
      finding_count: 2,
      findings: [
        rule_plan_sample_finding(
          Document(path="openspec/specs/app/rules/spec.md"),
          None,
          PolicyRoot,
          "12",
        ),
        rule_plan_sample_finding(
          PolicyFile(path="rules/team-design.yaml"),
          Some(3),
          Bundle(source=design_id),
          "0",
        ),
      ],
    },
    {
      name: "requirement-scenario-limit",
      description: Some("A requirement has more than three scenarios."),
      policy: "root:rules/decisions.yaml",
      defined_in: PolicyRoot,
      default_severity: Info,
      severity: Info,
      severity_layer: None,
      default_weight: rule_plan_dec("0.25"),
      weight: rule_plan_dec("0.5"),
      weight_layer: Some(PolicyRoot),
      state: Replaced(by="design-requirement-limit"),
      overridable: true,
      counted: EachFact,
      scope_history: [],
      selector_text: Some(
        "{ type: Requirements Specification, baseline: proposed, part: { type: Requirement } }",
      ),
      check_text: "parts: { of: { type: Scenario }, min: 0, max: 3 }",
      definition_kind: Some(YamlRulePack),
      steps: [
        {
          layer: PolicyRoot,
          changes: [
            {
              change: SetWeight(weight=rule_plan_dec("0.5")),
              source: Setting(file="mission-control.toml", key="kb.weight"),
              result: Applied,
            },
            {
              change: MarkOverridable,
              source: Default(source="advisory"),
              result: Applied,
            },
            {
              change: PermitLowerFacts,
              source: RuleDefinition(source="rules/decisions.yaml"),
              result: Applied,
            },
          ],
        },
      ],
      finding_count: 0,
      findings: [],
    },
    {
      name: "frontmatter-unknown-key",
      description: None,
      policy: "root:builtin:advisory",
      defined_in: PolicyRoot,
      default_severity: Warning,
      severity: Error,
      severity_layer: Some(PolicyRoot),
      default_weight: rule_plan_dec("0"),
      weight: rule_plan_dec("0"),
      weight_layer: None,
      state: TurnedOff(by=PolicyRoot),
      overridable: true,
      counted: TrustedBy(BundleLayer(label="design")),
      scope_history: [],
      selector_text: None,
      check_text: "Check in the code of advisory",
      definition_kind: None,
      steps: [
        {
          layer: PolicyRoot,
          changes: [
            {
              change: SetSeverity(severity=Error),
              source: CommandLineOption(option="--severity"),
              result: Applied,
            },
            {
              change: TurnOff,
              source: Setting(file="mission-control.toml", key="kb.disable"),
              result: Applied,
            },
          ],
        },
      ],
      finding_count: 0,
      findings: [],
    },
    {
      name: "rego-classifier-failed",
      description: None,
      policy: "root:merge",
      defined_in: PolicyRoot,
      default_severity: Error,
      severity: Error,
      severity_layer: None,
      default_weight: rule_plan_dec("0"),
      weight: rule_plan_dec("0"),
      weight_layer: None,
      state: Active,
      overridable: false,
      counted: ClassifierProblems,
      scope_history: [],
      selector_text: None,
      check_text: "Check in the code of merge",
      definition_kind: None,
      steps: [
        {
          layer: PolicyRoot,
          changes: [
            {
              change: SetWeight(weight=rule_plan_dec("5")),
              source: Setting(file="mission-control.toml", key="kb.weight"),
              result: Refused(MergeRuleTakesNoPoints),
            },
          ],
        },
      ],
      finding_count: 0,
      findings: [],
    },
    {
      name: "rule-override-refused",
      description: None,
      policy: "root:merge",
      defined_in: PolicyRoot,
      default_severity: Warning,
      severity: Warning,
      severity_layer: None,
      default_weight: rule_plan_dec("0"),
      weight: rule_plan_dec("0"),
      weight_layer: None,
      state: Active,
      overridable: false,
      counted: MergeDecisions,
      scope_history: [],
      selector_text: None,
      check_text: "Check in the code of merge",
      definition_kind: None,
      steps: [],
      finding_count: 0,
      findings: [],
    },
  ]

  let plan : @app.WorkspaceRulePlan = {
    scope: Bundle(source=design_id),
    bundles: [
      {
        source: design_id,
        location: "design",
        label: "design",
        has_layer: true,
      },
      { source: ops_id, location: "ops", label: "ops", has_layer: false, },
    ],
    policies,
    rules,
    gates: {
      digest: "fnv1a64:abcdef0123456789",
      gates: [
        {
          name: "Error Findings",
          description: "No error findings on live items.",
          in_allow: true,
          failing: Evaluated(["urn:mc:intent:add-status-11111111"]),
        },
        {
          name: "Scorecard Floor",
          description: "Every item meets the score floor.",
          in_allow: false,
          failing: Unavailable(reason="item evaluation failed"),
        },
      ],
    },
    problems: [
      Setting(
        path="mission-control.toml",
        key="kb.severity.link-broken",
        message="invalid severity loud",
      ),
      File(path="rules/missing.yaml", reason="file does not exist"),
      DuplicateDefinition(
        rule="decision-needs-owner",
        source="rules/dup.yaml",
        layer=BundleLayer(label="design"),
      ),
      UnknownRule(
        rule="no-such-rule",
        source=Setting(file="mission-control.toml", key="kb.disable"),
        layer=PolicyRoot,
      ),
      Merge(
        rule="rule-override-refused",
        message="replacement of openspec-requirement-no-shall refused",
      ),
    ],
    completeness: Incomplete(omitted=[
      Tests(["root:rules/decisions.yaml"]),
      Findings,
    ]),
  }

  let reply : @app.WireRulePlanReply = Plan(plan)
  let raw = reply.to_json().stringify()
  let decoded : @app.WireRulePlanReply = @json.from_json(@json.parse(raw))
  assert_eq(decoded, reply)

  // Verify partial test suite counts on decoded policy.
  match decoded {
    Plan(p) => {
      assert_eq(
        p.policies[4].file,
        Some(
          Read(
            check=Passed,
            tests=Ran(
              passed=1,
              failed=0,
              skipped=0,
              errors=0,
              not_run=Some({ count: 1, reason: LimitReached, }),
            ),
            digest="fnv1a64:0123456789abcdef",
          ),
        ),
      )
      // Policy that is too large has path, size, limit and no check/tests/digest.
      assert_eq(
        p.policies[8].file,
        Some(
          TooLarge(
            path="rules/huge.yaml",
            size_bytes=262145L,
            limit_bytes=262144L,
          ),
        ),
      )
      // Policy that is unreadable has path and reason and no check/tests/digest.
      assert_eq(
        p.policies[9].file,
        Some(
          Unreadable(path="rules/missing.yaml", reason="file does not exist"),
        ),
      )
    }
    TooLarge(..) => fail("expected Plan reply")
  }

  // Verify TooLarge policy omits check/tests/digest and handles > Int32::max_value sizes cleanly.
  let huge_file : @app.WirePolicyFile = TooLarge(
    path="rules/huge.yaml",
    size_bytes=5_368_709_120L,
    limit_bytes=262144L,
  )
  let huge_file_json = huge_file.to_json().stringify()
  assert_false(huge_file_json.contains("\"check\""))
  assert_false(huge_file_json.contains("\"tests\""))
  assert_false(huge_file_json.contains("\"digest\""))
  let decoded_huge_file : @app.WirePolicyFile = @json.from_json(
    @json.parse(huge_file_json),
  )
  assert_eq(decoded_huge_file, huge_file)

  // Verify Unreadable policy omits check/tests/digest.
  let unreadable_file : @app.WirePolicyFile = Unreadable(
    path="rules/missing.yaml",
    reason="permission denied",
  )
  let unreadable_json = unreadable_file.to_json().stringify()
  assert_false(unreadable_json.contains("\"check\""))
  assert_false(unreadable_json.contains("\"tests\""))
  assert_false(unreadable_json.contains("\"digest\""))
  let decoded_unreadable : @app.WirePolicyFile = @json.from_json(
    @json.parse(unreadable_json),
  )
  assert_eq(decoded_unreadable, unreadable_file)

  // Verify remaining WirePolicyTests cases round-trip with exact union encoding.
  assert_json(@app.WirePolicyTests::NoTests, "\"NoTests\"")
  assert_json(
    @app.WirePolicyTests::Ran(
      passed=3,
      failed=0,
      skipped=0,
      errors=0,
      not_run=None,
    ),
    "{\"Ran\":{\"passed\":3,\"failed\":0,\"skipped\":0,\"errors\":0}}",
  )
  assert_json(
    @app.WirePolicyTests::SuiteError(message="compile failed"),
    "{\"SuiteError\":{\"message\":\"compile failed\"}}",
  )
  assert_json(
    @app.WirePolicyTests::NotRun(CheckFailed),
    "{\"NotRun\":\"CheckFailed\"}",
  )
  assert_json(
    @app.WirePolicyTests::NotRun(InputUnavailable),
    "{\"NotRun\":\"InputUnavailable\"}",
  )
  assert_json(
    @app.WirePolicyTests::NotRun(LimitReached),
    "{\"NotRun\":\"LimitReached\"}",
  )

  // Verify Plan that is too large on the wire round-trips.
  let too_large : @app.WireRulePlanReply = TooLarge(
    limit_bytes=8388608L,
    size_bytes=9300000L,
    policies=40,
    rules=40,
  )
  let too_large_raw = too_large.to_json().stringify()
  let decoded_too_large : @app.WireRulePlanReply = @json.from_json(
    @json.parse(too_large_raw),
  )
  assert_eq(decoded_too_large, too_large)
  assert_json(@app.WireCompleteness::Complete, "\"Complete\"")
}

///|
test "rule plan values on the wire: weights, steps, refusal reasons, and self-replacement" {
  // Weight as text: default_weight "0.25", weight "0.5"
  let rule = rule_plan_minimal_rule("root:rules/decisions.yaml", 0, [])
  let rule_json = rule.to_json().stringify()
  assert_true(rule_json.contains("\"default_weight\":\"0.25\""))
  assert_true(rule_json.contains("\"weight\":\"0.5\""))
  assert_false(rule_json.contains("\"description\""))
  assert_false(rule_json.contains("\"severity_layer\""))

  // Refused change on the wire: bundle layer design + NotOverridable
  let refused_step : @app.WireLayerStep = {
    layer: BundleLayer(label="design"),
    changes: [
      {
        change: SetSeverity(severity=Warning),
        source: Setting(file="design/index.md", key="kb.severity"),
        result: Refused(NotOverridable),
      },
    ],
  }
  let refused_json = refused_step.to_json().stringify()
  assert_true(
    refused_json.contains("\"layer\":{\"BundleLayer\":{\"label\":\"design\"}}"),
  )
  assert_true(
    refused_json.contains("\"result\":{\"Refused\":\"NotOverridable\"}"),
  )
  let decoded_refused : @app.WireLayerStep = @json.from_json(
    @json.parse(refused_json),
  )
  assert_eq(decoded_refused, refused_step)

  // Rule that names itself on the wire: NotApplied(TargetIsSelf)
  let self_step : @app.WireLayerStep = {
    layer: PolicyRoot,
    changes: [
      {
        change: Replaces(rule="self-check"),
        source: RuleDefinition(source="rules/self.yaml"),
        result: NotApplied(TargetIsSelf),
      },
    ],
  }
  let self_json = self_step.to_json().stringify()
  assert_true(
    self_json.contains("\"result\":{\"NotApplied\":\"TargetIsSelf\"}"),
  )
  let decoded_self : @app.WireLayerStep = @json.from_json(
    @json.parse(self_json),
  )
  assert_eq(decoded_self, self_step)

  // Every WireRefusalReason and WireNotAppliedReason round-trips cleanly.
  for
    pair in [
      (@app.WireChangeResult::Applied, "\"Applied\""),
      (Refused(NotOverridable), "{\"Refused\":\"NotOverridable\"}"),
      (Refused(RuleOfTheMerge), "{\"Refused\":\"RuleOfTheMerge\"}"),
      (Refused(NoWeightAtRoot), "{\"Refused\":\"NoWeightAtRoot\"}"),
      (
        Refused(MergeRuleTakesNoPoints),
        "{\"Refused\":\"MergeRuleTakesNoPoints\"}",
      ),
      (NotApplied(TargetAbsent), "{\"NotApplied\":\"TargetAbsent\"}"),
      (NotApplied(TargetIsSelf), "{\"NotApplied\":\"TargetIsSelf\"}"),
      (NotApplied(TargetLater), "{\"NotApplied\":\"TargetLater\"}"),
      (NotApplied(TargetNotActive), "{\"NotApplied\":\"TargetNotActive\"}"),
      (NotApplied(RuleNotActive), "{\"NotApplied\":\"RuleNotActive\"}"),
    ] {
    let (res, expected) = pair
    assert_json(res, expected)
  }

  // Weight out of range ("120", "-1", >6 decimal places, JSON number) refused on decode.
  let bad_weight_rule_120 = rule_json.replace(
    old="\"weight\":\"0.5\"",
    new="\"weight\":\"120\"",
  )
  assert_true(refuses(bad_weight_rule_120, (_ : @app.WirePlannedRule) => ()))
  let bad_weight_rule_neg = rule_json.replace(
    old="\"weight\":\"0.5\"",
    new="\"weight\":\"-1\"",
  )
  assert_true(refuses(bad_weight_rule_neg, (_ : @app.WirePlannedRule) => ()))
  let bad_weight_rule_7dp = rule_json.replace(
    old="\"weight\":\"0.5\"",
    new="\"weight\":\"0.1234567\"",
  )
  assert_true(refuses(bad_weight_rule_7dp, (_ : @app.WirePlannedRule) => ()))
  let bad_weight_rule_num = rule_json.replace(
    old="\"weight\":\"0.5\"",
    new="\"weight\":0.5",
  )
  assert_true(refuses(bad_weight_rule_num, (_ : @app.WirePlannedRule) => ()))
  assert_true(
    refuses("{\"SetWeight\":{\"weight\":\"120\"}}", (_ : @app.WireRuleChange) => {
      ()
    }),
  )
  assert_true(
    refuses("{\"rule\":\"x\",\"weight\":\"101\"}", (
      _ : @app.WireReplacedScoring,
    ) => ()),
  )

  // Step that is not known ("Rename") refused on decode.
  assert_true(refuses("\"Rename\"", (_ : @app.WireRuleChange) => ()))
  assert_true(refuses("{\"Rename\":{}}", (_ : @app.WireRuleChange) => ()))
  assert_true(
    refuses(
      "{\"change\":\"Rename\",\"source\":{\"Default\":{\"source\":\"a\"}},\"result\":\"Applied\"}",
      (_ : @app.WireStepChange) => (),
    ),
  )

  // Unknown severity, state, layer, policy kind, subject, scope, negative finding_count refused.
  assert_true(refuses("\"Fatal\"", (_ : @app.WireRuleSeverity) => ()))
  assert_true(refuses("\"Disabled\"", (_ : @app.WireRuleState) => ()))
  assert_true(refuses("\"UserLayer\"", (_ : @app.WireRuleLayer) => ()))
  assert_true(
    refuses("{\"BundleLayer\":{\"label\":\"   \"}}", (_ : @app.WireRuleLayer) => {
      ()
    }),
  )
  assert_true(refuses("\"UnknownKind\"", (_ : @app.WirePolicyKind) => ()))
  assert_true(
    refuses("{\"OtherThing\":{\"path\":\"x\"}}", (_ : @app.WireFindingSubject) => {
      ()
    }),
  )
  assert_true(refuses("\"Global\"", (_ : @app.WireRuleScope) => ()))
  assert_true(
    refuses("{\"Incomplete\":{\"omitted\":[]}}", (_ : @app.WireCompleteness) => {
      ()
    }),
  )

  let neg_findings_rule = rule_json.replace(
    old="\"finding_count\":0",
    new="\"finding_count\":-1",
  )
  assert_true(refuses(neg_findings_rule, (_ : @app.WirePlannedRule) => ()))
  assert_true(
    refuses(
      "{\"TooLarge\":{\"limit_bytes\":\"-1\",\"size_bytes\":\"10\",\"policies\":1,\"rules\":1}}",
      (_ : @app.WireRulePlanReply) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"TooLarge\":{\"limit_bytes\":\"10\",\"size_bytes\":\"10\",\"policies\":-1,\"rules\":1}}",
      (_ : @app.WireRulePlanReply) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"Ran\":{\"passed\":-1,\"failed\":0,\"skipped\":0,\"errors\":0}}",
      (_ : @app.WirePolicyTests) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"TooLarge\":{\"path\":\"x\",\"size_bytes\":\"-1\",\"limit_bytes\":\"262144\"}}",
      (_ : @app.WirePolicyFile) => (),
    ),
  )
  assert_true(
    refuses("{\"Failed\":{\"line\":-1,\"message\":\"bad\"}}", (
      _ : @app.WirePolicyCheck,
    ) => ()),
  )
  assert_true(
    refuses(
      "{\"TooLarge\":{\"limit_bytes\":\"10\",\"size_bytes\":\"-1\",\"policies\":1,\"rules\":1}}",
      (_ : @app.WireRulePlanReply) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"TooLarge\":{\"limit_bytes\":\"10\",\"size_bytes\":\"10\",\"policies\":1,\"rules\":-1}}",
      (_ : @app.WireRulePlanReply) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"TooLarge\":{\"path\":\"x\",\"size_bytes\":\"10\",\"limit_bytes\":\"-1\"}}",
      (_ : @app.WirePolicyFile) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"Ran\":{\"passed\":0,\"failed\":-1,\"skipped\":0,\"errors\":0}}",
      (_ : @app.WirePolicyTests) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"Ran\":{\"passed\":0,\"failed\":0,\"skipped\":-1,\"errors\":0}}",
      (_ : @app.WirePolicyTests) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"Ran\":{\"passed\":0,\"failed\":0,\"skipped\":0,\"errors\":-1}}",
      (_ : @app.WirePolicyTests) => (),
    ),
  )
  assert_true(
    refuses("{\"count\":-1,\"reason\":\"LimitReached\"}", (
      _ : @app.WireTestsNotRun,
    ) => ()),
  )
  let base_policy_json = rule_plan_minimal_policy("root:rules/a.yaml", [])
    .to_json()
    .stringify()
  assert_true(
    refuses(
      base_policy_json.replace(
        old="\"declared_rule_count\":1",
        new="\"declared_rule_count\":-1",
      ),
      (_ : @app.WirePolicy) => (),
    ),
  )
  let cfg_policy_json = @app.WirePolicy::{
      ..rule_plan_minimal_policy("root:config", []),
      kind: Configuration,
      change_count: Some(1),
    }
    .to_json()
    .stringify()
  assert_true(
    refuses(
      cfg_policy_json.replace(
        old="\"change_count\":1",
        new="\"change_count\":-1",
      ),
      (_ : @app.WirePolicy) => (),
    ),
  )
  assert_true(
    refuses(
      "{\"subject\":{\"Document\":{\"path\":\"a.md\"}},\"line\":-1,\"evaluated_in\":\"PolicyRoot\",\"severity\":\"Error\",\"message\":\"m\",\"points\":\"1\"}",
      (_ : @app.WireRuleFinding) => (),
    ),
  )
}

///|
test "rule plan references and finding count invariants on decode" {
  let design_id = @app.SourceId::SourceId("urn:mc:src:design-3f9a12c0")
  let old_id = @app.SourceId::SourceId("urn:mc:src:old-00000001")
  let empty_gates : @app.WireGatePolicy = {
    digest: "fnv1a64:0000000000000000",
    gates: [],
  }
  let mk_findings = (count : Int32) => {
    let arr : Array[@app.WireRuleFinding] = []
    for i in 0..<count {
      arr.push(
        rule_plan_sample_finding(
          Document(path="docs/doc-\{i}.md"),
          Some(i + 1),
          PolicyRoot,
          "0.5",
        ),
      )
    }
    ReadOnlyArray::from_array(arr)
  }

  let mk_plan = (
    bundles : ReadOnlyArray[@app.WireRuleBundle],
    policies : ReadOnlyArray[@app.WirePolicy],
    rules : ReadOnlyArray[@app.WirePlannedRule],
    completeness : @app.WireCompleteness,
  ) => {
    let plan : @app.WorkspaceRulePlan = {
      scope: PolicyRoot,
      bundles,
      policies,
      rules,
      gates: empty_gates,
      problems: [],
      completeness,
    }
    plan
  }

  // Finding counts 0, 50, and 51 with 0, 50, and 50 findings decode when
  // Complete and when only Tests are omitted.
  let policy = rule_plan_minimal_policy("root:rules/decisions.yaml", [])
  for
    completeness in [
      @app.WireCompleteness::Complete,
      Incomplete(omitted=[Tests(["root:rules/decisions.yaml"])]),
    ] {
    for pair in [(0, 0), (50, 50), (51, 50)] {
      let (count, len) = pair
      let plan = mk_plan(
        [],
        [policy],
        [
          rule_plan_minimal_rule(
            "root:rules/decisions.yaml",
            count,
            mk_findings(len),
          ),
        ],
        completeness,
      )
      let decoded : @app.WorkspaceRulePlan = @json.from_json(
        @json.parse(plan.to_json().stringify()),
      )
      assert_eq(decoded, plan)
    }
  }

  // Policy key that is not in the reply is refused.
  let bad_policy_ref = mk_plan(
    [],
    [policy],
    [rule_plan_minimal_rule("root:rules/other.yaml", 0, [])],
    Complete,
  )
  assert_true(
    refuses(bad_policy_ref.to_json().stringify(), (_ : @app.WorkspaceRulePlan) => {
      ()
    }),
  )

  // Duplicate policy keys are refused.
  let dup_policy = mk_plan([], [policy, policy], [], Complete)
  assert_true(
    refuses(dup_policy.to_json().stringify(), (_ : @app.WorkspaceRulePlan) => ()),
  )

  // Finding count 0 with 1 finding is refused (even when Findings omitted).
  let too_many_findings = mk_plan(
    [],
    [policy],
    [rule_plan_minimal_rule("root:rules/decisions.yaml", 0, mk_findings(1))],
    Complete,
  )
  assert_true(
    refuses(too_many_findings.to_json().stringify(), (
      _ : @app.WorkspaceRulePlan,
    ) => ()),
  )
  let too_many_omitted = mk_plan(
    [],
    [policy],
    [rule_plan_minimal_rule("root:rules/decisions.yaml", 0, mk_findings(1))],
    Incomplete(omitted=[Findings]),
  )
  assert_true(
    refuses(too_many_omitted.to_json().stringify(), (_ : @app.WorkspaceRulePlan) => {
      ()
    }),
  )

  // Findings that are missing when only Tests are omitted (count 51, 49 findings) -> refused.
  let missing_findings = mk_plan(
    [],
    [policy],
    [rule_plan_minimal_rule("root:rules/decisions.yaml", 51, mk_findings(49))],
    Incomplete(omitted=[Tests(["root:rules/decisions.yaml"])]),
  )
  assert_true(
    refuses(missing_findings.to_json().stringify(), (_ : @app.WorkspaceRulePlan) => {
      ()
    }),
  )

  // Findings that the size limit omits (count 51, 49 findings, Findings omitted) -> decodes.
  let omitted_findings = mk_plan(
    [],
    [policy],
    [rule_plan_minimal_rule("root:rules/decisions.yaml", 51, mk_findings(49))],
    Incomplete(omitted=[Findings]),
  )
  let decoded_omitted : @app.WorkspaceRulePlan = @json.from_json(
    @json.parse(omitted_findings.to_json().stringify()),
  )
  assert_eq(decoded_omitted, omitted_findings)

  // Findings exceeding cap 50 (count 51, 51 findings) even with Findings omitted -> refused.
  let over_cap = mk_plan(
    [],
    [policy],
    [rule_plan_minimal_rule("root:rules/decisions.yaml", 51, mk_findings(51))],
    Incomplete(omitted=[Findings]),
  )
  assert_true(
    refuses(over_cap.to_json().stringify(), (_ : @app.WorkspaceRulePlan) => ()),
  )

  // Bundle of a policy that is not in bundles -> refused.
  let bad_bundle_policy : @app.WirePolicy = {
    ..rule_plan_minimal_policy("root:builtin:okf-v0.2", [old_id]),
    name: "okf-v0.2",
    kind: BuiltInRuleSet,
    in_root_plan: false,
  }
  let bad_bundle_plan = mk_plan(
    [
      {
        source: design_id,
        location: "design",
        label: "design",
        has_layer: true,
      },
    ],
    [bad_bundle_policy],
    [],
    Complete,
  )
  assert_true(
    refuses(bad_bundle_plan.to_json().stringify(), (_ : @app.WorkspaceRulePlan) => {
      ()
    }),
  )
}

///|
test "rule finding subjects and optional lines round-trip on the wire" {
  let design_id = @app.SourceId::SourceId("urn:mc:src:design-3f9a12c0")
  let doc_finding : @app.WireRuleFinding = {
    subject: Document(path="docs/guide.md"),
    line: None,
    evaluated_in: PolicyRoot,
    severity: Warning,
    message: "missing frontmatter",
    points: rule_plan_dec("2"),
  }
  let pack_finding : @app.WireRuleFinding = {
    subject: PolicyFile(path="rules/team-design.yaml"),
    line: Some(3),
    evaluated_in: Bundle(source=design_id),
    severity: Error,
    message: "invalid selector",
    points: rule_plan_dec("0"),
  }
  let config_finding : @app.WireRuleFinding = {
    subject: Configuration(path="mission-control.toml"),
    line: None,
    evaluated_in: PolicyRoot,
    severity: Error,
    message: "unknown key",
    points: rule_plan_dec("0"),
  }
  let other_finding : @app.WireRuleFinding = {
    subject: Other(label="workspace"),
    line: Some(1),
    evaluated_in: PolicyRoot,
    severity: Info,
    message: "note",
    points: rule_plan_dec("0.25"),
  }

  let doc_json = doc_finding.to_json().stringify()
  assert_false(doc_json.contains("\"line\""))
  assert_true(doc_json.contains("\"Document\":{\"path\":\"docs/guide.md\"}"))

  let pack_json = pack_finding.to_json().stringify()
  assert_true(pack_json.contains("\"line\":3"))
  assert_true(
    pack_json.contains("\"PolicyFile\":{\"path\":\"rules/team-design.yaml\"}"),
  )

  let config_json = config_finding.to_json().stringify()
  assert_false(config_json.contains("\"line\""))
  assert_true(
    config_json.contains(
      "\"Configuration\":{\"path\":\"mission-control.toml\"}",
    ),
  )

  let other_json = other_finding.to_json().stringify()
  assert_true(other_json.contains("\"line\":1"))
  assert_true(other_json.contains("\"Other\":{\"label\":\"workspace\"}"))

  let findings : Array[@app.WireRuleFinding] = [
    doc_finding, pack_finding, config_finding, other_finding,
  ]
  let decoded : Array[@app.WireRuleFinding] = @json.from_json(
    @json.parse(@json.to_json(findings).stringify()),
  )
  assert_eq(decoded, findings)
  assert_eq(decoded[0].line, None)
  assert_eq(decoded[1].line, Some(3))
  assert_eq(decoded[2].line, None)
  assert_eq(decoded[3].line, Some(1))

  // Out-of-range finding points refused on decode.
  let bad_points = doc_json.replace(
    old="\"points\":\"2\"",
    new="\"points\":\"120\"",
  )
  assert_true(refuses(bad_points, (_ : @app.WireRuleFinding) => ()))
}

///|
test "read_rule_plan wire hardening: strict decimals, 1-based lines, TooLarge string sizes, and cross-references" {
  // Exact JSON string encoding for Int64 byte sizes in TooLarge variants.
  let too_large_reply : @app.WireRulePlanReply = TooLarge(
    limit_bytes=8388608L,
    size_bytes=9300000L,
    policies=40,
    rules=40,
  )
  let tl_json = too_large_reply.to_json().stringify()
  assert_true(tl_json.contains("\"limit_bytes\":\"8388608\""))
  assert_true(tl_json.contains("\"size_bytes\":\"9300000\""))
  let too_large_file : @app.WirePolicyFile = TooLarge(
    path="rules/huge.yaml",
    size_bytes=262145L,
    limit_bytes=262144L,
  )
  let tlf_json = too_large_file.to_json().stringify()
  assert_true(tlf_json.contains("\"size_bytes\":\"262145\""))
  assert_true(tlf_json.contains("\"limit_bytes\":\"262144\""))

  // Reject 0 for 1-based line numbers and not_run.count.
  assert_true(
    refuses("{\"Failed\":{\"line\":0,\"message\":\"bad\"}}", (
      _ : @app.WirePolicyCheck,
    ) => ()),
  )
  assert_true(
    refuses("{\"count\":0,\"reason\":\"LimitReached\"}", (
      _ : @app.WireTestsNotRun,
    ) => ()),
  )
  let finding_zero_line =
    #|{"subject":{"PolicyFile":{"path":"rules/a.yaml"}},"line":0,"evaluated_in":"PolicyRoot","severity":"Error","message":"bad","points":"0"}
  assert_true(refuses(finding_zero_line, (_ : @app.WireRuleFinding) => ()))

  // Reject non-plain decimal forms (exponent, sign, leading zeros, >6 fractional digits).
  for bad_dec in ["5e1", "+5", "-0", "005", "1.5000000"] {
    let raw = "{\"subject\":{\"Document\":{\"path\":\"a.md\"}},\"evaluated_in\":\"PolicyRoot\",\"severity\":\"Error\",\"message\":\"m\",\"points\":\"\{bad_dec}\"}"
    assert_true(refuses(raw, (_ : @app.WireRuleFinding) => ()))
  }

  // Reject empty omitted Tests list.
  assert_true(refuses("{\"Tests\":[]}", (_ : @app.WireOmittedWork) => ()))

  // Reject unknown Tests key, duplicate bundle ID, unknown scope bundle ID, unknown evaluated_in bundle ID, and blank policy key.
  let b1 = @app.SourceId::SourceId("urn:mc:src:design-00000001")
  let b_missing = @app.SourceId::SourceId("urn:mc:src:missing-00000002")
  let base_plan : @app.WorkspaceRulePlan = {
    scope: PolicyRoot,
    bundles: [
      { source: b1, location: "design", label: "design", has_layer: false, },
    ],
    policies: [
      {
        key: "root:set:advisory",
        name: "advisory",
        kind: BuiltInRuleSet,
        layer: PolicyRoot,
        declared_rule_count: 1,
        change_count: None,
        files: None,
        rules_can_have_weight: true,
        replaces_scoring: [],
        in_root_plan: true,
        in_bundle_plans: [b1],
        file: None,
      },
    ],
    rules: [],
    gates: { digest: "fnv1a64:0000000000000001", gates: [], },
    problems: [],
    completeness: Complete,
  }
  let base_str = base_plan.to_json().stringify()
  let bad_omitted_key = base_str.replace(
    old="\"completeness\":\"Complete\"",
    new="\"completeness\":{\"Incomplete\":{\"omitted\":[{\"Tests\":[\"no-such-policy\"]}]}}",
  )
  assert_true(refuses(bad_omitted_key, (_ : @app.WorkspaceRulePlan) => ()))
  let bad_scope = base_str.replace(
    old="\"scope\":\"PolicyRoot\"",
    new="\"scope\":{\"Bundle\":{\"source\":\"\{b_missing}\"}}",
  )
  assert_true(refuses(bad_scope, (_ : @app.WorkspaceRulePlan) => ()))
  let blank_key = base_str.replace(
    old="\"key\":\"root:set:advisory\"",
    new="\"key\":\"\"",
  )
  assert_true(refuses(blank_key, (_ : @app.WorkspaceRulePlan) => ()))
  let dup_bundle = base_str.replace(
    old="\"bundles\":[{\"source\":\"\{b1}\",\"location\":\"design\",\"label\":\"design\",\"has_layer\":false}]",
    new="\"bundles\":[{\"source\":\"\{b1}\",\"location\":\"design\",\"label\":\"design\",\"has_layer\":false},{\"source\":\"\{b1}\",\"location\":\"design\",\"label\":\"design\",\"has_layer\":false}]",
  )
  assert_true(refuses(dup_bundle, (_ : @app.WorkspaceRulePlan) => ()))
}

///|
test "all migrated payload unions refuse legacy discriminator-tagged JSON" {
  // workspace.mbt payload enums
  assert_true(refuses("{\"kind\":\"unversioned\"}", (_ : @app.Position) => ()))
  assert_true(
    refuses(
      "{\"kind\":\"on_line\",\"line\":\"main\",\"revision\":\"\{rev40}\"}",
      (_ : @app.Position) => (),
    ),
  )
  assert_true(
    refuses("{\"kind\":\"store_missing\"}", (_ : @app.UnavailableReason) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"failed\",\"message\":\"boom\"}", (
      _ : @app.UnavailableReason,
    ) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"empty\"}", (_ : @app.ProjectWorkspaces) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"repository_only\"}", (_ : @app.AddedTarget) => ()),
  )
  // bundles.mbt payload enums
  assert_true(refuses("{\"kind\":\"folder\"}", (_ : @app.BundleKind) => ()))
  assert_true(
    refuses("{\"kind\":\"okf\",\"version\":\"0.3\"}", (_ : @app.BundleKind) => {
      ()
    }),
  )
  assert_true(
    refuses("{\"kind\":\"workspace\"}", (_ : @app.BundleContainer) => ()),
  )
  assert_true(refuses("{\"kind\":\"root\"}", (_ : @app.BundleLocation) => ()))
  assert_true(
    refuses("{\"kind\":\"available\"}", (_ : @app.BundleStatus) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"depth\",\"value\":32}", (_ : @app.DiscoveryLimit) => ()),
  )
  // sources.mbt payload enums
  assert_true(
    refuses("{\"kind\":\"workspace_root\"}", (_ : @app.InTreeLocation) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"available\"}", (_ : @app.InTreeStatus) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"missing\"}", (_ : @app.ResolvedMountStatus) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"escapes_workspace\"}", (_ : @app.MountRefusalReason) => {
      ()
    }),
  )
  assert_true(
    refuses(
      "{\"kind\":\"invalid_path\",\"error\":{\"text\":\"../a\",\"rule\":\"path_traversal\"}}",
      (_ : @app.MountRefusalReason) => (),
    ),
  )
  assert_true(
    refuses("{\"kind\":\"resolved\",\"mount\":{}}", (_ : @app.MountedSource) => {
      ()
    }),
  )
  assert_true(
    refuses("{\"kind\":\"in_tree\",\"source\":{}}", (_ : @app.WorkspaceSource) => {
      ()
    }),
  )
  assert_true(
    refuses("{\"kind\":\"config_too_large\",\"origin\":\"/a\"}", (
      _ : @app.SourceProblem,
    ) => ()),
  )
  // intent.mbt payload enums
  assert_true(
    refuses("{\"kind\":\"proposal\"}", (_ : @app.WireArtifactRole) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"custom\",\"id\":\"notes\"}", (
      _ : @app.WireArtifactRole,
    ) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"archived\"}", (_ : @app.WireIntentStatus) => ()),
  )
  assert_true(
    refuses("{\"kind\":\"blocked\",\"reason\":\"wait\"}", (
      _ : @app.WireIntentStatus,
    ) => ()),
  )
  // activity.mbt payload enum (legacy "state" discriminator)
  assert_true(
    refuses("{\"state\":\"silent\"}", (_ : @app.InstanceRuntimeState) => ()),
  )
  assert_true(
    refuses("{\"state\":\"newer_format\",\"format\":2}", (
      _ : @app.InstanceRuntimeState,
    ) => ()),
  )
  assert_json(@app.InstanceRuntimeState::Silent, "\"Silent\"")
  assert_json(@app.InstanceRuntimeState::NewerFormat(2), "{\"NewerFormat\":2}")
}

///|
test "all migrated unit enums and suberrors round-trip and refuse legacy forms" {
  // Unit enums: verify exact constructor string and refusal of legacy lower-case
  assert_json(@app.BackendIdRule::FirstCharacter, "\"FirstCharacter\"")
  assert_true(refuses("\"first_character\"", (_ : @app.BackendIdRule) => ()))
  assert_json(@app.LineNameRule::WhitespaceOrControl, "\"WhitespaceOrControl\"")
  assert_true(
    refuses("\"whitespace_or_control\"", (_ : @app.LineNameRule) => ()),
  )
  assert_json(@app.RevisionIdRule::Length, "\"Length\"")
  assert_true(refuses("\"length\"", (_ : @app.RevisionIdRule) => ()))
  assert_json(@app.StrategyIdRule::InvalidDash, "\"InvalidDash\"")
  assert_true(refuses("\"invalid_dash\"", (_ : @app.StrategyIdRule) => ()))
  assert_json(@app.SourceNameRule::InvalidStart, "\"InvalidStart\"")
  assert_true(refuses("\"invalid_start\"", (_ : @app.SourceNameRule) => ()))
  assert_json(@app.OpenIdRule::Characters, "\"Characters\"")
  assert_true(refuses("\"characters\"", (_ : @app.OpenIdRule) => ()))
  assert_json(@app.TreePathRule::PathTraversal, "\"PathTraversal\"")
  assert_true(refuses("\"path_traversal\"", (_ : @app.TreePathRule) => ()))
  assert_json(@app.SourceRole::KnowledgeBase, "\"KnowledgeBase\"")
  assert_true(refuses("\"knowledge-base\"", (_ : @app.SourceRole) => ()))
  assert_json(@app.SourceAccess::ReadOnly, "\"ReadOnly\"")
  assert_true(refuses("\"read-only\"", (_ : @app.SourceAccess) => ()))
  assert_json(@app.TrustTier::ProjectMount, "\"ProjectMount\"")
  assert_true(refuses("\"project_mount\"", (_ : @app.TrustTier) => ()))
  assert_json(@app.WireRequirementChange::Added, "\"Added\"")
  assert_true(refuses("\"added\"", (_ : @app.WireRequirementChange) => ()))
  assert_json(@app.WireSpecificationBaseline::Proposed, "\"Proposed\"")
  assert_true(
    refuses("\"proposed\"", (_ : @app.WireSpecificationBaseline) => ()),
  )
  assert_json(@app.DictionaryTermKind::Concept, "\"Concept\"")
  assert_true(refuses("\"concept\"", (_ : @app.DictionaryTermKind) => ()))
  assert_json(@app.WireKnowledgeDocKind::RootIndex, "\"RootIndex\"")
  assert_true(refuses("\"root_index\"", (_ : @app.WireKnowledgeDocKind) => ()))
  assert_json(@app.WireKnowledgeTrustTier::HumanReviewed, "\"HumanReviewed\"")
  assert_true(
    refuses("\"human_reviewed\"", (_ : @app.WireKnowledgeTrustTier) => ()),
  )
  assert_json(@app.Addition::New, "\"New\"")
  assert_true(refuses("\"new\"", (_ : @app.Addition) => ()))
  assert_json(@app.Surface::Desktop, "\"Desktop\"")
  assert_true(refuses("\"desktop\"", (_ : @app.Surface) => ()))
  assert_json(@app.SingleLineRule::ControlCharacter, "\"ControlCharacter\"")
  assert_true(refuses("\"control_character\"", (_ : @app.SingleLineRule) => ()))
  assert_json(@app.UrnRule::Prefix, "\"Prefix\"")
  assert_true(refuses("\"prefix\"", (_ : @app.UrnRule) => ()))
  assert_json(@app.FolderState::Present, "\"Present\"")
  assert_true(refuses("\"present\"", (_ : @app.FolderState) => ()))
  assert_json(@app.InstanceNameRule::Length, "\"Length\"")
  assert_true(refuses("\"length\"", (_ : @app.InstanceNameRule) => ()))
  assert_json(@app.DiagnosticSource::RpcCommand, "\"RpcCommand\"")
  assert_true(refuses("\"rpc_command\"", (_ : @app.DiagnosticSource) => ()))
  assert_json(@app.DiagnosticSeverity::Warn, "\"Warn\"")
  assert_true(refuses("\"warn\"", (_ : @app.DiagnosticSeverity) => ()))
  assert_json(@app.ConfigFileScope::LocalOverride, "\"LocalOverride\"")
  assert_true(refuses("\"local-override\"", (_ : @app.ConfigFileScope) => ()))
  assert_json(@app.ConfigFileFormat::Toml, "\"Toml\"")
  assert_true(refuses("\"toml\"", (_ : @app.ConfigFileFormat) => ()))
  assert_json(@app.DockSlot::Navigation, "\"Navigation\"")
  assert_true(refuses("\"navigation\"", (_ : @app.DockSlot) => ()))
  assert_json(@app.NavPanelPlacement::RightSecondary, "\"RightSecondary\"")
  assert_true(
    refuses("\"right-secondary\"", (_ : @app.NavPanelPlacement) => ()),
  )
  assert_json(@app.UiConfigScope::LocalProject, "\"LocalProject\"")
  assert_true(refuses("\"local-project\"", (_ : @app.UiConfigScope) => ()))
  assert_json(@app.UiConfigSourceKind::Environment, "\"Environment\"")
  assert_true(refuses("\"env\"", (_ : @app.UiConfigSourceKind) => ()))
  // All 18 migrated suberrors: round-trip wrapper form and refuse derived arrays
  assert_json(
    @app.WorkspaceIdError::InvalidWorkspaceId(text="x", rule=Prefix),
    "{\"InvalidWorkspaceId\":{\"text\":\"x\",\"rule\":\"Prefix\"}}",
  )
  assert_true(
    refuses("[\"InvalidWorkspaceId\",{\"text\":\"x\",\"rule\":\"Prefix\"}]", (
      _ : @app.WorkspaceIdError,
    ) => ()),
  )
  assert_json(
    @app.BackendIdError::InvalidBackendId(text="x", rule=Length),
    "{\"InvalidBackendId\":{\"text\":\"x\",\"rule\":\"Length\"}}",
  )
  assert_true(
    refuses("[\"InvalidBackendId\",{\"text\":\"x\",\"rule\":\"Length\"}]", (
      _ : @app.BackendIdError,
    ) => ()),
  )
  assert_json(
    @app.WorkspaceNameError::InvalidWorkspaceName(text="", rule=Empty),
    "{\"InvalidWorkspaceName\":{\"text\":\"\",\"rule\":\"Empty\"}}",
  )
  assert_true(
    refuses("[\"InvalidWorkspaceName\",{\"text\":\"\",\"rule\":\"Empty\"}]", (
      _ : @app.WorkspaceNameError,
    ) => ()),
  )
  assert_json(
    @app.LineNameError::InvalidLineName(text="", rule=Empty),
    "{\"InvalidLineName\":{\"text\":\"\",\"rule\":\"Empty\"}}",
  )
  assert_true(
    refuses("[\"InvalidLineName\",{\"text\":\"\",\"rule\":\"Empty\"}]", (
      _ : @app.LineNameError,
    ) => ()),
  )
  assert_json(
    @app.RevisionIdError::InvalidRevisionId(text="bad", rule=Length),
    "{\"InvalidRevisionId\":{\"text\":\"bad\",\"rule\":\"Length\"}}",
  )
  assert_true(
    refuses("[\"InvalidRevisionId\",{\"text\":\"bad\",\"rule\":\"Length\"}]", (
      _ : @app.RevisionIdError,
    ) => ()),
  )
  assert_json(@app.WorkspaceSetError::NoWorkspace, "\"NoWorkspace\"")
  assert_json(
    @app.WorkspaceSetError::DuplicateWorkspace(main_ws_id()),
    "{\"DuplicateWorkspace\":\"urn:mc:ws:payments-11223344\"}",
  )
  assert_json(
    @app.WorkspaceSetError::DefaultNotMember(main_ws_id()),
    "{\"DefaultNotMember\":\"urn:mc:ws:payments-11223344\"}",
  )
  assert_true(refuses("[\"NoWorkspace\"]", (_ : @app.WorkspaceSetError) => ()))
  assert_json(
    @app.ProjectTitleError::InvalidProjectTitle(text="", rule=Empty),
    "{\"InvalidProjectTitle\":{\"text\":\"\",\"rule\":\"Empty\"}}",
  )
  assert_json(
    @app.ProjectCaptionError::InvalidProjectCaption(text="", rule=Empty),
    "{\"InvalidProjectCaption\":{\"text\":\"\",\"rule\":\"Empty\"}}",
  )
  assert_true(
    refuses("[\"BelowZero\",\"-1\"]", (_ : @app.UnixMillisError) => ()),
  )
  assert_true(
    refuses(
      "[\"InvalidInstanceName\",{\"text\":\"4a\",\"rule\":\"FirstCharacter\"}]",
      (_ : @app.InstanceNameError) => (),
    ),
  )
  assert_true(
    refuses("[\"InvalidProjectId\",{\"text\":\"0\",\"rule\":\"Prefix\"}]", (
      _ : @app.ProjectIdError,
    ) => ()),
  )
  assert_json(
    @app.SourceIdError::InvalidSourceId(text="x", rule=Prefix),
    "{\"InvalidSourceId\":{\"text\":\"x\",\"rule\":\"Prefix\"}}",
  )
  assert_json(
    @app.SourceNameError::InvalidSourceName(text="", rule=Empty),
    "{\"InvalidSourceName\":{\"text\":\"\",\"rule\":\"Empty\"}}",
  )
  assert_json(
    @app.AdapterIdError::InvalidAdapterId(text="", rule=Length),
    "{\"InvalidAdapterId\":{\"text\":\"\",\"rule\":\"Length\"}}",
  )
  assert_json(
    @app.MountKindError::InvalidMountKind(text="", rule=Length),
    "{\"InvalidMountKind\":{\"text\":\"\",\"rule\":\"Length\"}}",
  )
  assert_json(
    @app.TreePathError::InvalidTreePath(text="../a", rule=PathTraversal),
    "{\"InvalidTreePath\":{\"text\":\"../a\",\"rule\":\"PathTraversal\"}}",
  )
  assert_true(
    refuses(
      "[\"InvalidTreePath\",{\"text\":\"../a\",\"rule\":\"PathTraversal\"}]",
      (_ : @app.TreePathError) => (),
    ),
  )
  assert_json(
    @app.ConfigOriginError::InvalidConfigOrigin(text="", rule=Empty),
    "{\"InvalidConfigOrigin\":{\"text\":\"\",\"rule\":\"Empty\"}}",
  )
  assert_json(
    @app.StrategyIdError::InvalidStrategyId(text="", rule=Empty),
    "{\"InvalidStrategyId\":{\"text\":\"\",\"rule\":\"Empty\"}}",
  )
  // The derived array form of the old encoding is refused.
  assert_true(
    refuses("[\"InvalidProjectTitle\",{\"text\":\"\",\"rule\":\"Empty\"}]", (
      _ : @app.ProjectTitleError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidProjectCaption\",{\"text\":\"\",\"rule\":\"Empty\"}]", (
      _ : @app.ProjectCaptionError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidSourceId\",{\"text\":\"\",\"rule\":\"Prefix\"}]", (
      _ : @app.SourceIdError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidSourceName\",{\"text\":\"\",\"rule\":\"Empty\"}]", (
      _ : @app.SourceNameError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidAdapterId\",{\"text\":\"\",\"rule\":\"Length\"}]", (
      _ : @app.AdapterIdError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidMountKind\",{\"text\":\"\",\"rule\":\"Length\"}]", (
      _ : @app.MountKindError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidConfigOrigin\",{\"text\":\"\",\"rule\":\"Empty\"}]", (
      _ : @app.ConfigOriginError,
    ) => ()),
  )
  assert_true(
    refuses("[\"InvalidStrategyId\",{\"text\":\"\",\"rule\":\"Empty\"}]", (
      _ : @app.StrategyIdError,
    ) => ()),
  )
}

///|
test "read_rule_definition schema/codec parity and reply validation" {
  let spec = @app.find_tool_spec("read_rule_definition").unwrap()
  let ws_json : Json = {
    "project": "urn:mc:proj:demo",
    "workspace": "urn:mc:ws:main",
  }
  let bad_inputs : Array[Json] = [
    {
      "workspace": ws_json,
      "target": { "Rule": { "policy": "root:pack:a\nb", "name": "ok" } },
    },
    {
      "workspace": ws_json,
      "target": { "Rule": { "policy": " root:pack:a.yaml ", "name": "ok" } },
    },
    {
      "workspace": ws_json,
      "target": { "Rule": { "policy": "root:pack:a.yaml", "name": "r\t1" } },
    },
    { "workspace": ws_json, "target": { "Gate": { "name": "a\u0007b" } } },
    {
      "workspace": ws_json,
      "target": { "Gate": { "name": " Scorecard Floor " } },
    },
  ]
  for bad in bad_inputs {
    assert_true(
      @app.validate_tool_input(spec.input_schema, bad) is Err(_),
      msg="schema should reject \{bad.stringify()}",
    )
    let decoded : @app.ReadRuleDefinition? = Some(@json.from_json(bad)) catch {
      _ => None
    }
    assert_true(decoded is None, msg="codec should reject \{bad.stringify()}")
  }

  let valid_input : Json = {
    "workspace": ws_json,
    "target": { "Gate": { "name": "Scorecard Floor" } },
  }
  assert_true(@app.validate_tool_input(spec.input_schema, valid_input) is Ok(_))
  let decoded_ok : @app.ReadRuleDefinition = @json.from_json(valid_input)
  assert_eq(
    decoded_ok.target,
    @app.WireRuleDefinitionTarget::gate(name="Scorecard Floor"),
  )

  let bad_replies : Array[String] = [
    "{\"Source\":{\"kind\":\"YamlRulePack\",\"language\":\"Rego\",\"source\":\"x\"}}",
    "{\"Source\":{\"kind\":\"RegoPolicy\",\"language\":\"Yaml\",\"source\":\"x\"}}",
    "{\"Source\":{\"kind\":\"YamlRulePack\",\"language\":\"Yaml\",\"source\":\"\"}}",
    "{\"Source\":{\"kind\":\"YamlRulePack\",\"language\":\"Yaml\",\"source\":\"x\",\"path\":\"   \"}}",
    "{\"BuiltInEngine\":{\"policy\":\"  \",\"name\":\"r\",\"summary\":\"s\"}}", "{\"BuiltInEngine\":{\"policy\":\"p\",\"name\":\"\",\"summary\":\"s\"}}",
    "{\"BuiltInEngine\":{\"policy\":\"p\",\"name\":\"r\",\"summary\":\"  \"}}", "{\"NotFound\":{\"reason\":\"\"}}",
    "{\"Unavailable\":{\"reason\":\"   \"}}", "{\"Unavailable\":{\"path\":\" \",\"reason\":\"failed\"}}",
  ]
  for raw in bad_replies {
    let decoded : @app.WireRuleDefinitionReply? = Some(
      @json.from_json(@json.parse(raw)),
    ) catch {
      _ => None
    }
    assert_true(decoded is None, msg="reply codec should reject \{raw}")
  }
}

///|
test "tracked activity distinguishes an empty scope from an unavailable repository" {
  let empty = @app.TrackedRuns::Empty
  assert_eq(empty.to_json().stringify(), "\"Empty\"")
  for reply in [empty, @app.TrackedRuns::Unavailable("no repository")] {
    let parsed : @app.TrackedRuns = @json.from_json(reply.to_json())
    assert_eq(parsed, reply)
  }
  assert_true(refuses("{\"Empty\":null}", (_ : @app.TrackedRuns) => ()))
}

///|
test "WireScopeDecision round-trips typed fields and outcomes and rejects unknown values" {
  let decision : @app.WireScopeDecision = {
    field: Targets,
    owner: Some("stray-markdown"),
    selectors: ["tree:kb", "path:docs/**/*.md"],
    origin: Some("mission-control.toml"),
    layer: PolicyRoot,
    outcome: Effective,
  }
  let encoded = decision.to_json().stringify()
  let decoded : @app.WireScopeDecision = @json.from_json(@json.parse(encoded))
  assert_eq(decoded, decision)
  for
    pair in [
      (@app.WireScopeField::SharedExclusions, "\"SharedExclusions\""),
      (Targets, "\"Targets\""),
      (Exclusions, "\"Exclusions\""),
    ] {
    assert_json(pair.0, pair.1)
  }
  for
    pair in [
      (@app.WireScopeOutcome::Effective, "\"Effective\""),
      (Superseded, "\"Superseded\""),
      (Refused, "\"Refused\""),
    ] {
    assert_json(pair.0, pair.1)
  }
  assert_true(refuses("\"Shared exclusions\"", (_ : @app.WireScopeField) => ()))
  assert_true(refuses("\"Applied\"", (_ : @app.WireScopeOutcome) => ()))
  let bad_field = encoded.replace(old="\"Targets\"", new="\"Other\"")
  assert_true(refuses(bad_field, (_ : @app.WireScopeDecision) => ()))
  let bad_outcome = encoded.replace(old="\"Effective\"", new="\"Unknown\"")
  assert_true(refuses(bad_outcome, (_ : @app.WireScopeDecision) => ()))
}

///|
test "work replies have one tagged payload, legacy replies keep their original encoding" {
  assert_json(@app.WorkReply::Items([]), "{\"Items\":[]}")
  assert_json(@app.WorkReply::Refused("reason"), "{\"Refused\":\"reason\"}")
  assert_json(
    @app.WorkSource::Discussion({
      url: "https://github.com/example/calendar/discussions/73",
      node_id: "D_73",
      title: "Quiet",
      answered: true,
    }),
    "{\"Discussion\":{\"url\":\"https://github.com/example/calendar/discussions/73\",\"node_id\":\"D_73\",\"title\":\"Quiet\",\"answered\":true}}",
  )
  for bad in ["{}", "{\"Refused\":true}", "{\"Items\":[],\"Refused\":\"x\"}"] {
    assert_true(refuses(bad, (_ : @app.WorkReply) => ()))
  }
  let old = @app.IntakeReply::Items([])
  assert_not_eq(old.to_json(), ToJson::to_json(@app.WorkReply::Items([])))
  assert_json(old, old.to_json().stringify())
}

///|
test "repository setup actions round trip without granting implicit confirmation" {
  let id = research_id()
  let targets : Array[@app.RepositoryTarget] = [
    Starter("work"),
    Demo("sample"),
    Existing("/work"),
    CopyPath("/work"),
    Registered(id, None),
    Registered(id, Some(main_ws_id())),
    DemoCopy(id, None),
    ResetDemo(id),
    ExitDemo(id),
  ]
  for target in targets {
    let request : @app.RepositorySetupRequest = {
      target,
      options: { product: true, knowledge: false, workflow: true, },
      confirm: None,
    }
    let json = ToJson::to_json(request)
    let read : @app.RepositorySetupRequest = @json.from_json(json)
    assert_eq(read, request)
  }
}
