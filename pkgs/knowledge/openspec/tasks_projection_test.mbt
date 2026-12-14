///|
fn test_task_subject(path : String) -> @view.Subject {
  let wp = @resource.WorkspacePath(path) catch { _ => abort("invalid path") }
  @view.Subject::Unbound(at=@resource.Location::InWorkspace(wp))
}

///|
fn find_cp_range(text : @text.DocumentText, needle : String) -> @text.TextRange {
  let raw = text.as_str()
  let utf16_idx = raw.find(needle).unwrap()
  let mut cp_start = 0
  let mut utf16 = 0
  for ch in raw {
    if utf16 >= utf16_idx {
      break
    }
    utf16 += ch.utf16_len()
    cp_start += 1
  }
  let mut cp_len = 0
  for _ in needle {
    cp_len += 1
  }
  @text.TextRange(start=cp_start, end=cp_start + cp_len) catch {
    _ => abort("invalid range")
  }
}

///|
test "task_groups_of_view groups tasks by level-2 sections, handles tabs, leading tasks, empty groups, and ignores bundle facts" {
  let src = [
      "- [ ] Write the docs", "", "## 2. Server", "", "- [x] 2.1\tAdd the module",
      "- [ ] 1. Write the docs", "- [ ] 1.1", "- [ ]   ", "", "## 3. Docs", "",
    ].join("\n") +
    "\n"
  let doc = @text.document_text(src)
  let fp = @text.fingerprint(doc)
  let subject = test_task_subject("openspec/changes/demo/tasks.md")
  let outline = @markdown.MarkdownProvider().outline(doc)
  let done_key = @view.FactKey("task-done")
  let text_key = @view.FactKey("task-text")

  // Locate deepest part containing each task range (the list part).
  fn part_for(r : @text.TextRange) -> @view.PartKey {
    let mut best : @view.PartKey? = None
    for p in outline.all_parts() {
      if p.selector() is TextSpan(pr) &&
        pr.start() <= r.start() &&
        r.end() <= pr.end() {
        best = Some(p.key())
      }
    }
    best.unwrap()
  }

  let r_lead = find_cp_range(doc, "- [ ] Write the docs")
  let r_tab = find_cp_range(doc, "- [x] 2.1\tAdd the module")
  let r_not_num = find_cp_range(doc, "- [ ] 1. Write the docs")
  let r_only_num = find_cp_range(doc, "- [ ] 1.1")
  let r_blank = find_cp_range(doc, "- [ ]   ")

  let mut cls = @view.Classification::empty(
    subject~,
    fingerprint=fp,
    outline=outline.digest(),
  )
  let add_task = (r : @text.TextRange, done : String, txt : String?) => {
    let pk = part_for(r)
    cls = cls.with_fact(
      @view.Fact(target=Within(pk, r), key=done_key, value=done),
      BuiltIn,
    )
    if txt is Some(t) {
      cls = cls.with_fact(
        @view.Fact(target=Within(pk, r), key=text_key, value=t),
        BuiltIn,
      )
    }
  }
  add_task(r_lead, "false", Some("Write the docs"))
  add_task(r_tab, "true", Some("2.1\tAdd the module"))
  add_task(r_not_num, "false", Some("1. Write the docs"))
  add_task(r_only_num, "false", Some("1.1"))
  add_task(r_blank, "false", None)

  // Bundle-layer fact trying to flip r_lead to done=true must be ignored.
  cls = cls.with_fact(
    @view.Fact(
      target=Within(part_for(r_lead), r_lead),
      key=done_key,
      value="true",
    ),
    BundleLayer(@view.LayerLabel("team-x")),
  )

  let view = @view.ResourceView(
    subject~,
    fingerprint=fp,
    outline~,
    classification=cls,
  )
  let groups = @openspec.task_groups_of_view(view, doc)
  assert_eq(groups.length(), 3)

  // Leading headingless group
  assert_eq(groups[0].heading, None)
  assert_eq(groups[0].tasks.length(), 1)
  assert_eq(groups[0].tasks[0].done, false)
  assert_eq(groups[0].tasks[0].number, None)
  assert_eq(groups[0].tasks[0].text, "Write the docs")
  assert_eq(groups[0].tasks[0].line, 1)

  // Section 2. Server
  assert_eq(groups[1].heading, Some("2. Server"))
  assert_eq(groups[1].tasks.length(), 4)
  assert_eq(groups[1].tasks[0].done, true)
  assert_eq(groups[1].tasks[0].number, Some(@openspec.TaskNumber("2.1")))
  assert_eq(groups[1].tasks[0].text, "Add the module")
  assert_eq(groups[1].tasks[0].line, 5)

  assert_eq(groups[1].tasks[1].number, None)
  assert_eq(groups[1].tasks[1].text, "1. Write the docs")
  assert_eq(groups[1].tasks[1].line, 6)

  assert_eq(groups[1].tasks[2].number, None)
  assert_eq(groups[1].tasks[2].text, "1.1")
  assert_eq(groups[1].tasks[2].line, 7)

  assert_eq(groups[1].tasks[3].done, false)
  assert_eq(groups[1].tasks[3].number, None)
  assert_eq(groups[1].tasks[3].text, "")
  assert_eq(groups[1].tasks[3].line, 8)

  // Empty section 3. Docs
  assert_eq(groups[2].heading, Some("3. Docs"))
  assert_eq(groups[2].tasks.length(), 0)
}
