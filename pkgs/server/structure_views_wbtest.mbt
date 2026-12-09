// White-box tests for the structure providers of a workspace in `read_resource_view` (the
// change `add-structure-provider-extensions`). The host of the program is a test double, and
// each test names its scenario of the capability `app/resource-views`.

///|
/// The host of the program in a test. It keeps each module that it gets, and it gives a new
/// guest of `team-notes` for each load.
priv struct NotesHost {
  /// True when each guest adds the number of its earlier calls to the title of a section.
  counts : Bool
  modules : Array[@extension.ExtensionModule]
  /// The calls of all the guests of this host.
  calls : Ref[Int32]
}

///|
/// One guest of `team-notes`, with the memory of one instance: the number of its calls.
priv struct NotesGuest {
  counts : Bool
  all_calls : Ref[Int32]
  mut calls : Int32
}

///|
impl @extension.ExtensionHost for NotesHost with fn load(self, module_) {
  self.modules.push(module_)
  Loaded(NotesGuest::{ counts: self.counts, all_calls: self.calls, calls: 0, })
}

///|
/// The text of an outline request.
fn note_text(request : BytesView) -> String {
  let json = @json.parse(@utf8.decode(request)) catch {
    _ => abort("the request is not JSON in UTF-8")
  }
  guard json is Object(fields) && fields.get("text") is Some(String(text)) else {
    abort("the request has no text")
  }
  text
}

///|
/// The number of the first line that is the start of a block and has no title: a line after
/// an empty line that starts with a space. The first line has the number 1.
fn line_without_heading(text : String) -> Int32? {
  let mut after_empty = false
  let mut number = 0
  for line in text.split("\n") {
    number += 1
    if after_empty && line.has_prefix(" ") {
      return Some(number)
    }
    after_empty = line.is_empty()
  }
  None
}

///|
/// The outline of a note: the first line is the title of a section over the whole text, and
/// the text after that line is one paragraph. A block without a title is an error of the
/// guest.
impl @extension.ExtensionPort for NotesGuest with fn call(self, _, request) {
  let earlier = self.calls
  self.calls += 1
  self.all_calls.val += 1
  let text = note_text(request)
  if line_without_heading(text) is Some(number) {
    raise Guest(@extension.GuestMessage("line \{number}: no heading"))
  }
  let first_line = match text.find("\n") {
    Some(end) => text[:end].to_owned()
    None => text
  }
  let title = if self.counts { "\{first_line} \{earlier}" } else { first_line }
  let end = text.length()
  let paragraph_start = first_line.length() + 1
  @utf8.encode(
    "{\"parts\":[{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"\{title}\",\"selector\":{\"TextSpan\":{\"start\":0,\"end\":\{end}}},\"parts\":[{\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":\{paragraph_start},\"end\":\{end}}}}]}]}",
  )
}

///|
impl @extension.ExtensionPort for NotesGuest with fn stop_reason(_) {
  None
}

///|
/// The committed configuration that declares `team-notes` as the structure provider of the
/// file extensions `file_extensions`, which is the text of the items of a TOML list.
fn notes_config(file_extensions : String) -> String {
  declaring(team_notes_file) +
  "structure = { media_type = \"text/x-team-notes\", file_extensions = [\{file_extensions}] }\n"
}

///|
/// The documents of the workspace `notes` of the example.
async fn write_notes(folder : String) -> Unit {
  let releases = below(folder, "releases")
  @fs.mkdir(releases)
  write_text(below(releases, "1.4.tnote"), "Fixes\nNo crash on start.")
  // The third line starts a block, and it has no title.
  write_text(below(releases, "1.5.tnote"), "Fixes\n\n  No crash on start.")
  let docs = below(folder, "docs")
  @fs.mkdir(docs)
  write_text(below(docs, "guide.md"), "# Guide\n\nSome guide prose.\n")
  let data = below(folder, "data")
  @fs.mkdir(data)
  write_text(below(data, "table.csv"), "name,count\nfixes,1\n")
}

///|
/// The workspace `notes` with its committed configuration, its module file and its
/// documents.
async fn notes_workspace(folder : String, config : String) -> Unit {
  workspace_with_module(folder, config)
  write_notes(folder)
}

