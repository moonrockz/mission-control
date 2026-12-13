///|
/// The five screens in the Home checklist.
#derive(Eq, Debug)
pub(all) enum SetupStep {
  Role
  Repository
  Catalog
  People
  ReviewSetup
}

///|
/// Explicit destinations keep the back and skip buttons in checklist order.
pub fn SetupStep::steps() -> ReadOnlyArray[SetupStep] {
  [Role, Repository, Catalog, People, ReviewSetup]
}

///|
/// The step key used by both clients.
pub fn SetupStep::key(self : SetupStep) -> String {
  match self {
    Role => "persona"
    Repository => "repository"
    Catalog => "product"
    People => "people"
    ReviewSetup => "later"
  }
}

///|
/// A change to the draft stays local until Save.
#derive(Eq, Debug)
pub(all) enum SetupEvent {
  Begin(SetupStep)
  Go(SetupStep)
  Edit(SetupDraft)
  Save(@app.SetupAction, SetupStep?)
  Loaded(Int32, @app.SetupAction, Result[@app.SetupReport, String])
  Close
}

///|
/// Raw input for the current form, before the server parses names.
#derive(Eq, Debug)
pub(all) struct SetupDraft {
  role : HomePersona
  path : String
  product : String
  existing : @app.SetupProduct?
  component : String
  kind : @app.PartyKind
  name : String
  identifier : String
  relationship : String
  related : String
  group : @app.PartyKind
  owner_product : @app.SetupProduct?
}

///|
/// The setup session and the last confirmed server state.
#derive(Eq, Debug)
pub struct Setup {
  screen : SetupStep?
  draft : SetupDraft
  report : @app.SetupReport?
  epoch : Int32
  pending : Bool
  destination : SetupStep?
  problem : String?
}

///|
fn Setup::initial() -> Setup {
  {
    screen: None,
    epoch: 0,
    pending: false,
    destination: None,
    problem: None,
    report: None,
    draft: {
      role: Engineer,
      path: "",
      product: "",
      existing: None,
      component: "",
      kind: Team,
      name: "",
      identifier: "",
      relationship: "No relationship",
      related: "",
      group: Organization,
      owner_product: None,
    },
  }
}

///|
/// Read the persisted role without modifying the Account profile.
pub fn Setup::persona(self : Setup) -> HomePersona? {
  let key = self.report.bind(r => r.data.persona)
  HomePersona::all().iter().find_first(p => Some(p.key()) == key)
}

///|
/// Steps without saved data remain available after a skip.
pub fn Setup::saved(self : Setup, screen : SetupStep) -> String? {
  guard self.report is Some(r) else { return None }
  match screen {
    Role => self.persona().map(p => p.label())
    Repository => r.project.map(p => p.name)
    Catalog => r.links().get(0).map(l => l.product.name)
    People => r.data.records.get(0).map(l => l.party.label())
    ReviewSetup => None
  }
}

///|
/// A deferred choice applies only to the relevant project.
pub fn Setup::skipped(self : Setup, screen : SetupStep) -> Bool {
  guard self.report is Some(r) else { return false }
  r.data.skipped
  .iter()
  .any(s => {
    s.step == screen.key() &&
    (
      s.project == r.project.map(p => p.id) ||
      (s.project is None && (screen is Role || screen is Repository))
    )
  })
}

///|
/// Start with the first relevant incomplete step.
pub fn Setup::next_step(self : Setup) -> SetupStep {
  for step in SetupStep::steps() {
    if self.saved(step) is None && !self.skipped(step) {
      return step
    }
  }
  ReviewSetup
}

///|
fn Model::request_setup(
  self : Model,
  action : @app.SetupAction,
  destination : SetupStep?,
) -> (Model, Array[Effect]) {
  let epoch = self.setup.epoch + 1
  let setup = {
    ..self.setup,
    epoch,
    pending: true,
    destination,
    problem: None,
  }
  let project = self.open_id()
  (
    { ..self, setup, },
    [
      Call(
        GuidedSetup(epoch, {
          project,
          workspace: self.active_workspace_id(),
          action,
        }),
      ),
    ],
  )
}

