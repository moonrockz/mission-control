// The structure provider of an extension and the structure plan. Each test
// uses a test double for the call port, so no test needs an engine.

///|
/// A call port that gives its replies in their order, and then the last one
/// again. It keeps the bytes of each request.
priv struct ScriptedPort {
  replies : Array[String]
  requests : Array[Bytes]
}

///|
impl @extension.ExtensionPort for ScriptedPort with fn call(
  self,
  _export,
  request,
) {
  self.requests.push(request.to_owned())
  let last = self.replies.length() - 1
  let index = if self.requests.length() - 1 < last {
    self.requests.length() - 1
  } else {
    last
  }
  @utf8.encode(self.replies[index])
}

///|
impl @extension.ExtensionPort for ScriptedPort with fn stop_reason(_self) {
  None
}

///|
fn file_extension(text : String) -> @extension.FileExtension {
  @extension.FileExtension(text) catch {
    _ => abort("valid test file extension")
  }
}

///|
fn media_type(text : String) -> @view.MediaType {
  @view.MediaType(text) catch {
    _ => abort("valid test media type")
  }
}

///|
/// The structure declaration of an extension for one media type and some
/// file extensions.
fn declared(
  name : String,
  media : String,
  file_extensions : Array[String],
) -> @extension.StructureDeclaration {
  @extension.StructureDeclaration(
    make_name(name),
    media_type(media),
    file_extensions.map(file_extension)[:],
  ) catch {
    _ => abort("valid test structure declaration")
  }
}

///|
/// The declaration of the example: `team-notes` for `text/x-team-notes` and
/// `tnote`.
fn team_notes_declaration() -> @extension.StructureDeclaration {
  declared("team-notes", "text/x-team-notes", ["tnote"])
}

///|
/// A set of extensions with one answer for `team-notes`, which counts its
/// questions.
fn counted_set(
  answer : @extension.ExtensionState?,
  questions : Ref[Int32],
) -> @extension.ExtensionSet {
  @extension.ExtensionSet(name => {
    questions.val += 1
    if name.as_str() == "team-notes" {
      answer
    } else {
      None
    }
  })
}

///|
/// The outcome of one outline of the provider, in a fixed text form: the
/// parts, or the media type and the message of the error.
fn provider_text(
  provider : &@view.StructureProvider,
  text~ : String = example_text,
) -> String {
  let outline = provider.outline(doc(text)) catch {
    ParseFailed(media_type~, message~) =>
      return "ParseFailed \{media_type.as_str()}: \{message}"
    InvalidOutline(_) => return "InvalidOutline"
  }
  outline_text(outline)
}

///|
fn workspace_path(text : String) -> @resource.WorkspacePath {
  @resource.WorkspacePath(text) catch {
    _ => abort("valid test path")
  }
}

///|
/// A provider registry with one built-in provider for Markdown, which gives
/// the empty outline. The library has no Markdown parser: `moonrockz/okf`
/// has it.
priv struct PlainMarkdown {}

///|
impl @view.StructureProvider for PlainMarkdown with fn media_type(_self) {
  @view.MediaType::markdown()
}

///|
impl @view.StructureProvider for PlainMarkdown with fn extensions(_self) {
  ["md", "markdown"]
}

///|
impl @view.StructureProvider for PlainMarkdown with fn outline(_self, text) {
  @view.Outline::empty_for(text)
}

///|
fn built_in() -> @view.ProviderRegistry {
  @view.ProviderRegistry::empty().with_provider(PlainMarkdown::{ }) catch {
    _ => abort("the Markdown provider registers in an empty registry")
  }
}

///|
/// The name of the extension of a provider of the registry for a path, or
/// `markdown` for the built-in provider, or `none`.
fn provider_name(
  registry : @view.ProviderRegistry,
  declarations : Array[@extension.StructureDeclaration],
  path : String,
) -> String {
  guard registry.provider_for_workspace_path(workspace_path(path))
    is Some(provider) else {
    return "none"
  }
  if provider.media_type() == @view.MediaType::markdown() {
    return "markdown"
  }
  // Two declarations can name one media type, so the file extensions also
  // identify the declaration of the provider.
  let extensions = provider.extensions()
  for declaration in declarations {
    if declaration.media_type == provider.media_type() &&
      declaration.file_extensions.map(e => e.as_str()) == extensions {
      return declaration.name.as_str()
    }
  }
  "unknown"
}

