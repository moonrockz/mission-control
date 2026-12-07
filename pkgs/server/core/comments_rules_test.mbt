///|
fn workspace_path(text : String) -> @resource.WorkspacePath raise {
  @resource.WorkspacePath(text)
}

///|
/// The paths that the OpenSpec relocator gives for `path`, bound at `bound_at`,
/// when the archive folder has `entries`.
fn relocated(
  path : String,
  bound_at : String,
  entries : Array[String],
) -> Array[String] raise {
  let relocator = @core.OpenSpecArchive()
  let source = workspace_path(path)
  let listings : Map[@resource.WorkspacePath, ReadOnlyArray[String]] = Map([])
  for folder in @resource.Relocator::folders_to_list(relocator, source) {
    listings[folder] = ReadOnlyArray::from_array(entries)
  }
  @resource.Relocator::relocate(
    relocator,
    source,
    @resource.Timestamp(bound_at),
    listings,
  ).map(found => found.to_text())
}

///|
test "the OpenSpec relocator finds an archive of the same UTC day" {
  assert_eq(
    relocated(
      "openspec/changes/add-thing/proposal.md",
      "2026-12-06T14:03:11.250Z",
      ["2026-12-06-add-thing", "2026-12-06-other"],
    ),
    ["openspec/changes/archive/2026-12-06-add-thing/proposal.md"],
  )
}

///|
test "the OpenSpec relocator accepts an archive one day before the UTC day" {
  // The archive of a machine at UTC-6: 04:36 UTC is 22:36 on the day before.
  assert_eq(
    relocated(
      "openspec/changes/add-thing/proposal.md",
      "2026-12-07T04:36:00.000Z",
      ["2026-12-06-add-thing"],
    ),
    ["openspec/changes/archive/2026-12-06-add-thing/proposal.md"],
  )
  assert_eq(
    relocated(
      "openspec/changes/add-thing/specs/a/spec.md",
      "2026-12-07T04:36:00.000Z",
      ["2026-12-05-add-thing", "2026-12-06-add-thing", "2027-01-02-add-thing"],
    ),
    [
      "openspec/changes/archive/2026-12-06-add-thing/specs/a/spec.md", "openspec/changes/archive/2027-01-02-add-thing/specs/a/spec.md",
    ],
  )
}

///|
test "the OpenSpec relocator ignores an archive more than one day before" {
  assert_eq(
    relocated(
      "openspec/changes/add-thing/proposal.md",
      "2026-12-06T14:03:11.250Z",
      ["2025-11-01-add-thing", "2026-12-04-add-thing"],
    ),
    [],
  )
}

///|
test "the OpenSpec relocator keeps a dated change name with no date check" {
  assert_eq(
    relocated(
      "openspec/changes/2025-11-01-add-thing/proposal.md",
      "2026-12-06T14:03:11.250Z",
      ["2025-11-01-add-thing", "2026-12-06-2025-11-01-add-thing"],
    ),
    ["openspec/changes/archive/2025-11-01-add-thing/proposal.md"],
  )
  // The archive folder does not have the change.
  assert_eq(
    relocated(
      "openspec/changes/2025-11-01-add-thing/proposal.md",
      "2026-12-06T14:03:11.250Z",
      ["2025-11-02-add-thing"],
    ),
    [],
  )
}

///|
test "the OpenSpec relocator gives a bare date name an archive date" {
  assert_eq(
    relocated(
      "openspec/changes/2025-11-01/proposal.md",
      "2026-12-06T14:03:11.250Z",
      ["2025-11-01", "2026-12-06-2025-11-01"],
    ),
    ["openspec/changes/archive/2026-12-06-2025-11-01/proposal.md"],
  )
}

///|
test "the OpenSpec relocator ignores names that only look like an archive" {
  assert_eq(
    relocated(
      "openspec/changes/add-thing/proposal.md",
      "2026-12-06T14:03:11.250Z",
      [
        "2026-12-06-x-add-thing", "2026-13-01-add-thing", "2026-12-06add-thing",
        "2026-12-06-add-thing-2",
      ],
    ),
    [],
  )
}

