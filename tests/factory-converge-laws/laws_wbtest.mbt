// Property-based laws of the pure core of `factory converge`
// (`moonrockz/mission-control-tools/converge`), on wasm and native: the parser
// of `git log --numstat`, the counts of the report, the budgets and the `ok`
// key of the JSON form.

///|
/// The names that the generator puts in a path. Some names have characters
/// that Git writes as escapes: a space is not one, but a tab, a quote, a
/// backslash, a control character and each character that is not ASCII are.
let names : ReadOnlyArray[String] = [
  "add-widget", "a\u{f1}adir", "\u{65e5}\u{672c}", "x y", "tab\there", "quo\"te",
  "back\\slash", "new\nline", "del\u{7f}", "bell\u{7}", "caf\u{e9}", "proposal.md",
  "tasks.md", "design.md",
]

///|
/// One file change that the generator makes. `None` for both counts is a
/// binary file.
#derive(Eq, Debug)
priv struct GenFile {
  path : String
  added : Int32?
  removed : Int32?
}

///|
/// One commit that the generator makes.
#derive(Eq, Debug)
priv struct GenCommit {
  id : String
  files : Array[GenFile]
}

///|
fn pick(word : UInt32, modulo : Int32) -> Int32 {
  (word % modulo.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn next_word(state : @quickcheck.RandomState) -> UInt32 {
  @quickcheck.Arbitrary::arbitrary(0, state)
}

///|
impl @quickcheck.Arbitrary for GenFile with fn arbitrary(_size, state) {
  let name = names[pick(next_word(state), names.length())]
  let file = names[pick(next_word(state), names.length())]
  let path = match pick(next_word(state), 3) {
    0 => "openspec/changes/\{name}/\{file}"
    1 => "openspec/changes/archive/\{name}/\{file}"
    _ => "apps/\{name}/\{file}"
  }
  if pick(next_word(state), 8) == 0 {
    { path, added: None, removed: None, }
  } else {
    {
      path,
      added: Some(pick(next_word(state), 100000)),
      removed: Some(pick(next_word(state), 100000)),
    }
  }
}

///|
impl @shrink.Shrink for GenFile with fn shrink(self) {
  let out : Array[GenFile] = []
  if self.added is Some(added) && added > 0 {
    out.push({ ..self, added: Some(0), })
    if added > 1 {
      out.push({ ..self, added: Some(added / 2), })
    }
  }
  if self.removed is Some(removed) && removed > 0 {
    out.push({ ..self, removed: Some(0), })
    if removed > 1 {
      out.push({ ..self, removed: Some(removed / 2), })
    }
  }
  let simple = if self.path.has_prefix("openspec/changes/") {
    "openspec/changes/add-widget/proposal.md"
  } else {
    "apps/add-widget/proposal.md"
  }
  if self.path != simple {
    out.push({ ..self, path: simple, })
  }
  out.iter()
}

///|
impl @quickcheck.Arbitrary for GenCommit with fn arbitrary(size, state) {
  let id = StringBuilder()
  for _ in 0..<5 {
    id.write_string(
      next_word(state).to_string(radix=16).pad_start(8, '0').to_string(),
    )
  }
  { id: id.to_string(), files: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for GenCommit with fn shrink(self) {
  @shrink.Shrink::shrink(self.files).map(files => { id: self.id, files, })
}

///|
/// The path as `git log --numstat` with `core.quotePath=true` writes it: the
/// `quote_c_style` form of Git when the path has a character that needs an
/// escape.
fn git_path(path : String) -> String {
  let bytes = @utf8.encode(path)
  let needs_quotes = bytes
    .iter()
    .any(b => b < b' ' || b >= b'\x7f' || b == b'"' || b == b'\\')
  guard needs_quotes else { return path }
  let text = StringBuilder()
  text.write_char('"')
  for b in bytes {
    match b {
      b'\x07' => text.write_string("\\a")
      b'\x08' => text.write_string("\\b")
      b'\t' => text.write_string("\\t")
      b'\n' => text.write_string("\\n")
      b'\x0b' => text.write_string("\\v")
      b'\x0c' => text.write_string("\\f")
      b'\r' => text.write_string("\\r")
      b'"' => text.write_string("\\\"")
      b'\\' => text.write_string("\\\\")
      _ =>
        if b < b' ' || b >= b'\x7f' {
          let value = b.to_int()
          text.write_char('\\')
          text.write_string((value / 64).to_string())
          text.write_string((value / 8 % 8).to_string())
          text.write_string((value % 8).to_string())
        } else {
          text.write_char(b.to_int().unsafe_to_char())
        }
    }
  }
  text.write_char('"')
  text.to_string()
}

///|
fn count_text(count : Int32?) -> String {
  match count {
    Some(count) => count.to_string()
    None => "-"
  }
}

///|
/// The output of `git log` with `log_args` for the commits, newest first.
fn render_log(commits : Array[GenCommit]) -> String {
  let text = StringBuilder()
  for commit in commits {
    text.write_string("\{@converge.commit_marker}\{commit.id}\n\n")
    for file in commit.files {
      text.write_string(
        "\{count_text(file.added)}\t\{count_text(file.removed)}\t\{git_path(file.path)}\n",
      )
    }
  }
  text.to_string()
}

///|
/// The generated commits as the parser gives them back.
fn parsed_form(commits : Array[@converge.Commit]) -> Array[GenCommit] {
  commits.map(commit => {
    id: commit.id.text(),
    files: commit.changes
    .iter()
    .map(change => {
      path: change.path.text(),
      added: change.added,
      removed: change.removed,
    })
    .collect(),
  })
}

///|
test "law: parse_log of rendered commits gives the same commits" {
  @expect.for_all(
    (commits : Array[GenCommit]) => {
      let parsed = @converge.parse_log(render_log(commits))
      @expect.expect(parsed_form(parsed)).to_equal(commits)
    },
    count=200U,
    max_size=8U,
    seed=0xC0_4E_00_01UL,
  )
}

///|
test "law: the counts after the last delivery commit are at most the counts of the branch" {
  @expect.for_all(
    (commits : Array[GenCommit]) => {
      let report = @converge.Report(
        @converge.parse_log(render_log(commits))[:],
        [],
      )
      @expect.expect_all(s => {
        s
        .expect(
          report.commits_since_delivery <= report.commits,
          label=report.render(),
        )
        .to_equal(true)
        s
        .expect(
          report.requirement_lines_since_delivery <= report.requirement_lines,
          label=report.render(),
        )
        .to_equal(true)
      })
    },
    count=200U,
    max_size=8U,
    seed=0xC0_4E_00_02UL,
  )
}

///|
/// Commits and two words for the budgets of a run.
#derive(Debug)
priv struct BudgetRun {
  commits : Array[GenCommit]
  lines : UInt32
  count : UInt32
}

///|
impl @quickcheck.Arbitrary for BudgetRun with fn arbitrary(size, state) {
  {
    commits: @quickcheck.Arbitrary::arbitrary(size, state),
    lines: next_word(state),
    count: next_word(state),
  }
}

///|
impl @shrink.Shrink for BudgetRun with fn shrink(self) {
  let commits = @shrink.Shrink::shrink(self.commits).map(commits => {
    ..self,
    commits,
  })
  let lines = @shrink.Shrink::shrink(self.lines).map(lines => { ..self, lines, })
  let count = @shrink.Shrink::shrink(self.count).map(count => { ..self, count, })
  commits.concat(lines).concat(count)
}

///|
/// The constructor name of an exceeded budget.
fn exceeded_name(exceeded : @converge.Exceeded) -> String {
  match exceeded {
    LineBudget(..) => "LineBudget"
    CommitBudget(..) => "CommitBudget"
  }
}

///|
test "law: ok is true only when exceeded is empty, and LineBudget comes before CommitBudget" {
  let tool = @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version("1.2.3"),
  )
  @expect.for_all(
    (run : BudgetRun) => {
      let report = @converge.Report(
        @converge.parse_log(render_log(run.commits))[:],
        [],
      )
      // Budgets near the counts of the report, so that each side of each
      // budget occurs.
      let max_lines = 1 +
        pick(run.lines, 2 * report.requirement_lines_since_delivery + 2)
      let max_commits = 1 +
        pick(run.count, 2 * report.commits_since_delivery + 2)
      let options = @converge.Options::parse(
        ["--max-lines", "\{max_lines}", "--max-commits", "\{max_commits}"][:],
      )
      let exceeded = report.exceeded(options)
      let json = @converge.report_json(report, options, tool)
      let expected_names = []
      if report.requirement_lines_since_delivery > max_lines {
        expected_names.push("LineBudget")
      }
      if report.commits_since_delivery > max_commits {
        expected_names.push("CommitBudget")
      }
      guard json is Object(fields) else {
        fail("the JSON form is not an object")
      }
      @expect.expect_all(s => {
        s
        .expect(fields.get("ok"), label=report.render())
        .to_equal(Some(Json::boolean(exceeded.is_empty())))
        s
        .expect(exceeded.map(exceeded_name), label=report.render())
        .to_equal(expected_names)
        s
        .expect(
          fields
          .get("exceeded")
          .map(value => {
            value is Array(items) && items.length() == exceeded.length()
          }),
        )
        .to_equal(Some(true))
      })
    },
    count=300U,
    max_size=8U,
    seed=0xC0_4E_00_03UL,
  )
}

///|
/// A whole number near a limit of a budget, or anywhere from -10 to
/// 2,000,000,000.
#derive(Debug)
priv struct BudgetNumber {
  value : Int64
}

///|
let budget_limits : ReadOnlyArray[Int64] = [
  -1, 0, 1, 2, 9, 10, 999_999_998, 999_999_999, 1_000_000_000, 1_000_000_001,
]

///|
impl @quickcheck.Arbitrary for BudgetNumber with fn arbitrary(_size, state) {
  let word = next_word(state)
  if pick(next_word(state), 2) == 0 {
    { value: budget_limits[pick(word, budget_limits.length())], }
  } else {
    { value: word.to_uint64().reinterpret_as_int64() % 2_000_000_011L - 10L, }
  }
}

///|
/// Shrinks `value` strictly toward `target` without crossing it.
fn shrink_toward(value : Int64, target : Int64) -> Array[BudgetNumber] {
  let out : Array[BudgetNumber] = []
  guard value != target else { return out }
  out.push({ value: target, })
  let mid = target + (value - target) / 2L
  if mid != target && mid != value {
    out.push({ value: mid, })
  }
  let step = if value > target { value - 1L } else { value + 1L }
  if step != target && step != mid && step != value {
    out.push({ value: step, })
  }
  out
}

///|
impl @shrink.Shrink for BudgetNumber with fn shrink(self) {
  let candidates = if self.value < 0L {
    shrink_toward(self.value, 0L)
  } else if self.value > 1L && self.value <= 999_999_999L {
    shrink_toward(self.value, 1L)
  } else if self.value > 1_000_000_000L {
    shrink_toward(self.value, 1_000_000_000L)
  } else {
    []
  }
  candidates.iter()
}

///|
test "law: Budget accepts exactly 1 to 999999999" {
  @expect.for_all(
    (number : BudgetNumber) => {
      let text = number.value.to_string()
      let (accepted, invalid_budget) = (
        Some(@converge.Budget(text).value().to_int64()),
        false,
      ) catch {
        @converge.InvalidBudget(_) => (None, true)
        _ => (None, false)
      }
      let in_range = number.value >= 1L && number.value <= 999_999_999L
      @expect.expect_all(s => {
        s
        .expect(accepted, label=text)
        .to_equal(if in_range { Some(number.value) } else { None })
        s.expect(invalid_budget, label=text).to_equal(!in_range)
      })
    },
    count=400U,
    max_size=16U,
    seed=0xC0_4E_00_04UL,
  )
}