///|
test "FileExtension keeps ASCII letters and digits in lower case" {
  @expect.expect_all(s => {
    s.expect(file_extension("tnote").as_str()).to_equal("tnote")
    s.expect(file_extension("TNote").as_str()).to_equal("tnote")
    s.expect(file_extension("mp4").as_str()).to_equal("mp4")
    s.expect(file_extension("TNOTE")).to_equal(file_extension("tnote"))
  })
}

///|
test "FileExtension refuses an empty text and each other character" {
  let rule = (text : String) => {
    try {
      ignore(@extension.FileExtension(text))
      None
    } catch {
      InvalidFileExtension(rule~, ..) => Some(rule)
    }
  }
  @expect.expect_all(s => {
    s.expect(rule("")).to_equal(Some(Empty))
    for
      text in [".tnote", "t.note", "t note", "tnote/", "t-note", "t_note", "é"] {
      s.expect(rule(text)).to_equal(Some(InvalidCharacter))
    }
    s.expect(rule("tnote")).to_equal(None)
  })
}

///|
test "FileExtension accepts the first and the last character of each range, and refuses the character before and after it" {
  let rule = (text : String) => {
    try {
      ignore(@extension.FileExtension(text))
      None
    } catch {
      InvalidFileExtension(rule~, ..) => Some(rule)
    }
  }
  @expect.expect_all(s => {
    // The ranges are `0` to `9`, `A` to `Z` and `a` to `z`.
    for text in ["0", "9", "A", "Z", "a", "z"] {
      s.expect(rule(text)).to_equal(None)
    }
    // `/` is before `0`, `:` is after `9`, `@` is before `A`, `[` is after
    // `Z`, the grave accent is before `a`, and `{` is after `z`.
    for text in ["/", ":", "@", "[", "`", "{"] {
      s.expect(rule(text)).to_equal(Some(InvalidCharacter))
    }
    s.expect(file_extension("AZ09az").as_str()).to_equal("az09az")
  })
}

///|
test "StructureDeclaration has one or more file extensions, each one time" {
  let declaration = declared("team-notes", "text/x-team-notes", [
    "tnote", "TNOTE", "tn2",
  ])
  let empty = try {
    ignore(
      @extension.StructureDeclaration(make_name("team-notes"), team_notes(), []),
    )
    None
  } catch {
    error => Some(error)
  }
  @expect.expect_all(s => {
    s
    .expect(declaration.file_extensions.map(e => e.as_str()))
    .to_equal(["tnote", "tn2"])
    s
    .expect(declaration.has_file_extension(file_extension("TN2")))
    .to_equal(true)
    s
    .expect(declaration.has_file_extension(file_extension("md")))
    .to_equal(false)
    s.expect(empty).to_equal(Some(NoFileExtension))
  })
}

///|
test "Structure provider of an extension: outline of a release note" {
  let port = ScriptedPort::{ replies: [example_reply], requests: [], }
  let questions = Ref(0)
  let provider : &@view.StructureProvider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Loaded(port)), questions),
  )
  @expect.expect_all(s => {
    s.expect(provider.media_type().as_str()).to_equal("text/x-team-notes")
    s.expect(provider.extensions()).to_equal(["tnote"])
    s
    .expect(provider_text(provider))
    .to_equal("0 Section 1 0-24 \"Fixes\"\n0.0 Paragraph 6-24\n")
    // The request is the outline request of the contract.
    s
    .expect(port.requests)
    .to_equal([@extension.outline_request(team_notes(), doc(example_text))])
  })
}

