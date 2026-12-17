///|
/// A normal save consumes its own editor's draft. A change of checkout
/// invalidates the whole set. Never reuse an old offer after a save.
fn SetupSession::after_setup_change(
  self : SetupSession,
  previous : @app.SetupReport,
  action : @app.SetupAction,
) -> Unit {
  let report = self.report
  if previous.project.map(p => p.id) != report.project.map(p => p.id) ||
    previous.workspace.map(ws => ws.id) != report.workspace.map(ws => ws.id) {
    self.suggestions = None
    self.draft = []
    return
  }
  if previous.data != report.data ||
    previous.catalog != report.catalog ||
    previous.repo_setup != report.repo_setup ||
    previous.overviews != report.overviews {
    self.suggestions = None
  }
  self.draft = self.draft.filter(item => {
    if item.problem(report) is Some(_) {
      return false
    }
    match (action, item.choice) {
      (Directory(edit), Owner(Some(kind), name)) =>
        edit.party.kind != kind || edit.party.name.to_lower() != name.to_lower()
      (Register(_), Repository(_)) | (ApplyFactorySetup(_), Factory(_)) => false
      _ => true
    }
  })
}

///|
async fn SetupSession::open_advice(
  self : SetupSession,
  item : @app.SetupAdvice,
) -> Unit raise LaunchFailure {
  // Use current directory and catalog values in the normal review and save paths.
  self.save(Status)
  if !self.draft.contains(item) {
    (self.host.write)(
      Stdout("Setup changed. Check the current answers before continuing."),
    )
    return
  }
  match item.choice {
    Link(product, component) => self.link_product(product, component)
    DraftProduct(title, component) => self.create_product(title, component)
    DefaultPersona(key) => {
      self.preview_personas()
      if self
        .ask(item.preview(self.report) + "\nSave this default persona? [y/N]")
        .to_lower() ==
        "y" {
        self.save(Persona(key))
      }
    }
    Owner(Some(kind), name) => {
      let matches = item.matching_parties(self.report)
      let party : @app.Party = if matches.is_empty() {
        guard self.choose(
            "People & teams · No matching record",
            ["Review a new " + kind.label() + " · " + name],
            enter="go back",
          )
          is Some(_) else {
          return
        }
        { kind, name, identifier: None, }
      } else {
        guard self.choose(
            "People & teams · Review an existing record",
            matches.map(p => p.label()),
            enter="go back",
          )
          is Some(index) else {
          return
        }
        matches[index]
      }
      self.relationships(party, false)
    }
    Owner(None, _) => ()
    Factory(agent) => self.factory(suggested=agent)
    Teams(team) =>
      if self.report.data.account is Some(account) {
        (self.host.write)(
          Stdout(
            "My teams · " + team.label() + " · Toggle to change membership.",
          ),
        )
        self.relationships(account.person, true, team~)
      }
    VerifiedProfile(identity) => {
      (self.host.write)(
        Stdout(
          "My profile · @" +
          identity.login +
          " · ID " +
          identity.id +
          " · Verified at link time",
        ),
      )
      if self.choose("Account", ["Manage my profile"], enter="go back")
        is Some(_) {
        self.account()
      }
    }
    Repository(path) => {
      (self.host.write)(
        Stdout("Repository · " + path + "\n" + self.report.discovery),
      )
      if self.ask("Use this registered repository for setup? [y/N]").to_lower() ==
        "y" {
        self.save(Register(path))
      }
    }
  }
}
