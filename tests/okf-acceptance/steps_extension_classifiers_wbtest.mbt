// The scenarios of the capability `okf/extension-classifiers`, with a test
// double for the call port of the extension `team-facts`. Each scenario has
// the name of its scenario in the specification.

///|
/// The rule pack of the example: `rules/notes.yaml` of the policy root.
let cw_example_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    extension: team-facts
  #|

///|
/// The rule pack of the example for each document.
let cw_plain_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    extension: team-facts
  #|

///|
/// A document in which the range of the paragraph `0.0` is 6 to 40.
let cw_short_note : String = "## Ab\nPAY-1042 No crash on start of app.\n"

///|
/// A release note whose only fix has the ticket that the caller gives.
fn cw_release_note(ticket : String) -> String {
  "---\ntype: Release Note\n---\n## Fixes\n\n\{ticket} No crash on start.\n"
}

///|
/// A text with one surrogate that is not in a pair.
fn cw_lone_surrogate() -> String {
  let buf = StringBuilder()
  buf.write_char((0xD83D).unsafe_to_char())
  buf.to_string()
}

///|
/// The items of a list in a step, which has `, ` between two items.
fn cw_items(list : String) -> Array[String] {
  list
  .split(", ")
  .map(item => item.to_owned())
  .filter(item => !item.is_empty())
  .collect()
}

///|
fn cw_sorted(items : Array[String]) -> Array[String] {
  let sorted = items.copy()
  sorted.sort_by((a, b) => @okf.lexical_compare(a, b))
  sorted
}

///|
fn cw_label(name : String) -> @okf.BundleLabel raise {
  @okf.BundleLabel(name)
}

///|
fn cw_pack(path : String, yaml : String) -> @packs.RuleSource raise {
  PackSource(@packs.PackLoad::read(@packs.PackOrigin(path), yaml))
}

///|
fn cw_json(text : String) -> Json raise {
  @json.parse(text) catch {
    _ => fail("the text is not a JSON document: \{text}")
  }
}