///|
test "Structure provider of an extension: provider that no caller asks" {
  let port = ScriptedPort::{ replies: [example_reply], requests: [], }
  let questions = Ref(0)
  let provider : &@view.StructureProvider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Loaded(port)), questions),
  )
  // The media type and the file extensions are from the declaration.
  ignore(provider.media_type())
  ignore(provider.extensions())
  @expect.expect_all(s => {
    s.expect(questions.val).to_equal(0)
    s.expect(port.requests.length()).to_equal(0)
  })
}

///|
test "Extension that gives no outline: extension without a permit" {
  let questions = Ref(0)
  let reason = "the file `mission-control.toml` of a project declares it, and the user configuration does not have the permit `extensions.project = \"allow\"`"
  let provider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Unavailable(NoPermit(reason))), questions),
  )
  @expect.expect(provider_text(provider)).to_equal(
    "ParseFailed text/x-team-notes: the extension `team-notes` is unavailable: \{reason}",
  )
}

///|
test "Extension that gives no outline: each reason of an unavailable extension" {
  let text = (reason : @extension.UnavailableReason) => {
    provider_text(
      @extension.ExtensionStructureProvider(
        team_notes_declaration(),
        counted_set(Some(Unavailable(reason)), Ref(0)),
      ),
    )
  }
  let prefix = "ParseFailed text/x-team-notes: the extension `team-notes` is unavailable: "
  @expect.expect_all(s => {
    s
    .expect(text(NoHost))
    .to_equal("\{prefix}the program has no extension host")
    s
    .expect(text(FileRefused("the file `notes.wasm` is absent")))
    .to_equal("\{prefix}the file `notes.wasm` is absent")
    s
    .expect(text(DigestDifferent("the digests are different")))
    .to_equal("\{prefix}the digests are different")
    s
    .expect(text(LoadFailed(@extension.GuestMessage("not a module"))))
    .to_equal("\{prefix}the module did not load: not a module")
  })
}

///|
test "Extension that gives no outline: no extension has the name" {
  let provider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(None, Ref(0)),
  )
  @expect.expect(provider_text(provider)).to_equal(
    "ParseFailed text/x-team-notes: no extension has the name `team-notes`",
  )
}

///|
test "Extension that gives no outline: error of the guest" {
  let port = failing_port(Guest(@extension.GuestMessage("line 3: no heading")))
  let provider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Loaded(port)), Ref(0)),
  )
  @expect.expect(provider_text(provider)).to_equal(
    "ParseFailed text/x-team-notes: the extension `team-notes` gave no outline: it reported the error: line 3: no heading",
  )
}

///|
test "Extension that gives no outline: each cause of a failed call" {
  let text = (error : @extension.ExtensionCallError) => {
    provider_text(
      @extension.ExtensionStructureProvider(
        team_notes_declaration(),
        counted_set(Some(Loaded(failing_port(error))), Ref(0)),
      ),
    )
  }
  let prefix = "ParseFailed text/x-team-notes: the extension `team-notes` gave no outline: "
  @expect.expect_all(s => {
    s
    .expect(text(TimeLimit))
    .to_equal("\{prefix}the call reached the time limit")
    s
    .expect(text(InstructionLimit))
    .to_equal("\{prefix}the call reached the instruction limit")
    s
    .expect(text(MemoryLimit(GuestMemory)))
    .to_equal("\{prefix}the call reached the memory limit")
    s
    .expect(text(MemoryLimit(TransferMemory)))
    .to_equal(
      "\{prefix}the call reached the fixed memory limit for a request and a reply",
    )
    s
    .expect(text(NoExport(@extension.ExportName::outline())))
    .to_equal("\{prefix}it has no export `outline_v1`")
    s
    .expect(text(Denied(@extension.GuestMessage("http_request"))))
    .to_equal(
      "\{prefix}it asked for a capability that the host does not give: http_request",
    )
    s
    .expect(text(Engine(@extension.GuestMessage("unreachable"))))
    .to_equal("\{prefix}the call failed in the engine: unreachable")
    s
    .expect(text(Stopped(FailedCalls)))
    .to_equal(
      "\{prefix}the host stopped the extension, because four of its calls failed",
    )
    s
    .expect(text(Stopped(TotalTime)))
    .to_equal(
      "\{prefix}the host stopped the extension, because its calls reached the limit for their total time",
    )
  })
}

