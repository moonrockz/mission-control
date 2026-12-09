// Tests of the parse of `git log` and of the size of a run. The scenarios of
// `checks/drafts/delivery-convergence/fixtures/convergence.feature` that count
// lines have one test each here.

///|
/// A revision ID of 40 hexadecimal digits from a number.
fn rev(n : Int32) -> String {
  let digits = "0123456789abcdef"
  let text = StringBuilder()
  let mut rest = n
  for _ in 0..<8 {
    text.write_char(digits.get_char(rest % 16).unwrap_or('0'))
    rest = rest / 16
  }
  "0".repeat(32) + text.to_string()
}

///|
/// The output of `git log` with `log_arguments` for commits that each have
/// `--numstat` lines. The commits are the oldest first, as a scenario gives
/// them. Git prints the newest first.
fn log_text(commits : Array[Array[String]]) -> String {
  let text = StringBuilder()
  for i = commits.length() - 1; i >= 0; i = i - 1 {
    text.write_string(
      "\{@runs.commit_marker}\{rev(i + 1)} \{1796839893 + i}\n\n",
    )
    for line in commits[i] {
      text.write_string(line + "\n")
    }
  }
  text.to_string()
}

///|
/// The size of the commits of a scenario.
fn measure(commits : Array[Array[String]]) -> @app.RunSize raise {
  @runs.size_of(@runs.parse_log(log_text(commits))[:])
}

///|
/// The counts of a size, in the order of the fields.
fn counts(size : @app.RunSize) -> (Int32, Int32, Int32, Int32, Int32) {
  (
    size.commits,
    size.requirement_lines,
    size.delivery_lines,
    size.commits_after_delivery,
    size.requirement_lines_after_delivery,
  )
}

///|
test "convergence: requirements only" {
  let size = measure([
    ["1500\t0\topenspec/changes/add-widget/proposal.md"],
    ["1500\t0\topenspec/changes/add-widget/specs/widget/spec.md"],
  ])
  assert_eq(counts(size), (2, 3000, 0, 2, 3000))
}

///|
test "convergence: delivery after requirements" {
  let size = measure([
    ["800\t0\topenspec/changes/add-widget/design.md"],
    ["120\t0\tpkgs/widget/widget.mbt"],
  ])
  assert_eq(counts(size), (2, 800, 120, 0, 0))
}

///|
test "convergence: requirements after the last delivery commit" {
  let size = measure([
    ["120\t0\tpkgs/widget/widget.mbt"],
    ["300\t0\topenspec/changes/add-widget/design.md"],
    ["200\t0\topenspec/changes/add-gadget/design.md"],
  ])
  assert_eq(size.commits_after_delivery, 2)
  assert_eq(size.requirement_lines_after_delivery, 500)
}

///|
test "convergence: guidance is delivery" {
  let size = measure([
    ["900\t0\topenspec/changes/add-widget/design.md"],
    ["40\t0\tSOFTWARE_FACTORY.md"],
  ])
  assert_eq(size.commits_after_delivery, 0)
}

///|
test "convergence: main specs are delivery" {
  let size = measure([
    ["900\t0\topenspec/changes/add-widget/design.md"],
    ["40\t0\topenspec/specs/widget/spec.md"],
  ])
  assert_eq(size.commits_after_delivery, 0)
}

///|
test "convergence: a commit that only removes delivery lines is a delivery commit" {
  let size = measure([
    ["900\t0\topenspec/changes/add-widget/design.md"],
    ["0\t30\tapps/cli/main.mbt"],
  ])
  assert_eq(size.commits_after_delivery, 0)
  assert_eq(size.delivery_lines, 0)
}

///|
test "convergence: a binary delivery file is a delivery commit" {
  let size = measure([
    ["900\t0\topenspec/changes/add-widget/design.md"],
    ["-\t-\tdocs/assets/brand/logo.png"],
  ])
  assert_eq(size.commits_after_delivery, 0)
}

///|
test "convergence: an empty commit counts toward the commit budget" {
  let size = measure([["120\t0\tpkgs/widget/widget.mbt"], []])
  assert_eq(size.commits, 2)
  assert_eq(size.commits_after_delivery, 1)
}

///|
test "convergence: changes are in the order of their names" {
  let commits = @runs.parse_log(
    log_text([
      ["40\t0\topenspec/changes/add-zed/tasks.md"],
      ["40\t0\topenspec/changes/add-check-extensions/tasks.md"],
    ]),
  )
  assert_eq(@runs.changes_of(commits[:]).map(name => name.to_string()), [
    "add-check-extensions", "add-zed",
  ])
}

///|
test "spec: requirements after the last delivery" {
  let size = measure([
    ["40\t0\tpkgs/widget/widget.mbt"],
    ["150\t0\topenspec/changes/add-widget/proposal.md"],
    ["150\t0\topenspec/changes/add-widget/design.md"],
  ])
  assert_eq(counts(size), (3, 300, 40, 2, 300))
}

