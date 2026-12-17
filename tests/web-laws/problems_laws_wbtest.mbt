// Laws of the `Problems` tab of the bottom drawer (design UI-2 and UI-6 of the
// change `add-problems-panel`): the groups that the tab shows, the next and
// the previous problem, and the state of the drawer that the browser keeps.

///|
/// The numbers that give one problem of the tab. Each field has a small set
/// of values, so a list of seeds has equal problems, problems of one subject,
/// and subjects that differ only in case or only in kind.
#derive(Debug)
priv struct TabProblemSeed {
  subject : UInt32
  line : UInt32
  severity : UInt32
  source : UInt32
  message : UInt32
}

///|
impl @quickcheck.Arbitrary for TabProblemSeed with fn arbitrary(size, state) {
  let (subject, line, severity, source, message) : (
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { subject, line, severity, source, message, }
}

///|
impl @shrink.Shrink for TabProblemSeed with fn shrink(self) {
  @shrink.Shrink::shrink(
    (self.subject, self.line, self.severity, self.source, self.message),
  ).map(p => {
    subject: p.0,
    line: p.1,
    severity: p.2,
    source: p.3,
    message: p.4,
  })
}

///|
/// The subjects of the seeds. Some have the same text with a different kind,
/// and some have the same text with a different case.
fn tab_subjects() -> ReadOnlyArray[@app.WireFindingSubject] {
  [
    Configuration(path="mission-control.toml"),
    Configuration(path="docs/a.md"),
    PolicyFile(path="docs/a.md"),
    Other(label="docs/a.md"),
    Document(path="docs/a.md"),
    Document(path="Docs/a.md"),
    Document(path="docs/ab.md"),
    Document(path="docs/\u{C9}.md"),
    Document(path="docs/\u{E9}.md"),
    Other(label="User configuration"),
  ]
}

///|
fn tab_seed_subject(code : UInt32) -> @app.WireFindingSubject {
  let subjects = tab_subjects()
  subjects[(code % subjects.length().reinterpret_as_uint()).reinterpret_as_int()]
}

///|
fn tab_seed_line(code : UInt32) -> Int32? {
  match (code % 4U).reinterpret_as_int() {
    0 => None
    1 => Some(1)
    2 => Some(14)
    _ => Some(140)
  }
}

///|
fn tab_seed_severity(code : UInt32) -> @app.WireFindingSeverity {
  match (code % 3U).reinterpret_as_int() {
    0 => Error
    1 => Warning
    _ => Info
  }
}

///|
fn tab_seed_workflow_code(code : UInt32) -> @app.WireWorkflowProblemCode {
  match (code % 7U).reinterpret_as_int() {
    0 => OverrideRefused
    1 => ChangeRefused
    2 => ChangeNotApplied
    3 => NameConflict
    4 => NotUsable
    5 => PolicyNotApplied
    _ => PackInvalid
  }
}

///|
fn tab_seed_source(code : UInt32) -> @app.WireProblemSource {
  match (code % 7U).reinterpret_as_int() {
    0 => Rule(rule="link-broken")
    1 => Rule(rule="frontmatter-missing")
    2 => RulePlan
    3 => Configuration
    4 => TermAudit
    _ => Workflow(code=tab_seed_workflow_code(code / 7U))
  }
}

///|
fn tab_seed_message(code : UInt32) -> @app.ProblemMessage {
  @app.ProblemMessage::cut(
    match (code % 3U).reinterpret_as_int() {
      0 => "The link has no target."
      1 => "the Link has no Target."
      _ => "Use `Requirements specification` in place of `Spec Delta`."
    },
  )
}

///|
/// The problem of a seed. Each seed gives a valid problem.
fn tab_seed_problem(seed : TabProblemSeed) -> @app.WireProblem {
  let severity = tab_seed_severity(seed.severity)
  let source = tab_seed_source(seed.source)
  let subject = tab_seed_subject(seed.subject)
  let message = tab_seed_message(seed.message)
  match tab_seed_line(seed.line) {
    Some(line) =>
      @app.WireProblem::WireProblem(
        severity~,
        source~,
        subject~,
        line~,
        message~,
      ) catch {
        _ => panic()
      }
    None =>
      @app.WireProblem::without_line(severity~, source~, subject~, message~)
  }
}

///|
/// A list of problems, the filters of a user, the groups that the user
/// collapsed, and a number that gives a different order of the list.
#derive(Debug)
priv struct TabSample {
  seeds : Array[TabProblemSeed]
  filter : UInt32
  collapsed : UInt32
  order : UInt32
}

///|
impl @quickcheck.Arbitrary for TabSample with fn arbitrary(size, state) {
  let (seeds, filter, collapsed, order) : (
    Array[TabProblemSeed],
    UInt32,
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { seeds, filter, collapsed, order, }
}

///|
impl @shrink.Shrink for TabSample with fn shrink(self) {
  @shrink.Shrink::shrink((self.seeds, self.filter, self.collapsed, self.order)).map(p => {
      seeds: p.0,
      filter: p.1,
      collapsed: p.2,
      order: p.3,
    },
  )
}

///|
fn tab_problems(sample : TabSample) -> ReadOnlyArray[@app.WireProblem] {
  ReadOnlyArray::from_array(sample.seeds.map(tab_seed_problem))
}

///|
/// The severity toggles of a sample. Each toggle is off for one number in
/// three.
fn tab_severities(sample : TabSample) -> @state.SeverityFilter {
  @state.SeverityFilter(
    errors=sample.filter % 3U != 0U,
    warnings=sample.filter / 3U % 3U != 0U,
    infos=sample.filter / 9U % 3U != 0U,
  )
}

///|
/// The text filter of a sample. Two texts in five are no filter.
fn tab_query(sample : TabSample) -> String {
  let queries = [
    "", "   ", "link", "LINK has", "docs/a", "\u{C9}", "zzz", "  target. ", "frontmatter",
    "configuration", "workflow",
  ]
  queries[(sample.filter / 27U % queries.length().reinterpret_as_uint()).reinterpret_as_int()]
}

///|
/// The subjects that the user collapsed: one for each bit of the number.
fn tab_collapsed(sample : TabSample) -> ReadOnlyArray[@app.WireFindingSubject] {
  let collapsed : Array[@app.WireFindingSubject] = []
  for index, subject in tab_subjects() {
    if (sample.collapsed >> index) % 2U == 1U {
      collapsed.push(subject)
    }
  }
  ReadOnlyArray::from_array(collapsed)
}

///|
/// The same problems in a different order, which the number gives.
fn tab_permuted(
  problems : ReadOnlyArray[@app.WireProblem],
  order : UInt32,
) -> ReadOnlyArray[@app.WireProblem] {
  let out : Array[@app.WireProblem] = problems.iter().collect()
  let mut state = order
  for i = out.length() - 1; i > 0; i = i - 1 {
    state = state * 1664525U + 1013904223U
    let j = (state / 65536U % (i + 1).reinterpret_as_uint()).reinterpret_as_int()
    out.swap(i, j)
  }
  ReadOnlyArray::from_array(out)
}

///|
/// The groups of a sample, with its filters and its collapsed groups.
fn tab_groups(sample : TabSample) -> ReadOnlyArray[@state.ProblemGroup] {
  @state.problem_groups(
    tab_problems(sample),
    tab_severities(sample),
    tab_query(sample),
    tab_collapsed(sample),
  )
}

///|
/// The problems in one order, to compare two lists that have the same
/// problems.
fn tab_sorted(problems : Array[@app.WireProblem]) -> Array[@app.WireProblem] {
  let sorted = problems.copy()
  sorted.sort_by((left, right) => left.compare(right))
  sorted
}

///|
/// The order of two texts by their code points.
fn tab_compare_text(left : String, right : String) -> Int32 {
  let a : Array[Char] = left.iter().collect()
  let b : Array[Char] = right.iter().collect()
  let mut index = 0
  while index < a.length() && index < b.length() {
    if a[index] != b[index] {
      return if a[index].to_int() < b[index].to_int() { -1 } else { 1 }
    }
    index = index + 1
  }
  if a.length() == b.length() {
    0
  } else if a.length() < b.length() {
    -1
  } else {
    1
  }
}

///|
fn tab_severity_rank(severity : @app.WireFindingSeverity) -> Int32 {
  match severity {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
fn tab_subject_rank(subject : @app.WireFindingSubject) -> Int32 {
  match subject {
    Configuration(..) => 0
    PolicyFile(..) => 1
    Other(..) => 2
    Document(..) => 3
  }
}

///|
fn tab_source_rank(source : @app.WireProblemSource) -> Int32 {
  match source {
    Rule(..) => 0
    RulePlan => 1
    Configuration => 2
    TermAudit => 3
    Workflow(..) => 4
  }
}

///|
/// The class of a group in the order of the tab: the highest severity of its
/// rows.
fn tab_group_class(group : @state.ProblemGroup) -> Int32 {
  let mut class = 2
  for row in group.rows {
    let rank = tab_severity_rank(row.problem.severity)
    if rank < class {
      class = rank
    }
  }
  class
}

///|
/// The first group is before the second one, by the requirement `Order of
/// groups and rows`: the class, the text of the subject without regard to
/// case, the text with regard to case, the kind of the subject.
fn tab_group_before(
  first : @state.ProblemGroup,
  second : @state.ProblemGroup,
) -> Bool {
  let by_class = tab_group_class(first) - tab_group_class(second)
  guard by_class == 0 else { return by_class < 0 }
  let by_folded = tab_compare_text(
    @state.lower_case(first.label()),
    @state.lower_case(second.label()),
  )
  guard by_folded == 0 else { return by_folded < 0 }
  let by_text = tab_compare_text(first.label(), second.label())
  guard by_text == 0 else { return by_text < 0 }
  tab_subject_rank(first.subject) < tab_subject_rank(second.subject)
}

///|
/// The order of two rows of one group by the requirement `Order of groups and
/// rows`: the line with no line first, the severity, the source, the message.
fn tab_row_order(first : @app.WireProblem, second : @app.WireProblem) -> Int32 {
  let by_line = match (first.line, second.line) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(a), Some(b)) => a.compare(b)
  }
  guard by_line == 0 else { return by_line }
  let by_severity = tab_severity_rank(first.severity) -
    tab_severity_rank(second.severity)
  guard by_severity == 0 else { return by_severity }
  let by_source = match (first.source, second.source) {
    (Rule(rule=a), Rule(rule=b)) => tab_compare_text(a, b)
    (Workflow(code=a), Workflow(code=b)) =>
      tab_compare_text(a.to_string(), b.to_string())
    (a, b) => tab_source_rank(a) - tab_source_rank(b)
  }
  guard by_source == 0 else { return by_source }
  tab_compare_text(first.message.as_str(), second.message.as_str())
}

///|
test "law: the rows of the groups are the problems that pass the filters, each one time" {
  @expect.for_all(
    (sample : TabSample) => {
      let problems = tab_problems(sample)
      let groups = tab_groups(sample)
      let rows = @state.matching_problems(groups)
      let passing : Array[@app.WireProblem] = problems
        .iter()
        .filter(problem => {
          @state.problem_matches(
            problem,
            tab_severities(sample),
            tab_query(sample),
          )
        })
        .collect()
      @expect.expect_all(s => {
        s
        .expect(
          tab_sorted(rows.iter().map(row => row.problem).collect()),
          label="rows",
        )
        .to_equal(tab_sorted(passing))
        // Two rows of the list never have the same key.
        for i, row in rows {
          s.expect(rows.search(row), label="key of row \{i}").to_equal(Some(i))
        }
        for i, group in groups {
          // A group in view has a row, and each row is of its subject.
          s
          .expect(group.rows.length() > 0, label="rows of group \{i}")
          .to_equal(true)
          s
          .expect(
            group.rows.iter().all(row => row.problem.subject == group.subject),
            label="subject of group \{i}",
          )
          .to_equal(true)
          // One subject has one group.
          s
          .expect(
            groups
            .iter()
            .filter(other => other.subject == group.subject)
            .count(),
            label="groups of the subject of group \{i}",
          )
          .to_equal(1)
        }
      })
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=4201,
  )
}

///|
test "law: a filter only removes rows" {
  @expect.for_all(
    (sample : TabSample) => {
      let problems = tab_problems(sample)
      let all = @state.matching_problems(
        @state.problem_groups(problems, @state.SeverityFilter(), "", []),
      )
      let filtered = @state.matching_problems(tab_groups(sample))
      @expect.expect_all(s => {
        s
        .expect(all.length(), label="rows with no filter")
        .to_equal(problems.length())
        for i, row in filtered {
          s
          .expect(all.contains(row), label="row \{i} is a row with no filter")
          .to_equal(true)
        }
      })
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=4202,
  )
}

///|
/// A model with a workspace open and its list of problems loaded.
fn problems_model_for_law(
  problems : ReadOnlyArray[@app.WireProblem],
) -> @state.Model {
  let pid = try! @app.ProjectId("urn:mc:proj:p-00000001")
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000001")
  let proj : @app.Project = {
    id: pid,
    name: "demo",
    title: try! @app.ProjectTitle("demo"),
    caption: None,
    demo: false,
    registration: None,
    parent: None,
    path: "/code/demo",
    folder: Present,
    backend: @app.BackendId::folder(),
    added: @app.UnixMillis::zero(),
    opened: None,
  }
  let ws : @app.Workspace = {
    id: ws_id,
    name: try! @app.WorkspaceName("main"),
    path: "/code/demo",
    position: Unversioned,
    backend: @app.BackendId::folder(),
    folder: Present,
    opened: None,
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let msgs : Array[@state.Msg] = [
    ConnectionChanged(Connected),
    ProjectsListed([proj]),
    HashChanged(WorkspaceRoute(pid, ws_id)),
    WorkspacesListed(
      pid,
      Populated(try! @app.WorkspaceSet([ws], default_id=ws_id)),
    ),
  ]
  for msg in msgs {
    model = @state.step(model, msg).0
  }
  @state.step(
    model,
    ProblemsLoaded(
      ws_id,
      model.problems.generation_of(ws_id),
      @app.WorkspaceProblems::of_all(workspace=ws_id, problems~),
    ),
  ).0
}

///|
test "law: the counts of the toggles and of the status bar ignore the filters" {
  @expect.for_all(
    (sample : TabSample) => {
      let problems = tab_problems(sample)
      let loaded = problems_model_for_law(problems)
      let severities = tab_severities(sample)
      let mut model = loaded
      for severity in @state.problem_severities() {
        if !severities.shows(severity) {
          model = @state.step(model, ProblemsSeverityToggled(severity)).0
        }
      }
      model = @state.step(model, ProblemsQueryChanged(tab_query(sample))).0
      let count = (severity : @app.WireFindingSeverity) => {
        problems.iter().filter(problem => problem.severity == severity).count()
      }
      @expect.expect_all(s => {
        s
        .expect(model.problems.severities, label="toggles")
        .to_equal(severities)
        s
        .expect(model.active_problems(), label="list")
        .to_equal(loaded.active_problems())
        for severity in @state.problem_severities() {
          s
          .expect(
            model
            .active_problems()
            .map(list => list.counts.of_severity(severity)),
            label="count of \{@state.problem_severity_plural(severity)}",
          )
          .to_equal(Some(count(severity)))
        }
        // The groups of the model are the groups of the pure function.
        s
        .expect(model.active_problem_groups(), label="groups")
        .to_equal(
          @state.problem_groups(problems, severities, tab_query(sample), []),
        )
      })
    },
    count=120,
    max_size=30,
    max_shrinks=100,
    seed=4203,
  )
}

///|
test "law: a collapsed group has the same rows and the same count" {
  @expect.for_all(
    (sample : TabSample) => {
      let expanded = @state.problem_groups(
        tab_problems(sample),
        tab_severities(sample),
        tab_query(sample),
        [],
      )
      let groups = tab_groups(sample)
      let collapsed = tab_collapsed(sample)
      @expect.expect_all(s => {
        s.expect(groups.length(), label="groups").to_equal(expanded.length())
        for i, group in groups {
          s
          .expect(group.subject, label="subject of group \{i}")
          .to_equal(expanded[i].subject)
          s
          .expect(group.rows, label="rows of group \{i}")
          .to_equal(expanded[i].rows)
          s
          .expect(group.collapsed, label="collapsed state of group \{i}")
          .to_equal(collapsed.contains(group.subject))
          s
          .expect(expanded[i].collapsed, label="expanded state of group \{i}")
          .to_equal(false)
        }
        // The keys of the next and the previous problem go over the same
        // problems.
        s
        .expect(@state.matching_problems(groups), label="matching problems")
        .to_equal(@state.matching_problems(expanded))
        // The arrow keys go over the headers, and the rows of the expanded
        // groups only.
        let in_view = groups
          .iter()
          .map(group => {
            if group.collapsed {
              1
            } else {
              1 + group.rows.length()
            }
          })
          .fold(init=0, (sum, n) => sum + n)
        s
        .expect(@state.visible_tree_items(groups).length(), label="items")
        .to_equal(in_view)
      })
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=4204,
  )
}

///|
test "law: the groups and the rows have the order of the requirement, for each order of the input" {
  @expect.for_all(
    (sample : TabSample) => {
      let problems = tab_problems(sample)
      let groups = tab_groups(sample)
      let again = @state.problem_groups(
        tab_permuted(problems, sample.order),
        tab_severities(sample),
        tab_query(sample),
        tab_collapsed(sample),
      )
      @expect.expect_all(s => {
        s.expect(again, label="groups of a different order").to_equal(groups)
        for i in 1..<groups.length() {
          s
          .expect(
            tab_group_before(groups[i - 1], groups[i]),
            label="group \{i - 1} is before group \{i}",
          )
          .to_equal(true)
        }
        for g, group in groups {
          for i in 1..<group.rows.length() {
            let before = group.rows[i - 1]
            let row = group.rows[i]
            let order = tab_row_order(before.problem, row.problem)
            s
            .expect(
              order <= 0,
              label="row \{i - 1} of group \{g} is not after row \{i}",
            )
            .to_equal(true)
            // Equal problems have the numbers 0, 1, 2 in the order of the rows.
            s
            .expect(row.occurrence, label="number of row \{i} of group \{g}")
            .to_equal(if order == 0 { before.occurrence + 1 } else { 0 })
          }
          if group.rows.length() > 0 {
            s
            .expect(
              group.rows[0].occurrence,
              label="number of the first row of group \{g}",
            )
            .to_equal(0)
          }
        }
      })
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=4205,
  )
}

///|
test "law: next and previous go over each matching problem one time, and around" {
  @expect.for_all(
    (sample : TabSample) => {
      let groups = tab_groups(sample)
      let keys = @state.matching_problems(groups)
      @expect.expect_all(s => {
        // With no selection.
        s
        .expect(@state.next_problem(groups, None), label="next of no selection")
        .to_equal(keys.get(0))
        s
        .expect(
          @state.previous_problem(groups, None),
          label="previous of no selection",
        )
        .to_equal(keys.last())
        // `next`, as many times as the matching problems, gives each one.
        let seen : Array[@state.ProblemKey] = []
        let mut selected : @state.ProblemKey? = None
        for _ in 0..<keys.length() {
          selected = @state.next_problem(groups, selected)
          if selected is Some(key) {
            seen.push(key)
          }
        }
        s
        .expect(ReadOnlyArray::from_array(seen), label="problems of next")
        .to_equal(keys)
        // One more time gives the first problem again.
        if !keys.is_empty() {
          s
          .expect(
            @state.next_problem(groups, selected),
            label="next of the last",
          )
          .to_equal(keys.get(0))
        }
        // `next` and then `previous` gives the same problem again.
        for i, key in keys {
          let there = @state.next_problem(groups, Some(key))
          s
          .expect(
            @state.previous_problem(groups, there),
            label="previous of next of problem \{i}",
          )
          .to_equal(Some(key))
          let back = @state.previous_problem(groups, Some(key))
          s
          .expect(
            @state.next_problem(groups, back),
            label="next of previous of problem \{i}",
          )
          .to_equal(Some(key))
        }
      })
    },
    count=300,
    max_size=30,
    max_shrinks=200,
    seed=4206,
  )
}

///|
test "law: a key of the problem list moves to an item in view, or changes the state of its group" {
  @expect.for_all(
    (sample : TabSample) => {
      let groups = tab_groups(sample)
      let items = @state.visible_tree_items(groups)
      @expect.expect_all(s => {
        for i, item in items {
          // Each item in view has a place, and no two items have the same id.
          let place = @state.tree_place_of(groups, item)
          s.expect(place is Some(_), label="place of item \{i}").to_equal(true)
          s
          .expect(
            items
            .iter()
            .filter(other => {
              @state.tree_place_of(groups, other).map(p => p.id()) ==
              place.map(p => p.id())
            })
            .count(),
            label="items with the id of item \{i}",
          )
          .to_equal(1)
          for
            key in [
              "ArrowDown", "ArrowUp", "Home", "End", "ArrowLeft", "ArrowRight",
            ] {
            match @state.problems_tree_key(groups, item, key~) {
              Some(MoveFocus(to)) =>
                s
                .expect(
                  items.contains(to) && to != item,
                  label="\{key} on item \{i} moves to a different item in view",
                )
                .to_equal(true)
              Some(SetCollapsed(subject, collapsed)) =>
                s
                .expect(
                  groups
                  .iter()
                  .any(group => {
                    group.subject == subject && group.collapsed != collapsed
                  }),
                  label="\{key} on item \{i} changes the state of a group",
                )
                .to_equal(true)
              Some(Activate(_)) =>
                s.expect(key, label="a key that activates").to_equal("Enter")
              None => ()
            }
          }
          // The tab stop is an item in view.
          s
          .expect(
            @state.tree_tab_stop(groups, Some(item)),
            label="tab stop on item \{i}",
          )
          .to_equal(Some(item))
        }
        s
        .expect(
          @state.tree_tab_stop(groups, None),
          label="tab stop at the start",
        )
        .to_equal(items.get(0))
      })
    },
    count=200,
    max_size=30,
    max_shrinks=200,
    seed=4207,
  )
}

///|
/// A state of the drawer, and a text that a browser can have for it.
#derive(Debug)
priv struct DrawerSample {
  open : Bool
  tab : UInt32
  height : Int32
  /// A free text, as a storage that a different program wrote.
  text : String
  /// The numbers that give a text with fields that are near the valid ones.
  fields : Array[UInt32]
}

///|
impl @quickcheck.Arbitrary for DrawerSample with fn arbitrary(size, state) {
  let (open, tab, height, text, fields) : (
    Bool,
    UInt32,
    Int32,
    String,
    Array[UInt32],
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { open, tab, height, text, fields, }
}

///|
impl @shrink.Shrink for DrawerSample with fn shrink(self) {
  @shrink.Shrink::shrink(
    (self.open, self.tab, self.height, self.text, self.fields),
  ).map(p => { open: p.0, tab: p.1, height: p.2, text: p.3, fields: p.4, })
}

///|
/// A text of fields, some valid and some not, with `;` between them.
fn drawer_fields_text(fields : Array[UInt32]) -> String {
  let parts = [
    "open=true", "open=false", "open=", "open", "open=TRUE", "tab=problems", "tab=events",
    "tab=activity", "tab=logs", "tab=", "height=400", "height=5000", "height=0",
    "height=-20", "height=tall", "height=1234567", "height=", "=", "", "other=1",
    "height=400=1", " open=true",
  ]
  fields
  .map(code => {
    parts[(code % parts.length().reinterpret_as_uint()).reinterpret_as_int()]
  })
  .join(";")
}

///|
test "law: each stored text gives a state of the drawer with a height in range, and a state is the same after the browser keeps it" {
  @expect.for_all(
    (sample : DrawerSample) => {
      let tabs = @state.DiagnosticsTab::all()
      let prefs = @state.BottomPanelPrefs(
        open=sample.open,
        tab=tabs[(sample.tab % tabs.length().reinterpret_as_uint()).reinterpret_as_int()],
        height=@state.DiagnosticsHeight::clamped(sample.height),
      )
      let in_range = (read : @state.BottomPanelPrefs) => {
        read.height.pixels() >= @state.min_diagnostics_height &&
        read.height.pixels() <= @state.max_diagnostics_height
      }
      let fields = drawer_fields_text(sample.fields)
      @expect.expect_all(s => {
        // The round trip.
        s
        .expect(
          @state.BottomPanelPrefs::of_stored(prefs.stored()),
          label="round trip of \{prefs.stored()}",
        )
        .to_equal(prefs)
        // The page starts with the state that the browser kept, docked.
        let restored = @state.DiagnosticsState::restored(prefs)
        s.expect(restored.prefs(), label="restored state").to_equal(prefs)
        s.expect(restored.is_maximized(), label="maximized").to_equal(false)
        // The parser is total, and the height is in range.
        s
        .expect(
          in_range(@state.BottomPanelPrefs::of_stored(sample.text)),
          label="height of a free text",
        )
        .to_equal(true)
        s
        .expect(
          in_range(@state.BottomPanelPrefs::of_stored(fields)),
          label="height of \{fields}",
        )
        .to_equal(true)
        // What the parser read is a state that it reads again.
        let read = @state.BottomPanelPrefs::of_stored(fields)
        s
        .expect(
          @state.BottomPanelPrefs::of_stored(read.stored()),
          label="second read of \{fields}",
        )
        .to_equal(read)
      })
    },
    count=300,
    max_size=30,
    max_shrinks=200,
    seed=4208,
  )
}