///|
test "Extension that gives no outline: reply with a range after the end of the text" {
  let port = ScriptedPort::{
    replies: [one_part(paragraph(0, 500))],
    requests: [],
  }
  let provider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Loaded(port)), Ref(0)),
  )
  let text = provider_text(provider)
  @expect.expect_all(s => {
    // A reply of a guest is input: it is `ParseFailed`, and not the error of
    // a provider of the product, and the caller gets no part of it.
    s
    .expect(
      text.has_prefix(
        "ParseFailed text/x-team-notes: the extension `team-notes` gave a reply that is not an outline: the parts break an outline rule: ",
      ),
    )
    .to_equal(true)
    s.expect(text.contains("RangePastTextEnd")).to_equal(true)
  })
}

///|
test "Extension that gives no outline: reply that is not of the contract" {
  let text = (reply : String) => {
    provider_text(
      @extension.ExtensionStructureProvider(
        team_notes_declaration(),
        counted_set(
          Some(Loaded(ScriptedPort::{ replies: [reply], requests: [], })),
          Ref(0),
        ),
      ),
    )
  }
  let prefix = "ParseFailed text/x-team-notes: the extension `team-notes` gave a reply that is not an outline: "
  @expect.expect_all(s => {
    s
    .expect(text("{\"parts\":{}}"))
    .to_equal("\{prefix}the value at `$.parts` is not an array")
    s
    .expect(text("{\"parts\":null}"))
    .to_equal("\{prefix}the value at `$.parts` is null")
    s
    .expect(text("{\"parts\":[],\"version\":1}"))
    .to_equal(
      "\{prefix}the object at `$` has the key `version`, which the contract does not have",
    )
    s
    .expect(text("{}"))
    .to_equal("\{prefix}the object at `$` does not have the key `parts`")
    s
    .expect(
      text("{\"parts\":[").has_prefix(
        "\{prefix}the reply is not one JSON document",
      ),
    )
    .to_equal(true)
  })
}

///|
test "Extension that gives no outline: reply above a limit of the provider" {
  let port = ScriptedPort::{ replies: [example_reply], requests: [], }
  let provider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Loaded(port)), Ref(0)),
    limits=limits(parts=1),
  )
  @expect.expect(provider_text(provider)).to_equal(
    "ParseFailed text/x-team-notes: the extension `team-notes` gave a reply that is not an outline: the reply has more than 1 parts",
  )
}

///|
test "Same text, same outline: two calls of an extension with one text" {
  let port = ScriptedPort::{ replies: [example_reply], requests: [], }
  let provider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Loaded(port)), Ref(0)),
  )
  let first = provider_text(provider)
  let second = provider_text(provider)
  guard port.requests is [first_request, second_request] else {
    fail("the provider made \{port.requests.length()} calls, not two")
  }
  @expect.expect_all(s => {
    s.expect(first_request).to_equal(second_request)
    s.expect(first).to_equal(second)
    s.expect(first).to_equal("0 Section 1 0-24 \"Fixes\"\n0.0 Paragraph 6-24\n")
  })
}

///|
test "Same text, same outline: guest that counts its calls" {
  let reply = (title : String) => {
    "{\"parts\":[{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"\{title}\",\"selector\":\{span(0, 24)}}]}"
  }
  let port = ScriptedPort::{
    replies: [reply("Fixes 0"), reply("Fixes 1")],
    requests: [],
  }
  let provider = @extension.ExtensionStructureProvider(
    team_notes_declaration(),
    counted_set(Some(Loaded(port)), Ref(0)),
  )
  let first = provider_text(provider)
  let second = provider_text(provider)
  guard port.requests is [first_request, second_request] else {
    fail("the provider made \{port.requests.length()} calls, not two")
  }
  @expect.expect_all(s => {
    // The provider promises equal requests, and equal outlines for equal
    // replies. The replies are from the guest.
    s.expect(first_request).to_equal(second_request)
    s.expect(first).to_equal("0 Section 1 0-24 \"Fixes 0\"\n")
    s.expect(second).to_equal("0 Section 1 0-24 \"Fixes 1\"\n")
  })
}

