// Tests of a notes log of v0.9.0 in a workspace: the problem, the blocked
// writes and `convert_notes_log` (FMT-1 and CONV-1 of the change
// `rename-notes-to-comments`).

///|
/// The v0.9.0 form of a comment log line that a test made. The bodies of the
/// tests do not contain the names that change.
fn notes_form(line : String) -> String {
  line
  .replace(old="{\"CommentAdded\":", new="{\"NoteAdded\":")
  .replace(old="\"comment\":{", new="\"note\":{")
  .replace_all(old="urn:mc:comment:", new="urn:mc:note:")
}

///|
/// A thread state event, for logs that a test writes.
fn state_line(event : String, thread : String) -> String raise {
  @resource.CommentEvent::ThreadStateSet(
    @resource.Envelope(
      event=@resource.EventId(event),
      at=@resource.Timestamp("2026-12-06T15:10:02.004Z"),
      by=@resource.Actor("human:ben@example.org"),
    ),
    thread=@resource.CommentId(thread),
    state=Resolved,
  ).to_line()
}

///|
let ana_resource : String = "urn:mc:res:01jf2k00000000000000000001"

///|
let ana_comment : String = "urn:mc:comment:01jf2m00000000000000000003"

///|
/// Ana's thread on the proposal, as comment log lines: her comment, and Ben's
/// state `Resolved`.
fn ana_lines() -> Array[String] raise {
  [
    comment_line(
      "urn:mc:event:01jf2m00000000000000000002", ana_comment, ana_resource, "Is this step still needed?",
    ),
    state_line("urn:mc:event:01jf2m00000000000000000004", ana_comment),
  ]
}

///|
/// A workspace with the proposal, its binding, and Ana's thread in a notes log
/// of v0.9.0.
async fn Comments::with_old_log(self : Comments) -> Unit {
  self.write(proposal_path, proposal_text)
  self.write(
    ".mission-control/resources.jsonl",
    binding_line(
      "urn:mc:event:01jf2m00000000000000000001",
      ana_resource,
      proposal_path,
      fingerprint_of(proposal_text),
    ) +
    "\n",
  )
  self.write(
    ".mission-control/notes.jsonl",
    ana_lines().map(notes_form).join("\n") + "\n",
  )
}

///|
async fn Comments::convert(self : Comments) -> @app.WorkspaceComments {
  self.call(@app.convert_notes_log, self.workspace)
}

///|
/// Whether the path of the notes log exists.
async fn Comments::has_notes_log(self : Comments) -> Bool {
  let _ = @fs.kind(
    self.at(".mission-control/notes.jsonl"),
    follow_symlink=false,
  ) catch {
    _ => return false
  }
  true
}

///|
async test "an old notes log is reported, not read, and blocks each write" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    let before = comments.snapshot()
    let listed = comments.list()
    assert_eq(listed.notes_log, NotesLogFound)
    assert_eq(listed.threads().length(), 0)
    assert_eq(
      listed.problems
      .iter()
      .filter(problem => problem.contains(".mission-control/notes.jsonl"))
      .count(),
      1,
    )
    let add : @app.AddComment = {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "A new comment",
    }
    let state : @app.SetThreadState = {
      workspace: comments.workspace,
      thread: @app.CommentId(ana_comment),
      state: Open,
    }
    let attach : @app.AttachResource = {
      workspace: comments.workspace,
      resource: @app.ResourceId(ana_resource),
      path: proposal_path,
    }
    for
      refusal in [
        comments.refusal(@app.add_comment, add),
        comments.refusal(@app.set_thread_state, state),
        comments.refusal(@app.attach_resource, attach),
      ] {
      assert_true(refusal.contains(".mission-control/notes.jsonl"), msg=refusal)
    }
    assert_eq(comments.snapshot(), before)
    assert_true(comments.has_notes_log())
  })
}

///|
async test "an old notes log path of another kind blocks the writes and is not converted" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    @fs.mkdir(comments.at(".mission-control"))
    @fs.mkdir(comments.at(".mission-control/notes.jsonl"))
    let listed = comments.list()
    assert_eq(listed.notes_log, NotesLogBlocked)
    assert_true(
      listed.problems
      .iter()
      .any(problem => problem.contains("removed or replaced")),
    )
    let before = comments.snapshot()
    assert_true(
      comments
      .refusal(@app.convert_notes_log, comments.workspace)
      .contains("not a regular file"),
    )
    assert_true(
      comments
      .refusal(@app.add_comment, {
        workspace: comments.workspace,
        target: document(proposal_path),
        text: "A new comment",
      })
      .contains(".mission-control/notes.jsonl"),
    )
    assert_eq(comments.snapshot(), before)
  })
}