///|
/// One server with the workspace `notes`, and what its host and its reads got.
priv struct NotesCase {
  app : App
  workspace : @app.WorkspaceRef
  host : NotesHost
  /// The file of each read of content of a policy file, which includes each module.
  reads : Array[String]
}

///|
/// Runs `run` with a server whose workspace `setup` makes. The defaults are the permit
/// `allow` and a host.
async fn with_notes(
  name : String,
  setup : async (String) -> Unit,
  run : async (NotesCase) -> Unit,
  permit~ : @core.ProjectExtensions = Allow,
  has_host~ : Bool = true,
  counts~ : Bool = false,
) -> Unit {
  let host = NotesHost::{ counts, modules: [], calls: Ref(0), }
  let extensions = if has_host {
    ServerExtensions(permit~, host=host as &@extension.ExtensionHost)
  } else {
    ServerExtensions(permit~)
  }
  with_workspace_app(
    name,
    setup,
    async fn(app, workspace, _) {
      let reads = []
      app.on_policy_file_read.val = Some(path => reads.push(path))
      run({ app, workspace, host, reads, })
    },
    extensions~,
  )
}

///|
/// The reply of `read_resource_view` for a path of the workspace.
async fn NotesCase::view(
  self : NotesCase,
  path : String,
) -> @app.ResourceViewReply {
  @json.from_json(
    self.app.call(
      @app.read_resource_view.name(),
      @app.ReadResourceView::{ workspace: self.workspace, path, }.to_json(),
    ),
  )
}

///|
/// The number of reads of content of the file of `team-notes`.
fn NotesCase::module_reads(self : NotesCase) -> Int32 {
  self.reads.filter(path => path == team_notes_file).length()
}

///|
/// Checks that the server read no content of the file of `team-notes` and asked the host
/// for no load.
fn NotesCase::read_no_module(self : NotesCase) -> Unit raise {
  assert_eq(self.module_reads(), 0)
  assert_eq(self.host.modules.length(), 0)
  assert_eq(self.host.calls.val, 0)
}

///|
/// The key, the kind and the title of each part of a reply.
fn part_lines(reply : @app.ResourceViewReply) -> Array[String] {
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
      Some(title) => "\{part.key} \{kind} \{title}"
      None => "\{part.key} \{kind}"
    }
  })
  .collect()
}

///|
/// The parts of the note `releases/1.4.tnote`.
let note_parts : Array[String] = ["0 Section 1 Fixes", "0.0 Paragraph"]

///|
/// The reason of the one problem of a reply, which must be of the kind no outline. The
/// reply must have no part, and the reason must have each text of `names`.
fn no_outline_reason(
  reply : @app.ResourceViewReply,
  names : Array[String],
) -> String raise {
  assert_eq(part_lines(reply), [])
  guard reply.problems.iter().collect() is [NoOutline(reason~)] else {
    fail("the problems of the reply are \{@debug.to_string(reply.problems)}")
  }
  for name in names {
    assert_true(reason.contains(name), msg="\{name}: \{reason}")
  }
  reason
}

///|
async test "Structure providers of a workspace: view of a release note" {
  with_notes(
    "notes-view",
    folder => notes_workspace(folder, notes_config("\"tnote\"")),
    async fn(case) {
      let reply = case.view("releases/1.4.tnote")
      assert_eq(part_lines(reply), note_parts)
      assert_eq(reply.problems.iter().collect(), [])
      // The request is a use of the extension: one bounded read of the module, one load and
      // one call.
      assert_eq(case.module_reads(), 1)
      guard case.host.modules is [module_] else {
        fail("the host got \{case.host.modules.length()} modules")
      }
      assert_eq(module_.name, team_notes())
      assert_eq(module_.bytes, module_bytes)
      assert_eq(case.host.calls.val, 1)
    },
  )
}