///|
test "Provider registry with extensions: Markdown and one extension" {
  let declarations = [team_notes_declaration()]
  let plan = @extension.StructurePlan(built_in(), declarations[:])
  let questions = Ref(0)
  let registry = plan.registry(counted_set(None, questions))
  @expect.expect_all(s => {
    s.expect(plan.problems()).to_equal([])
    s
    .expect(provider_name(registry, declarations, "docs/guide.md"))
    .to_equal("markdown")
    s
    .expect(provider_name(registry, declarations, "releases/1.4.TNOTE"))
    .to_equal("team-notes")
    s
    .expect(provider_name(registry, declarations, "data/table.csv"))
    .to_equal("none")
    // The registry asks the set no question.
    s.expect(questions.val).to_equal(0)
  })
}

///|
test "Provider registry with extensions: extension that names the extension of Markdown" {
  let declarations = [declared("team-notes", "text/x-team-notes", ["md"])]
  let plan = @extension.StructurePlan(built_in(), declarations[:])
  let registry = plan.registry(@extension.ExtensionSet::empty())
  guard plan.problems()[:] is [problem] else {
    fail("the plan has \{plan.problems().length()} problems, not one")
  }
  @expect.expect_all(s => {
    s
    .expect(provider_name(registry, declarations, "docs/guide.md"))
    .to_equal("markdown")
    s
    .expect(registry.provider_for_media_type(team_notes()) is None)
    .to_equal(true)
    s.expect(problem.extension.as_str()).to_equal("team-notes")
    s.expect(problem.claim).to_equal(FileExtensionClaim(file_extension("md")))
    s
    .expect(problem.holder)
    .to_equal(BuiltInProvider(@view.MediaType::markdown()))
    s
    .expect(problem.message())
    .to_equal(
      "the extension `team-notes` is not a structure provider: the Markdown provider has the file extension `md`",
    )
  })
}

///|
test "Provider registry with extensions: extension that names the media type of Markdown" {
  let declarations = [declared("team-notes", "Text/Markdown", ["tnote"])]
  let plan = @extension.StructurePlan(built_in(), declarations[:])
  let registry = plan.registry(@extension.ExtensionSet::empty())
  @expect.expect_all(s => {
    s
    .expect(provider_name(registry, declarations, "releases/1.4.tnote"))
    .to_equal("none")
    s
    .expect(plan.problems().map(problem => problem.message()))
    .to_equal([
      "the extension `team-notes` is not a structure provider: the Markdown provider has the media type `text/markdown`",
    ])
  })
}

///|
test "Provider registry with extensions: two extensions for one media type" {
  // The order of the declarations does not change the result.
  for
    declarations in [
      [
        declared("team-notes", "text/x-team-notes", ["tnote"]),
        declared("alpha-notes", "text/x-team-notes", ["anote"]),
      ],
      [
        declared("alpha-notes", "text/x-team-notes", ["anote"]),
        declared("team-notes", "text/x-team-notes", ["tnote"]),
      ],
    ] {
    let plan = @extension.StructurePlan(built_in(), declarations[:])
    let registry = plan.registry(@extension.ExtensionSet::empty())
    @expect.expect_all(s => {
      s
      .expect(provider_name(registry, declarations, "notes/a.anote"))
      .to_equal("alpha-notes")
      s
      .expect(provider_name(registry, declarations, "notes/a.tnote"))
      .to_equal("none")
      s
      .expect(plan.problems().map(problem => problem.message()))
      .to_equal([
        "the extension `team-notes` is not a structure provider: the extension `alpha-notes` has the media type `text/x-team-notes`",
      ])
    })
  }
}