///|
fn cw_field(json : Json, key : String) -> Json {
  match json {
    Object(fields) => fields.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
fn cw_keys(json : Json) -> Array[String] {
  match json {
    Object(fields) => cw_sorted(fields.keys().collect())
    _ => []
  }
}

///|
fn cw_count(text : String, wanted : Char) -> Int32 {
  let mut count = 0
  for char in text {
    if char == wanted {
      count += 1
    }
  }
  count
}

///|
/// True when the text starts with a ticket, such as `PAY-1042`.
fn cw_starts_with_ticket(text : String) -> Bool {
  guard text.length() >= 8 else { return false }
  for index in 0..<8 {
    let unit = text.code_unit_at(index).to_int()
    let ok = if index < 3 {
      unit >= 'A'.to_int() && unit <= 'Z'.to_int()
    } else if index == 3 {
      unit == '-'.to_int()
    } else {
      unit >= '0'.to_int() && unit <= '9'.to_int()
    }
    guard ok else { return false }
  }
  true
}

///|
/// The guest of the example, as a function of its request: each paragraph
/// that starts with a ticket gets the fact `type: Fix`, and the range of the
/// ticket gets the fact `ticket`.
fn cw_example_reply(request : String) -> String {
  let facts : Array[String] = []
  let parsed = @json.parse(request) catch { _ => Json::null() }
  let view = cw_field(parsed, "view")
  guard cw_field(view, "parts") is Array(parts) &&
    cw_field(view, "lines") is Array(lines) else {
    return "{\"facts\":[]}"
  }
  for part in parts {
    guard part
      is {
        "kind": String("paragraph"),
        "key": String(key),
        "start": Number(start, ..),
        ..
      } else {
      continue
    }
    for line in lines {
      guard line
        is { "start": Number(line_start, ..), "text": String(text), .. } &&
        line_start == start else {
        continue
      }
      if cw_starts_with_ticket(text) {
        let from = start.to_int()
        let to = from + 8
        let ticket = text[:8].to_owned()
        facts.push("{\"part\":\"\{key}\",\"key\":\"type\",\"value\":\"Fix\"}")
        facts.push(
          "{\"part\":\"\{key}\",\"start\":\{from},\"end\":\{to},\"key\":\"ticket\",\"value\":\"\{ticket}\"}",
        )
      }
      break
    }
  }
  "{\"facts\":[" + facts.join(",") + "]}"
}

///|
/// The guest of the test double.
priv enum ClassifierGuest {
  /// The guest of the example.
  Example
  /// One fact about the part `0`, whose value is the number of the earlier
  /// requests of the call port.
  Counting
  /// One reply for each request.
  Fixed(String)
  /// This number of fact objects about the part `0`.
  ManyFacts(Int32)
  /// One fact whose value is a list that is nested this number of levels.
  Nested(Int32)
  /// Each call ends with this error.
  Failing(@extension.ExtensionCallError)
}

///|
fn ClassifierGuest::reply(
  self : ClassifierGuest,
  earlier : Int32,
  request : String,
) -> String raise @extension.ExtensionCallError {
  match self {
    Example => cw_example_reply(request)
    Counting =>
      "{\"facts\":[{\"part\":\"0\",\"key\":\"count\",\"value\":\"\{earlier}\"}]}"
    Fixed(reply) => reply
    ManyFacts(count) => {
      let facts : Array[String] = []
      for index in 0..<count {
        facts.push("{\"part\":\"0\",\"key\":\"k\",\"value\":\"v\{index}\"}")
      }
      "{\"facts\":[" + facts.join(",") + "]}"
    }
    Nested(levels) =>
      "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":" +
      "[".repeat(levels) +
      "]".repeat(levels) +
      "}]}"
    Failing(error) => raise error
  }
}

///|
/// A call port for the extension `team-facts`. It records each request in
/// its world. As the host does, it stops after four failed calls.
priv struct ClassifierPort {
  world : ClassifierWorld
  mut requests : Int32
  mut failures : Int32
  mut stop : @extension.StopReason?
}

///|
impl @extension.ExtensionPort for ClassifierPort with fn call(
  self,
  _export_name,
  request,
) {
  if self.stop is Some(reason) {
    raise Stopped(reason)
  }
  let (text, valid) = try @utf8.decode(request) catch {
    _ => (@utf8.decode_lossy(request), false)
  } noraise {
    text => (text, true)
  }
  let earlier = self.requests
  self.requests += 1
  self.world.log.push(text)
  self.world.valid.push(valid)
  let reply = self.world.guest.reply(earlier, text) catch {
    NoExport(_) as error => raise error
    error => {
      // A limit or a failure of the engine: the host counts it.
      self.failures += 1
      if self.failures >= 4 {
        self.stop = Some(FailedCalls)
      }
      raise error
    }
  }
  @utf8.encode(reply)
}

///|
impl @extension.ExtensionPort for ClassifierPort with fn stop_reason(self) {
  self.stop
}

///|
/// The state of one scenario.
priv struct ClassifierWorld {
  ran : Array[String]
  /// The path and the text of each rule pack of the policy root.
  root : Array[(String, String)]
  /// The bundle, the path and the text of each rule pack of a bundle.
  layers : Array[(String, String, String)]
  bundles : Array[String]
  /// The store path and the text of each document.
  docs : Array[(String, String)]
  mut guest : ClassifierGuest
  mut unavailable : @extension.UnavailableReason?
  mut scope : String?
  mut fact_base : Int32?
  /// The facts of the caller, which each view has before its first classifier.
  caller : Array[(@view.Fact, @view.FactOrigin)]
  rules : Array[@knowledge.Rule]
  /// What the rule of a scenario read, in the order of its reads.
  reads : Array[String]
  /// Each request of each call port, in the order of the calls.
  log : Array[String]
  /// False for a request whose bytes are not valid UTF-8.
  valid : Array[Bool]
  ports : Array[ClassifierPort]
  /// The number of the requests at the end of each validation.
  marks : Array[Int32]
  /// The line and the message of the problem of a rule pack that a step parsed.
  mut refused : (Int32, String)?
  mut plan : @packs.RulePlan?
  mut knowledge : @okf.Knowledge?
  /// Each view that a step made, with the bundle and the path of its document.
  made : Array[(String, @view.ResourceView)]
  mut last_made : (String, String)?
  /// Each view of the last validation.
  validated : Array[(String, @view.ResourceView)]
  mut report : @knowledge.Report?
}

///|
fn ClassifierWorld::ClassifierWorld(ran : Array[String]) -> ClassifierWorld {
  {
    ran,
    root: [],
    layers: [],
    bundles: [],
    docs: [],
    guest: Example,
    unavailable: None,
    scope: None,
    fact_base: None,
    caller: [],
    rules: [],
    reads: [],
    log: [],
    valid: [],
    ports: [],
    marks: [],
    refused: None,
    plan: None,
    knowledge: None,
    made: [],
    last_made: None,
    validated: [],
    report: None,
  }
}

///|
fn ClassifierWorld::add_document(
  self : ClassifierWorld,
  bundle : String,
  path : String,
  text : String,
) -> Unit {
  if !self.bundles.contains(bundle) {
    self.bundles.push(bundle)
  }
  self.docs.push(("\{bundle}/\{path}", text))
}

///|
fn ClassifierWorld::the_knowledge(
  self : ClassifierWorld,
) -> @okf.Knowledge raise {
  if self.knowledge is Some(knowledge) {
    return knowledge
  }
  let files : Array[(String, String)] = []
  for bundle in self.bundles {
    files.push(("\{bundle}/index.md", "---\nokf_version: \"0.3\"\n---\n"))
  }
  for doc in self.docs {
    files.push(doc)
  }
  let knowledge = @okf.discover(@okf.DocumentSet::of_texts(files))
  self.knowledge = Some(knowledge)
  knowledge
}

///|
/// The rule plan of the scenario. Each question of the plan for `team-facts`
/// gives a new call port, so each rule layer has its own port.
fn ClassifierWorld::the_plan(self : ClassifierWorld) -> @packs.RulePlan raise {
  if self.plan is Some(plan) {
    return plan
  }
  let root : Array[@packs.RuleSource] = []
  for pack in self.root {
    root.push(cw_pack(pack.0, pack.1))
  }
  let layer_bundles : Array[String] = []
  for pack in self.layers {
    if !layer_bundles.contains(pack.0) {
      layer_bundles.push(pack.0)
    }
  }
  let layers : Array[@packs.Layer] = []
  for bundle in layer_bundles {
    let sources : Array[@packs.RuleSource] = []
    for pack in self.layers {
      if pack.0 == bundle {
        sources.push(cw_pack(pack.1, pack.2))
      }
    }
    layers.push(@packs.Layer::bundle(cw_label(bundle), sources~))
  }
  let extensions = @packs.ExtensionSource(() => {
    @extension.ExtensionSet(name => {
      guard name.as_str() == "team-facts" else { return None }
      match self.unavailable {
        Some(reason) => Some(Unavailable(reason))
        None => {
          let port : ClassifierPort = {
            world: self,
            requests: 0,
            failures: 0,
            stop: None,
          }
          self.ports.push(port)
          Some(Loaded(port))
        }
      }
    })
  })
  let limits = match self.fact_base {
    Some(base) => @packs.RegoClassifierLimits(max_fact_objects_base=base)
    None => @packs.RegoClassifierLimits::default()
  }
  let base : Array[@knowledge.RuleSet] = if self.rules.is_empty() {
    []
  } else {
    [@knowledge.RuleSet("team", self.rules)]
  }
  let policy = @packs.PolicyLayer(sources=root)
  let caller = ReadOnlyArray::from_array(self.caller)
  let plan = match self.scope {
    Some(bundle) =>
      @packs.RulePlan::merge(
        base,
        policy,
        layers,
        extensions~,
        limits~,
        caller_facts=(_, _) => caller,
        scope=[cw_label(bundle)],
      )
    None =>
      @packs.RulePlan::merge(base, policy, layers, extensions~, limits~, caller_facts=(
        _,
        _,
      ) => caller)
  }
  self.plan = Some(plan)
  plan
}

///|
fn ClassifierWorld::document(
  self : ClassifierWorld,
  bundle : String,
  path : String,
) -> (@okf.Bundle, @okf.Document) raise {
  for found in self.the_knowledge().bundles() {
    if found.label().to_string() == bundle {
      guard found.document(@okf.BundlePath("/" + path)) is Some(doc) else {
        fail("the bundle \{bundle} has no document \{path}")
      }
      return (found, doc)
    }
  }
  fail("the knowledge has no bundle \{bundle}")
}

///|
/// The name of a view in the records of the world.
fn cw_key(bundle : String, path : String) -> String {
  "\{bundle} /\{path}"
}

///|
fn ClassifierWorld::make_view(
  self : ClassifierWorld,
  bundle : String,
  path : String,
) -> @view.ResourceView raise {
  let (found, doc) = self.document(bundle, path)
  let view = self.the_plan().view_of(found, doc).view()
  self.made.push((cw_key(bundle, path), view))
  self.last_made = Some((bundle, path))
  view
}

///|
fn ClassifierWorld::validate(self : ClassifierWorld) -> Unit raise {
  let plan = self.the_plan()
  let knowledge = self.the_knowledge()
  self.validated.clear()
  let lookup = (bundle : @okf.Bundle, doc : @okf.Document) => {
    let view = plan.view_of(bundle, doc).view()
    let label = bundle.label().to_string()
    let path = doc.path().to_string()
    self.validated.push(("\{label} \{path}", view))
    view
  }
  let validation = plan.validate_with_selections(
    knowledge,
    @okf.FixedClock(@okf.Instant::of_millis(1700000000000L)),
    views=lookup,
  )
  self.report = Some(validation.report())
  self.marks.push(self.log.length())
}

///|
/// The last view that a step made for the document, or the view of the last
/// validation, or a new view.
fn ClassifierWorld::view_for(
  self : ClassifierWorld,
  bundle : String,
  path : String,
) -> @view.ResourceView raise {
  let key = cw_key(bundle, path)
  let mut found : @view.ResourceView? = None
  for pair in self.made {
    if pair.0 == key {
      found = Some(pair.1)
    }
  }
  if found is Some(view) {
    return view
  }
  for pair in self.validated {
    if pair.0 == key {
      found = Some(pair.1)
    }
  }
  if found is Some(view) {
    return view
  }
  self.make_view(bundle, path)
}

///|
/// The facts of a view that are not the fact of a problem, as text.
fn cw_facts(view : @view.ResourceView) -> Array[String] {
  let out : Array[String] = []
  for fact in view.facts() {
    guard fact.key().as_str() != "classifier-problem" else { continue }
    let target = match fact.target() {
      Whole => "whole"
      Part(key) => key.as_str()
      Within(key, range) => "\{key.as_str()}[\{range.start()}..\{range.end()}]"
    }
    out.push("\{target} \{fact.key().as_str()}=\{fact.value()}")
  }
  cw_sorted(out)
}

///|
/// The values of the facts `classifier-problem` of a view.
fn cw_problems(view : @view.ResourceView) -> Array[String] {
  @packs.classifier_problems_of_view(view).iter().map(pair => pair.0).collect()
}

///|
/// The target, the key and the value of a fact in a step, such as
/// `0.0 type=Fix` or `whole type=Release Note`.
fn cw_fact(text : String) -> (@view.Target, @view.FactKey, String) raise {
  guard text.find(" ") is Some(space) else {
    fail("the fact `\{text}` has no target")
  }
  let target_text = text[:space].to_owned()
  let rest = text[space + 1:].to_owned()
  guard rest.find("=") is Some(equals) else {
    fail("the fact `\{text}` has no value")
  }
  let target : @view.Target = if target_text == "whole" {
    Whole
  } else {
    Part(@view.PartKey(target_text))
  }
  (
    target,
    @view.FactKey(rest[:equals].to_owned()),
    rest[equals + 1:].to_owned(),
  )
}

///|
fn ClassifierWorld::findings_of(
  self : ClassifierWorld,
  rule : String,
) -> Array[@knowledge.Finding] raise {
  guard self.report is Some(report) else {
    fail("this step needs a validation report")
  }
  report.of_rule(@knowledge.RuleName(rule))
}

///|
/// The input of a Rego classifier in the place of the extension classifier of
/// the one rule pack of the policy root, for the document of the last view.
fn ClassifierWorld::rego_input(self : ClassifierWorld) -> Json raise {
  guard self.root is [(path, yaml)] else {
    fail("this step needs one rule pack of the policy root")
  }
  guard self.last_made is Some((bundle, doc_path)) else {
    fail("this step needs a view")
  }
  let lines : Array[String] = []
  for line in yaml.split("\n") {
    let line = line.to_owned()
    match line.find("extension: team-facts") {
      Some(index) => {
        let indent = " ".repeat(index)
        lines.push(indent + "rego: |")
        lines.push(indent + "  package echo")
        lines.push(
          indent +
          "  facts contains {\"part\": \"0\", \"key\": \"seen\", \"value\": json.marshal(input)}",
        )
      }
      None => lines.push(line)
    }
  }
  // The same facts of the caller as the plan of the extension classifier.
  let caller = ReadOnlyArray::from_array(self.caller)
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[cw_pack(path, lines.join("\n") + "\n")]),
    [],
    caller_facts=(_, _) => caller,
  )
  let (found, doc) = self.document(bundle, doc_path)
  guard plan
    .view_of(found, doc)
    .view()
    .value_of(Part(@view.PartKey("0")), @view.FactKey("seen"))
    is Some(seen) else {
    fail("the Rego classifier gave no fact")
  }
  cw_json(seen)
}

