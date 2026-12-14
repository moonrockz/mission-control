// The scenarios of the capability `okf/extension-checks` and the new
// scenarios of `okf/rule-packs` and `okf/validation`, with a test double for
// the call port of the extension `team-checks`. Each scenario has the name of
// its scenario in the specification.

///|
/// The rule pack of the example: `rules/notes.yaml` of the policy root.
let kw_example_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    match: { kind: paragraph }
  #|    assert: { type: Fix }
  #|rules:
  #|  - name: release-note-fix-has-ticket
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Release Note, part: { type: Fix } }
  #|    extension: team-checks
  #|

///|
/// A release note with two fixes. The part `0.0` starts on line 6 with the
/// ticket that the caller gives, and the part `0.1` starts on line 8.
fn kw_release_note(ticket : String) -> String {
  "---\ntype: Release Note\n---\n## Fixes\n\n\{ticket} No crash on start.\n\nFaster start of the app.\n"
}

///|
/// A release note in which the part `0.0` has the lines 6 to 9.
let kw_long_note : String =
  #|---
  #|type: Release Note
  #|---
  #|## Fixes
  #|
  #|PAY-1042 No crash on start
  #|of the app, also when
  #|the disk is full or
  #|the network is slow.
  #|
  #|Faster start of the app.
  #|

///|
/// The path of the rule pack of the rule of the example.
let kw_pack_path : String = "rules/notes.yaml"

///|
/// The guest of the example, as a function of its request: a target that
/// starts with the open ticket `PAY-1042` gets a finding with a hint and 2
/// points, and a target that starts with no ticket gets a finding without
/// points.
fn kw_example_reply(request : String) -> String {
  let findings : Array[String] = []
  let parsed = @json.parse(request) catch { _ => Json::null() }
  let view = cw_field(parsed, "view")
  guard cw_field(parsed, "targets") is Array(targets) &&
    cw_field(view, "parts") is Array(parts) &&
    cw_field(view, "lines") is Array(lines) else {
    return "{\"findings\":[]}"
  }
  for target in targets {
    guard target is String(key) else { continue }
    for part in parts {
      guard part is { "key": String(found), "start": Number(start, ..), .. } &&
        found == key else {
        continue
      }
      for line in lines {
        guard line
          is { "start": Number(line_start, ..), "text": String(text), .. } &&
          line_start == start else {
          continue
        }
        if !cw_starts_with_ticket(text) {
          findings.push(
            "{\"part\":\"\{key}\",\"message\":\"the fix names no ticket\"}",
          )
        } else if text.has_prefix("PAY-1042") {
          findings.push(
            "{\"part\":\"\{key}\",\"message\":\"PAY-1042 is still open\",\"hint\":\"Close the ticket or move the fix.\",\"points\":\"2\"}",
          )
        }
        break
      }
      break
    }
  }
  "{\"findings\":[" + findings.join(",") + "]}"
}

///|
/// The guest of the test double.
priv enum CheckGuest {
  /// The guest of the example.
  Example
  /// One finding whose message is the number of the earlier requests of the
  /// call port.
  Counting
  /// One reply for each request.
  Fixed(String)
  /// This number of finding objects for the part.
  ManyFindings(Int32, String)
  /// A value of `findings` that is a list nested this number of levels.
  Nested(Int32)
  /// One finding for the part, whose message is this number of times the code
  /// point U+1F600.
  LongMessage(Int32, String)
  /// Each call ends with this error.
  Failing(@extension.ExtensionCallError)
  /// A call for a request with this text ends with this error. Each other
  /// call gets the reply of the guest of the example.
  FailingFor(String, @extension.ExtensionCallError)
  /// A request of a classifier ends with this error, and a request of a check
  /// gets a reply without a finding.
  ClassifierFails(@extension.ExtensionCallError)
}

///|
fn CheckGuest::reply(
  self : CheckGuest,
  earlier : Int32,
  request : String,
) -> String raise @extension.ExtensionCallError {
  match self {
    Example => kw_example_reply(request)
    Counting => "{\"findings\":[{\"message\":\"\{earlier}\"}]}"
    Fixed(reply) => reply
    ManyFindings(count, part) => {
      let findings : Array[String] = []
      for _ in 0..<count {
        findings.push("{\"part\":\"\{part}\",\"message\":\"m\"}")
      }
      "{\"findings\":[" + findings.join(",") + "]}"
    }
    Nested(levels) =>
      "{\"findings\":" + "[".repeat(levels) + "]".repeat(levels) + "}"
    LongMessage(count, part) =>
      "{\"findings\":[{\"part\":\"\{part}\",\"message\":\"" +
      "\u{1F600}".repeat(count) +
      "\"}]}"
    Failing(error) => raise error
    FailingFor(text, error) =>
      if request.contains(text) {
        raise error
      } else {
        kw_example_reply(request)
      }
    ClassifierFails(error) =>
      if request.has_prefix("{\"classifier\"") {
        raise error
      } else {
        "{\"findings\":[]}"
      }
  }
}

