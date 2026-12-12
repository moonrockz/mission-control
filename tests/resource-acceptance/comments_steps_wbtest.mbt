///|
/// Give the relocator a historical last binding while the server uses its
/// normal clock to write Ana's comment and Ben's reply.
async fn Workspace::bind_proposal(self : Workspace, at : String) -> Unit {
  let path = self.proposal()
  let binding = @resource.ResourceBound(
    envelope=@resource.Envelope(
      event=@resource.EventId("urn:mc:event:01jf2m00000000000000000001"),
      at=@resource.Timestamp(at),
      by=@resource.Actor("human:ana@example.org"),
    ),
    resource=@resource.ResourceId("urn:mc:res:01jf2m00000000000000000000"),
    location=InWorkspace(@resource.WorkspacePath(path.to_string())),
    fingerprint=@text.fingerprint(self.read_document(path)),
  )
  self.write(@app.TreePath(binding_log), binding.to_line() + "\n")
}

///|
async fn Workspace::range_comment(
  self : Workspace,
  email : String,
  body : String,
  sentence : String,
) -> Unit {
  self.git(["config", "user.email", email]) |> ignore
  let path = self.proposal()
  let text = self.read_document(path)
  guard text.as_str().find(sentence) is Some(offset) else {
    fail("The proposal has no sentence \{sentence}")
  }
  let start = text.code_point_offset(offset)
  let end = text.code_point_offset(offset + sentence.length())
  let comments = self.add_comment(
    Range(path=path.to_string(), start~, end~, exact=sentence),
    body,
  )
  self.original_thread = Some(only_thread(comments).id())
}

///|
async fn Workspace::reply_and_resolve(
  self : Workspace,
  email : String,
  body : String,
) -> Unit {
  self.git(["config", "user.email", email]) |> ignore
  guard self.original_thread is Some(thread) else { fail("No range thread") }
  self.add_comment(Reply(comment=thread), body) |> ignore
  self.server.call(@app.set_thread_state, {
    workspace: self.registered(),
    thread,
    state: Resolved,
  })
  |> ignore
}

///|
async fn Workspace::archive(self : Workspace, folder : @app.TreePath) -> Unit {
  let proposal = self.root.join_tree(self.proposal())
  let archive = self.root.join_tree(folder)
  guard proposal.parent() is Some(change) && archive.parent() is Some(parent) else {
    fail("Expected folders for the change and the archive")
  }
  @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
  @fs.rename(change.to_string(), archive.to_string())
  self.archived = Some(
    @app.TreePath("\{folder.to_string()}/\{proposal.name()}"),
  )
}

///|
async fn Workspace::check_anchor(self : Workspace, sentence : String) -> Unit {
  let thread = only_thread(self.listed())
  guard thread.range is Some(range) && range.position is Some(position) else {
    fail("The saved range has no position")
  }
  let original = @text.TextRange(start=position.start, end=position.end)
  let selectors = @text.RangeSelectors(
    quote=@text.TextQuote(
      exact=range.exact,
      prefix=range.prefix,
      suffix=range.suffix,
    ),
    position=original,
  )
  let text = self.read_document(self.archived())
  guard @text.anchor(text, selectors) is Anchored(found) else {
    fail("The saved range did not anchor in the archived proposal")
  }
  let anchored = text.slice(found)
  @expect.expect_all(s => {
    s.expect(range.exact).to_equal(sentence)
    s.expect(anchored).to_equal(sentence)
    s.expect(found.start() > original.start()).to_equal(true)
  })
}

