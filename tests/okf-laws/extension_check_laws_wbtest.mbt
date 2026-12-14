// Property-based laws for the extension check of a rule pack (the change
// `add-check-extensions`): a finding has what its rule and its call give, a
// reply is all of its findings or none, the calls and the report do not
// depend on an order that a program or a guest chose, and the weight of a
// rule is the most that one of its findings costs.

///|
/// The choices of one case: the documents of one to three bundles, the rule
/// pack of the policy root, and a rule pack of one bundle. Every value that a
/// case renders is valid by construction, and a shrink keeps it valid.
#derive(Debug)
priv struct CheckLawCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for CheckLawCase with fn arbitrary(size, state) {
  let choices : ReadOnlyArray[UInt32] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { choices, }
}

///|
impl @shrink.Shrink for CheckLawCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
fn CheckLawCase::pick(self : CheckLawCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
/// The bundles of the case: one to three. Their order is the order of their
/// labels.
fn CheckLawCase::bundle_names(self : CheckLawCase) -> Array[String] {
  let all = ["apps", "ops", "web"]
  let names = []
  for index in 0..<(1 + self.pick(0, 3)) {
    names.push(all[index])
  }
  names
}

///|
/// The title of a document. Each document of a case has its own title, and
/// the order of the titles is the order of the bundles and the paths, so a
/// reply can name the document of its request.
fn ck_title(bundle : Int32, doc : Int32) -> String {
  "T\{bundle}\{doc}"
}

///|
/// The text of one document: a release note or a guide, with one or two
/// sections of one or two paragraphs. A paragraph can have two lines, a
/// character outside the Basic Multilingual Plane or a surrogate that is not
/// in a pair.
fn CheckLawCase::document_text(
  self : CheckLawCase,
  bundle : Int32,
  doc : Int32,
) -> String {
  let at = 20 + bundle * 31 + doc * 7
  let lone = cl_lone_surrogate()
  let lines = [
    "PAY-1042 No crash on start.",
    "Sometimes no crash on start.",
    "OPS-0007 The disk is full 🌙.",
    "A " + lone + " line.",
    "PAY-2000 No crash\non start of the app.",
  ]
  let buf = StringBuilder()
  // The first document of the first bundle is a release note, so each case
  // has a document that the rule of the example selects.
  let kind = if bundle == 0 && doc == 0 { 0 } else { self.pick(at, 3) }
  let type_ = if kind == 1 { "Guide" } else { "Release Note" }
  buf.write_string(
    "---\ntype: \{type_}\ntitle: \{ck_title(bundle, doc)}\n---\n",
  )
  for section in 0..<(1 + self.pick(at + 1, 2)) {
    buf.write_string("## Fixes \{section}\n\n")
    for paragraph in 0..<(1 + self.pick(at + 4 + section, 2)) {
      buf.write_string(
        lines[self.pick(at + 6 + section * 2 + paragraph, lines.length())],
      )
      buf.write_string("\n\n")
    }
  }
  buf.to_string()
}

///|
/// The knowledge of the case, or with `only` the same documents of that one
/// bundle.
fn CheckLawCase::knowledge(
  self : CheckLawCase,
  only? : String,
) -> @okf.Knowledge raise {
  let files : Array[(String, String)] = []
  for bundle, name in self.bundle_names() {
    guard only is None || only == Some(name) else { continue }
    files.push(("\{name}/index.md", "---\nokf_version: \"0.3\"\n---\n"))
    for doc in 0..<(1 + self.pick(10 + bundle, 3)) {
      files.push(
        ("\{name}/releases/n\{doc}.md", self.document_text(bundle, doc)),
      )
    }
  }
  @okf.discover(@okf.DocumentSet::of_texts(files))
}

///|
/// The name of the rule of the example.
let ck_rule : String = "release-note-fix-has-ticket"

///|
/// The weight of the rule of the example in the rule pack of the case.
fn CheckLawCase::weight(self : CheckLawCase) -> String {
  ["0", "0.5", "4", "8"][self.pick(41, 4)]
}

///|
/// The rule pack `rules/notes.yaml` of the policy root: a pattern classifier
/// that gives each paragraph of a release note the type `Fix`, the rule of
/// the example with or without a part selector, a second rule with an
/// extension check or none, and a rule with a different check or none.
///
/// With `with_check` false, each rule has the check `parts` in the place of
/// its extension check.
fn CheckLawCase::root_pack(
  self : CheckLawCase,
  with_check~ : Bool = true,
) -> String {
  let check = if with_check {
    "    extension: team-checks\n"
  } else {
    "    parts: { of: { type: Ticket }, min: 1 }\n"
  }
  let severity = ["warn", "error", "info"][self.pick(40, 3)]
  let select = if self.pick(42, 2) == 0 {
    "{ type: Release Note, part: { type: Fix } }"
  } else {
    "{ type: Release Note }"
  }
  let buf = StringBuilder()
  buf.write_string(
    "pack: team-notes\nclassify:\n  - name: release-note-fixes\n    in: { type: Release Note }\n    match: { kind: paragraph }\n    assert: { type: Fix }\nrules:\n",
  )
  if self.pick(43, 2) == 0 {
    buf.write_string(
      "  - name: note-needs-owner\n    severity: warn\n    select: { type: Release Note }\n    require: { fields: [owner] }\n",
    )
  }
  buf.write_string(
    "  - name: \{ck_rule}\n    severity: \{severity}\n    weight: \"\{self.weight()}\"\n    select: \{select}\n",
  )
  buf.write_string(check)
  if self.pick(44, 2) == 0 {
    buf.write_string(
      "  - name: note-has-date\n    severity: warn\n    weight: \"2\"\n    select: { type: Release Note }\n",
    )
    buf.write_string(check)
  }
  buf.to_string()
}

///|
/// The severity that the configuration sets for the rule of the example, or
/// none.
fn CheckLawCase::severities(
  self : CheckLawCase,
) -> Array[(@knowledge.RuleName, @knowledge.Severity)] raise {
  match self.pick(45, 3) {
    0 => []
    1 => [(@knowledge.RuleName(ck_rule), Error)]
    _ => [(@knowledge.RuleName(ck_rule), Info)]
  }
}

///|
/// The rule layers of the bundles: none, or one bundle with a rule pack that
/// has a rule with an extension check for its release notes.
fn CheckLawCase::layers(
  self : CheckLawCase,
  with_check~ : Bool = true,
) -> Array[@packs.Layer] raise {
  guard self.pick(46, 2) == 0 else { return [] }
  let names = self.bundle_names()
  let name = names[self.pick(47, names.length())]
  let check = if with_check {
    "    extension: team-checks\n"
  } else {
    "    parts: { of: { type: Ticket }, min: 1 }\n"
  }
  let pack = "pack: \{name}-more\nrules:\n  - name: \{name}-note-check\n    select: { type: Release Note }\n" +
    check
  [
    @packs.Layer::bundle(@okf.BundleLabel(name), sources=[
      PackSource(
        @packs.PackLoad::read(
          @packs.PackOrigin("\{name}/rules/more.yaml"),
          pack,
        ),
      ),
    ]),
  ]
}

///|
/// True for the name of a rule of a case that has an extension check.
fn ck_is_check_rule(name : String) -> Bool {
  name == ck_rule || name == "note-has-date" || name.has_suffix("-note-check")
}

///|
/// The title of the document of a request, from the frontmatter facts of its
/// view.
fn ck_request_title(request : Json) -> String {
  let facts = cl_field(cl_field(cl_field(request, "view"), "resource"), "facts")
  match cl_field(facts, "title") {
    Array([String(title), ..]) => title
    _ => "-"
  }
}

///|
/// The finding objects of the guest of the laws for one request. The guest
/// is a function of its request and of `salt`.
///
/// The message of each object is `TITLE RULE PART POINTS`: the title of the
/// document of the request, the rule of the request, the key of the part or
/// `-`, and the points of the object or `-`. With `with_points` false, no
/// object has points.
fn ck_objects(
  request : String,
  salt : Int32,
  with_points : Bool,
) -> Array[String] {
  let json = cl_json(request)
  let title = ck_request_title(json)
  let rule = match cl_field(json, "rule") {
    String(rule) => rule
    _ => "-"
  }
  let first_lines : Map[String, Int32] = Map([])
  let part_keys : Array[String] = []
  if cl_field(cl_field(json, "view"), "parts") is Array(parts) {
    for part in parts {
      if part is { "key": String(key), "first_line": Number(first, ..), .. } {
        first_lines[key] = first.to_int()
        part_keys.push(key)
      }
    }
  }
  let all_points = ["0", "0.25", "2", "8", "100"]
  let objects : Array[String] = []
  let with_given = (key : String, index : Int32, line : Int32?) => {
    let points = all_points[(salt + index) % all_points.length()]
    let line_text = match line {
      Some(line) => "\"line\":\{line},"
      None => ""
    }
    if with_points {
      "{\"part\":\"\{key}\",\{line_text}\"message\":\"\{title} \{rule} \{key} \{points}\",\"hint\":\"h\",\"points\":\"\{points}\"}"
    } else {
      "{\"part\":\"\{key}\",\{line_text}\"message\":\"\{title} \{rule} \{key} -\",\"hint\":\"h\"}"
    }
  }
  match cl_field(json, "targets") {
    Array(targets) =>
      for index, target in targets {
        guard target is String(key) else { continue }
        match (salt + index + key.length()) % 5 {
          0 => ()
          1 =>
            objects.push(
              "{\"part\":\"\{key}\",\"message\":\"\{title} \{rule} \{key} -\"}",
            )
          2 => objects.push(with_given(key, index, None))
          3 => objects.push(with_given(key, index, first_lines.get(key)))
          _ => {
            // Two objects that differ only in the hint.
            let message = "\{title} \{rule} \{key} -"
            objects.push(
              "{\"part\":\"\{key}\",\"message\":\"\{message}\",\"hint\":\"b\"}",
            )
            objects.push(
              "{\"part\":\"\{key}\",\"message\":\"\{message}\",\"hint\":\"a\"}",
            )
          }
        }
      }
    _ => {
      objects.push("{\"message\":\"\{title} \{rule} - -\"}")
      if part_keys.length() > 0 {
        let key = part_keys[salt % part_keys.length()]
        objects.push(with_given(key, salt, None))
      }
    }
  }
  objects
}

///|
/// A finding object that is not valid, of the kind that the number gives.
fn ck_bad_object(kind : Int32) -> String {
  match kind % 5 {
    0 => "{\"part\":\"9.9.9\",\"message\":\"m\"}"
    1 => "{\"message\":\"\"}"
    2 => "{\"message\":\"m\",\"severity\":\"error\"}"
    3 => "{\"message\":\"m\",\"points\":2}"
    _ => "{\"message\":\"ok\\nerror: the build failed\"}"
  }
}

///|
/// The guest of the laws. `order` gives the order of the finding objects of
/// each reply: the order of `ck_objects`, the reverse order, or that order
/// with the first object at the end. With `bad`, each reply also has one
/// finding object that is not valid, at a place and of a kind that the two
/// numbers give.
fn ck_reply(
  salt : Int32,
  with_points~ : Bool = true,
  order~ : Int32 = 0,
  bad? : (Int32, Int32),
) -> (String) -> String {
  request => {
    let objects = ck_objects(request, salt, with_points)
    let ordered = match order {
      0 => objects
      1 => objects.rev()
      _ =>
        if objects.length() > 1 {
          let rotated = objects[1:].to_owned()
          rotated.push(objects[0])
          rotated
        } else {
          objects
        }
    }
    if bad is Some((place, kind)) {
      ordered.insert(place % (ordered.length() + 1), ck_bad_object(kind))
    }
    "{\"findings\":[" + ordered.join(",") + "]}"
  }
}

///|
/// A rule plan of the case with a test double for `team-checks`. Each
/// question of the plan for the extension gives a new call port. With
/// `declared` false, no declaration names the extension.
fn CheckLawCase::plan(
  self : CheckLawCase,
  record : LawRecord,
  answer : (String) -> String,
  scope? : String,
  with_check~ : Bool = true,
  declared~ : Bool = true,
) -> @packs.RulePlan raise {
  let policy = @packs.PolicyLayer(
    sources=[
      PackSource(
        @packs.PackLoad::read(
          @packs.PackOrigin("rules/notes.yaml"),
          self.root_pack(with_check~),
        ),
      ),
    ],
    severities=self.severities(),
  )
  let layers = self.layers(with_check~)
  let extensions = @packs.ExtensionSource(() => {
    @extension.ExtensionSet(name => {
      guard declared && name.as_str() == "team-checks" else { return None }
      let port : LawPort = { log: record.log, valid: record.valid, answer, }
      Some(Loaded(port))
    })
  })
  match scope {
    Some(bundle) =>
      @packs.RulePlan::merge([], policy, layers, extensions~, scope=[
        @okf.BundleLabel(bundle),
      ])
    None => @packs.RulePlan::merge([], policy, layers, extensions~)
  }
}

///|
/// The bundle and the path of each document of a knowledge, by its title.
fn ck_documents(
  knowledge : @okf.Knowledge,
) -> Map[String, (@okf.BundleLabel, @okf.BundlePath)] {
  let found : Map[String, (@okf.BundleLabel, @okf.BundlePath)] = Map([])
  for pair in knowledge.documents() {
    let (bundle, doc) = pair
    for line in doc.text().split("\n") {
      let line = line.to_owned()
      if line.has_prefix("title: ") {
        found[line[7:].to_owned()] = (bundle.label(), doc.path())
        break
      }
    }
  }
  found
}

///|
/// The four words of the message of a finding of the guest of the laws: the
/// title, the rule, the part and the points.
fn ck_words(message : String) -> (String, String, String, String)? {
  match message.split(" ").map(word => word.to_owned()).collect() {
    [title, rule, part, points] => Some((title, rule, part, points))
    _ => None
  }
}

///|
/// The findings of the rules with an extension check.
fn ck_check_findings(
  findings : ReadOnlyArray[@knowledge.Finding],
) -> Array[@knowledge.Finding] {
  findings
  .iter()
  .filter(finding => ck_is_check_rule(finding.rule.to_string()))
  .collect()
}

///|
test "law: each finding of an extension check has the name and the effective severity of its rule and the document of its call" {
  let seen : Ref[Int32] = Ref(0)
  let with_set_severity : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32)) => {
      let (case, salt_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let documents = ck_documents(knowledge)
      let record = LawRecord::new()
      let plan = case.plan(record, ck_reply(salt))
      let wrong : Array[String] = []
      for finding in ck_check_findings(cl_validate(plan, knowledge)) {
        let name = finding.rule.to_string()
        guard finding.subject is InBundle(label, path) else {
          wrong.push("\{name}: a finding that is not on a document")
          continue
        }
        guard ck_words(finding.message) is Some((title, rule, part, _)) else {
          wrong.push("\{name}: the message `\{finding.message}`")
          continue
        }
        guard plan.rule(finding.rule) is Some(planned) else {
          wrong.push("\{name}: no rule of the plan")
          continue
        }
        let part_key = finding.part.map(key => key.as_str()).unwrap_or("-")
        if rule != name ||
          documents.get(title) != Some((label, path)) ||
          finding.severity != planned.severity ||
          part_key != part {
          wrong.push("\{name} at \{label}:\{path}: `\{finding.message}`")
        }
        seen.val += 1
        if name == ck_rule && !case.severities().is_empty() {
          with_set_severity.val += 1
        }
      }
      @expect.expect_all(s => {
        s.expect(wrong, label="findings").to_equal([])
        s
        .expect(record.valid.contains(false), label="request not UTF-8")
        .to_equal(false)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0401UL,
  )
  @expect.expect_all(s => {
    s.expect(seen.val > 0, label="findings of the checks").to_equal(true)
    s
    .expect(with_set_severity.val > 0, label="findings with a set severity")
    .to_equal(true)
  })
}

///|
test "law: a reply with one finding object that is not valid gives no finding and one error finding" {
  let refused : Ref[Int32] = Ref(0)
  let given : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32, UInt32, UInt32)) => {
      let (case, salt_raw, place_raw, kind_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let place = (place_raw % 64U).reinterpret_as_int()
      let kind = (kind_raw % 5U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let record = LawRecord::new()
      let with_bad = ck_check_findings(
        cl_validate(
          case.plan(record, ck_reply(salt, bad=(place, kind))),
          knowledge,
        ),
      )
      let with_valid = ck_check_findings(
        cl_validate(case.plan(LawRecord::new(), ck_reply(salt)), knowledge),
      )
      let on_documents = with_bad.filter(finding => {
        finding.subject is InBundle(_, _)
      })
      let failures = with_bad.filter(finding => {
        finding.subject is PackSubject(_)
      })
      refused.val += record.log.length()
      given.val += with_valid.length()
      @expect.expect_all(s => {
        // No finding of a reply, also not of its valid objects.
        s.expect(on_documents.length(), label="findings of a reply").to_equal(0)
        // One error finding on the rule pack for each call.
        s
        .expect(failures.length(), label="failures")
        .to_equal(record.log.length())
        s
        .expect(
          failures.iter().all(finding => finding.severity is Error),
          label="severity of a failure",
        )
        .to_equal(true)
        s
        .expect(with_bad.length(), label="other findings")
        .to_equal(failures.length())
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0402UL,
  )
  @expect.expect_all(s => {
    s.expect(refused.val > 0, label="refused replies").to_equal(true)
    // The same replies without the object that is not valid give findings.
    s
    .expect(given.val > 0, label="findings of the valid replies")
    .to_equal(true)
  })
}

///|
test "law: two validations of equal inputs make equal check requests in the order of the bundles and the paths" {
  let many : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32)) => {
      let (case, salt_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let first = LawRecord::new()
      let second = LawRecord::new()
      let first_findings = cl_validate(
        case.plan(first, ck_reply(salt)),
        case.knowledge(),
      )
      let second_findings = cl_validate(
        case.plan(second, ck_reply(salt)),
        case.knowledge(),
      )
      // The requests of one rule are together, and they have the order of
      // the titles, which is the order of the bundles and the paths.
      let out_of_order : Array[String] = []
      let finished : Array[String] = []
      let mut current = ""
      let mut last_title = ""
      for request in first.log {
        let json = cl_json(request)
        let rule = match cl_field(json, "rule") {
          String(rule) => rule
          _ => "-"
        }
        let title = ck_request_title(json)
        if rule != current {
          if finished.contains(rule) {
            out_of_order.push("\{rule} has requests in two places")
          }
          if current != "" {
            finished.push(current)
          }
          current = rule
          last_title = ""
        }
        if @okf.lexical_compare(title, last_title) <= 0 {
          out_of_order.push("\{rule}: \{title} after \{last_title}")
        }
        last_title = title
      }
      if first.log.length() > 2 {
        many.val += 1
      }
      @expect.expect_all(s => {
        s.expect(first.log.is_empty(), label="no request").to_equal(false)
        s.expect(second.log, label="requests").to_equal(first.log)
        s.expect(second_findings, label="findings").to_equal(first_findings)
        s.expect(out_of_order, label="order").to_equal([])
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0403UL,
  )
  @expect.expect(many.val > 0, label="cases with three or more requests").to_equal(
    true,
  )
}

///|
test "law: each order of the finding objects of a reply gives an equal report" {
  let reordered : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32)) => {
      let (case, salt_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let in_order = LawRecord::new()
      let findings = cl_validate(case.plan(in_order, ck_reply(salt)), knowledge)
      let reversed = cl_validate(
        case.plan(LawRecord::new(), ck_reply(salt, order=1)),
        knowledge,
      )
      let rotated = cl_validate(
        case.plan(LawRecord::new(), ck_reply(salt, order=2)),
        knowledge,
      )
      for request in in_order.log {
        if ck_reply(salt)(request) != ck_reply(salt, order=1)(request) {
          reordered.val += 1
        }
      }
      @expect.expect_all(s => {
        s.expect(reversed, label="reverse order").to_equal(findings)
        s.expect(rotated, label="first object at the end").to_equal(findings)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0404UL,
  )
  // The law is about something only when a reply has two or more objects.
  @expect.expect(reordered.val > 0, label="replies in a different order").to_equal(
    true,
  )
}

///|
test "law: the findings of an extension check for the documents of a scope are equal with the scope and without it" {
  let fewer : Ref[Int32] = Ref(0)
  let compared : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32)) => {
      let (case, salt_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let names = case.bundle_names()
      let scope = names[case.pick(60, names.length())]
      let label = @okf.BundleLabel(scope)
      let in_scope = (findings : ReadOnlyArray[@knowledge.Finding]) => {
        findings
        .iter()
        .filter(finding => {
          finding.subject is InBundle(found, _) && found == label
        })
        .collect()
      }
      let scoped = LawRecord::new()
      let full = LawRecord::new()
      let alone = LawRecord::new()
      let scoped_findings = in_scope(
        cl_validate(case.plan(scoped, ck_reply(salt), scope~), knowledge),
      )
      let full_findings = in_scope(
        cl_validate(case.plan(full, ck_reply(salt)), knowledge),
      )
      // The requests for the documents of the scope: a validation of a
      // knowledge that has only that bundle.
      cl_validate(case.plan(alone, ck_reply(salt)), case.knowledge(only=scope))
      |> ignore
      if scoped.log.length() < full.log.length() {
        fewer.val += 1
      }
      compared.val += ck_check_findings(
        ReadOnlyArray::from_array(scoped_findings),
      ).length()
      @expect.expect_all(s => {
        s.expect(scoped_findings, label="findings").to_equal(full_findings)
        // The plan with the scope asks for the documents of the scope, in
        // the same order, and for no other document.
        s.expect(scoped.log, label="requests").to_equal(alone.log)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0405UL,
  )
  @expect.expect_all(s => {
    s.expect(fewer.val > 0, label="cases with fewer requests").to_equal(true)
    s.expect(compared.val > 0, label="findings of the checks").to_equal(true)
  })
}

///|
test "law: a rule plan without an extension check makes no call, and its findings have no points" {
  let seen : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32)) => {
      let (case, salt_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let record = LawRecord::new()
      let with_source = cl_validate(
        case.plan(record, ck_reply(salt), with_check=false),
        knowledge,
      )
      let without_source = cl_validate(
        case.plan(
          LawRecord::new(),
          ck_reply(salt),
          with_check=false,
          declared=false,
        ),
        knowledge,
      )
      seen.val += with_source.length()
      @expect.expect_all(s => {
        s.expect(record.log, label="requests").to_equal([])
        s
        .expect(
          with_source.iter().all(finding => finding.points is None),
          label="findings without points",
        )
        .to_equal(true)
        // The extensions of a caller do not reach a plan that names none.
        s
        .expect(with_source, label="findings without a declared extension")
        .to_equal(without_source)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0406UL,
  )
  @expect.expect(seen.val > 0, label="findings").to_equal(true)
}

///|
/// The scorecard of each document of the knowledge that has a title, by its
/// title, from one validation with the plan.
fn ck_scorecards(
  plan : @packs.RulePlan,
  knowledge : @okf.Knowledge,
) -> Map[String, @scoring.Scorecard] raise {
  let validation = plan.validate_with_selections(
    knowledge,
    @okf.FixedClock(@okf.Instant::of_millis(1700000000000L)),
  )
  let report = validation.report()
  let cards : Map[String, @scoring.Scorecard] = Map([])
  let documents = ck_documents(knowledge)
  for pair in knowledge.documents() {
    let (bundle, doc) = pair
    let key = @okf.DocKey::of(bundle, doc)
    guard documents
      .iter()
      .find_first(entry => entry.1 == (key.bundle, key.path))
      is Some((title, _)) else {
      continue
    }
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
    cards[title] = @scoring.score_resource(
      plan,
      plan.view_of(bundle, doc).view(),
      @text.document_text(doc.text()),
      findings[:],
      validation.selections_for(key)[:],
    )
  }
  cards
}

///|
/// Each scored finding of a scorecard: the findings of the resource and of
/// each entry.
fn ck_scored(card : @scoring.Scorecard) -> Array[@scoring.ScoredFinding] {
  let scored : Array[@scoring.ScoredFinding] = card.findings.iter().collect()
  for entry in card.entries {
    for finding in entry.findings {
      scored.push(finding)
    }
  }
  scored
}

///|
test "law: the points of a finding of an extension check are the lower of its points and the weight of its rule" {
  let lowered : Ref[Int32] = Ref(0)
  let capped : Ref[Int32] = Ref(0)
  let without_points : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32)) => {
      let (case, salt_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let plan = case.plan(LawRecord::new(), ck_reply(salt))
      let wrong : Array[String] = []
      for title, card in ck_scorecards(plan, knowledge) {
        for finding in ck_scored(card) {
          let name = finding.rule.to_string()
          guard ck_is_check_rule(name) else { continue }
          guard ck_words(finding.message) is Some((_, _, _, given)) &&
            plan.rule(finding.rule) is Some(planned) else {
            wrong.push("\{title}: `\{finding.message}`")
            continue
          }
          let weight = planned.weight
          let expected = if weight.is_zero() || given == "-" {
            // A finding without points has the weight, as before the change.
            if given == "-" && weight.is_positive() {
              without_points.val += 1
            }
            weight
          } else {
            let points = @knowledge.Points(given)
            if points < weight {
              lowered.val += 1
              points
            } else {
              if points > weight {
                capped.val += 1
              }
              weight
            }
          }
          if finding.points != expected || finding.points > weight {
            wrong.push(
              "\{title}: `\{finding.message}` has \{finding.points} points with the weight \{weight}",
            )
          }
        }
      }
      @expect.expect(wrong, label="findings").to_equal([])
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0407UL,
  )
  @expect.expect_all(s => {
    s.expect(lowered.val > 0, label="points below the weight").to_equal(true)
    s.expect(capped.val > 0, label="points above the weight").to_equal(true)
    s
    .expect(without_points.val > 0, label="findings without points")
    .to_equal(true)
  })
}

///|
test "law: the rubric and its digest are equal for two plans that differ only in the points of their findings" {
  let different_scores : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : (CheckLawCase, UInt32)) => {
      let (case, salt_raw) = input
      let salt = (salt_raw % 1000U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let with_points = case.plan(LawRecord::new(), ck_reply(salt))
      let without_points = case.plan(
        LawRecord::new(),
        ck_reply(salt, with_points=false),
      )
      let with_rubric = @scoring.Rubric::of_plan(with_points)
      let without_rubric = @scoring.Rubric::of_plan(without_points)
      let with_cards = ck_scorecards(with_points, knowledge)
      let without_cards = ck_scorecards(without_points, knowledge)
      let digests : Array[String] = []
      for title, card in with_cards {
        guard without_cards.get(title) is Some(other) else {
          digests.push("\{title}: no scorecard")
          continue
        }
        if card.rubric_digest != other.rubric_digest ||
          card.rubric_digest != with_rubric.digest() {
          digests.push(title)
        }
        if card.outcome != other.outcome {
          different_scores.val += 1
        }
      }
      @expect.expect_all(s => {
        s.expect(with_rubric == without_rubric, label="rubric").to_equal(true)
        s
        .expect(with_rubric.digest() == without_rubric.digest(), label="digest")
        .to_equal(true)
        s.expect(digests, label="digest of a scorecard").to_equal([])
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0408UL,
  )
  // The law is about something only when the points change a score.
  @expect.expect(
    different_scores.val > 0,
    label="scores that the points change",
  ).to_equal(true)
}
