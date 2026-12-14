///|
/// Property-based laws and stress tests for `openspec-renames` and
/// `openspec-tasks` (Task 3.4 / TEST-1, REN-1, TASK-1, LIMIT-1).

///|
#derive(Debug)
priv struct RenameLinesCase {
  ops : ReadOnlyArray[(UInt32, UInt32)]
}

///|
impl @quickcheck.Arbitrary for RenameLinesCase with fn arbitrary(size, state) {
  let raw : ReadOnlyArray[(UInt32, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    if size > 12 {
      12
    } else {
      size
    },
    state,
  )
  { ops: raw, }
}

///|
impl @shrink.Shrink for RenameLinesCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.ops).map(ops => { ops, })
}

///|
fn render_rename_entry(kind : Int32, name_idx : Int32) -> (String, String?) {
  let names = ["Alpha", "Beta", "Gamma", "Delta", "Epsilon"]
  let n = names[name_idx % names.length()]
  match kind {
    0 => ("- FROM: \{n}", Some("F:" + n))
    1 => ("- TO: \{n}", Some("T:" + n))
    2 => ("- FROM: `### Requirement: \{n}`", Some("F:" + n))
    3 => ("- TO: `Requirement: \{n}`", Some("T:" + n))
    4 => ("FROM: \{n}", Some("F:" + n))
    5 => ("TO: \{n}", Some("T:" + n))
    6 => ("- FROM:   ", None)
    _ => ("Some prose line.", None)
  }
}

///|
test "law: openspec-renames projection equals fold with one pending FROM line" {
  let prof = @openspec.OpenSpecProfile()
  let clss : Array[(&@view.Classifier, @view.FactOrigin)] = @openspec.openspec_classifiers().map(c => {
      (c, @view.FactOrigin::BuiltIn)
    },
  )
  let cap = @openspec.CapabilityPath("app/law")
  @expect.for_all(
    (c : RenameLinesCase) => {
      let buf = StringBuilder()
      buf.write_string("# Delta\n\n## RENAMED Requirements\n\n")
      let expected_complete : Array[(String, String, Int32)] = []
      let expected_incomplete : Array[(String, Int32)] = []
      let mut pending : (String, Int32)? = None
      let mut line_num = 5
      for pair in c.ops {
        let kind = (pair.0 % 8U).reinterpret_as_int()
        let nidx = (pair.1 % 5U).reinterpret_as_int()
        let (line_text, parsed) = render_rename_entry(kind, nidx)
        buf.write_string(line_text + "\n")
        match parsed {
          Some(tag) if tag.has_prefix("F:") => {
            let nm = tag[2:].to_owned()
            if pending is Some((pf, pl)) {
              expected_incomplete.push(("MissingTo:" + pf, pl))
            }
            pending = Some((nm, line_num))
          }
          Some(tag) if tag.has_prefix("T:") => {
            let nm = tag[2:].to_owned()
            match pending {
              Some((pf, pl)) => {
                expected_complete.push((pf, nm, pl))
                pending = None
              }
              None => expected_incomplete.push(("MissingFrom:" + nm, line_num))
            }
          }
          _ => ()
        }
        line_num += 1
      }
      if pending is Some((pf, pl)) {
        expected_incomplete.push(("MissingTo:" + pf, pl))
      }
      let raw = buf.to_string()
      let raw_doc = @okf.Document(
        @okf.BundlePath("/changes/c/specs/app/law/spec.md"),
        @okf.StorePath("openspec/changes/c/specs/app/law/spec.md"),
        raw,
      )
      let doc = match prof.derive_metadata(raw_doc) {
        Some(f) => raw_doc.with_derived(f)
        None => raw_doc
      }
      let text = @text.document_text(doc.text())
      let outline = @markdown.MarkdownProvider().outline(text)
      let subject = @view.Subject::Unbound(
        at=InWorkspace(
          @resource.WorkspacePath("openspec/changes/c/specs/app/law/spec.md"),
        ),
      )
      let view = @view.build_view(
        subject~,
        text~,
        outline~,
        metadata_facts=@knowledge.metadata_facts(doc)[:],
        classifiers=clss[:],
      )
      let model = @openspec.SpecModel::of_view(view, text, capability=cap)
      let got_complete = model.deltas[0].renames
        .iter()
        .map(r => (r.from.to_string(), r.to.to_string(), r.line))
        .collect()
      let got_incomplete = model.deltas[0].incomplete_renames
        .iter()
        .map(inc => {
          match inc {
            MissingTo(from~, line~) => ("MissingTo:" + from.to_string(), line)
            MissingFrom(to~, line~) => ("MissingFrom:" + to.to_string(), line)
          }
        })
        .collect()
      @expect.expect_all(s => {
        s.expect(got_complete).to_equal(expected_complete)
        s.expect(got_incomplete).to_equal(expected_incomplete)
      })
    },
    seed=2026120810UL,
    count=25U,
    max_size=12U,
  )
}