///|
/// A call port for the extension `team-checks`. It records each request in
/// its world. As the host does, it stops after four calls that end an
/// instance, and it does not count an error that the guest reports or an
/// export that the module does not have.
priv struct CheckPort {
  world : CheckWorld
  mut requests : Int32
  mut failures : Int32
  mut stop : @extension.StopReason?
}

///|
impl @extension.ExtensionPort for CheckPort with fn call(
  self,
  export_name,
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
  self.world.exports.push(export_name.as_str())
  let reply = self.world.guest.reply(earlier, text) catch {
    NoExport(_) as error => raise error
    Guest(_) as error => raise error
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
impl @extension.ExtensionPort for CheckPort with fn stop_reason(self) {
  self.stop
}

///|
/// A structure provider that gives each document one part of the kind
/// `clause`, with a selector in the scheme `office.selector/1` and no range
/// of text.
priv struct SchemePartProvider {}

///|
impl @view.StructureProvider for SchemePartProvider with fn media_type(_self) {
  @view.MediaType("application/x-office-test") catch {
    _ => abort("valid media type")
  }
}

///|
impl @view.StructureProvider for SchemePartProvider with fn extensions(_self) {
  ["md"]
}

///|
impl @view.StructureProvider for SchemePartProvider with fn outline(_self, text) {
  let scheme = @view.SelectorScheme("office.selector/1") catch {
    _ => abort("valid scheme")
  }
  @view.Outline::from_drafts(text_length=text.length(), drafts=[
    @view.PartDraft(kind=Custom("clause"), selector=Scheme(scheme, "Sheet1!A1")),
  ]) catch {
    err => raise @view.StructureError::InvalidOutline(err)
  }
}

///|
/// The state of one scenario.
priv struct CheckWorld {
  ran : Array[String]
  /// The path and the text of each rule pack of the policy root.
  root : Array[(String, String)]
  /// The bundle, the path and the text of each rule pack of a bundle.
  layers : Array[(String, String, String)]
  bundles : Array[String]
  /// The store path and the text of each document.
  docs : Array[(String, String)]
  mut guest : CheckGuest
  mut unavailable : @extension.UnavailableReason?
  mut scope : String?
  /// The rules that the configuration turns off.
  disabled : Array[String]
  /// The severity that the configuration sets for a rule.
  severities : Array[(String, @knowledge.Severity)]
  /// The bundle, the rule and the weight that the layer of the bundle sets.
  weights : Array[(String, String, String)]
  /// True when a provider gives each document a part in a named scheme.
  mut scheme_parts : Bool
  /// The rules in code of the scenario.
  rules : Array[@knowledge.Rule]
  /// Each request of each call port, in the order of the calls.
  log : Array[String]
  /// False for a request whose bytes are not valid UTF-8.
  valid : Array[Bool]
  /// The export of each call.
  exports : Array[String]
  ports : Array[CheckPort]
  /// The number of the requests at the end of each validation.
  marks : Array[Int32]
  mut parsed : @packs.RulePack?
  /// The message of the problem of a rule pack that a step parsed.
  mut refused : String?
  mut plan : @packs.RulePlan?
  mut knowledge : @okf.Knowledge?
  /// The report of each validation.
  reports : Array[@knowledge.Report]
  /// The scorecard of each document that is not an index.
  cards : Array[@scoring.Scorecard]
}

///|
fn CheckWorld::CheckWorld(ran : Array[String]) -> CheckWorld {
  {
    ran,
    root: [],
    layers: [],
    bundles: [],
    docs: [],
    guest: Example,
    unavailable: None,
    scope: None,
    disabled: [],
    severities: [],
    weights: [],
    scheme_parts: false,
    rules: [],
    log: [],
    valid: [],
    exports: [],
    ports: [],
    marks: [],
    parsed: None,
    refused: None,
    plan: None,
    knowledge: None,
    reports: [],
    cards: [],
  }
}

///|
fn CheckWorld::add_document(
  self : CheckWorld,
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
fn CheckWorld::the_knowledge(self : CheckWorld) -> @okf.Knowledge raise {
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
/// The rule plan of the scenario. Each question of the plan for `team-checks`
/// gives a new call port, so each rule layer has its own port.
fn CheckWorld::the_plan(self : CheckWorld) -> @packs.RulePlan raise {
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
  for weight in self.weights {
    if !layer_bundles.contains(weight.0) {
      layer_bundles.push(weight.0)
    }
  }
  let layers : Array[@packs.Layer] = []
  // A bundle layer can lower the weight of a rule only with the permit of
  // the policy root.
  let overridable : Array[@knowledge.RuleName] = []
  for bundle in layer_bundles {
    let sources : Array[@packs.RuleSource] = []
    for pack in self.layers {
      if pack.0 == bundle {
        sources.push(cw_pack(pack.1, pack.2))
      }
    }
    let weights : Array[(@knowledge.RuleName, @knowledge.Points)] = []
    for weight in self.weights {
      if weight.0 == bundle {
        let rule = @knowledge.RuleName(weight.1)
        weights.push((rule, @knowledge.Points(weight.2)))
        overridable.push(rule)
      }
    }
    layers.push(@packs.Layer::bundle(cw_label(bundle), sources~, weights~))
  }
  let extensions = @packs.ExtensionSource(() => {
    @extension.ExtensionSet(name => {
      guard name.as_str() == "team-checks" else { return None }
      match self.unavailable {
        Some(reason) => Some(Unavailable(reason))
        None => {
          let port : CheckPort = {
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
  let disabled : Array[@knowledge.RuleName] = []
  for rule in self.disabled {
    disabled.push(@knowledge.RuleName(rule))
  }
  let severities : Array[(@knowledge.RuleName, @knowledge.Severity)] = []
  for pair in self.severities {
    severities.push((@knowledge.RuleName(pair.0), pair.1))
  }
  let policy = @packs.PolicyLayer(
    sources=root,
    disabled~,
    severities~,
    overridable~,
  )
  let base : Array[@knowledge.RuleSet] = if self.rules.is_empty() {
    []
  } else {
    [@knowledge.RuleSet("team", self.rules)]
  }
  let registry : @view.ProviderRegistry? = if self.scheme_parts {
    Some(@view.ProviderRegistry::empty().with_provider(SchemePartProvider::{ }))
  } else {
    None
  }
  let scope : Array[@okf.BundleLabel]? = match self.scope {
    Some(bundle) => Some([cw_label(bundle)])
    None => None
  }
  let plan = @packs.RulePlan::merge(
    base,
    policy,
    layers,
    extensions~,
    registry?,
    scope?=scope.map(labels => labels[:]),
  )
  self.plan = Some(plan)
  plan
}

///|
fn kw_clock() -> @okf.FixedClock {
  @okf.FixedClock(@okf.Instant::of_millis(1700000000000L))
}

///|
fn CheckWorld::validate(self : CheckWorld) -> @packs.PlanValidation raise {
  let validation = self
    .the_plan()
    .validate_with_selections(self.the_knowledge(), kw_clock())
  self.reports.push(validation.report())
  self.marks.push(self.log.length())
  validation
}

///|
/// Validates the knowledge and makes the scorecard of each document that is
/// not an index, in the order of the knowledge.
fn CheckWorld::score(self : CheckWorld) -> Unit raise {
  let plan = self.the_plan()
  let validation = self.validate()
  let report = validation.report()
  for pair in self.the_knowledge().documents() {
    let (bundle, doc) = pair
    guard doc.path().to_string() != "/index.md" else { continue }
    let key = @okf.DocKey::of(bundle, doc)
    let findings = report
      .findings()
      .iter()
      .filter(finding => {
        match finding.subject {
          InBundle(label, path) => label == key.bundle && path == key.path
          _ => true
        }
      })
      .collect()
    self.cards.push(
      @scoring.score_resource(
        plan,
        plan.view_of(bundle, doc).view(),
        @text.document_text(doc.text()),
        findings[:],
        validation.selections_for(key)[:],
      ),
    )
  }
}

///|
/// The full view of a document, with the facts of each layer.
fn CheckWorld::full_view(
  self : CheckWorld,
  bundle : String,
  path : String,
) -> @view.ResourceView raise {
  for found in self.the_knowledge().bundles() {
    if found.label().to_string() == bundle {
      guard found.document(@okf.BundlePath("/" + path)) is Some(doc) else {
        fail("the bundle \{bundle} has no document \{path}")
      }
      return self.the_plan().view_of(found, doc).view()
    }
  }
  fail("the knowledge has no bundle \{bundle}")
}

///|
/// The report of the last validation.
fn CheckWorld::report(self : CheckWorld) -> @knowledge.Report raise {
  guard self.reports.last() is Some(report) else {
    fail("this step needs a validation report")
  }
  report
}

///|
fn CheckWorld::findings_of(
  self : CheckWorld,
  rule : String,
) -> Array[@knowledge.Finding] raise {
  self.report().of_rule(@knowledge.RuleName(rule))
}

///|
/// The requests of the checks: a request of a classifier has a different
/// first key.
fn CheckWorld::check_requests(self : CheckWorld) -> Array[String] {
  self.log.filter(request => request.has_prefix("{\"rule\""))
}

///|
fn kw_subject(subject : @knowledge.FindingSubject) -> String {
  match subject {
    InBundle(label, path) => "\{label}:\{path}"
    PackSubject(path) => "pack \{path}"
    Stray(_) => "stray"
    ProfileSubject(name) => "profile \{name}"
    ConfigSubject => "config"
  }
}

///|
/// One finding as a line of text: the severity, the subject, the line, the
/// part, the message, the hint and the points.
fn kw_row(finding : @knowledge.Finding) -> String {
  let severity = match finding.severity {
    Error => "error"
    Warning => "warning"
    Info => "info"
  }
  let line = match finding.line {
    Some(line) => line.to_string()
    None => "-"
  }
  let part = match finding.part {
    Some(part) => part.as_str()
    None => "-"
  }
  let hint = finding.hint.unwrap_or("-")
  "\{severity} \{kw_subject(finding.subject)} line \{line} part \{part}: \{finding.message} | \{hint} | \{kw_points(finding)}"
}

///|
fn kw_points(finding : @knowledge.Finding) -> String {
  match finding.points {
    Some(points) => points.to_string()
    None => "-"
  }
}

///|
/// The error finding of a failed call or of a reply that is not valid, as a
/// line of text.
fn kw_failure(path : String, bundle : String, cause : String) -> String {
  "error pack \{kw_pack_path} line - part -: /\{path} in the bundle \{bundle}: extension team-checks: \{cause} | - | -"
}

///|
/// The lines of a text in a step that are not empty.
fn kw_lines(text : String) -> Array[String] {
  text
  .split("\n")
  .map(line => line.to_owned())
  .filter(line => !line.is_empty())
  .collect()
}

///|
/// The targets of a request, or no key when the request has no targets.
fn kw_targets(request : Json) -> Array[String] {
  let targets : Array[String] = []
  if cw_field(request, "targets") is Array(items) {
    for item in items {
      if item is String(key) {
        targets.push(key)
      }
    }
  }
  targets
}

///|
/// The keys of the parts of the view of a request that have the fact
/// `type: Fix`.
fn kw_fix_parts(request : Json) -> Array[String] {
  let keys : Array[String] = []
  if cw_field(cw_field(request, "view"), "parts") is Array(parts) {
    for part in parts {
      if cw_field(part, "key") is String(key) &&
        cw_field(cw_field(part, "facts"), "type") is Array([String("Fix")]) {
        keys.push(key)
      }
    }
  }
  keys
}

///|
/// What a rule in code reports for one finding of a step: `hint=TEXT`,
/// `points=VALUE` or `plain`.
fn kw_draft(item : String) -> (String?, @knowledge.Points?) raise {
  if item.has_prefix("hint=") {
    (Some(item[5:].to_owned()), None)
  } else if item.has_prefix("points=") {
    (None, Some(@knowledge.Points(item[7:].to_owned())))
  } else if item == "plain" {
    (None, None)
  } else {
    fail("the finding `\{item}` is not hint=TEXT, points=VALUE or plain")
  }
}

///|
impl @moonspec.World for CheckWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  setup.given0("the rule pack of the example", () => {
    self.root.push((kw_pack_path, kw_example_pack))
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
    "the rule pack {string} of the policy root has {int} rules with an extension check for release notes",
    (path : String, count : Int32) => {
      let pack = StringBuilder()
      pack.write_string("pack: team-many\nrules:\n")
      for index in 0..<count {
        pack.write_string(
          "  - name: note-\{index}\n    select: { type: Release Note }\n    extension: team-checks\n",
        )
      }
      self.root.push((path, pack.to_string()))
    },
  )
  setup.given2(
    "the release note of the example at {string} of the bundle {string}",
    (path : String, bundle : String) => {
      self.add_document(bundle, path, kw_release_note("PAY-1042"))
    },
  )
  setup.given2("the long release note at {string} of the bundle {string}", (
    path : String,
    bundle : String,
  ) => self.add_document(bundle, path, kw_long_note))
  setup.given3(
    "the release note {string} of the bundle {string} with the ticket {string}",
    (path : String, bundle : String, ticket : String) => {
      self.add_document(bundle, path, kw_release_note(ticket))
    },
  )
  setup.given3("the document {string} of the bundle {string}:", (
    path : String,
    bundle : String,
    doc : @moonspec.DocString,
  ) => self.add_document(bundle, path, doc.content + "\n"))
  setup.given2("{int} release notes of the bundle {string}", (
    count : Int32,
    bundle : String,
  ) => {
    for index in 0..<count {
      self.add_document(
        bundle,
        "releases/n\{1000 + index}.md",
        kw_release_note("PAY-1042"),
      )
    }
  })
  setup.given2(
    "the bundles {string} each have the release note of the example at {string}",
    (bundles : String, path : String) => {
      for bundle in cw_items(bundles) {
        self.add_document(bundle, path, kw_release_note("PAY-1042"))
      }
    },
  )
  setup.given2(
    "the release note {string} of the bundle {string} has a surrogate that is not in a pair in a line",
    (path : String, bundle : String) => {
      let lone = cw_lone_surrogate()
      self.add_document(
        bundle,
        path,
        "---\ntype: Release Note\n---\n## Fixes\n\nPAY-1042 a\{lone}b.\n",
      )
    },
  )
  setup.given0("the guest counts its requests", () => self.guest = Counting)
  setup.given1("the guest gives the reply:", (doc : @moonspec.DocString) => {
    self.guest = Fixed(doc.content)
  })
  setup.given2("the guest gives {int} finding objects for the part {string}", (
    count : Int32,
    part : String,
  ) => self.guest = ManyFindings(count, part))
  setup.given1("the guest gives findings that are nested {int} levels deep", (
    levels : Int32,
  ) => self.guest = Nested(levels))
  setup.given2(
    "the guest gives for the part {string} a message of {int} times the code point U+1F600",
    (part : String, count : Int32) => self.guest = LongMessage(count, part),
  )
  setup.given0("each call of the guest reaches the instruction limit", () => {
    self.guest = Failing(InstructionLimit)
  })
  setup.given1(
    "the call of the guest reaches the instruction limit for a request with the text {string}",
    (text : String) => self.guest = FailingFor(text, InstructionLimit),
  )
  setup.given1("each call of the guest ends with the guest error {string}", (
    message : String,
  ) => self.guest = Failing(Guest(@extension.GuestMessage(message))))
  setup.given1(
    "the guest fails each request of a classifier with the guest error {string}",
    (message : String) => {
      self.guest = ClassifierFails(Guest(@extension.GuestMessage(message)))
    },
  )
  setup.given1(
    "the extension {string} is unavailable because the program has no host",
    (name : String) => {
      @expect.expect(name).to_equal("team-checks")
      self.unavailable = Some(NoHost)
    },
  )
  setup.given1("the configuration turns off the rule {string}", (rule : String) => {
    self.disabled.push(rule)
  })
  setup.given1(
    "the configuration sets the severity of the rule {string} to error",
    (rule : String) => self.severities.push((rule, Error)),
  )
  setup.given1("the scope of the rule plan is the bundle {string}", (
    bundle : String,
  ) => self.scope = Some(bundle))
  setup.given3(
    "the bundle layer of {string} sets the weight of the rule {string} to {string}",
    (bundle : String, rule : String, weight : String) => {
      self.weights.push((bundle, rule, weight))
    },
  )
  setup.given1(
    "a provider gives each document one part with a selector in the scheme {string}",
    (scheme : String) => {
      @expect.expect(scheme).to_equal("office.selector/1")
      self.scheme_parts = true
    },
  )
  setup.given3(
    "a rule {string} that reports on line {int} of each release note the findings {string}",
    (name : String, line : Int32, list : String) => {
      let drafts : Array[(String?, @knowledge.Points?)] = []
      for item in cw_items(list) {
        drafts.push(kw_draft(item))
      }
      self.rules.push(
        @knowledge.Rule::Rule(@knowledge.RuleName(name), Warning, ctx => {
          let issues : Array[@knowledge.Issue] = []
          for pair in ctx.knowledge.documents() {
            let (bundle, doc) = pair
            guard doc.path().to_string().has_prefix("/releases/") else {
              continue
            }
            for draft in drafts {
              issues.push(
                @knowledge.Issue::at(
                  bundle,
                  doc,
                  "m",
                  line~,
                  hint?=draft.0,
                  points?=draft.1,
                ),
              )
            }
          }
          issues
        }),
      )
    },
  )
  setup.when0("the rule pack of the example is parsed", () => {
    self.parsed = Some(
      @packs.RulePack(@packs.PackOrigin(kw_pack_path), kw_example_pack),
    )
  })
  setup.when2("the rule pack {string} is parsed:", (
    path : String,
    doc : @moonspec.DocString,
  ) => {
    let origin = @packs.PackOrigin(path)
    self.refused = try @packs.RulePack(origin, doc.content + "\n") catch {
      PackError(problem~, ..) => Some(problem.message())
    } noraise {
      _ => None
    }
  })
  setup.when0("the knowledge is validated", () => self.validate() |> ignore)
  setup.when1("the knowledge is validated with the reply:", (
    doc : @moonspec.DocString,
  ) => {
    self.guest = Fixed(doc.content)
    self.validate() |> ignore
  })
  setup.when0("the scorecards of the release notes are made", () => self.score())
  setup.then2(
    "the pack has the rule {string} with an extension check that names {string}",
    (rule : String, name : String) => {
      guard self.parsed is Some(pack) else { fail("the parse gave no pack") }
      let found : Array[(String, String?)] = []
      for planned in pack.rules() {
        found.push(
          (
            planned.name().to_string(),
            planned.extension_name().map(found => found.as_str()),
          ),
        )
      }
      @expect.expect(found).to_equal([(rule, Some(name))])
    },
  )
  setup.then2("the parse raises an error that names {string} and {string}", (
    first : String,
    second : String,
  ) => {
    guard self.refused is Some(message) else {
      fail("the parse raised no error")
    }
    @expect.expect_all(s => {
      s.expect(message.contains(first), label=message).to_equal(true)
      s.expect(message.contains(second), label=message).to_equal(true)
    })
  })
  setup.then2("the report has {int} findings of the rule {string}", (
    count : Int32,
    rule : String,
  ) => {
    let found = self.findings_of(rule)
    @expect.expect(found.length(), label=found.map(kw_row).join(" || ")).to_equal(
      count,
    )
  })
  setup.then2("each finding of the rule {string} names {string}", (
    rule : String,
    text : String,
  ) => {
    let found = self.findings_of(rule)
    @expect.expect_all(s => {
      s.expect(found.is_empty()).to_equal(false)
      for finding in found {
        let row = kw_row(finding)
        s.expect(row.contains(text), label=row).to_equal(true)
      }
    })
  })
  setup.then2("the findings of the rule {string} are:", (
    rule : String,
    doc : @moonspec.DocString,
  ) => {
    @expect.expect(self.findings_of(rule).map(kw_row)).to_equal(
      kw_lines(doc.content),
    )
  })
  setup.then2("the findings of the rule {string} have the messages {string}", (
    rule : String,
    list : String,
  ) => {
    @expect.expect(self.findings_of(rule).map(finding => finding.message)).to_equal(
      cw_items(list),
    )
  })
  setup.then2("the findings of the rule {string} have the hints {string}", (
    rule : String,
    list : String,
  ) => {
    @expect.expect(
      self.findings_of(rule).map(finding => finding.hint.unwrap_or("-")),
    ).to_equal(cw_items(list))
  })
  setup.then2("the findings of the rule {string} have the points {string}", (
    rule : String,
    list : String,
  ) => {
    @expect.expect(self.findings_of(rule).map(kw_points)).to_equal(
      cw_items(list),
    )
  })
  setup.then2("the findings of the rule {string} have the lines {string}", (
    rule : String,
    list : String,
  ) => {
    @expect.expect(
      self
      .findings_of(rule)
      .map(finding => {
        match finding.line {
          Some(line) => line.to_string()
          None => "-"
        }
      }),
    ).to_equal(cw_items(list))
  })
  setup.then4(
    "the rule {string} reports only the failure {string} for {string} in the bundle {string}",
    (rule : String, cause : String, path : String, bundle : String) => {
      @expect.expect(self.findings_of(rule).map(kw_row)).to_equal([
        kw_failure(path, bundle, cause),
      ])
    },
  )
  setup.then2(
    "the rule {string} reports only one failure, which names {string}",
    (rule : String, text : String) => {
      let rows = self.findings_of(rule).map(kw_row)
      guard rows is [row] else {
        fail("the rule reports \{rows.length()} findings, not one")
      }
      @expect.expect_all(s => {
        s
        .expect(row.has_prefix("error pack \{kw_pack_path} "), label=row)
        .to_equal(true)
        s.expect(row.contains(text), label=row).to_equal(true)
      })
    },
  )
  setup.then2(
    "the one finding of the rule {string} is a warning with a message of {int} code points",
    (rule : String, count : Int32) => {
      guard self.findings_of(rule) is [finding] else {
        fail("the rule does not report one finding")
      }
      @expect.expect_all(s => {
        s.expect(finding.severity).to_equal(Warning)
        s.expect(finding.message.iter().count()).to_equal(count)
      })
    },
  )
  setup.then0("the reports of the two validations are equal", () => {
    guard self.reports is [first, second] else {
      fail("the scenario has \{self.reports.length()} validations, not two")
    }
    @expect.expect_all(s => {
      s.expect(first.findings().is_empty()).to_equal(false)
      s.expect(second.findings()).to_equal(first.findings())
    })
  })
  setup.then1("the extension got {int} requests", (count : Int32) => {
    @expect.expect(self.log.length()).to_equal(count)
  })
  setup.then1("the extension got {int} requests of a check", (count : Int32) => {
    @expect.expect(self.check_requests().length()).to_equal(count)
  })
  setup.then1("each call of the extension is a call of the export {string}", (
    export_name : String,
  ) => {
    @expect.expect_all(s => {
      s.expect(self.exports.is_empty()).to_equal(false)
      for found in self.exports {
        s.expect(found).to_equal(export_name)
      }
    })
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
  setup.then0("the requests have equal bytes", () => {
    guard self.log is [first, .. rest] else {
      fail("the extension got no request")
    }
    @expect.expect_all(s => {
      s.expect(rest.length() > 0).to_equal(true)
      for request in rest {
        s.expect(request).to_equal(first)
      }
    })
  })
  setup.then1("no request has the text {string}", (text : String) => {
    @expect.expect(self.log.filter(request => request.contains(text))).to_equal([],
    )
  })
  setup.then1("no request of a check has the text {string}", (text : String) => {
    @expect.expect(
      self.check_requests().filter(request => request.contains(text)),
    ).to_equal([])
  })
  setup.then1("each request has the text {string}", (text : String) => {
    @expect.expect_all(s => {
      s.expect(self.log.is_empty()).to_equal(false)
      s.expect(self.log.filter(request => !request.contains(text))).to_equal([])
    })
  })
  setup.then1("each request has only the keys {string}", (list : String) => {
    let expected = cw_items(list)
    @expect.expect_all(s => {
      s.expect(self.log.is_empty()).to_equal(false)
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
  setup.then1("each request names the rule {string}", (rule : String) => {
    @expect.expect_all(s => {
      s.expect(self.log.is_empty()).to_equal(false)
      for request in self.log {
        s
        .expect(cw_field(cw_json(request), "rule"))
        .to_equal(Json::string(rule))
      }
    })
  })
  setup.then1("each request has the targets {string}", (list : String) => {
    let expected = cw_items(list)
    @expect.expect_all(s => {
      s.expect(self.log.is_empty()).to_equal(false)
      for request in self.log {
        s.expect(kw_targets(cw_json(request))).to_equal(expected)
      }
    })
  })
  setup.then1("each request has the fact type Fix only on the parts {string}", (
    list : String,
  ) => {
    let expected = cw_items(list)
    @expect.expect_all(s => {
      s.expect(self.log.is_empty()).to_equal(false)
      for request in self.log {
        s.expect(kw_fix_parts(cw_json(request))).to_equal(expected)
      }
    })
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
  setup.then1("the rule plan made {int} call ports", (count : Int32) => {
    @expect.expect(self.ports.length()).to_equal(count)
  })
  setup.then0("the rule plan uses no extension", () => {
    @expect.expect(
      self.the_plan().extensions().map(planned => planned.name.as_str()),
    ).to_equal([])
  })
  setup.then1("the rule plan uses the extension {string}", (name : String) => {
    @expect.expect(
      self.the_plan().extensions().map(planned => planned.name.as_str()),
    ).to_equal([name])
  })
  setup.then2("the rule plan gives the rule {string} the weight {string}", (
    rule : String,
    weight : String,
  ) => {
    let plan = self.the_plan()
    @expect.expect_all(s => {
      s
      .expect(
        plan
        .rule(@knowledge.RuleName(rule))
        .map(planned => planned.weight.to_string()),
      )
      .to_equal(Some(weight))
      // The plan did not refuse the weight of the layer.
      s.expect(plan.problems().length()).to_equal(0)
    })
  })
  setup.then3(
    "the full view of {string} in the bundle {string} has the fact {string}",
    (path : String, bundle : String, fact : String) => {
      let facts = cw_facts(self.full_view(bundle, path))
      @expect.expect(facts.contains(fact), label=facts.join(" | ")).to_equal(
        true,
      )
    },
  )
  setup.then3(
    "the full view of {string} in the bundle {string} has {int} problems of a classifier",
    (path : String, bundle : String, count : Int32) => {
      @expect.expect(cw_problems(self.full_view(bundle, path)).length()).to_equal(
        count,
      )
    },
  )
  setup.then2(
    "each of the {int} scorecards has no finding with points and the score 100 for each of its {int} parts",
    (count : Int32, parts : Int32) => {
      let expected : Array[String] = []
      for _ in 0..<parts {
        expected.push("100")
      }
      @expect.expect_all(s => {
        s.expect(self.cards.length()).to_equal(count)
        for card in self.cards {
          let mut scored = card.findings.length()
          let scores : Array[String] = []
          for entry in card.entries {
            scored += entry.findings.length()
            match (entry.kind, entry.outcome) {
              (PartEntry(_), Scored(score, _)) => scores.push(score.to_string())
              (PartEntry(_), Unscored) => scores.push("unscored")
              _ => ()
            }
          }
          s.expect(scored).to_equal(0)
          s.expect(scores).to_equal(expected)
        }
      })
    },
  )
  setup.then4(
    "each of the {int} scorecards has one rule problem of {string} on {string} for {int} findings",
    (count : Int32, rule : String, subject : String, findings : Int32) => {
      @expect.expect_all(s => {
        s.expect(self.cards.length()).to_equal(count)
        for card in self.cards {
          s
          .expect(
            card.rule_problems
            .iter()
            .map(problem => {
              (
                problem.rule.map(found => found.to_string()),
                problem.subject,
                problem.finding_count,
              )
            })
            .collect(),
          )
          .to_equal([(Some(rule), subject, findings)])
        }
      })
    },
  )
}

///|
async test "Extension checks of a rule pack" {
  let ran = []
  @moonspec.run_or_fail(
    () => CheckWorld(ran),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "okf-acceptance/features/extension-checks.feature",
      ),
    ]),
  )
  // The 41 scenarios of the capability `okf/extension-checks`, in the order
  // of the specification, then the four new scenarios of `okf/rule-packs` and
  // the three new scenarios of `okf/validation`.
  @expect.expect(ran).to_equal([
    "Rule of the example", "Extension check and a Rego check", "Value that is not an extension name",
    "Program without a host", "Rule that the configuration turns off", "Document with two selected parts",
    "Document without a selected part", "Document that the selector does not match",
    "Plan of one bundle and a knowledge of five bundles", "Two validations", "Guest that keeps the facts of a bundle",
    "Request of the example", "Rule without a part selector", "Fact that the rule does not count",
    "Problem fact of a classifier", "Line with a surrogate that is not in a pair",
    "Equal documents at two paths", "Weight that a bundle layer sets", "Reply of the example",
    "Reply without a finding", "Severity of the rule", "Line inside a part", "Finding on a document",
    "Two equal finding objects", "Two findings that differ only in the hint", "One finding object that is not valid",
    "Second key in the reply", "Reply that is nested too deep", "Part that is not a target",
    "Points as a number", "Points above the limit of a points value", "Severity in a reply",
    "Line for a part in a named scheme", "Message with a line break", "Hint with an escape character",
    "Message of 2000 code points outside the basic plane", "Too many finding objects",
    "Sixty-fifth rule", "Instruction limit for one document", "Error of the guest",
    "Failure of a scoring rule in a scorecard", "Stop after four failed calls", "Extension check on parts",
    "Line where a requirement starts", "Line that an extension check gives", "Line outside the part",
    "Finding with points", "Findings that differ only in the hint", "Findings that differ only in the points",
  ])
}