///|
impl @moonspec.World for ClassifierWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  setup.given0("the rule pack of the example", () => {
    self.root.push(("rules/notes.yaml", cw_example_pack))
  })
  setup.given0("the rule pack of the example without a document selector", () => {
    self.root.push(("rules/notes.yaml", cw_plain_pack))
  })
  setup.given2("the rule pack {string} of the policy root:", (
    path : String,
    doc : @moonspec.DocString,
  ) => self.root.push((path, doc.content + "\n")))
  setup.given3("the rule pack {string} of the bundle {string}:", (
    path : String,
    bundle : String,
    doc : @moonspec.DocString,
  ) => self.layers.push((bundle, path, doc.content + "\n")))
  setup.given2(
    "the rule pack {string} of the policy root has {int} extension classifiers for release notes",
    (path : String, count : Int32) => {
      let pack = StringBuilder()
      pack.write_string("pack: team-many\nclassify:\n")
      for index in 0..<count {
        pack.write_string(
          "  - name: note-\{index}\n    in: { type: Release Note }\n    extension: team-facts\n",
        )
      }
      self.root.push((path, pack.to_string()))
    },
  )
  setup.given3("the document {string} of the bundle {string}:", (
    path : String,
    bundle : String,
    doc : @moonspec.DocString,
  ) => self.add_document(bundle, path, doc.content + "\n"))
  setup.given3(
    "the release note {string} of the bundle {string} with the ticket {string}",
    (path : String, bundle : String, ticket : String) => {
      self.add_document(bundle, path, cw_release_note(ticket))
    },
  )
  setup.given3(
    "the bundle {string} gives the part {string} the fact {string} before each classifier",
    (bundle : String, part : String, fact : String) => {
      guard fact.split("=").map(piece => piece.to_owned()).collect()
        is [key, value] else {
        fail("the fact `\{fact}` is not KEY=VALUE")
      }
      self.caller.push(
        (
          @view.Fact(
            target=Part(@view.PartKey(part)),
            key=@view.FactKey(key),
            value~,
          ),
          BundleLayer(@view.LayerLabel(bundle)),
        ),
      )
    },
  )
  setup.given1(
    "the program gives each document the containment fact of {string}",
    (container : String) => {
      self.caller.push(
        @scoring.containment_fact(@scoring.ContainerRef(id=container)),
      )
    },
  )
  setup.given2("the short note {string} of the bundle {string}", (
    path : String,
    bundle : String,
  ) => self.add_document(bundle, path, cw_short_note))
  setup.given2("{int} release notes of the bundle {string}", (
    count : Int32,
    bundle : String,
  ) => {
    for index in 0..<count {
      self.add_document(
        bundle,
        "releases/n\{1000 + index}.md",
        cw_release_note("PAY-1042"),
      )
    }
  })
  setup.given2(
    "the bundles {string} each have a release note for each of the tickets {string}",
    (bundles : String, tickets : String) => {
      for bundle in cw_items(bundles) {
        for ticket in cw_items(tickets) {
          self.add_document(
            bundle,
            "releases/\{ticket}.md",
            cw_release_note(ticket),
          )
        }
      }
    },
  )
  setup.given2(
    "the release note {string} of the bundle {string} has a surrogate that is not in a pair in its title and in a line",
    (path : String, bundle : String) => {
      let lone = cw_lone_surrogate()
      self.add_document(
        bundle,
        path,
        "---\ntype: Release Note\n---\n## Fix\{lone}es\n\nPAY-1042 No \{lone}crash on start.\n",
      )
    },
  )
  setup.given0("the guest counts its requests", () => self.guest = Counting)
  setup.given1("the guest gives the reply:", (doc : @moonspec.DocString) => {
    self.guest = Fixed(doc.content)
  })
  setup.given1("the guest gives {int} fact objects", (count : Int32) => {
    self.guest = ManyFacts(count)
  })
  setup.given1(
    "the guest gives a fact whose value is a list that is nested {int} levels deep",
    (levels : Int32) => self.guest = Nested(levels),
  )
  setup.given0("each call of the guest reaches the instruction limit", () => {
    self.guest = Failing(InstructionLimit)
  })
  setup.given1("each call of the guest ends with the guest error {string}", (
    message : String,
  ) => self.guest = Failing(Guest(@extension.GuestMessage(message))))
  setup.given1("the module of the guest has no export {string}", (
    export_name : String,
  ) => {
    @expect.expect(export_name).to_equal(@packs.classify_export().as_str())
    self.guest = Failing(NoExport(@packs.classify_export()))
  })
  setup.given1(
    "the extension {string} is unavailable because the program has no host",
    (name : String) => {
      @expect.expect(name).to_equal("team-facts")
      self.unavailable = Some(NoHost)
    },
  )
  setup.given1("the host limit has a base of {int} fact objects", (base : Int32) => {
    self.fact_base = Some(base)
  })
  setup.given1("the scope of the rule plan is the bundle {string}", (
    bundle : String,
  ) => self.scope = Some(bundle))
  setup.given3(
    "a rule that reads the facts of {string} and then of {string} in the bundle {string}",
    (first : String, second : String, bundle : String) => {
      let reads = self.reads
      self.rules.push(
        @knowledge.Rule::Rule(
          @knowledge.RuleName("reads-last-first"),
          Warning,
          ctx => {
            for found in ctx.knowledge.bundles() {
              guard found.label().to_string() == bundle else { continue }
              for path in [first, second] {
                let bundle_path = @okf.BundlePath("/" + path) catch {
                  _ => continue
                }
                guard found.document(bundle_path) is Some(doc) else { continue }
                if ctx.view_of(found, doc) is Some(view) {
                  let fixes = view.parts_with(type_="Fix").length()
                  reads.push("\{path} \{fixes}")
                }
              }
            }
            []
          },
        ),
      )
    },
  )
  setup.when2("the rule pack {string} is parsed:", (
    path : String,
    doc : @moonspec.DocString,
  ) => {
    let origin = @packs.PackOrigin(path)
    self.refused = try @packs.RulePack(origin, doc.content + "\n") catch {
      PackError(line~, problem~) => Some((line, problem.message()))
    } noraise {
      _ => None
    }
  })
  setup.when2("the view of {string} in the bundle {string} is made", (
    path : String,
    bundle : String,
  ) => self.make_view(bundle, path) |> ignore)
  setup.when0("the knowledge is validated", () => self.validate())
  setup.then3(
    "the parse raises an error at line {int} that names {string} and {string}",
    (line : Int32, first : String, second : String) => {
      guard self.refused is Some((found_line, message)) else {
        fail("the parse raised no error")
      }
      @expect.expect_all(s => {
        s.expect(found_line).to_equal(line)
        s.expect(message.contains(first), label=message).to_equal(true)
        s.expect(message.contains(second), label=message).to_equal(true)
      })
    },
  )
  setup.then3(
    "the view of {string} in the bundle {string} has the fact {string}",
    (path : String, bundle : String, fact : String) => {
      let facts = cw_facts(self.view_for(bundle, path))
      @expect.expect(facts.contains(fact), label=facts.join(" | ")).to_equal(
        true,
      )
    },
  )
  setup.then3(
    "the view of {string} in the bundle {string} does not have the fact {string}",
    (path : String, bundle : String, fact : String) => {
      let facts = cw_facts(self.view_for(bundle, path))
      @expect.expect(facts.contains(fact), label=facts.join(" | ")).to_equal(
        false,
      )
    },
  )
  setup.then3(
    "the view of {string} in the bundle {string} has only the facts {string}",
    (path : String, bundle : String, list : String) => {
      @expect.expect(cw_facts(self.view_for(bundle, path))).to_equal(
        cw_sorted(cw_items(list)),
      )
    },
  )
  setup.then2("the view of {string} in the bundle {string} has no fact", (
    path : String,
    bundle : String,
  ) => @expect.expect(cw_facts(self.view_for(bundle, path))).to_equal([]))
  setup.then2("the view of {string} in the bundle {string} has no problem", (
    path : String,
    bundle : String,
  ) => @expect.expect(cw_problems(self.view_for(bundle, path))).to_equal([]))
  setup.then3(
    "the view of {string} in the bundle {string} has the problem {string}",
    (path : String, bundle : String, problem : String) => {
      @expect.expect(cw_problems(self.view_for(bundle, path))).to_equal([
        problem,
      ])
    },
  )
  setup.then3(
    "the one problem of the view of {string} in the bundle {string} names {string}",
    (path : String, bundle : String, text : String) => {
      guard cw_problems(self.view_for(bundle, path)) is [problem] else {
        fail("the view does not have one problem")
      }
      @expect.expect((problem, problem.contains(text))).to_equal(
        (problem, true),
      )
    },
  )
  setup.then3(
    "the one problem of the view of {string} in the bundle {string} has the character U+FFFD {int} times and no control character",
    (path : String, bundle : String, count : Int32) => {
      guard cw_problems(self.view_for(bundle, path)) is [problem] else {
        fail("the view does not have one problem")
      }
      let mut replaced = 0
      let controls : Array[Int32] = []
      for char in problem {
        let code = char.to_int()
        if char == '\u{FFFD}' {
          replaced += 1
        }
        if code <= 0x1F || (code >= 0x7F && code <= 0x9F) {
          controls.push(code)
        }
      }
      @expect.expect_all(s => {
        s.expect(replaced).to_equal(count)
        s.expect(controls).to_equal([])
      })
    },
  )
  setup.then1("{int} views of the validation have a problem", (count : Int32) => {
    let found = self.validated.filter(pair => cw_problems(pair.1).length() == 1)
    @expect.expect(found.length()).to_equal(count)
  })
  setup.then2(
    "{int} views of the validation have the facts {string} and no problem",
    (count : Int32, list : String) => {
      let facts = cw_sorted(cw_items(list))
      let found = self.validated.filter(pair => {
        cw_facts(pair.1) == facts && cw_problems(pair.1).is_empty()
      })
      @expect.expect(found.length()).to_equal(count)
    },
  )
  setup.then3(
    "the fact {string} of {string} in the bundle {string} has the origin of the policy root",
    (fact : String, path : String, bundle : String) => {
      let (target, key, value) = cw_fact(fact)
      @expect.expect(self.view_for(bundle, path).origins_of(target, key, value)).to_equal([
          @view.FactOrigin::PolicyRoot,
        ],
      )
    },
  )
  setup.then4(
    "the fact {string} of {string} in the bundle {string} has the origin of the bundle layer {string}",
    (fact : String, path : String, bundle : String, layer : String) => {
      let (target, key, value) = cw_fact(fact)
      @expect.expect(self.view_for(bundle, path).origins_of(target, key, value)).to_equal([
          @view.FactOrigin::BundleLayer(@view.LayerLabel(layer)),
        ],
      )
    },
  )
  setup.then2(
    "the two views of {string} in the bundle {string} have equal facts",
    (path : String, bundle : String) => {
      let key = cw_key(bundle, path)
      let views = self.made.filter(pair => pair.0 == key)
      guard views is [first, second] else {
        fail("the steps made \{views.length()} views of the document, not two")
      }
      @expect.expect(cw_facts(first.1)).to_equal(cw_facts(second.1))
    },
  )
  setup.then3(
    "the views of {string} in the bundle {string} have the counts {string}",
    (path : String, bundle : String, list : String) => {
      let key = cw_key(bundle, path)
      let section = @view.Target::Part(@view.PartKey("0"))
      let count = @view.FactKey("count")
      let counts : Array[String] = []
      for pair in self.made {
        guard pair.0 == key else { continue }
        for value in pair.1.values_of(section, count) {
          counts.push(value)
        }
      }
      @expect.expect(counts).to_equal(cw_items(list))
    },
  )
  setup.then1("the extension got {int} requests", (count : Int32) => {
    @expect.expect(self.log.length()).to_equal(count)
  })
  setup.then1("the extension got the requests of the classifiers {string}", (
    list : String,
  ) => {
    let names : Array[String] = []
    for request in self.log {
      guard cw_field(cw_json(request), "classifier") is String(name) else {
        fail("a request has no name of a classifier")
      }
      names.push(name)
    }
    @expect.expect(names).to_equal(cw_items(list))
  })
  // Each request has the text of its document, so the ticket of a release
  // note names its request. The list is in the order of the calls.
  setup.then1("the extension got the requests for the tickets {string}", (
    list : String,
  ) => {
    let tickets = cw_items(list)
    let asked = self.log.map(request => {
      tickets
      .iter()
      .find_first(ticket => request.contains(ticket))
      .unwrap_or("a different document")
    })
    @expect.expect(asked).to_equal(tickets)
  })
  setup.then0("the requests have equal bytes", () => {
    guard self.log is [first, .. rest] else {
      fail("the extension got no request")
    }
    @expect.expect_all(s => {
      for request in rest {
        s.expect(request).to_equal(first)
      }
    })
  })
  setup.then0("the records of the requests of the two validations are equal", () => {
    guard self.marks is [first_end, second_end] else {
      fail("the scenario has \{self.marks.length()} validations, not two")
    }
    let first = self.log[:first_end].to_owned()
    let second = self.log[first_end:second_end].to_owned()
    @expect.expect_all(s => {
      s.expect(first.is_empty()).to_equal(false)
      s.expect(second).to_equal(first)
    })
  })
  setup.then1("no request has the text {string}", (text : String) => {
    @expect.expect(self.log.filter(request => request.contains(text))).to_equal([],
    )
  })
  setup.then1("each request has the text {string}", (text : String) => {
    @expect.expect(self.log.filter(request => !request.contains(text))).to_equal([],
    )
  })
  setup.then1("each request has only the keys {string}", (list : String) => {
    let expected = cw_items(list)
    @expect.expect_all(s => {
      for request in self.log {
        s.expect(cw_keys(cw_json(request))).to_equal(expected)
      }
    })
  })
  setup.then1("the view of each request has only the keys {string}", (
    list : String,
  ) => {
    let expected = cw_items(list)
    @expect.expect_all(s => {
      for request in self.log {
        s.expect(cw_keys(cw_field(cw_json(request), "view"))).to_equal(expected)
      }
    })
  })
  setup.then3("the request has the part {string} from {int} to {int}", (
    key : String,
    start : Int32,
    end : Int32,
  ) => {
    guard self.log is [request] else {
      fail("the extension got \{self.log.length()} requests, not one")
    }
    let ranges : Array[(Int32, Int32)] = []
    if cw_field(cw_field(cw_json(request), "view"), "parts") is Array(parts) {
      for part in parts {
        if part
          is {
            "key": String(found),
            "start": Number(from, ..),
            "end": Number(to, ..),
            ..
          } &&
          found == key {
          ranges.push((from.to_int(), to.to_int()))
        }
      }
    }
    @expect.expect(ranges).to_equal([(start, end)])
  })
  setup.then0("each request is valid UTF-8", () => {
    @expect.expect(self.valid.contains(false)).to_equal(false)
  })
  setup.then1("each request has the character U+FFFD {int} times", (
    count : Int32,
  ) => {
    @expect.expect_all(s => {
      for request in self.log {
        s.expect(cw_count(request, '\u{FFFD}')).to_equal(count)
      }
    })
  })
  setup.then0(
    "the view of the request is equal to the input of a Rego classifier in the place of the extension classifier",
    () => {
      guard self.log is [request] else {
        fail("the extension got \{self.log.length()} requests, not one")
      }
      @expect.expect(cw_field(cw_json(request), "view")).to_equal(
        self.rego_input(),
      )
    },
  )
  setup.then1("the rule plan made {int} call ports", (count : Int32) => {
    @expect.expect(self.ports.length()).to_equal(count)
  })
  setup.then2(
    "the rule plan uses the extension {string} for the bundle layer {string}",
    (name : String, bundle : String) => {
      let layer = @packs.LayerOrigin::BundleLayer(cw_label(bundle))
      let uses : Array[(String, Bool)] = []
      for planned in self.the_plan().extensions() {
        uses.push((planned.name.as_str(), planned.layer == layer))
      }
      @expect.expect(uses).to_equal([(name, true)])
    },
  )
  setup.then2("the report has {int} findings of the rule {string}", (
    count : Int32,
    rule : String,
  ) => {
    let found = self.findings_of(rule)
    @expect.expect(
      found.length(),
      label=found.map(finding => finding.message).join(" | "),
    ).to_equal(count)
  })
  setup.then4(
    "the report has {int} findings of the rule {string} for {string} in the bundle {string}",
    (count : Int32, rule : String, path : String, bundle : String) => {
      let subject : @knowledge.FindingSubject = InBundle(
        cw_label(bundle),
        @okf.BundlePath("/" + path),
      )
      let found = self
        .findings_of(rule)
        .filter(finding => finding.subject == subject)
      @expect.expect(found.length()).to_equal(count)
    },
  )
  setup.then2("each finding of the rule {string} names {string}", (
    rule : String,
    text : String,
  ) => {
    let found = self.findings_of(rule)
    @expect.expect_all(s => {
      s.expect(found.is_empty()).to_equal(false)
      for finding in found {
        s
        .expect(finding.message.contains(text), label=finding.message)
        .to_equal(true)
      }
    })
  })
  setup.then2(
    "each finding of the rule {string} is an error with the message {string}",
    (rule : String, message : String) => {
      let found = self.findings_of(rule)
      @expect.expect_all(s => {
        s.expect(found.is_empty()).to_equal(false)
        for finding in found {
          s.expect(finding.severity).to_equal(Error)
          s.expect(finding.message).to_equal(message)
        }
      })
    },
  )
  setup.then1("the rule read {string}", (list : String) => {
    @expect.expect(self.reads).to_equal(cw_items(list))
  })
}

