// Steps of the conversion of a v0.9.0 notes log (CONV-1 and CONV-3 of the
// change `rename-notes-to-comments`).

///|
let notes_log : String = ".mission-control/notes.jsonl"

///|
let ana_resource_id : String = "urn:mc:res:01jf2m00000000000000000000"

///|
let ana_comment_id : String = "urn:mc:comment:01jf2m00000000000000000003"

///|
/// The v0.9.0 form of a comment log line of these steps. Their bodies do not
/// contain the names that change.
fn notes_form(line : String) -> String {
  line
  .replace(old="{\"CommentAdded\":", new="{\"NoteAdded\":")
  .replace(old="\"comment\":{", new="\"note\":{")
  .replace_all(old="urn:mc:comment:", new="urn:mc:note:")
}

///|
fn envelope_of(event : String, by : String) -> @resource.Envelope raise {
  @resource.Envelope(
    event=@resource.EventId(event),
    at=@resource.Timestamp("2026-12-06T14:03:11.250Z"),
    by=@resource.Actor(by),
  )
}

///|
/// Ana's comment on the proposal and Ben's state `Resolved`, as comment log
/// lines.
fn ana_thread_lines() -> Array[String] raise {
  [
    @resource.CommentEvent::CommentAdded(
      envelope_of(
        "urn:mc:event:01jf2m00000000000000000002", "human:ana@example.org",
      ),
      @resource.Comment(
        id=@resource.CommentId(ana_comment_id),
        target=OnResource(@resource.ResourceId(ana_resource_id)),
        body=@resource.CommentBody("Is this step still needed?"),
      ),
    ).to_line(),
    @resource.CommentEvent::ThreadStateSet(
      envelope_of(
        "urn:mc:event:01jf2m00000000000000000004", "human:ben@example.org",
      ),
      thread=@resource.CommentId(ana_comment_id),
      state=Resolved,
    ).to_line(),
  ]
}

///|
/// Ben's reply to Ana's comment, as a comment log line.
fn ben_reply_line() -> String raise {
  @resource.CommentEvent::CommentAdded(
    envelope_of(
      "urn:mc:event:01jf2m00000000000000000006", "human:ben@example.org",
    ),
    @resource.Comment(
      id=@resource.CommentId("urn:mc:comment:01jf2m00000000000000000005"),
      target=OnComment(@resource.CommentId(ana_comment_id)),
      body=@resource.CommentBody("Yes, for the first run."),
    ),
  ).to_line()
}

///|
/// A comment in the format of this version, which the conversion does not
/// change.
fn other_comment_line(index : Int32) -> String raise {
  let suffix = (1000 + index).to_string()
  @resource.CommentEvent::CommentAdded(
    envelope_of(
      "urn:mc:event:01jf2m0000000000000000\{suffix}",
      "human:ana@example.org",
    ),
    @resource.Comment(
      id=@resource.CommentId("urn:mc:comment:01jf2n0000000000000000\{suffix}"),
      target=OnResource(@resource.ResourceId(ana_resource_id)),
      body=@resource.CommentBody("Earlier remark number \{index}."),
    ),
  ).to_line()
}

///|
async fn Workspace::text_of(self : Workspace, path : String) -> String {
  @fs.read_file(self.at(@app.TreePath(path))).text()
}

///|
async fn Workspace::exists(self : Workspace, path : String) -> Bool {
  let _ = @fs.kind(self.at(@app.TreePath(path)), follow_symlink=false) catch {
    _ => return false
  }
  true
}

///|
async fn Workspace::convert(self : Workspace) -> Unit {
  self.listed = Some(
    self.server.call(@app.convert_notes_log, self.registered()),
  )
}

///|
/// The exit code and the output of a Git command that can fail.
async fn Workspace::git_result(
  self : Workspace,
  args : Array[String],
) -> (Int32, String) {
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    cwd=self.root.to_string(),
    extra_env={
      "GIT_CONFIG_NOSYSTEM": "1",
      "GIT_CONFIG_GLOBAL": self.at(@app.TreePath("missing-git-config")),
      "GIT_ATTR_NOSYSTEM": "1",
    },
    no_console_window=true,
  )
  (code, out.text() + err.text())
}