///|
test "spec: archive of a change" {
  // With `--no-renames`, the move removes the lines of the change folder and
  // adds them in the archive.
  let commits = @runs.parse_log(
    log_text([
      ["2500\t0\topenspec/changes/add-x/design.md"],
      [
        "0\t2500\topenspec/changes/add-x/design.md", "2500\t0\topenspec/changes/archive/2026-12-09-add-x/design.md",
      ],
    ]),
  )
  let size = @runs.size_of(commits[:])
  assert_eq(counts(size), (2, 2500, 2500, 0, 0))
  assert_eq(@runs.changes_of(commits[:]).map(name => name.to_string()), [
    "add-x",
  ])
  // The archive commit is the newest. It removes the files of `add-x`, so it
  // names that change, and not the folder in the archive.
  assert_eq(@runs.changes_of(commits[0:1]).map(name => name.to_string()), [
    "add-x",
  ])
  assert_eq(
    @runs.FileKind::of("openspec/changes/archive/2026-12-09-add-x/design.md"),
    Delivery,
  )
  assert_eq(
    @runs.change_of("openspec/changes/archive/2026-12-09-add-x/design.md"),
    None,
  )
}

///|
test "spec: moved file" {
  let size = measure([
    ["10\t0\topenspec/changes/add-x/proposal.md"],
    ["0\t70\tapps/old/main.mbt", "70\t0\tapps/new/main.mbt"],
  ])
  assert_eq(counts(size), (2, 10, 70, 0, 0))
}

///|
test "the kind of a file" {
  for
    item in [
      ("openspec/changes/a/proposal.md", @runs.FileKind::Requirement),
      ("openspec/changes/README.md", Requirement),
      ("openspec/changes/archive/2026-01-01-a/tasks.md", Delivery),
      ("openspec/changesets.md", Delivery),
      ("openspec/changes", Delivery),
      ("openspec/specs/a/spec.md", Delivery),
      ("apps/cli/main.mbt", Delivery),
    ] {
    assert_eq(@runs.FileKind::of(item.0), item.1, msg=item.0)
  }
  assert_eq(
    @runs.change_of("openspec/changes/a/proposal.md").map(c => c.to_string()),
    Some("a"),
  )
  assert_eq(@runs.change_of("openspec/changes/README.md"), None)
  assert_eq(@runs.change_of("openspec/changes/a b/proposal.md"), None)
}

///|
test "a quoted path keeps its kind and its change" {
  let commits = @runs.parse_log(
    "\{@runs.commit_marker}\{rev(1)} 1\n\n1\t0\t\"openspec/changes/caf\\303\\251/specs/a\\tb.md\"\n2\t0\t\"apps/\\303\\251.mbt\"\n",
  )
  let changes = commits[0].changes
  assert_eq(changes[0].path, "openspec/changes/café/specs/a\tb.md")
  assert_eq(changes[0].kind, Requirement)
  assert_eq(changes[0].change.map(c => c.to_string()), Some("café"))
  assert_eq(changes[1].path, "apps/é.mbt")
  assert_eq(changes[1].kind, Delivery)
}

///|
test "the line of a commit gives its ID and its committer time" {
  let commits = @runs.parse_log(
    "\{@runs.commit_marker}\{rev(2)} 1796839893\r\n\r\n3\t1\ta.mbt\r\n\{@runs.commit_marker}\{rev(1)} 1796839000\n",
  )
  assert_eq(commits.length(), 2)
  assert_eq(commits[0].id.to_string(), rev(2))
  assert_eq(commits[0].committed_at.to_int64(), 1796839893000L)
  assert_eq(commits[0].changes.length(), 1)
  assert_eq(commits[1].changes.length(), 0)
  assert_eq(@runs.parse_log("").length(), 0)
}

///|
test "output of git log that the parse refuses" {
  for
    text in [
      "1\t0\tfile.txt\n",
      "\{@runs.commit_marker}\{rev(1)}\n",
      "\{@runs.commit_marker}abc 1\n",
      "\{@runs.commit_marker}\{rev(1)} x\n",
      "\{@runs.commit_marker}\{rev(1)} 1\n1\t0\n",
      "\{@runs.commit_marker}\{rev(1)} 1\nx\t0\tfile\n",
      "\{@runs.commit_marker}\{rev(1)} 1\n1\t0\t\n",
      "\{@runs.commit_marker}\{rev(1)} 1\n1234567890\t0\tfile\n",
      "\{@runs.commit_marker}\{rev(1)} 1\n1\t0\t\"bad\\q\"\n",
      "\{@runs.commit_marker}\{rev(1)} 1\n1\t0\t\"bad\\3\"\n",
      "\{@runs.commit_marker}\{rev(1)} 1\n1\t0\t\"\\377\"\n",
    ] {
    let refused = try {
      ignore(@runs.parse_log(text))
      false
    } catch {
      _ => true
    }
    assert_true(refused, msg=text)
  }
}

///|
test "the arguments of git log" {
  let base = @app.RevisionId::RevisionId(rev(1))
  let tip = @app.RevisionId::RevisionId(rev(2))
  let args = @runs.log_arguments(base, tip)
  assert_eq(args[0:4].iter().collect(), [
    "-c", "core.quotePath=true", "-c", "log.showSignature=false",
  ])
  assert_true(args.contains(@runs.log_format))
  assert_true(args.contains("--no-merges"))
  assert_true(args.contains("--no-renames"))
  assert_true(args.contains("--numstat"))
  assert_eq(args[args.length() - 2], "\{rev(1)}..\{rev(2)}")
  assert_eq(args[args.length() - 1], "--")
  assert_eq(@runs.log_format, "--format=@@commit %H %ct")
}