///|
async test "Extension classifiers of a rule pack" {
  let ran = []
  @moonspec.run_or_fail(
    () => ClassifierWorld(ran),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "okf-acceptance/features/extension-classifiers.feature",
      ),
    ]),
  )
  // The 33 scenarios of the capability, in the order of the specification.
  @expect.expect(ran).to_equal([
    "Rule with a document selector", "Extension together with a pattern", "Value that is not an extension name",
    "Program without a host", "Pack of a bundle that names an extension of the configuration",
    "View that is equal to the input of a Rego classifier", "Fact of a lower layer",
    "Request without a path", "Two rules for one extension", "Containment fact of the caller",
    "Line with a surrogate that is not in a pair", "Guest that keeps the facts of a bundle",
    "Plan of one bundle and a knowledge of five bundles", "Two rules that read one view",
    "Reply of the example", "Reply without a fact", "Part that the outline does not have",
    "One fact object that is not valid", "Origin in the reply", "Value that is nested too deep",
    "Pack of a bundle and an extension of the configuration", "Too many fact objects",
    "Thirty-third extension classifier", "Instruction limit", "Finding for the failure",
    "Extension without the export", "Line end and escape character in the cause",
    "Plan with only an extension classifier", "Stop after four failed calls", "Two validations",
    "Rule that reads the last document first", "Same document two times", "Guest that counts its calls",
  ])
}