///|
fn configure_conversion_steps(
  world : CommentsWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given0("the proposal has Ana's resolved thread in a v0.9.0 notes log", () => {
    world.step(workspace => {
      workspace.bind_proposal("2026-12-06T14:00:00.000Z")
      workspace.write(
        @app.TreePath(notes_log),
        ana_thread_lines().map(notes_form).join("\n") + "\n",
      )
    })
  })
  setup.given1(
    "the notes log also has {int} lines that the conversion does not change",
    (count : Int32) => {
      world.step(workspace => {
        let lines = ana_thread_lines().map(notes_form)
        for index in 0..<count {
          lines.push(other_comment_line(index))
        }
        workspace.write(@app.TreePath(notes_log), lines.join("\n") + "\n")
      })
    },
  )
  setup.given0("the comment log already has the converted lines", () => {
    world.step(workspace => {
      workspace.write(
        @app.TreePath(comments_log),
        ana_thread_lines().join("\n") + "\n",
      )
    })
  })
  setup.given0("the proposal and the notes log are committed on main", () => {
    world.step(workspace => {
      workspace.git([
        "add",
        "--",
        workspace.proposal().to_string(),
        ".mission-control",
      ])
      |> ignore
      workspace.git(["commit", "-m", "Add the proposal and its notes"])
      |> ignore
    })
  })
  setup.when1("branch {string} converts the notes log", (branch : String) => {
    world.step(workspace => {
      workspace.git(["switch", "-c", branch, "main"]) |> ignore
      workspace.convert()
      workspace.git(["add", "-A", "--", ".mission-control"]) |> ignore
      workspace.git(["commit", "-m", "Convert the notes log"]) |> ignore
    })
  })
  setup.when1("branch {string} appends Ben's v0.9.0 reply to the notes log", (
    branch : String,
  ) => {
    world.step(workspace => {
      workspace.git(["switch", "-c", branch, "main"]) |> ignore
      let text = workspace.text_of(notes_log)
      workspace.write(
        @app.TreePath(notes_log),
        text + notes_form(ben_reply_line()) + "\n",
      )
      workspace.git(["add", "--", notes_log]) |> ignore
      workspace.git(["commit", "-m", "Reply on v0.9.0"]) |> ignore
    })
  })
  setup.when2(
    "Git merges {string} into {string} with a modify and delete conflict on the notes log",
    (from : String, into : String) => {
      world.step(workspace => {
        workspace.git(["switch", into]) |> ignore
        let (code, output) = workspace.git_result(["merge", "--no-edit", from])
        let unmerged = workspace.git(["ls-files", "--unmerged", "--", notes_log])
        @expect.expect_all(s => {
          s.expect(code == 0).to_equal(false)
          s.expect(output.contains("CONFLICT (modify/delete)")).to_equal(true)
          s.expect(unmerged == "").to_equal(false)
        })
      })
    },
  )
  setup.when1("the merge keeps the notes log of {string}", (_ : String) => {
    world.step(workspace => {
      workspace.git(["add", "--", notes_log]) |> ignore
      workspace.git(["commit", "--no-edit"]) |> ignore
    })
  })
  setup.when0("the notes log is converted", () => {
    world.step(workspace => {
      workspace.convert() catch {
        _ => workspace.listed = None
      }
    })
  })
  setup.then0(
    "the comment log has Ana's comment and Ben's state with their old identifiers",
    () => {
      world.step(workspace => {
        @expect.expect(workspace.text_of(comments_log)).to_equal(
          ana_thread_lines().join("\n") + "\n",
        )
      })
    },
  )
  setup.then0("the notes log is removed", () => {
    world.step(workspace => {
      @expect.expect(workspace.exists(notes_log)).to_equal(false)
    })
  })
  setup.then0("the reply shows Ana's resolved thread with no problem", () => {
    world.step(workspace => {
      let comments = workspace.listed()
      let thread = only_thread(comments)
      @expect.expect_all(s => {
        s.expect(thread.id().to_string()).to_equal(ana_comment_id)
        s.expect(thread.state).to_equal(Resolved)
        s.expect(comments.notes_log).to_equal(NoNotesLog)
        s.expect(comments.problems.length()).to_equal(0)
      })
    })
  })
  setup.then0("the conversion is refused and no file is written", () => {
    world.step(workspace => {
      let folder = workspace.exists(".mission-control")
      @expect.expect_all(s => {
        s.expect(workspace.listed is None).to_equal(true)
        s.expect(folder).to_equal(false)
      })
    })
  })
  setup.then0("the reply has an old notes log to convert", () => {
    world.step(workspace => {
      let comments = workspace.listed()
      @expect.expect_all(s => {
        s.expect(comments.notes_log).to_equal(NotesLogFound)
        s
        .expect(
          comments.problems.iter().any(problem => problem.contains(notes_log)),
        )
        .to_equal(true)
      })
    })
  })
  setup.then0("the comment log has Ben's v0.9.0 reply unchanged", () => {
    world.step(workspace => {
      let text = workspace.text_of(comments_log)
      let old_log = workspace.exists(notes_log)
      @expect.expect_all(s => {
        s.expect(text.contains(notes_form(ben_reply_line()))).to_equal(true)
        s.expect(old_log).to_equal(false)
      })
    })
  })
  setup.then0(
    "the reply shows Ana's thread with Ben's reply once and no problem",
    () => {
      world.step(workspace => {
        let comments = workspace.listed()
        let threads = comments
          .threads()
          .iter()
          .filter(thread => thread.id().to_string() == ana_comment_id)
          .collect()
        guard threads is [thread] else { fail("Expected Ana's thread once") }
        @expect.expect_all(s => {
          s
          .expect(thread.replies.iter().map(reply => reply.text).collect())
          .to_equal(["Yes, for the first run."])
          s.expect(comments.notes_log).to_equal(NoNotesLog)
          s.expect(comments.problems.length()).to_equal(0)
        })
      })
    },
  )
}
