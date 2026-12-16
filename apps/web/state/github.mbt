///|
/// Current Account screen. A credential never enters this model.
#derive(Eq, Debug)
pub(all) enum GitHubPanel {
  Methods
  ReadForm
  ReviewReads(@app.GitHubIdentity, @app.GitHubReadPlan)
  ReadResult(@app.GitHubReadReport)
  Password
  Busy(@app.GitHubIntent)
  Approval(@app.GitHubUserCode, Int32)
  Storage(@app.GitHubStorage)
  Selection(@app.GitHubSelection)
  ReviewLink(@app.GitHubConfirmation)
  Result(String)
  Retry
}

///|
/// Leaving an active panel also retires its private connection state.
pub fn GitHubPanel::active(self : GitHubPanel) -> Bool {
  !(self is (Methods | Result(_) | Retry))
}

///|
fn Model::github_call(
  self : Model,
  intent : @app.GitHubIntent,
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard s.screen is Some(Profile) else { return (self, []) }
  if intent is Cancel {
    let (next, fx) = self.setup_page(Profile, {
      ..Setup::initial().draft,
      role: s.draft.role,
      path: s.draft.path,
      source_read: s.draft.source_read,
    })
    return (
      { ..next, setup: { ..next.setup, epoch: s.epoch + 1, }, },
      [Call(GitHub(s.epoch, Cancel)), ..fx],
    )
  }
  guard !(s.draft.github is (Busy(_) | Approval(_, _))) else {
    return (self, [])
  }
  let epoch = s.epoch + 1
  let draft = { ..s.draft, github: Busy(intent), }
  // Confirmation can commit even if navigation retires the private channel
  // before its reply arrives. Only a fresh read can restore Account details.
  let report = if intent is Confirm(..) { None } else { s.report }
  let refresh_context = if intent is Confirm(..) {
    s.report.map(r => (r.project.map(p => p.id), r.workspace.map(w => w.id)))
  } else {
    s.refresh_context
  }
  (
    {
      ..self,
      setup: { ..s, epoch, draft, report, refresh_context, problem: None, },
    },
    [Call(GitHub(epoch, intent))],
  )
}

///|
fn Model::github_reply(
  self : Model,
  epoch : Int32,
  reply : @app.GitHubAnswer?,
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard epoch == s.epoch &&
    s.screen is Some(Profile) &&
    s.draft.github is (Busy(_) | Approval(_, _)) else {
    return (self, [])
  }
  let base = {
    ..Setup::initial().draft,
    role: s.draft.role,
    path: s.draft.path,
    reading: s.draft.reading,
    source_read: s.draft.source_read,
  }
  if base.reading is Some(draft) && !(reply is Some(Pending(_, _))) {
    let plan = draft.plan()
    match (s.draft.github, reply) {
      (Busy(PrepareReads(_)) | Approval(_, _), Some(ReadReview(id, target))) if Some(
          target,
        ) ==
        plan &&
        id.id == draft.user.id =>
        return self.setup_page(Profile, {
          ..base,
          github: ReviewReads(id, target),
          reading: Some({ ..draft, user: id, }),
        })
      (Busy(CheckReads), Some(ReadResult(report))) if plan is Some(target) &&
        report.matches(target) &&
        report.identity == draft.user =>
        return self.setup_page(Profile, { ..base, github: ReadResult(report), })
      _ => {
        let (retry, effects) = self.setup_page(Profile, {
          ..base,
          github: ReadForm,
        })
        return (
          {
            ..retry,
            setup: {
              ..retry.setup,
              epoch: epoch + 1,
              problem: Some(
                "Could not verify this linked login. Check the credential and connection or reopen Account to refresh the link.",
              ),
            },
          },
          [Call(GitHub(epoch, Cancel)), ..effects],
        )
      }
    }
  }
  match reply {
    Some(ReadResult(_) | ReadReview(_, _)) => self.github_call(Cancel)
    Some(Pending(code, ms)) => {
      let draft = { ..base, github: Approval(code, ms), }
      let effects : Array[Effect] = [Call(GitHub(epoch + 1, Poll))]
      if s.draft.github is Busy(Device | PrepareReads(_)) {
        effects.push(Focus(LiveItemTrigger("mc-github-approval")))
      }
      ({ ..self, setup: { ..s, draft, epoch: epoch + 1, }, }, effects)
    }
    Some(Select(v)) =>
      self.setup_page(Profile, {
        ..base,
        github: Selection(v),
        phase: if v.account is Some(_) || !v.needs_individual {
          Inspect
        } else {
          Find
        },
        selected: v.account.bind(a => a.person),
      })
    Some(Review(r)) =>
      self.setup_page(Profile, {
        ..base,
        github: ReviewLink(r),
        phase: if r.disconnect {
          Disconnect(r.identity)
        } else {
          Confirm
        },
      })
    Some(Storage(v)) =>
      self.setup_page(Profile, { ..base, github: Storage(v), })
    Some(Finished(text)) => {
      let saved = {
        ..self,
        setup: { ..s, report: None, draft: { ..base, github: Result(text), }, },
      }
      saved.request_setup(Status, Some(Profile))
    }
    _ => {
      let (next, fx) = self.setup_page(Profile, base)
      if s.draft.github is Busy(Confirm(..)) {
        let refresh = {
          ..self,
          setup: { ..s, report: None, draft: { ..base, github: Retry, }, },
        }
        return refresh.request_setup(Status, Some(Profile))
      }
      let problem = if s.draft.github is Busy(Token) {
        "Could not verify the token. Check that it is valid and GitHub is reachable. Try again or approve on GitHub."
      } else if s.draft.github is (Busy(Device) | Approval(_, _)) {
        "GitHub approval did not finish. The code may have expired, the request was denied or the connection was lost. Choose Approve on GitHub for a new code or continue locally."
      } else {
        github_retry
      }
      ({ ..next, setup: { ..next.setup, problem: Some(problem), }, }, fx)
    }
  }
}

///|
let github_retry = "The review expired, changed or was refused. Check the current link, retry or continue locally."

///|
fn Model::submit_github(self : Model) -> (Model, Array[Effect]) {
  let draft = self.setup.draft
  match draft.github {
    ReadForm | Password if draft.reading is Some(reading) => {
      guard reading.plan() is Some(plan) else {
        return (
          {
            ..self,
            setup: {
              ..self.setup,
              problem: Some("Enter owner/name and select at least one list."),
            },
          },
          [],
        )
      }
      if plan.credential is Pat && draft.github is ReadForm {
        let (next, _) = self.setup_page(Profile, { ..draft, github: Password, })
        return (next, [Focus(LiveItemTrigger("mc-github-token"))])
      }
      self.github_call(PrepareReads(plan))
    }
    ReviewReads(_, _) => self.github_call(CheckReads)
    Password => self.github_call(Token)
    Selection(v) if draft.phase is Create && v.people().contains(draft.person()) =>
      (
        {
          ..self,
          setup: {
            ..self.setup,
            problem: Some(
              "Choose the existing record or enter a distinct identifier.",
            ),
          },
        },
        [],
      )
    Selection({ needs_individual: false, .. }) =>
      self.github_call(SelectAccount(remember=draft.remember))
    Selection(_) if draft.phase is (Inspect | Create) =>
      self.github_call(
        Select(
          draft.person(),
          existing=draft.selected is Some(_),
          remember=draft.remember,
        ),
      )
    ReviewLink(r) =>
      self.github_call(Confirm(existing=r.existing, remember=r.remember))
    _ => (self, [])
  }
}