///|
#derive(Debug)
priv struct TaskLinesCase {
  items : ReadOnlyArray[(UInt32, UInt32)]
}

///|
impl @quickcheck.Arbitrary for TaskLinesCase with fn arbitrary(size, state) {
  let raw : ReadOnlyArray[(UInt32, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    if size > 12 {
      12
    } else {
      size
    },
    state,
  )
  { items: raw, }
}

///|
impl @shrink.Shrink for TaskLinesCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.items).map(items => { items, })
}

///|
test "law: openspec-tasks projection equals TASK-1 reference model" {
  let prof = @openspec.OpenSpecProfile()
  let clss : Array[(&@view.Classifier, @view.FactOrigin)] = @openspec.openspec_classifiers().map(c => {
      (c, @view.FactOrigin::BuiltIn)
    },
  )
  @expect.for_all(
    (c : TaskLinesCase) => {
      let buf = StringBuilder()
      buf.write_string("# Tasks\n\n")
      let mut line_num = 3
      let expected : Array[(String?, Array[(String?, String, Bool, Int32)])] = []
      let push_task = (num : String?, txt : String, done : Bool, ln : Int32) => {
        match expected.last() {
          Some(g) => g.1.push((num, txt, done, ln))
          None => expected.push((None, [(num, txt, done, ln)]))
        }
      }
      for pair in c.items {
        let kind = (pair.0 % 8U).reinterpret_as_int()
        let n = 1 + (pair.1 % 4U).reinterpret_as_int()
        match kind {
          0 => {
            buf.write_string("## \{n}. Group \{n}\n")
            expected.push((Some("\{n}. Group \{n}"), []))
          }
          1 => {
            buf.write_string("- [ ] \{n}.1 Do work\n")
            push_task(Some("\{n}.1"), "Do work", false, line_num)
          }
          2 => {
            buf.write_string("* [X] \{n}.2\tTab work\n")
            push_task(Some("\{n}.2"), "Tab work", true, line_num)
          }
          3 => {
            buf.write_string("- [😀] Emoji box\n")
            push_task(None, "Emoji box", false, line_num)
          }
          4 => buf.write_string("- [ ]😀\n")
          5 => {
            buf.write_string("- [~] 1. Bad num\n")
            push_task(None, "1. Bad num", false, line_num)
          }
          6 => {
            buf.write_string("- [ ]   \n")
            push_task(None, "", false, line_num)
          }
          _ => buf.write_string("Plain text line.\n")
        }
        line_num += 1
      }
      let raw = buf.to_string()
      let raw_doc = @okf.Document(
        @okf.BundlePath("/changes/c/tasks.md"),
        @okf.StorePath("openspec/changes/c/tasks.md"),
        raw,
      )
      let doc = match prof.derive_metadata(raw_doc) {
        Some(f) => raw_doc.with_derived(f)
        None => raw_doc
      }
      let text = @text.document_text(doc.text())
      let outline = @markdown.MarkdownProvider().outline(text)
      let subject = @view.Subject::Unbound(
        at=InWorkspace(@resource.WorkspacePath("openspec/changes/c/tasks.md")),
      )
      let view = @view.build_view(
        subject~,
        text~,
        outline~,
        metadata_facts=@knowledge.metadata_facts(doc)[:],
        classifiers=clss[:],
      )
      let got = @openspec.task_groups_of_view(view, text)
        .iter()
        .map(g => {
          (
            g.heading,
            g.tasks
            .iter()
            .map(t => (t.number.map(x => x.to_string()), t.text, t.done, t.line))
            .collect(),
          )
        })
        .collect()
      @expect.expect(got).to_equal(expected)
    },
    seed=2026120811UL,
    count=25U,
    max_size=12U,
  )
}

