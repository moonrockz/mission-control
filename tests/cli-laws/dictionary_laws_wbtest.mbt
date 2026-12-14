// Laws of the dictionary commands, with the files of a workspace in memory.
// The commands are async, so each law is an async test that goes through cases
// from a fixed seed. A case that fails names its label and its platform.

///|
let no_server : @command.LaunchFailure = NotReachable(
  "These laws have no server.",
)

///|
/// A launcher of servers that starts nothing. A dictionary command does not
/// call it.
priv struct NoServer {}

///|
impl @command.Launcher for NoServer with fn start(_, _, _, late~) {
  ignore(late)
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn start_desktop(_, _, folder~, late~) {
  ignore((folder, late))
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn running(_, _) {
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn link(_, _, _, _) {
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn code(_, _, _) {
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn call(_, _, _, _) {
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn post_tool_json(_, _, _, _) {
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn post_hosted_tool_json(
  _,
  server_url~,
  token~,
  path~,
  body~,
) {
  ignore((server_url, token, path, body))
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn stream_agent_session(
  _,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((session_id, after, turn_id, on_event))
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn probe_agent_providers(_, _) {
  []
}

///|
impl @command.Launcher for NoServer with fn stop(_, _) {
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn serve(
  _,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((ready, permit, extension_host))
  raise no_server
}

///|
impl @command.Launcher for NoServer with fn open_browser(_, _) {
  NotOpened("these laws have no browser")
}

///|
impl @command.Launcher for NoServer with fn copy_to_clipboard(_, _) {
  Skipped("these laws have no clipboard")
}

///|
/// A host for a dictionary command with the files of a workspace in memory.
fn dictionary_host(
  files : @command.MemoryFiles,
  platform : @config.Platform,
  working_dir : String,
) -> @command.Host {
  let store = @memory.MemoryStore()
  {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir,
    env_vars: Map([]),
    platform: Some(platform),
    read_stdin: fn() { "" },
    read_stdin_line: None,
    clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
    launcher: NoServer::{ },
    desktop_app: (_, _) => {
      raise @desktop.ProviderError::Failed("These laws have no desktop app.")
    },
    log: (_, work) => (work(@logging.null_logger()), NoSteps),
    real_folder: fn(folder) noraise { folder },
    real_folder_strict: fn(folder) noraise { Some(folder) },
    write: fn(_) noraise {  },
    stderr_is_terminal: false,
    extension_host: None,
    workspace_files: files,
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
}

///|
/// A workspace root of a platform, with its local dictionary folder.
priv struct LawRoot {
  platform : @config.Platform
  path_platform : @core.Platform
  root : String
}

///|
let law_roots : ReadOnlyArray[LawRoot] = [
  { platform: Linux, path_platform: Linux, root: "/work/app", },
  { platform: Windows, path_platform: Windows, root: "C:\\work\\app", },
]

///|
fn LawRoot::folder(self : LawRoot) -> @core.FolderPath {
  @core.FolderPath::FolderPath(self.root, self.path_platform) catch {
    _ => abort("a workspace root is an absolute path")
  }
}

///|
/// The parts of a generated label or definition: words with capital letters,
/// digits, signs that a slug does not keep, characters that Turtle and JSON
/// escape, and characters outside ASCII.
let law_words : ReadOnlyArray[String] = [
  "Stage", "work", "item", "C#", "C++", "v2", "a/b", "Über", "目標", "quote\"mark",
  "back\\slash", "it's", "(draft)", "x_y", "A.B", "100%", "né", "Wave-plan",
]

///|
/// The next state of a small generator with a fixed seed.
fn next_state(state : UInt32) -> UInt32 {
  state * 1664525U + 1013904223U
}

///|
/// A text of one to four words that the state chooses. It has no space at its
/// start or at its end, and it does not start with `-`.
fn text_of_state(state : UInt32) -> (String, UInt32) {
  let mut state = next_state(state)
  let count = 1 + ((state >> 8) % 4U).reinterpret_as_int()
  let words : Array[String] = []
  for _ in 0..<count {
    state = next_state(state)
    let index = ((state >> 8) % law_words.length().reinterpret_as_uint()).reinterpret_as_int()
    words.push(law_words[index])
  }
  (words.join(" "), state)
}

///|
fn records_of_outcome(
  outcome : @command.Outcome,
) -> Array[@output.Record] raise {
  outcome.lines.filter_map(line => {
    match line {
      Stdout(text) => Some(@output.Line::parse(text).record())
      _ => None
    }
  })
}

///|
fn errors_of_outcome(outcome : @command.Outcome) -> String {
  outcome.lines
  .filter_map(line => if line is Stderr(text) { Some(text) } else { None })
  .join("\n")
}

///|
/// Each path of a record of a dictionary command.
fn record_paths(record : @output.Record) -> Array[String] {
  match record {
    DictionaryTerm(term) => term.file.map_or([], file => [file])
    DictionaryWrite(write) => [write.file]
    DictionaryFinding(finding) => [finding.file]
    Error(error) => error.path.map_or([], path => [path])
    _ => []
  }
}

///|
async test "law: add and then show give the label and the definition, a second add is refused, and each path has / on each platform" {
  let local_file = ".mission-control/dictionary/local.ttl"
  let mut state = 0x5eed_0506U
  for case in 0..<60 {
    let (label, after_label) = text_of_state(state)
    let (definition, after_definition) = text_of_state(after_label)
    state = after_definition
    let texts : Array[String] = []
    for root in law_roots {
      let name = "case \{case}, label '\{label}', root \{root.root}"
      let files = @command.MemoryFiles::new()
      let folder = @core.local_dictionary_folder(root.folder())
      files.add_folder(folder)
      let host = dictionary_host(files, root.platform, root.root)
      let file = @core.local_dictionary_file(
        root.folder(),
        @core.DictionaryFilePath::local_file(),
      )
      // Add makes the concept.
      let added = @command.execute(
        [
          "dictionary", "add", label, "--definition", definition, "--format", "jsonl",
        ],
        host,
      )
      @expect.expect(
        added.exit.to_int(),
        label="\{name}: \{errors_of_outcome(added)}",
      ).to_equal(0)
      let added_records = records_of_outcome(added)
      guard added_records is [DictionaryWrite(write)] else {
        fail("\{name}: add gave \{added_records.length()} records")
      }
      @expect.expect((write.file, write.changed), label=name).to_equal(
        (local_file, true),
      )
      guard write.change is Add(iri~, label=added_label) else {
        fail("\{name}: the change is not an add")
      }
      @expect.expect(added_label, label=name).to_equal(label)
      // Show gives the same label and definition.
      let shown = @command.execute(
        ["dictionary", "show", "--format", "jsonl"],
        host,
      )
      @expect.expect(
        shown.exit.to_int(),
        label="\{name}: \{errors_of_outcome(shown)}",
      ).to_equal(0)
      let shown_records = records_of_outcome(shown)
      guard shown_records is [DictionaryTerm(term)] else {
        fail("\{name}: show gave \{shown_records.length()} records")
      }
      @expect.expect(
        (term.iri, term.label, term.definition, term.file),
        label=name,
      ).to_equal((iri, label, Some(definition), Some(local_file)))
      // A second add of the label, in a different case of the letters, is
      // refused and changes no file.
      let before = files.text(file)
      let again = @command.execute(
        [
          "dictionary",
          "add",
          label.to_upper(),
          "--definition",
          "A second definition.",
          "--format",
          "jsonl",
        ],
        host,
      )
      @expect.expect(again.exit.to_int(), label=name).to_equal(1)
      @expect.expect(files.text(file), label=name).to_equal(before)
      let again_records = records_of_outcome(again)
      guard again_records is [Error(_)] else {
        fail("\{name}: the second add gave no error record")
      }
      // Each path of the output has `/` between the names.
      for record in added_records + shown_records + again_records {
        for path in record_paths(record) {
          @expect.expect(path.contains("\\"), label="\{name}: \{path}").to_equal(
            false,
          )
        }
      }
      guard before is Some(text) else { fail("\{name}: no file") }
      texts.push(text)
    }
    // The file has the same bytes on each platform.
    @expect.expect(texts[1], label="case \{case}, label '\{label}'").to_equal(
      texts[0],
    )
  }
}