///|
test "the OpenSpec relocator moves only files of an active change" {
  let relocator = @core.OpenSpecArchive()
  for
    path in [
      "docs/guide.md", "openspec/changes/archive/2026-12-06-add-thing/proposal.md",
      "openspec/specs/comments/spec.md", "openspec/changes/add-thing",
    ] {
    assert_eq(
      @resource.Relocator::folders_to_list(relocator, workspace_path(path)),
      [],
      msg=path,
    )
    assert_eq(
      relocated(path, "2026-12-06T14:03:11.250Z", ["2026-12-06-add-thing"]),
      [],
      msg=path,
    )
  }
}

///|
test "the attributes of the logs keep each other line" {
  let line = @core.jsonl_attributes_line
  assert_eq(line, "*.jsonl text eol=lf merge=union")
  assert_eq(@core.with_jsonl_attributes(""), Some(line + "\n"))
  assert_eq(
    @core.with_jsonl_attributes("*.ttl text eol=lf\n"),
    Some("*.ttl text eol=lf\n" + line + "\n"),
  )
  // A last line without a line feed stays a line.
  assert_eq(
    @core.with_jsonl_attributes("*.ttl text eol=lf"),
    Some("*.ttl text eol=lf\n" + line + "\n"),
  )
  assert_eq(@core.with_jsonl_attributes("*.ttl text\n" + line + "\n"), None)
  assert_eq(
    @core.with_jsonl_attributes("  " + line + "\r\n*.md text\r\n"),
    None,
  )
  // A different rule for the logs is not the line.
  assert_eq(
    @core.with_jsonl_attributes("*.jsonl text\n"),
    Some("*.jsonl text\n" + line + "\n"),
  )
}

///|
/// The actor that `comments_actor` gives when Git answers `inside` for the check of
/// the work tree and `email` for `user.email`.
fn actor_of(
  inside : @core.ToolAnswer,
  email : @core.ToolAnswer,
) -> (String, Array[Array[String]]) raise {
  let root = @core.FolderPath("C:\\work", @core.Platform::Windows)
  let calls : Array[Array[String]] = []
  let mut step = @core.comments_actor(root)
  while true {
    match step {
      Done(actor) => return (actor.to_text(), calls)
      Run(call, next_step) => {
        assert_eq(call.program, @core.ToolName::git())
        assert_eq(call.cwd, root)
        let args = call.args.iter().collect()
        calls.push(args)
        step = next_step(if calls.length() == 1 { inside } else { email })
      }
      _ => fail("comments_actor reads no file")
    }
  }
  fail("unreachable")
}

///|
test "the actor of a comment comes from the Git address of the workspace" {
  let inside = @core.ToolAnswer::Exited(code=0, stdout="true\n", stderr="")
  let (actor, calls) = actor_of(
    inside,
    Exited(code=0, stdout="  ana@example.org \n", stderr=""),
  )
  assert_eq(actor, "human:ana@example.org")
  assert_eq(calls, [
    ["rev-parse", "--is-inside-work-tree"],
    ["config", "--get", "user.email"],
  ])
}

///|
test "the actor is human:local without a valid Git address" {
  let inside = @core.ToolAnswer::Exited(code=0, stdout="true\n", stderr="")
  let outside = @core.ToolAnswer::Exited(
    code=128,
    stdout="",
    stderr="fatal: not a git repository",
  )
  let no_value = @core.ToolAnswer::Exited(code=1, stdout="", stderr="")
  let cases : Array[(@core.ToolAnswer, @core.ToolAnswer)] = [
    (outside, Exited(code=0, stdout="ana@example.org\n", stderr="")),
    (inside, no_value),
    (inside, Exited(code=0, stdout="Ana <ana@example.org>\n", stderr="")),
    (inside, Exited(code=0, stdout="   \n", stderr="")),
    (inside, Exited(code=0, stdout="bad^id\n", stderr="")),
    (NotInstalled, NotInstalled),
    (inside, TimedOut),
    (Exited(code=0, stdout="false\n", stderr=""), no_value),
  ]
  for case in cases {
    let (actor, _) = actor_of(case.0, case.1)
    assert_eq(actor, "human:local")
  }
  // Outside a work tree, the address is not read.
  let (_, calls) = actor_of(outside, no_value)
  assert_eq(calls.length(), 1)
}
