///|
async test "two overlapping GitHub confirmations commit one event per reviewed revision" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    let entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
    let link : @app.IdentityLink = {
      person: { kind: Individual, name: "Sam", identifier: None, },
      identity: { id: "7501", login: "sam", },
    }
    let machine = FakeMachine::FakeMachine(on_run=call => {
      guard call.program == @core.ToolName::gh() &&
        call.args == github_user_args else {
        return NotInstalled
      }
      ignore(entered.try_put(()) catch { _ => false })
      Exited(
        code=0,
        stdout=ToJson::to_json(link.identity).stringify(),
        stderr="",
      )
    })
    @async.with_task_group(group => {
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states=FolderStates(group, check=folder_state),
        machine=machine as &Machine,
        now=case.app.now,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
      )
      for
        index, action in [
          @app.SetupAction::LinkNew(link),
          ConfirmExisting(link),
        ] {
        let save = async fn() -> String? {
          try {
            ignore(
              app.guided_setup({ project: None, workspace: None, action, }),
            )
            None
          } catch {
            Refusal(message) => Some(message)
          }
        }
        // Neither call may write until both have read the same snapshot.
        app.config_write_lock.acquire()
        let first = group.spawn(save)
        let second = group.spawn(save)
        entered.get()
        entered.get()
        app.config_write_lock.release()
        let results = [first.wait(), second.wait()]
        assert_eq(results.filter(r => r is None).length(), 1)
        assert_true(
          results.contains(
            Some("The GitHub link or Individual changed. Review it again."),
          ),
        )
        let saved = read_stored_setup(path)
        assert_eq(saved.history.length(), index + 1)
        assert_eq(saved.data.account.unwrap().identities, [link.identity])
      }
    })
  })
}

///|
async test "GitHub link history survives restart and disconnect and rejects stale reviews" {
  with_case(async fn(case) {
    let path = case.app.folder.file("setup.json")
    let person : @app.Party = {
      kind: Individual,
      name: "Sam",
      identifier: None,
    }
    let identity : @app.GitHubIdentity = {
      id: "9007199254740993",
      login: "sam",
    }
    let link : @app.IdentityLink = { person, identity, }
    let request : @app.SetupRequest = {
      project: None,
      workspace: None,
      action: LinkNew(link),
    }
    let same = @app.SetupRequest::{ ..request, action: ConfirmExisting(link), }
    let remove = @app.SetupRequest::{ ..request, action: Unlink(identity), }
    let subject = @app.GitHubUserId(identity.id)
    let active = Ref(identity)
    let machine = FakeMachine::FakeMachine(on_run=call => {
      guard call.program == @core.ToolName::gh() &&
        call.args == github_user_args else {
        return NotInstalled
      }
      Exited(
        code=0,
        stdout=ToJson::to_json(active.val).stringify(),
        stderr="synthetic-private-diagnostic",
      )
    })
    @async.with_task_group(group => {
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states=FolderStates(group, check=folder_state),
        machine=machine as &Machine,
        now=case.app.now,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
      )
      let first = app.guided_setup(request)
      assert_eq(first.data.account.unwrap().identities, [identity])
      let old = read_stored_setup(path)
      let change = old.github_review(same.action, Some(identity)).unwrap()
      let removal = old.github_review(remove.action, None).unwrap()
      let before = @fs.read_file(path).text()
      active.val = { ..identity, id: "9007199254740992", }
      assert_true(
        (Some(app.guided_setup(same)) catch { Refusal(_) => None }) is None,
      )
      assert_eq(@fs.read_file(path).text(), before)
      active.val = identity
      ignore(app.guided_setup(remove))
      let gone = read_stored_setup(path)
      let new_link = gone.github_review(same.action, Some(identity)).unwrap()
      assert_eq(gone.data.account.unwrap().identities, [])
      assert_eq(gone.data.records, first.data.records)
      assert_eq(gone.history.length(), 2)
      ignore(app.guided_setup(same))
      let latest = read_stored_setup(path)
      assert_eq(latest.data, first.data)
      assert_eq(latest.account_id(), old.account_id())
      let revision = latest.revision(subject)
      let proof = @core.GitHubLinkEvidence::Verified(GitHubCli, identity)
      for
        (review, evidence) in [
          (change, proof),
          (removal, Disconnect),
          (new_link, proof),
        ] {
        let stale = Some(
          review.confirm(latest.data, latest.account_id(), revision, evidence),
        ) catch {
          _ => None
        }
        assert_true(stale is None)
      }
      // A confirmed update can change credential handling even when the
      // displayed login and Individual remain the same.
      ignore(app.guided_setup(same))
      let updated = read_stored_setup(path)
      assert_true(updated.revision(subject) != revision)
      assert_eq(updated.data, latest.data)
    })
    // A different server reads the same private file and saves a preference.
    let report = case.app.guided_setup({
      ..request,
      action: Persona("architect"),
    })
    let reopened = read_stored_setup(path)
    assert_eq(reopened.history.map(e => e.action), [
      "link", "disconnect", "link", "update",
    ])
    assert_eq(report.data.account.unwrap().identities, [identity])
    assert_true(
      reopened.history
      .iter()
      .all(e => {
        e.account_id == reopened.account_id().unwrap().to_string() &&
        e.subject == identity.id &&
        e.provider == "github.com" &&
        e.actor == "local" &&
        e.outcome == "saved"
      }),
    )
    let public_json = ToJson::to_json(report).stringify()
    assert_false(public_json.contains("github_history"))
    assert_false(
      public_json.contains(reopened.account_id().unwrap().to_string()),
    )
    let bytes = @fs.read_file(path).text()
    assert_false(bytes.contains("synthetic-private-diagnostic"))
    for
      damaged in [
        bytes.replace(old="github.com", new="other.example"),
        bytes.replace(old="\"update\"", new="\"disconnect\""),
        bytes.replace(old="\"saved\"", new="\"other\""),
        bytes.replace(
          old="\"github_history\":",
          new="\"github_history\":[],\"github_history\":",
        ),
      ] {
      assert_true(damaged != bytes)
      write_private(path, damaged)
      assert_true(
        (Some(
          case.app.guided_setup({ ..request, action: Persona("engineer"), }),
        ) catch {
          Refusal(_) => None
        })
        is None,
      )
      assert_eq(@fs.read_file(path).text(), damaged)
    }
  })
}
