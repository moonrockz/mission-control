///|
priv struct IntentWorld {
  files : Map[String, String]
  folders : Map[String, Bool]
  mut last_intent : @app.WorkspaceIntent?
  mut last_spec : @app.WirePacketDocument?
  mut last_tasks_doc : @app.WirePacketDocument?
}

///|
fn IntentWorld::IntentWorld() -> IntentWorld {
  {
    files: Map([]),
    folders: Map([]),
    last_intent: None,
    last_spec: None,
    last_tasks_doc: None,
  }
}

///|
fn IntentWorld::add_file(
  self : IntentWorld,
  path : String,
  content : String,
) -> Unit {
  self.files[path] = content
  let segs = path.split("/").map(s => s.to_owned()).collect()
  let mut cur = ""
  for i in 0..<(segs.length() - 1) {
    let seg = segs[i]
    if seg.is_empty() {
      continue
    }
    cur = cur + "/" + seg
    self.folders[cur] = true
  }
}

///|
fn IntentWorld::machine(self : IntentWorld) -> @server.FakeMachine {
  @server.FakeMachine::FakeMachine(
    on_look=path => {
      let key = path.to_string()
      if self.files.contains(key) {
        File
      } else if self.folders.contains(key) {
        Folder
      } else {
        Missing
      }
    },
    on_names=path => {
      let dir = path.to_string()
      guard self.folders.contains(dir) else { return Missing }
      let prefix = dir + "/"
      let seen : Map[String, Bool] = Map([])
      let out : Array[String] = []
      let collect_from = (p : String) => {
        if p.has_prefix(prefix) {
          let rest = p[prefix.length():].to_owned()
          let child = match rest.split_once("/") {
            Some((first, _)) => first.to_owned()
            None => rest
          }
          if !child.is_empty() && !seen.contains(child) {
            seen[child] = true
            out.push(child)
          }
        }
      }
      for p in self.files.keys() {
        collect_from(p)
      }
      for p in self.folders.keys() {
        collect_from(p)
      }
      out.sort()
      Entries(ReadOnlyArray::from_array(out))
    },
    on_read_file=path => {
      match self.files.get(path.to_string()) {
        Some(content) => Found(content)
        None => Missing
      }
    },
    on_real_path=path => {
      let key = path.to_string()
      if self.files.contains(key) || self.folders.contains(key) {
        Resolved(path)
      } else {
        Missing
      }
    },
  )
}

///|
/// The proposed requirements specification of the change `slug` at `path`.
fn IntentWorld::proposed_spec(
  self : IntentWorld,
  slug : String,
  path : String,
) -> @app.WirePacketDocument raise {
  let intent = self.last_intent.unwrap()
  let item = intent.items.iter().find_first(i => i.slug == slug).unwrap()
  let doc = item.packet.documents
    .iter()
    .find_first(d => d.path == path)
    .unwrap()
  @expect.expect(doc.role).to_equal(RequirementsSpecification(Proposed))
  doc
}

///|
impl @moonspec.World for IntentWorld with fn configure(self, setup) {
  setup.given1("an intent workspace at {string}", (path : String) => {
    self.folders[path] = true
  })
  setup.given2("the intent file {string} contains:", (
    path : String,
    doc : @moonspec.DocString,
  ) => self.add_file(path, doc.content))
  setup.when1("`list_workspace_intent` runs for {string}", (raw_root : String) => {
    let root = @core.FolderPath::FolderPath(raw_root, Linux)
    let ws_id = @core.workspace_id_of(root)
    let machine = self.machine()
    let intent = machine.answer_sync(
      @core.inspect_workspace_intent(ws_id, root),
    )
    self.last_intent = Some(intent)
  })
  setup.then3(
    "the change {string} has the proposed requirements specification {string} with {int} requirement",
    (slug : String, path : String, expected : Int32) => {
      let doc = self.proposed_spec(slug, path)
      @expect.expect(doc.requirements.length()).to_equal(expected)
      self.last_spec = Some(doc)
    },
  )
  setup.then3(
    "the change {string} has the proposed requirements specification {string} with {int} requirements",
    (slug : String, path : String, expected : Int32) => {
      let doc = self.proposed_spec(slug, path)
      @expect.expect(doc.requirements.length()).to_equal(expected)
      self.last_spec = Some(doc)
    },
  )
  setup.then2(
    "the current requirements specification {string} has {int} requirement",
    (path : String, expected : Int32) => {
      let intent = self.last_intent.unwrap()
      let doc = intent.specs.iter().find_first(d => d.path == path).unwrap()
      @expect.expect(doc.role).to_equal(RequirementsSpecification(Current))
      @expect.expect(doc.requirements.length()).to_equal(expected)
      self.last_spec = Some(doc)
    },
  )
  setup.then3(
    "requirement {int} of that specification has the change {string} and the title {string}",
    (idx : Int32, change : String, title : String) => {
      let doc = self.last_spec.unwrap()
      let req = doc.requirements[idx]
      @expect.expect(req.change.map(c => c.label())).to_equal(Some(change))
      @expect.expect(req.title).to_equal(title)
    },
  )
  setup.then2(
    "requirement {int} of that specification has no change and the title {string}",
    (idx : Int32, title : String) => {
      let doc = self.last_spec.unwrap()
      let req = doc.requirements[idx]
      @expect.expect(req.change).to_equal(None)
      @expect.expect(req.title).to_equal(title)
    },
  )
  setup.then3(
    "requirement {int} of that specification is renamed from {string} to {string}",
    (idx : Int32, from : String, to : String) => {
      let doc = self.last_spec.unwrap()
      let req = doc.requirements[idx]
      @expect.expect(req.change).to_equal(Some(Renamed(from~)))
      @expect.expect(req.title).to_equal(to)
      @expect.expect(req.text).to_equal("")
      @expect.expect(req.scenarios.length()).to_equal(0)
    },
  )
  setup.then2("the change {string} has tasks document with {int} task", (
    slug : String,
    expected : Int32,
  ) => {
    let intent = self.last_intent.unwrap()
    let item = intent.items.iter().find_first(i => i.slug == slug).unwrap()
    let doc = item.packet.documents
      .iter()
      .find_first(d => d.role == Tasks)
      .unwrap()
    @expect.expect(doc.tasks.length()).to_equal(expected)
    self.last_tasks_doc = Some(doc)
  })
  setup.then4(
    "task {int} has code {string}, label {string}, and completed {string}",
    (idx : Int32, code : String, label : String, completed : String) => {
      let doc = self.last_tasks_doc.unwrap()
      let task = doc.tasks[idx]
      @expect.expect(task.code).to_equal(code)
      @expect.expect(task.label).to_equal(label)
      @expect.expect(task.completed.to_string()).to_equal(completed)
    },
  )
  setup.then2("the intent projection has {int} {string} diagnostics", (
    expected : Int32,
    kind : String,
  ) => {
    let intent = self.last_intent.unwrap()
    let actual = intent.diagnostics.iter().filter(d => d.kind == kind).count()
    @expect.expect(actual).to_equal(expected)
  })
}

///|
async test "acceptance: openspec intent projection from ResourceView (ADP-1)" {
  @moonspec.run_or_fail(
    () => IntentWorld::IntentWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "workspace-acceptance/features/openspec_intent.feature",
      ),
    ]),
  )
}