///|
test "Task 3.4 LIMIT-1: 5001 x 200-char tasks (1,035,207 bytes) and shortest task/rename lines pass output limits" {
  let prof = @openspec.OpenSpecProfile()
  let clss : Array[(&@view.Classifier, @view.FactOrigin)] = @openspec.openspec_classifiers().map(c => {
      (c, @view.FactOrigin::BuiltIn)
    },
  )

  // 1. 5,001 lines of `- [ ] ` + 200 ASCII chars + `\n` = 207 * 5001 = 1,035,207 bytes.
  let label_200 = String::make(200, 'a')
  let buf = StringBuilder()
  for _ in 0..<5001 {
    buf.write_string("- [ ] ")
    buf.write_string(label_200)
    buf.write_string("\n")
  }
  let big_tasks = buf.to_string()
  @expect.expect(big_tasks.length()).to_equal(1035207)
  let raw_doc = @okf.Document(
    @okf.BundlePath("/changes/c/tasks.md"),
    @okf.StorePath("openspec/changes/c/tasks.md"),
    big_tasks,
  )
  let doc = match prof.derive_metadata(raw_doc) {
    Some(f) => raw_doc.with_derived(f)
    None => raw_doc
  }
  let text = @text.document_text(doc.text())
  let outline = @markdown.MarkdownProvider().outline(text)
  let subject = @view.Subject::Unbound(
    at=InWorkspace(@resource.WorkspacePath("openspec/changes/c/tasks.md")),
  )
  let view = @view.build_view(
    subject~,
    text~,
    outline~,
    metadata_facts=@knowledge.metadata_facts(doc)[:],
    classifiers=clss[:],
  )
  let groups = @openspec.task_groups_of_view(view, text)
  @expect.expect_all(s => {
    s
    .expect(view.values_of(Whole, @packs.classifier_problem_key()).is_empty())
    .to_equal(true)
    s.expect(groups.length()).to_equal(1)
    s.expect(groups[0].tasks.length()).to_equal(5001)
    s.expect(groups[0].tasks[0].text).to_equal(label_200)
    s.expect(groups[0].tasks[5000].text).to_equal(label_200)
  })

  // 2. Shortest task line (`- [ ] a`, 7 cp -> 9+5+9+1=24 <= 4*7=28) and
  //    shortest rename line (`- FROM: a`, 9 cp -> 11+1=12 <= 4*9=36) at tight base=1.
  let tight_limits = @packs.RegoClassifierLimits(
    max_fact_objects_base=1,
    max_code_points_base=1,
  )
  let tight_clss : Array[(&@view.Classifier, @view.FactOrigin)] = @openspec.openspec_classifiers(
    limits=tight_limits,
  ).map(c => (c, @view.FactOrigin::BuiltIn))

  let short_task_doc = @okf.Document(
    @okf.BundlePath("/changes/c/tasks.md"),
    @okf.StorePath("openspec/changes/c/tasks.md"),
    "- [ ] a",
  )
  let st_doc = prof
    .derive_metadata(short_task_doc)
    .map(f => short_task_doc.with_derived(f))
    .unwrap()
  let st_text = @text.document_text(st_doc.text())
  let st_view = @view.build_view(
    subject~,
    text=st_text,
    outline=@markdown.MarkdownProvider().outline(st_text),
    metadata_facts=@knowledge.metadata_facts(st_doc)[:],
    classifiers=tight_clss[:],
  )
  let short_ren_raw = "## RENAMED Requirements\n- FROM: a\n- TO: b\n"
  let short_ren_doc = @okf.Document(
    @okf.BundlePath("/changes/c/specs/app/demo/spec.md"),
    @okf.StorePath("openspec/changes/c/specs/app/demo/spec.md"),
    short_ren_raw,
  )
  let sr_doc = prof
    .derive_metadata(short_ren_doc)
    .map(f => short_ren_doc.with_derived(f))
    .unwrap()
  let sr_text = @text.document_text(sr_doc.text())
  let sr_view = @view.build_view(
    subject=@view.Subject::Unbound(
      at=InWorkspace(
        @resource.WorkspacePath("openspec/changes/c/specs/app/demo/spec.md"),
      ),
    ),
    text=sr_text,
    outline=@markdown.MarkdownProvider().outline(sr_text),
    metadata_facts=@knowledge.metadata_facts(sr_doc)[:],
    classifiers=tight_clss[:],
  )
  @expect.expect_all(s => {
    s
    .expect(
      st_view.values_of(Whole, @packs.classifier_problem_key()).is_empty(),
    )
    .to_equal(true)
    s
    .expect(@openspec.task_groups_of_view(st_view, st_text)[0].tasks.length())
    .to_equal(1)
    s
    .expect(
      sr_view.values_of(Whole, @packs.classifier_problem_key()).is_empty(),
    )
    .to_equal(true)
    s
    .expect(
      @openspec.SpecModel::of_view(sr_view, sr_text).deltas[0].renames.length(),
    )
    .to_equal(1)
  })
}