///|
async test "Structure providers of a workspace: classifier of the rule plan on a part of the extension" {
  with_notes(
    "notes-classifier",
    async fn(folder) {
      notes_workspace(
        folder,
        "[kb]\nuse = [\"./rules/team.yaml\"]\n\n" + notes_config("\"tnote\""),
      )
      @fs.mkdir(below(folder, "rules"))
      write_text(
        below(below(folder, "rules"), "team.yaml"),
        "pack: team\nclassify:\n  - name: team-fix\n    match:\n      kind: paragraph\n    assert:\n      type: Fix\n",
      )
    },
    async fn(case) {
      let reply = case.view("releases/1.4.tnote")
      assert_eq(part_lines(reply), note_parts)
      assert_eq(reply.problems.iter().collect(), [])
      let facts = reply.facts
        .iter()
        .filter(fact => fact.key == "type" && fact.value == "Fix")
        .collect()
      guard facts is [fact] else {
        fail("the reply has \{facts.length()} facts `type: Fix`")
      }
      // The fact is on the paragraph that the extension gave.
      assert_eq(fact.target, Part(key="0.0"))
      assert_eq(fact.origins.iter().collect(), [@app.WireFactOrigin::PolicyRoot])
    },
  )
}

///|
async test "Structure providers of a workspace: Markdown document of the same workspace" {
  with_notes(
    "notes-markdown",
    folder => notes_workspace(folder, notes_config("\"tnote\"")),
    async fn(case) {
      let reply = case.view("docs/guide.md")
      case.read_no_module()
      assert_eq(part_lines(reply), markdown_guide_parts)
      assert_eq(reply.problems.iter().collect(), [])
    },
  )
}

///|
/// The parts of `docs/guide.md`, which the Markdown provider gives.
let markdown_guide_parts : Array[String] = [
  "0 Section 1 Guide", "0.0 Paragraph",
]

///|
async test "Structure providers of a workspace: Markdown document and a declaration that names the extension of Markdown" {
  with_notes(
    "notes-markdown-taken",
    folder => notes_workspace(folder, notes_config("\"tnote\", \"md\"")),
    async fn(case) {
      let reply = case.view("docs/guide.md")
      // The plan refused the declaration as a whole, so the path has no extension.
      case.read_no_module()
      assert_eq(part_lines(reply), markdown_guide_parts)
      // The refused declaration is not a problem of this document.
      assert_eq(reply.problems.iter().collect(), [])
    },
  )
}

///|
async test "Structure providers of a workspace: structure declaration in a local override file" {
  with_notes(
    "notes-local",
    async fn(folder) {
      // The committed file declares the extension, and only the local file makes it a
      // structure provider.
      notes_workspace(folder, declaring(team_notes_file))
      write_text(
        below(folder, "mission-control.local.toml"),
        notes_config("\"tnote\""),
      )
    },
    async fn(case) {
      let reply = case.view("releases/1.4.tnote")
      case.read_no_module()
      assert_eq(part_lines(reply), [])
      assert_eq(reply.problems.iter().collect(), [])
    },
  )
}

///|
async test "Call port of a view request: guest that counts its calls" {
  with_notes(
    "notes-counting",
    folder => notes_workspace(folder, notes_config("\"tnote\"")),
    async fn(case) {
      let first = case.view("releases/1.4.tnote")
      let second = case.view("releases/1.4.tnote")
      // Each guest starts with the memory of a new instance. A call port or a context that
      // the server kept for the second request gives the title `Fixes 1`.
      assert_eq(part_lines(first), ["0 Section 1 Fixes 0", "0.0 Paragraph"])
      assert_eq(part_lines(second), part_lines(first))
      assert_eq(second.parts, first.parts)
      assert_eq(second.problems.iter().collect(), [])
      // One read, one load and one call for each request.
      assert_eq(case.module_reads(), 2)
      assert_eq(case.host.modules.length(), 2)
      assert_eq(case.host.calls.val, 2)
    },
    counts=true,
  )
}

///|
async test "Document whose extension gives no outline: workspace without the permit" {
  with_notes(
    "notes-no-permit",
    folder => notes_workspace(folder, notes_config("\"tnote\"")),
    async fn(case) {
      let reply = case.view("releases/1.4.tnote")
      case.read_no_module()
      ignore(
        no_outline_reason(reply, [
          "`team-notes`", "does not have the permit `extensions.project",
        ]),
      )
    },
    permit=Deny,
  )
}

