///|
/// Current Account screen. A credential never enters this model.
#derive(Eq, Debug)
pub(all) enum GitHubPanel {
  Methods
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
  (
    { ..self, setup: { ..s, epoch, draft, report, problem: None, }, },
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
  }
  match reply {
    Some(Pending(code, ms)) => {
      let draft = { ..base, github: Approval(code, ms), }
      let effects : Array[Effect] = [Call(GitHub(epoch + 1, Poll))]
      if s.draft.github is Busy(Device) {
        effects.push(Focus(LiveItemTrigger("mc-github-approval")))
      }
      ({ ..self, setup: { ..s, draft, epoch: epoch + 1, }, }, effects)
    }
    Some(Select(v)) =>
      self.setup_page(Profile, {
        ..base,
        github: Selection(v),
        phase: if v.account is Some(_) {
          Inspect
        } else {
          Find
        },
        selected: v.account.map(a => a.person),
      })
    Some(Review(r)) =>
      self.setup_page(Profile, {
        ..base,
        github: ReviewLink(r),
        phase: if r.disconnect {
          Disconnect(r.link.identity)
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