///|
async test "a link at the old notes log path is not followed or converted" {
  with_comments(async fn(comments) {
    @fs.mkdir(comments.at(".mission-control"))
    let outside = below(comments.folder, "outside.jsonl")
    @fs.write_file(outside, notes_form(ana_lines()[0]) + "\n")
    guard file_link(outside, comments.at(".mission-control/notes.jsonl")) else {
      return
    }
    assert_eq(comments.list().notes_log, NotesLogBlocked)
    let before = comments.snapshot()
    assert_true(
      comments
      .refusal(@app.convert_notes_log, comments.workspace)
      .contains("not a regular file"),
    )
    assert_eq(comments.snapshot(), before)
    assert_eq(@fs.read_file(outside).text(), notes_form(ana_lines()[0]) + "\n")
  })
}

///|
async test "the conversion keeps the identifiers and the thread state" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    let resources = comments.meta("resources.jsonl")
    let converted = comments.convert()
    assert_eq(converted.notes_log, NoNotesLog)
    assert_eq(converted.problems.length(), 0)
    let thread = converted.documents[0].threads[0]
    assert_eq(thread.id().to_string(), ana_comment)
    assert_eq(thread.state, Resolved)
    assert_eq(converted.documents[0].path, proposal_path)
    assert_eq(comments.meta("comments.jsonl"), ana_lines().join("\n") + "\n")
    assert_eq(comments.meta("resources.jsonl"), resources)
    assert_true(comments.meta(".gitattributes").contains("*.jsonl"))
    assert_false(comments.has_notes_log())
    assert_eq(comments.list(), converted)
  })
}

///|
async test "the conversion appends after the lines of an existing comment log" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    let ben = comment_line(
        "urn:mc:event:01jf2m00000000000000000007", "urn:mc:comment:01jf2m00000000000000000008",
        ana_resource, "Ben's own comment",
      ) +
      "\n"
    comments.write(".mission-control/comments.jsonl", ben)
    let converted = comments.convert()
    assert_eq(
      comments.meta("comments.jsonl"),
      ben + ana_lines().join("\n") + "\n",
    )
    assert_eq(converted.threads().length(), 2)
  })
}

///|
async test "the conversion drops a byte order mark and CR, and copies a damaged line" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    let truncated = "{\"ThreadStateSet\":{\"event\":\"urn:mc:event:01jf2n"
    comments.write(
      ".mission-control/notes.jsonl",
      "\u{FEFF}" + notes_form(ana_lines()[0]) + "\r\n" + truncated,
    )
    let converted = comments.convert()
    assert_eq(
      comments.meta("comments.jsonl"),
      ana_lines()[0] + "\n" + truncated + "\n",
    )
    assert_eq(converted.threads().length(), 1)
    assert_eq(converted.problems.length(), 1)
    assert_eq(converted.notes_log, NoNotesLog)
  })
}

///|
async test "a repeated conversion appends nothing that is there" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    let complete = ana_lines().join("\n") + "\n"
    comments.write(".mission-control/comments.jsonl", complete)
    let converted = comments.convert()
    assert_eq(comments.meta("comments.jsonl"), complete)
    assert_eq(converted.problems.length(), 0)
    assert_false(comments.has_notes_log())
  })
}

///|
async test "a conversion after a stop during the append makes each line complete once" {
  // The first half of a converted line.
  with_comments(async fn(comments) {
    comments.with_old_log()
    let first = ana_lines()[0]
    let half = first[:first.length() / 2].to_owned()
    comments.write(".mission-control/comments.jsonl", half)
    let converted = comments.convert()
    assert_eq(
      comments.meta("comments.jsonl"),
      half + "\n" + ana_lines().join("\n") + "\n",
    )
    assert_eq(converted.threads().length(), 1)
    assert_eq(converted.problems.length(), 1)
  })
  // A complete event without its line feed.
  with_comments(async fn(comments) {
    comments.with_old_log()
    let first = ana_lines()[0]
    comments.write(".mission-control/comments.jsonl", first)
    let converted = comments.convert()
    assert_eq(
      comments.meta("comments.jsonl"),
      first + "\n" + ana_lines().join("\n") + "\n",
    )
    assert_eq(converted.threads().length(), 1)
    assert_eq(converted.problems.length(), 0)
  })
}

