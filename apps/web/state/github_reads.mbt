///|
#derive(Eq, Debug)
pub(all) struct GitHubReadDraft {
  user : @app.GitHubIdentity
  repository : String
  lists : ReadOnlyArray[@app.GitHubList]
  credential : @app.GitHubReadMethod
}

///|
fn GitHubReadDraft::plan(self : GitHubReadDraft) -> @app.GitHubReadPlan? {
  Some(
    @app.GitHubReadPlan(
      self.user.id,
      self.repository,
      self.lists,
      self.credential,
    ),
  ) catch {
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ReadEvent {
  FromWork(@app.WireRepositorySlug, @app.GitHubList)
  Start(@app.GitHubIdentity)
  Name(String)
  Toggle(@app.GitHubList)
  Credential(@app.GitHubReadMethod)
  Change
}

///|
fn Model::read_event(self : Model, event : ReadEvent) -> (Model, Array[Effect]) {
  let s = self.setup
  let d = s.draft
  if event is FromWork(repo, list) &&
    self.strip is Home &&
    self.home_view is Today {
    let draft = {
      ..Setup::initial().draft,
      role: self.home_persona,
      source_read: Some((repo, list)),
    }
    let view = {
      ..self,
      home_view: Setup,
      setup: {
        ..s,
        return_view: Today,
        screen: None,
        draft,
        account_view: true,
        studio: None,
      },
    }
    return view.request_setup(Status, Some(Profile))
  }
  guard s.screen is Some(Profile) && s.report is Some(report) else {
    return (self, [])
  }
  if event is Start(user) &&
    !d.github.active() &&
    report.data.account is Some(owner) &&
    owner.identities.contains(user) {
    let reading : GitHubReadDraft = {
      user,
      repository: d.source_read.map(v => v.0.to_string()).unwrap_or(""),
      lists: match d.source_read {
        Some((_, list)) => [list]
        None => []
      },
      credential: Pat,
    }
    return self.setup_page(Profile, {
      ..d,
      github: ReadForm,
      reading: Some(reading),
    })
  }
  guard d.reading is Some(old) else { return (self, []) }
  if event is Change {
    let (next, fx) = self.setup_page(Profile, { ..d, github: ReadForm, })
    return (
      { ..next, setup: { ..next.setup, epoch: s.epoch + 1, }, },
      [Call(GitHub(s.epoch, Cancel)), ..fx],
    )
  }
  guard d.github is ReadForm else { return (self, []) }
  let reading = match event {
    Name(repository) => { ..old, repository, }
    Credential(credential) => { ..old, credential, }
    Toggle(list) =>
      {
        ..old,
        lists: if old.lists.contains(list) {
          old.lists.filter(l => l != list)
        } else {
          ReadOnlyArray::from_array([..old.lists, list])
        },
      }
    _ => return (self, [])
  }
  (
    {
      ..self,
      setup: { ..s, problem: None, draft: { ..d, reading: Some(reading), }, },
    },
    [],
  )
}