///|
async test "Document whose extension gives no outline: server without a host" {
  with_notes(
    "notes-no-host",
    folder => notes_workspace(folder, notes_config("\"tnote\"")),
    async fn(case) {
      let reply = case.view("releases/1.4.tnote")
      assert_eq(case.module_reads(), 0)
      ignore(
        no_outline_reason(reply, [
          "`team-notes`", "the program has no extension host",
        ]),
      )
    },
    has_host=false,
  )
}

///|
async test "Document whose extension gives no outline: text that the extension refuses" {
  with_notes(
    "notes-refused-text",
    folder => notes_workspace(folder, notes_config("\"tnote\"")),
    async fn(case) {
      let refused = case.view("releases/1.5.tnote")
      ignore(no_outline_reason(refused, ["`team-notes`", "line 3: no heading"]))
      // The command is not refused, and the error of one text is not the error of the next.
      let later = case.view("releases/1.4.tnote")
      assert_eq(part_lines(later), note_parts)
      assert_eq(later.problems.iter().collect(), [])
    },
  )
}

///|
async test "Document of a refused structure declaration: declaration that also names the extension of Markdown" {
  with_notes(
    "notes-refused-declaration",
    folder => notes_workspace(folder, notes_config("\"tnote\", \"md\"")),
    async fn(case) {
      let reply = case.view("releases/1.4.tnote")
      case.read_no_module()
      let reason = no_outline_reason(reply, [
        "`team-notes`", "`md`", "the Markdown provider",
      ])
      // The rule view of the workspace has the refusal as a problem of the configuration,
      // with the file and the key of the declaration.
      let plan = expect_rule_plan(case.app, case.workspace, PolicyRoot)
      let settings = plan.problems
        .iter()
        .filter_map(problem => {
          match problem {
            Setting(path~, key~, message~) => Some((path, key, message))
            _ => None
          }
        })
        .collect()
      guard settings is [(path, key, message)] else {
        fail("the rule view has \{settings.length()} problems of a setting")
      }
      assert_eq(path, "mission-control.toml")
      assert_eq(key, "kb.extensions.team-notes.structure.file_extensions")
      assert_true(message.has_suffix(reason), msg=message)
      case.read_no_module()
    },
  )
}

///|
async test "Document of a refused structure declaration: file of a format that no declaration names" {
  with_notes(
    "notes-csv",
    folder => notes_workspace(folder, notes_config("\"tnote\"")),
    async fn(case) {
      let reply = case.view("data/table.csv")
      case.read_no_module()
      assert_eq(part_lines(reply), [])
      assert_eq(reply.problems.iter().collect(), [])
    },
  )
}

///|
/// Checks the scenario "Module that is a link out of the workspace" for a workspace whose
/// module `arrange` makes a link. `arrange` gets the folder of the workspace and a folder
/// outside it, which has a module file. It gives `false` when the system refused the link
/// and the test has a named skip.
async fn refuses_linked_module(
  name : String,
  arrange : async (String, String) -> Bool,
) -> Unit {
  let linked = Ref(true)
  with_notes(
    name,
    async fn(folder) {
      let outside = folder + "-outside"
      @fs.mkdir(outside)
      @fs.write_file(
        below(outside, "team-notes.wasm"),
        module_bytes,
        create_mode=CreateOrTruncate,
      )
      write_text(
        below(folder, "mission-control.toml"),
        notes_config("\"tnote\""),
      )
      linked.val = arrange(folder, outside)
      write_notes(folder)
    },
    async fn(case) {
      guard linked.val else { return }
      let reply = case.view("releases/1.4.tnote")
      case.read_no_module()
      ignore(
        no_outline_reason(reply, [
          "`team-notes`",
          "`\{team_notes_file}`",
          "is outside the project folder",
        ]),
      )
    },
  )
}

///|
async test "Bounded reads for a resource view: module in a folder that is a link out of the workspace" {
  // A link of a folder is a junction on Windows, which needs no privilege.
  refuses_linked_module("notes-folder-link", (folder, outside) => {
    @fs.symlink(target=outside, below(folder, "extensions"))
    true
  })
}

///|
async test "Bounded reads for a resource view: module that is a link out of the workspace" {
  refuses_linked_module("notes-file-link", (folder, outside) => {
    @fs.mkdir(below(folder, "extensions"))
    file_link(
      below(outside, "team-notes.wasm"),
      below(below(folder, "extensions"), "team-notes.wasm"),
    )
  })
}
