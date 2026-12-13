///|
let pack_prefix : String =
  #|workflow: build
  #|initial: test
  #|stages: [{id: test}]
  #|# Retain this comment.

///|
let entry : String =
  #|id: check
  #|on: {event: run.started}
  #|action: {kind: run_check, check: lint}
  #|policy: automatic

///|
test "preview preserves comments, another trigger and every untouched byte" {
  let name = @workflows.WorkflowName("build")
  let earlier = @workflows.Trigger::parse(entry)
  let changed = @workflows.Trigger::parse(
    entry.replace(old="lint", new="verify"),
  )
  let prefix = pack_prefix + "\ntriggers: # edits\n  # keep me\n"
  let selected = "  - " + entry.replace_all(old="\n", new="\n    ")
  let suffix = "\n  # sibling\n" +
    selected.replace(old="id: check", new="id: sibling") +
    "\ntitle: Build # unchanged 😀"
  for eol in ["\n", "\r\n"] {
    let encode = (text : String) => {
      @utf8.encode(text.replace_all(old="\n", new=eol))
    }
    let source = encode(prefix + selected + suffix)
    let patch = preview(source, name, Replace(earlier.revision()), changed)
    @expect.expect(patch.before).to_equal(Some(earlier))
    @expect.expect(patch.after).to_equal(changed)
    @expect.expect(patch.removed).to_equal(
      (selected + "\n").replace_all(old="\n", new=eol),
    )
    @expect.expect(patch.apply(source)).to_equal(
      encode(prefix + "  - " + changed.canonical() + suffix),
    )
    try patch.apply(encode(prefix + selected + suffix + " ")) catch {
      Conflict => ()
      err => raise err
    } noraise {
      _ => fail("an edit to a comment must invalidate the preview")
    }
  }
}

///|
test "create a first rule then add a sibling and edit the original rule again" {
  let name = @workflows.WorkflowName("build")
  let first = @workflows.Trigger::parse(entry)
  let sibling = @workflows.Trigger::parse(
    entry.replace(old="id: check", new="id: second"),
  )
  for ending in ["", "\n", "\r\n"] {
    let base = if ending == "\r\n" {
      pack_prefix.replace_all(old="\n", new=ending)
    } else {
      pack_prefix
    }
    let original = @utf8.encode(base + ending)
    let one = preview(original, name, Create, first).apply(original)
    let both = preview(one, name, Create, sibling).apply(one)
    let revised = @workflows.Trigger::parse(
      entry.replace(old="automatic", new="notify"),
    )
    let saved = preview(both, name, Replace(first.revision()), revised).apply(
      both,
    )
    let result = @utf8.decode(saved)
    @expect.expect(result.contains(sibling.canonical())).to_equal(true)
    @expect.expect(result.contains(revised.canonical())).to_equal(true)
    @expect.expect(result.has_suffix("\n")).to_equal(ending != "")
  }
}

///|
test "conflicting, commented and ambiguous edits refuse before save" {
  let name = @workflows.WorkflowName("build")
  let first = @workflows.Trigger::parse(entry)
  let other = @workflows.Trigger::parse(
    entry.replace(old="lint", new="another"),
  )
  let block = pack_prefix +
    "\ntriggers:\n  - " +
    entry.replace_all(old="\n", new="\n    ")
  let cases : Array[(String, Edit, EditError)] = [
    (block, Create, Conflict),
    (block, Replace(other.revision()), Conflict),
    (pack_prefix, Replace(first.revision()), Conflict),
    (block + " # keep me", Replace(first.revision()), AmbiguousLayout(9)),
    (
      pack_prefix + "\ntriggers: [" + first.canonical() + "]",
      Replace(first.revision()),
      AmbiguousLayout(5),
    ),
  ]
  for pair in cases {
    let (text, edit, problem) = pair
    try preview(@utf8.encode(text), name, edit, other) catch {
      err => @expect.expect(err).to_equal(problem)
    } noraise {
      _ => fail("must refuse the requested edit")
    }
  }
}

///|
test "confirmation is scoped to reviewed bytes, layer, revision, actor, project and time" {
  let project = @app.ProjectId("urn:mc:proj:build")
  let actor = @app.ActorRef("owner")
  let path = @workflows.PackPath("build.yaml")
  let name = @workflows.WorkflowName("build")
  let selection : Selection = {
    project,
    actor,
    path,
    layer: Workspace,
    revision: @app.RevisionId("1".repeat(64)),
  }
  let rule = @workflows.Trigger::parse(entry)
  let source = @utf8.encode(pack_prefix)
  let patch = preview(source, name, Create, rule)
  let layer = @workflows.WorkspaceLayer(preset=name, packs=[
    @workflows.SourcedPack(@workflows.WorkflowPack::parse(pack_prefix), path),
  ])
  let policy = @workflows.PolicyLayer()
  let now = @app.UnixMillis(1000L)
  let review = patch.review(selection, policy, layer, now)
  @expect.expect(review.effective.rule).to_equal(rule)
  @expect.expect(review.confirm(selection, source, now)).to_equal(
    patch.apply(source),
  )
  for
    attempt in [
      ({ ..selection, actor: @app.ActorRef("editor"), }, source, now),
      (
        { ..selection, project: @app.ProjectId("urn:mc:proj:sibling"), },
        source,
        now,
      ),
      ({ ..selection, path: @workflows.PackPath("second.yaml"), }, source, now),
      ({ ..selection, layer: PolicyRoot, }, source, now),
      ({ ..selection, revision: @app.RevisionId("2".repeat(64)), }, source, now),
      (selection, source, @app.UnixMillis(999L)),
      (selection, source, @app.UnixMillis(301000L)),
      (selection, @utf8.encode(pack_prefix + " "), now),
    ] {
    try review.confirm(attempt.0, attempt.1, attempt.2) catch {
      Conflict => ()
      err => raise err
    } noraise {
      _ => fail("confirmation must apply to this review only")
    }
  }
  try patch.review({ ..selection, layer: Preset, }, policy, layer, now) catch {
    IneffectiveEdit => ()
    err => raise err
  } noraise {
    _ => fail("built-in presets are immutable")
  }
}