///|
test "Provider registry with extensions: two extensions for one file extension" {
  let declarations = [
    declared("team-notes", "text/x-team-notes", ["tnote"]),
    declared("alpha-notes", "text/x-alpha-notes", ["TNOTE"]),
  ]
  let plan = @extension.StructurePlan(built_in(), declarations[:])
  let registry = plan.registry(@extension.ExtensionSet::empty())
  @expect.expect_all(s => {
    s
    .expect(provider_name(registry, declarations, "notes/a.tnote"))
    .to_equal("alpha-notes")
    s
    .expect(plan.problems().map(problem => problem.message()))
    .to_equal([
      "the extension `team-notes` is not a structure provider: the extension `alpha-notes` has the file extension `tnote`",
    ])
  })
}

///|
test "Provider registry with extensions: a refused declaration takes nothing from a later one" {
  // `alpha-notes` is refused for `md`, so `team-notes` has `tnote`.
  let declarations = [
    declared("alpha-notes", "text/x-alpha-notes", ["tnote", "md"]),
    declared("team-notes", "text/x-team-notes", ["tnote"]),
  ]
  let plan = @extension.StructurePlan(built_in(), declarations[:])
  let registry = plan.registry(@extension.ExtensionSet::empty())
  @expect.expect_all(s => {
    s
    .expect(provider_name(registry, declarations, "notes/a.tnote"))
    .to_equal("team-notes")
    s
    .expect(plan.problems().map(problem => problem.extension.as_str()))
    .to_equal(["alpha-notes"])
  })
}

///|
test "Structure declaration of a path: path of a registered declaration" {
  let plan = @extension.StructurePlan(built_in(), [team_notes_declaration()])
  @expect.expect_all(s => {
    s
    .expect(
      plan
      .extension_for(workspace_path("releases/1.4.TNOTE"))
      .map(name => name.as_str()),
    )
    .to_equal(Some("team-notes"))
    s
    .expect(plan.refusal_for(workspace_path("releases/1.4.TNOTE")))
    .to_equal(None)
  })
}

///|
test "Structure declaration of a path: Markdown path and a declaration that names the extension of Markdown" {
  let plan = @extension.StructurePlan(built_in(), [
    declared("team-notes", "text/x-team-notes", ["tnote", "md"]),
  ])
  let path = workspace_path("docs/guide.md")
  @expect.expect_all(s => {
    s.expect(plan.extension_for(path)).to_equal(None)
    s.expect(plan.refusal_for(path)).to_equal(None)
  })
}

///|
test "Structure declaration of a path: path of a refused declaration" {
  let plan = @extension.StructurePlan(built_in(), [
    declared("team-notes", "text/x-team-notes", ["tnote", "md"]),
  ])
  let path = workspace_path("releases/1.4.tnote")
  @expect.expect_all(s => {
    s.expect(plan.extension_for(path)).to_equal(None)
    s
    .expect(plan.refusal_for(path).map(problem => problem.message()))
    .to_equal(
      Some(
        "the extension `team-notes` is not a structure provider: the Markdown provider has the file extension `md`",
      ),
    )
  })
}

///|
test "Structure declaration of a path: path that no declaration names" {
  let plan = @extension.StructurePlan(built_in(), [team_notes_declaration()])
  @expect.expect_all(s => {
    for text in ["data/table.csv", "Makefile", "notes/.tnote", "notes/a.tnöte"] {
      let path = workspace_path(text)
      s.expect(plan.extension_for(path)).to_equal(None)
      s.expect(plan.refusal_for(path)).to_equal(None)
    }
  })
}

///|
test "Structure declaration of a path: a plan without declarations" {
  let plan = @extension.StructurePlan(built_in(), [])
  let path = workspace_path("releases/1.4.tnote")
  @expect.expect_all(s => {
    s.expect(plan.problems()).to_equal([])
    s.expect(plan.extension_for(path)).to_equal(None)
    s.expect(plan.refusal_for(path)).to_equal(None)
  })
}