///|
async test "an old log that changed during the conversion is kept" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    let ben = notes_form(
      comment_line(
        "urn:mc:event:01jf2m00000000000000000007", "urn:mc:comment:01jf2m00000000000000000008",
        ana_resource, "Ben's new reply",
      ),
    )
    let path = comments.at(".mission-control/notes.jsonl")
    let reply = comments.app.convert_notes(comments.workspace, before_second_read=async fn() raise Refusal {
      let text = @fs.read_file(path).text() catch {
        error => raise Refusal("test read: \{error}")
      }
      @fs.write_file(path, text + ben + "\n") catch {
        error => raise Refusal("test write: \{error}")
      }
    })
    assert_true(comments.has_notes_log())
    assert_eq(reply.notes_log, NotesLogFound)
    assert_true(
      reply.problems.iter().any(problem => problem.contains("Convert again")),
    )
    // A second conversion appends only the new line.
    comments.convert() |> ignore
    assert_eq(
      comments.meta("comments.jsonl"),
      ana_lines().join("\n") + "\n" + @resource.convert_notes_line(ben) + "\n",
    )
    assert_false(comments.has_notes_log())
  })
}

///|
async test "identifiers after a conversion are larger than the converted identifiers" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    comments.convert() |> ignore
    // A clock before the time of the converted identifiers.
    comments.clock.val = 1_700_000_000_000L
    comments.add(document(proposal_path), "After the conversion") |> ignore
    let events = comments.comment_events()
    assert_eq(events.length(), 3)
    for event in events {
      if event is CommentAdded(_, comment) &&
        comment.body().to_text() == "After the conversion" {
        assert_true(
          event.event_id().to_text() > "urn:mc:event:01jf2m00000000000000000004",
        )
        assert_true(comment.id().to_text() > ana_comment)
      }
    }
  })
}

///|
async test "convert_notes_log refuses and changes no file" {
  // No old log.
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    assert_true(
      comments
      .refusal(@app.convert_notes_log, comments.workspace)
      .contains("no .mission-control/notes.jsonl"),
    )
    assert_eq(comments.snapshot(), "none|<none>|<none>|<none>")
  })
  // An old log that is not UTF-8.
  with_comments(async fn(comments) {
    comments.with_old_log()
    let path = comments.at(".mission-control/notes.jsonl")
    @fs.write_file(path, b"{\"NoteAdded\":\xff}\n")
    let before = comments.snapshot()
    assert_true(
      comments
      .refusal(@app.convert_notes_log, comments.workspace)
      .contains("not valid UTF-8"),
    )
    assert_eq(comments.snapshot(), before)
    assert_true(comments.has_notes_log())
  })
  // A resource log of a wrong kind, before any write.
  with_comments(async fn(comments) {
    comments.with_old_log()
    @fs.remove(comments.at(".mission-control/resources.jsonl"))
    @fs.mkdir(comments.at(".mission-control/resources.jsonl"))
    assert_true(
      comments
      .refusal(@app.convert_notes_log, comments.workspace)
      .contains("not a regular file"),
    )
    assert_eq(comments.meta("comments.jsonl"), "<none>")
    assert_eq(comments.meta(".gitattributes"), "<none>")
    assert_true(comments.has_notes_log())
  })
  // An append that would pass the read limit.
  with_comments(async fn(comments) {
    comments.with_old_log()
    let filler = "x".repeat(16_777_216 - 10)
    comments.write(".mission-control/comments.jsonl", filler)
    let before = comments.snapshot()
    assert_true(
      comments
      .refusal(@app.convert_notes_log, comments.workspace)
      .contains("16 MiB"),
    )
    assert_eq(comments.snapshot(), before)
    assert_true(comments.has_notes_log())
  })
  // A comment log that is not UTF-8: its lines cannot be compared.
  with_comments(async fn(comments) {
    comments.with_old_log()
    @fs.write_file(
      comments.at(".mission-control/comments.jsonl"),
      b"{\"CommentAdded\":\xff}\n",
    )
    let before = comments.snapshot()
    assert_true(
      comments
      .refusal(@app.convert_notes_log, comments.workspace)
      .contains("comments.jsonl is not valid UTF-8"),
    )
    assert_eq(comments.snapshot(), before)
    assert_true(comments.has_notes_log())
  })
}

///|
async test "an old log that is too large at the second read is kept, with the converted lines" {
  with_comments(async fn(comments) {
    comments.with_old_log()
    let path = comments.at(".mission-control/notes.jsonl")
    let reply = comments.app.convert_notes(comments.workspace, before_second_read=async fn() raise Refusal {
      @fs.write_file(path, "x".repeat(16_777_216 + 1)) catch {
        error => raise Refusal("test write: \{error}")
      }
    })
    // The reply is not a refusal: the lines were appended, and the old log
    // stays.
    assert_true(comments.has_notes_log())
    assert_true(
      reply.problems.iter().any(problem => problem.contains("Convert again")),
    )
    assert_eq(comments.meta("comments.jsonl"), ana_lines().join("\n") + "\n")
  })
}