///|
fn configure_comments_steps(
  world : CommentsWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given1("a proposal at {string}", (path : String) => {
    world.step(workspace => {
      let proposal = @app.TreePath(path)
      workspace.write(proposal, proposal_text)
      workspace.proposal = Some(proposal)
    })
  })
  setup.given1("the proposal has a binding dated {string}", (at : String) => {
    world.step(workspace => workspace.bind_proposal(at))
  })
  let design = "openspec/changes/add-thing/design.html"
  let sheet = "openspec/changes/add-thing/style.css"
  let html = "<link rel='stylesheet' href='style.css'><h1>Terms</h1>"
  let snapshot = async fn(workspace : Workspace) -> @app.ReviewFiles {
    workspace.server.call(@app.read_review_files, {
      workspace: workspace.registered(),
      document: design,
      revision: @text.fingerprint(@text.document_text(html)).as_str(),
      snapshot: None,
    })
  }
  setup.given0(
    "a design with a local style sheet and both an ordinary and a preview comment",
    () => {
      world.step(workspace => {
        workspace.write(@app.TreePath(design), html)
        workspace.write(@app.TreePath(sheet), "h1{color:blue}")
        ignore(workspace.add_comment(Document(path=design), "Review the title"))
        let current = snapshot(workspace)
        ignore(
          workspace.add_comment(
            Preview({
              document: design,
              page: design,
              snapshot: current.snapshot,
              revision: current.revision,
              selection: None,
            }),
            "Check the blue heading",
          ),
        )
      })
    },
  )
  setup.when0("only the style sheet changes", () => {
    world.step(workspace => {
      workspace.write(@app.TreePath(sheet), "h1{color:red}")
    })
  })
  setup.then0(
    "the ordinary comment has no preview and the preview comment belongs to the earlier snapshot",
    () => {
      world.step(workspace => {
        let current = snapshot(workspace)
        let threads = workspace.listed().threads()
        @expect.expect(threads.length()).to_equal(2)
        for thread in threads {
          match thread.preview {
            None =>
              @expect.expect(thread.root.text).to_equal("Review the title")
            Some(context) => {
              @expect.expect(thread.root.text).to_equal(
                "Check the blue heading",
              )
              @expect.expect(context.snapshot != current.snapshot).to_equal(
                true,
              )
              @expect.expect(context.revision).to_equal(current.revision)
              @expect.expect(context.dependencies[0].path).to_equal(sheet)
              @expect.expect(
                context.dependencies[0].digest != current.files[0].fingerprint,
              ).to_equal(true)
            }
          }
        }
      })
    },
  )
  setup.given1("the proposal has a document comment {string}", (body : String) => {
    world.step(workspace => workspace.document_comment(body))
  })
  setup.when3("{string} comments {string} on the sentence {string}", (
    email : String,
    body : String,
    sentence : String,
  ) => world.step(workspace => workspace.range_comment(email, body, sentence)))
  setup.when2("{string} replies {string} and resolves the thread", (
    email : String,
    body : String,
  ) => world.step(workspace => workspace.reply_and_resolve(email, body)))
  setup.when1("the proposal heading changes to {string}", (heading : String) => {
    world.step(workspace => {
      let proposal = workspace.proposal()
      let text = @fs.read_file(workspace.at(proposal)).text()
      workspace.write(proposal, text.replace(old="# Add thing", new=heading))
    })
  })
  setup.when1("the change folder moves to {string}", (folder : String) => {
    world.step(workspace => workspace.archive(@app.TreePath(folder)))
  })
  setup.when0("a different proposal takes the original path", () => {
    world.step(workspace => {
      workspace.write(workspace.proposal(), "# A different change\n")
    })
  })
  setup.when1("the proposal is copied to {string}", (path : String) => {
    world.step(workspace => {
      let text = @fs.read_file(workspace.at(workspace.proposal())).text()
      workspace.write(@app.TreePath(path), text)
    })
  })
  setup.when1("a document comment {string} is added", (body : String) => {
    world.step(workspace => workspace.document_comment(body))
  })
  setup.when0("the workspace comments are listed", () => {
    world.step(workspace => {
      workspace.logs_before_list = Some(workspace.logs())
      workspace.listed = Some(
        workspace.server.call(
          @app.list_workspace_comments,
          workspace.registered(),
        ),
      )
    })
  })
  setup.then1("the only commented document is {string}", (path : String) => {
    world.step(workspace => {
      let comments = workspace.listed()
      @expect.expect_all(s => {
        s
        .expect(comments.documents.iter().map(doc => doc.path).collect())
        .to_equal([path])
        s.expect(comments.detached.length()).to_equal(0)
        s.expect(comments.problems.length()).to_equal(0)
      })
    })
  })
  setup.then0("the resolved thread keeps Ana's comment and Ben's reply", () => {
    world.step(workspace => {
      let thread = only_thread(workspace.listed())
      @expect.expect_all(s => {
        s.expect(Some(thread.id())).to_equal(workspace.original_thread)
        s.expect(thread.state).to_equal(Resolved)
        s.expect(thread.root.by).to_equal("human:ana@example.org")
        s.expect(thread.root.text).to_equal("Is this floor too strict?")
        s
        .expect(
          thread.replies
          .iter()
          .map(comment => (comment.by, comment.text))
          .collect(),
        )
        .to_equal([
          ("human:ben@example.org", "The floor keeps weak proposals out."),
        ])
      })
    })
  })
  setup.then1("the saved range locates {string} in the edited document", (
    sentence : String,
  ) => world.step(workspace => workspace.check_anchor(sentence)))
  setup.then0("listing leaves both logs unchanged", () => {
    world.step(workspace => {
      let logs = workspace.logs()
      @expect.expect(Some(logs)).to_equal(workspace.logs_before_list)
    })
  })
  setup.then0("no document has comments", () => {
    world.step(workspace => {
      @expect.expect(workspace.listed().documents.length()).to_equal(0)
    })
  })
  setup.then0(
    "the thread is detached with the old and archived paths as candidates",
    () => {
      world.step(workspace => {
        let comments = workspace.listed()
        let detached = comments.detached.iter().collect()
        guard detached is [resource] else {
          fail("Expected one detached resource")
        }
        let prior = workspace.proposal().to_string()
        let archived = workspace.archived().to_string()
        let candidates = resource.candidates.iter().collect()
        @expect.expect_all(s => {
          s.expect(resource.last_path).to_equal(Some(prior))
          s.expect(candidates.length()).to_equal(2)
          s.expect(candidates.contains(prior)).to_equal(true)
          s.expect(candidates.contains(archived)).to_equal(true)
          s
          .expect(
            resource.threads.iter().map(thread => thread.root.text).collect(),
          )
          .to_equal(["On the first change"])
        })
      })
    },
  )
  setup.then1("it keeps the comment {string}", (body : String) => {
    world.step(workspace => {
      @expect.expect(only_thread(workspace.listed()).root.text).to_equal(body)
    })
  })
  setup.then1("the comment author is {string}", (author : String) => {
    world.step(workspace => {
      @expect.expect(only_thread(workspace.listed()).root.by).to_equal(author)
    })
  })
}