///|
fn Model::setup_event(
  self : Model,
  event : SetupEvent,
) -> (Model, Array[Effect]) {
  let s = self.setup
  match event {
    Begin(screen) => {
      let (home, effects) = self.do_action(SelectStripItem(Home))
      let draft = {
        ..Setup::initial().draft,
        role: self.home_persona,
        path: self.open_project().map(p => p.path).unwrap_or(""),
      }
      let opened = {
        ..home,
        home_view: Today,
        setup: { ..s, screen: None, draft, },
      }
      let (next, calls) = opened.request_setup(Status, Some(screen))
      (next, [..effects, ..calls])
    }
    Go(screen) =>
      (
        { ..self, setup: { ..s, screen: Some(screen), problem: None, }, },
        [Focus(LiveItemTrigger("mc-setup-heading"))],
      )
    Edit(draft) => ({ ..self, setup: { ..s, draft, }, }, [])
    Close =>
      (
        { ..self, setup: { ..s, screen: None, destination: None, }, },
        [Focus(LiveItemTrigger("mc-open-setup"))],
      )
    Save(action, destination) => self.request_setup(action, destination)
    Loaded(epoch, action, result) => {
      guard epoch == s.epoch else { return (self, []) }
      guard result is Ok(report) else {
        let reason = match result {
          Err(text) => text
          Ok(_) => ""
        }
        return (
          {
            ..self,
            setup: {
              ..s,
              screen: if action is Status {
                s.destination
              } else {
                s.screen
              },
              pending: false,
              problem: Some(reason),
            },
          },
          [],
        )
      }
      let setup = {
        ..s,
        pending: false,
        report: Some(report),
        screen: s.destination,
        problem: None,
      }
      let home_persona = setup.persona().unwrap_or(self.home_persona)
      let base = if action is Register(_) &&
        (
          s.report.bind(r => r.project.map(p => p.id)) !=
          report.project.map(p => p.id) ||
          s.report.bind(r => r.workspace.map(ws => ws.id)) !=
          report.workspace.map(ws => ws.id)
        ) {
        Setup::initial().draft
      } else {
        s.draft
      }
      let draft = {
        ..base,
        role: home_persona,
        path: report.workspace
        .map(ws => ws.path)
        .unwrap_or(report.project.map(p => p.path).unwrap_or("")),
        owner_product: if action is Product(link) {
          Some(link.product)
        } else {
          base.owner_product
        },
      }
      let screen = match (action, setup.screen) {
        (Persona(_) | Skip({ step: "persona", .. }), Some(Repository)) if report.project
          is Some(_) => Some(setup.next_step())
        (Register(_), Some(Catalog)) if !report.links().is_empty() =>
          Some(setup.next_step())
        _ => setup.screen
      }
      let mut next = {
        ..self,
        home_persona,
        setup: { ..setup, draft, screen, },
      }
      let effects : Array[Effect] = []
      if report.project is Some(p) &&
        (
          action is Register(_) ||
          (self.open_id() is None && self.strip is Home)
        ) {
        next = next.with_project(p)
        if next.open_id() != Some(p.id) ||
          (
            action is Register(_) &&
            next.active_workspace_id() != report.workspace.map(ws => ws.id)
          ) {
          let place = match report.workspace {
            Some(ws) => Route::WorkspaceRoute(p.id, ws.id)
            None => Route::ProjectRoute(p.id)
          }
          let history = next.history.replace_current({
            ..next.nav_target(),
            route: place,
          })
          next = { ..next, open_place: place, history, }
          let (updated, calls) = next.ensure_workspaces(p.id)
          next = updated
          effects.append(calls)
        }
      }
      if s.destination is Some(_) {
        effects.push(Focus(LiveItemTrigger("mc-setup-heading")))
      } else if s.screen is Some(_) {
        effects.push(Focus(LiveItemTrigger("mc-open-setup")))
      }
      (next, effects)
    }
  }
}
