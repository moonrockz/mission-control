///|
/// The screens in the Home checklist.
#derive(Eq, Debug)
pub(all) enum SetupStep {
  Profile
  Role
  Teams
  Repository
  Factory
  Catalog
  People
  ReviewSetup
}

///|
/// Explicit destinations keep the back and skip buttons in checklist order.
pub fn SetupStep::steps() -> ReadOnlyArray[SetupStep] {
  [Profile, Role, Teams, Repository, Factory, Catalog, People, ReviewSetup]
}

///|
/// The step key used by both clients.
pub fn SetupStep::key(self : SetupStep) -> String {
  match self {
    Profile => "profile"
    Teams => "teams"
    Role => "persona"
    Repository => "repository"
    Factory => "factory"
    Catalog => "product"
    People => "people"
    ReviewSetup => "later"
  }
}

///|
/// The sections of the shared People directory.
#derive(Eq, Debug)
pub(all) enum PeopleSection {
  Directory
  Teams
  Organization
  Roles
  Responsibilities
}

///|
/// Sections in sidebar order.
pub fn PeopleSection::all() -> ReadOnlyArray[PeopleSection] {
  [Directory, Teams, Organization, Roles, Responsibilities]
}

///|
/// The heading and navigation label of this section.
pub fn PeopleSection::label(self : PeopleSection) -> String {
  match self {
    Directory => "Directory"
    Teams => "Teams"
    Organization => "Organization"
    Roles => "Roles"
    Responsibilities => "Responsibilities"
  }
}

///|
/// The user's choice while GitHub approval is pending.
#derive(Eq, Debug)
pub(all) enum GitHubCopy {
  CopyOnly
  CopyAndOpen
}

///|
/// A change to the draft stays local until Save.
#derive(Eq, Debug)
pub(all) enum SetupEvent {
  Assist(SetupAssistEvent)
  GitHub(@app.GitHubIntent)
  GitHubReply(Int32, @app.GitHubAnswer?)
  CopyUserCode(GitHubCopy)
  ShowToken
  RepositoryRead(ReadEvent)
  Remember(Bool)
  Browse(PeopleSection)
  Resume
  Checklist
  SelectProject(@app.ProjectId)
  Begin(SetupStep)
  Account(SetupStep)
  Studio(@app.CatalogSource)
  Phase(SetupPhase)
  ViewRecord(@app.Party)
  Choose(@app.Party)
  Association(AssociationEvent)
  New(@app.PartyKind)
  Toggle(@app.PartyLink)
  Go(SetupStep)
  Edit(SetupEdit)
  Submit(SetupStep, SetupStep?)
  Save(@app.SetupAction, SetupStep?)
  Loaded(Int32, @app.SetupAction, Result[@app.SetupReport, String])
  Close
}

///|
/// The active part of a setup step.
#derive(Eq, Debug)
pub(all) enum SetupPhase {
  Start
  Find
  Create
  Inspect
  Configure
  Confirm
  /// A GitHub link without an Individual.
  Alone
  /// The user reviews a directory record as their own Individual.
  Own
  Disconnect(@app.GitHubIdentity)
  Saved
}

///|
/// Raw input for the current form, before the server parses names.
#derive(Eq, Debug)
pub(all) struct SetupDraft {
  github : GitHubPanel
  reading : GitHubReadDraft?
  source_read : (@app.WireRepositorySlug, @app.GitHubList)?
  remember : Bool
  role : HomePersona
  path : String
  product : String
  association : AssociationDraft
  kind : @app.PartyKind
  name : String
  identifier : String
  phase : SetupPhase
  search : String
  bundle : String
  document : String
  description : String
  version : String
  selected : @app.Party?
  toggled : ReadOnlyArray[@app.PartyLink]
  factory_agents : ReadOnlyArray[@app.FactoryAgentId]
  factory_profile : @app.FactoryProfileId
  openspec_schema : @app.OpenSpecSchemaId?
  update_gitattributes : Bool
  run_openspec_init : Bool
}

///|
/// Changes carry only the edited field. Two events can arrive before the next render.
#derive(Eq, Debug)
pub(all) enum SetupEdit {
  Role(HomePersona)
  Path(String)
  Product(String)
  Name(String)
  Identifier(String)
  Search(String)
  Bundle(String)
  Document(String)
  Description(String)
  Version(String)
  ToggleAgent(@app.FactoryAgentId)
  FactoryProfile(@app.FactoryProfileId)
  OpenSpecSchema(@app.OpenSpecSchemaId?)
  UpdateGitattributes(Bool)
  RunOpenSpecInit(Bool)
}

///|
fn SetupDraft::edit(self : SetupDraft, change : SetupEdit) -> SetupDraft {
  match change {
    Role(role) => { ..self, role, }
    Path(path) => { ..self, path, }
    Product(product) => { ..self, product, }
    Name(name) => { ..self, name, toggled: [], }
    Identifier(identifier) => { ..self, identifier, toggled: [], }
    Search(search) => { ..self, search, }
    Bundle(bundle) => { ..self, bundle, }
    Document(document) => { ..self, document, }
    Description(description) => { ..self, description, }
    Version(version) => { ..self, version, }
    ToggleAgent(agent) => {
      let next = if self.factory_agents.contains(agent) {
        self.factory_agents.filter(a => a != agent)
      } else {
        ReadOnlyArray::from_array(
          @app.FactoryAgentId::all()
          .iter()
          .filter(a => a == agent || self.factory_agents.contains(a))
          .to_array(),
        )
      }
      { ..self, factory_agents: next, }
    }
    FactoryProfile(factory_profile) => { ..self, factory_profile, }
    OpenSpecSchema(openspec_schema) =>
      {
        ..self,
        openspec_schema,
        run_openspec_init: if openspec_schema is None {
          false
        } else {
          self.run_openspec_init
        },
      }
    UpdateGitattributes(update_gitattributes) =>
      { ..self, update_gitattributes, }
    RunOpenSpecInit(run_openspec_init) => { ..self, run_openspec_init, }
  }
}

///|
/// Build the canonical factory setup selection from the current draft.
pub fn SetupDraft::factory_selection(
  self : SetupDraft,
) -> @app.RepoFactorySelection {
  {
    agents: self.factory_agents,
    profile: self.factory_profile,
    openspec_schema: self.openspec_schema,
    update_gitattributes: self.update_gitattributes,
    run_openspec_init: self.run_openspec_init,
  }
}

///|
fn optional_setup_text(raw : String) -> String? {
  let text = raw.trim().to_owned()
  if text.is_empty() {
    None
  } else {
    Some(text)
  }
}

///|
/// The exact entry under review.
pub fn SetupDraft::person(self : SetupDraft) -> @app.Party {
  self.selected.unwrap_or({
    kind: self.kind,
    name: self.name.trim().to_owned(),
    identifier: optional_setup_text(self.identifier),
  })
}

///|
/// Explicit review uses the same projection as the terminal.
pub fn SetupDraft::directory(
  self : SetupDraft,
  data : @app.SetupData,
) -> @app.DirectoryEdit {
  data.review_directory(self.person(), self.toggled)
}

///|
fn SetupDraft::submission(
  self : SetupDraft,
  step : SetupStep,
  report : @app.SetupReport,
) -> @app.SetupAction {
  match step {
    Role => Persona(self.role.key())
    Repository => Register(self.path)
    Factory =>
      if self.phase is Confirm &&
        report.factory_preview is Some(preview) &&
        preview.refusals.is_empty() {
        ApplyFactorySetup({
          target: preview.target,
          selection: preview.selection,
          preview_digest: preview.digest,
        })
      } else {
        PreviewFactorySetup(self.factory_selection())
      }
    Catalog => Status // AssociationEvent owns both review gates.
    People if self.phase is Own =>
      ChooseIndividual({ person: self.person(), before: report.data.person(), })
    People | Teams => Directory(self.directory(report.data))
    Profile => Status
    ReviewSetup =>
      Skip({ project: report.project.map(p => p.id), step: "finished", })
  }
}

///|
/// Resolve resume from a fresh report. Explicit navigation keeps its destination.
#derive(Eq, Debug)
pub(all) enum SetupDestination {
  NextIncomplete
  Overview
  AtStep(SetupStep)
  Outside
}

///|
/// The setup session and the last confirmed server state.
#derive(Eq, Debug)
pub struct Setup {
  return_view : HomeView
  priv paused_repository : RepositoryDraft?
  priv place : Route
  priv buffers : ReadOnlyArray[SetupBuffer]
  panel : SetupPanel
  edits : ReadOnlyArray[(SetupStep, SetupDraft)]
  staged : ReadOnlyArray[@app.SetupAdvice]
  people : PeopleSection
  account_view : Bool
  studio : @app.CatalogSource?
  screen : SetupStep?
  draft : SetupDraft
  report : @app.SetupReport?
  epoch : Int32
  pending : Bool
  destination : SetupDestination
  problem : String?
}

///|
fn Setup::initial() -> Setup {
  {
    return_view: Today,
    paused_repository: None,
    place: NoRoute,
    buffers: [],
    panel: Closed,
    edits: [],
    staged: [],
    screen: None,
    people: Directory,
    account_view: false,
    studio: None,
    epoch: 0,
    pending: false,
    destination: Outside,
    problem: None,
    report: None,
    draft: {
      github: Methods,
      reading: None,
      source_read: None,
      remember: false,
      role: Engineer,
      path: "",
      product: "",
      association: AssociationDraft::initial(),
      kind: Team,
      name: "",
      identifier: "",
      phase: Start,
      search: "",
      bundle: "kb",
      document: "",
      description: "",
      version: "",
      selected: None,
      toggled: [],
      factory_agents: [Claude, Codex],
      factory_profile: Moonbit,
      openspec_schema: None,
      update_gitattributes: true,
      run_openspec_init: false,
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
    Profile =>
      r.data.account.map(a => {
        a.person.map(p => p.label()).unwrap_or("GitHub identity")
      })
    Teams =>
      r.data
      .person()
      .bind(person => {
        let count = r.data.records
          .iter()
          .filter(l => l.party == person && l.relation is Some(MemberOf(_)))
          .count()
        if count == 0 {
          None
        } else {
          Some("\{count} teams")
        }
      })
    Role => self.persona().map(p => p.label())
    Repository => r.project.map(p => p.name)
    Factory =>
      r.repo_setup.bind(rs => {
        match rs.factory {
          Healthy(summary) => Some(summary)
          _ => None
        }
      })
    Catalog => {
      if !r.project_complete() {
        return None
      }
      let count = r.resolve_products(r.links().map(l => l.product)).products.length()
      Some(if count == 1 { "1 Product" } else { "\{count} Products" })
    }
    People => r.data.records.get(0).map(l => l.party.label())
    ReviewSetup => None
  }
}

///|
/// A deferred choice applies only to the relevant project.
pub fn Setup::skipped(self : Setup, screen : SetupStep) -> Bool {
  guard self.report is Some(r) else { return false }
  if screen is Catalog {
    return false
  }
  r.data.skipped
  .iter()
  .any(s => {
    (s.step == screen.key() || (screen is ReviewSetup && s.step == "finished")) &&
    (
      s.project == r.project.map(p => p.id) ||
      (
        s.project is None &&
        (
          screen is Role ||
          screen is Repository ||
          screen is Profile ||
          screen is Teams
        )
      )
    )
  })
}

///|
/// Start with the first relevant incomplete step. Teams need an Individual.
pub fn Setup::next_step(self : Setup) -> SetupStep {
  if self.saved(Repository) is Some(_) && self.saved(Catalog) is None {
    return Catalog
  }
  for step in SetupStep::steps() {
    if step is Teams && self.report.bind(r => r.data.person()) is None {
      continue
    }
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
    place: self.setup.report.map(setup_report_place).unwrap_or(self.setup.place),
    panel: Closed,
    epoch,
    pending: true,
    destination: match destination {
      Some(step) => AtStep(step)
      None => Outside
    },
    problem: None,
  }
  (
    { ..self, setup, },
    [
      Call(
        GuidedSetup(epoch, {
          project: setup.place.project(),
          workspace: setup.place.workspace(),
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
  if self.demo_project() is Some(_) &&
    !s.account_view &&
    event
    is (Resume
    | Account(_)
    | Begin(_)
    | Go(_)
    | Submit(_, _)
    | Assist(_)
    | Edit(_)
    | Save(Skip(_), _)) {
    return (self, [])
  }
  // All sections share one directory read. Keep its pending state or retry
  // message when the user changes sections before the data arrives.
  if event is Browse(people) && s.report is None {
    return (
      { ..self, setup: { ..s, people, }, },
      [Focus(LiveItemTrigger(main_title_id))],
    )
  }
  // A Studio write and its reply must stay with the originating editor.
  // Tab switches keep the editor parked while the write finishes.
  if s.pending && s.screen is Some(Catalog) && !(event is Loaded(_, _, _)) {
    return (self, [])
  }
  if s.pending &&
    !(event is Loaded(_, _, _) ||
    event is Begin(_) ||
    event is Account(_) ||
    event is Close) {
    return (self, [])
  }
  // Section changes replace the draft. Only a fresh report can restore
  // the Account choices after confirmation invalidated the previous one.
  if s.report is None && event is (GitHub(_) | ShowToken) {
    return (self, [])
  }
  if s.panel.visible() &&
    !(event is (Assist(_) | Begin(_) | Resume | Account(_) | Close)) {
    return (self, [])
  }
  let (next, fx) = self.update_setup(event)
  if event is (Edit(_) | Toggle(_) | New(_) | Choose(_)) ||
    (event is Phase(_) && next.setup.screen is Some(page) && s.has_edits(page)) {
    return ({ ..next, setup: next.setup.remember_step(), }, fx)
  }
  (next, fx)
}

///|
fn Model::update_setup(
  self : Model,
  event : SetupEvent,
) -> (Model, Array[Effect]) {
  let s = self.setup
  match event {
    Assist(event) => self.assist_event(event)
    CopyUserCode(choice) => {
      guard s.screen is Some(Profile) && s.draft.github is Approval(_, _) else {
        return (self, [])
      }
      (self, [CopyGitHubCode(choice)])
    }
    RepositoryRead(event) => self.read_event(event)
    GitHub(intent) => self.github_call(intent)
    GitHubReply(epoch, reply) => self.github_reply(epoch, reply)
    ShowToken => {
      let (next, _) = self.setup_page(Profile, { ..s.draft, github: Password, })
      (next, [Focus(LiveItemTrigger("mc-github-token"))])
    }
    Remember(remember) =>
      ({ ..self, setup: { ..s, draft: { ..s.draft, remember, }, }, }, [])
    Browse(people) => {
      let next = {
        ..self,
        setup: {
          ..s,
          people,
          screen: None,
          draft: Setup::initial().draft,
          account_view: false,
          problem: None,
        },
      }
      (next, [Focus(LiveItemTrigger(main_title_id))])
    }
    Studio(source) => {
      if self.products_authoring.draft is Some(_) {
        return (
          {
            ..self,
            setup: {
              ..s,
              problem: Some("Save or close your open Studio draft first."),
            },
          },
          [],
        )
      }
      let target = source.target
      guard self.find(target.project) is Some(_) else {
        return (
          {
            ..self,
            setup: { ..s, problem: Some("The source project is unavailable."), },
          },
          [],
        )
      }
      let base = {
        ..self,
        strip: Products,
        products_mode: Catalog,
        setup: { ..s, screen: None, studio: Some(source), },
        pending_today_nav: None,
      }
      let (moved, fx) = base
        .with_products_load(target.workspace, Idle)
        .show_workspace(target.project, target.workspace, record=true)
      let (loaded, ws) = moved.ensure_workspaces(target.project)
      let (ready, products) = loaded.ensure_products(
        target.project,
        target.workspace,
      )
      let next = {
        ..ready,
        products_selection: SelectedProduct(source.bundle, source.document),
      }
      (
        { ..next, history: self.history.push(next.nav_target()), },
        [..fx, ..ws, ..products],
      )
    }
    SelectProject(id) => {
      guard self.strip is Home &&
        self.home_view is Setup &&
        !self.setup_project_locked() &&
        self.setup_project_id() != Some(id) &&
        self.activity_projects().iter().any(p => p.id == id) else {
        return (self, [])
      }
      self.read_setup(self.setup_place(Some(id)))
    }
    Checklist =>
      (
        {
          ..self,
          setup: {
            ..s,
            screen: None,
            account_view: false,
            panel: Closed,
            draft: { ..Setup::initial().draft, path: s.draft.path, },
            problem: None,
            destination: Outside,
          },
        },
        [Focus(LiveItemTrigger("mc-setup-heading"))],
      )
    Resume | Begin(_) | Account(_) => {
      let (home, effects) = self.do_action(SelectStripItem(Home))
      let draft = {
        ..Setup::initial().draft,
        role: self.home_persona,
        path: s.draft.path,
      }
      let opened = {
        ..home,
        home_view: Setup,
        account_menu_open: false,
        setup: {
          ..s,
          return_view: if self.home_view is Setup {
            s.return_view
          } else {
            self.home_view
          },
          studio: None,
          account_view: event is Account(_),
          screen: None,
          draft,
        },
      }
      let (next, calls) = opened.request_setup(Status, None)
      let destination : SetupDestination = match event {
        Begin(screen) | Account(screen) => AtStep(screen)
        _ if s.screen is Some(page) && s.has_edits(page) => AtStep(page)
        _ => NextIncomplete
      }
      let next = { ..next, setup: { ..next.setup, destination, }, }
      (next, [..effects, ..calls])
    }
    Go(screen) => {
      let seeded = Setup::initial().draft
      let (factory_agents, factory_profile, openspec_schema) = match
        s.report.bind(r => r.repo_setup) {
        Some(rs) =>
          (
            if !rs.agents.is_empty() {
              rs.agents
            } else {
              s.draft.factory_agents
            },
            rs.profile.unwrap_or(s.draft.factory_profile),
            match rs.openspec_schema {
              Some(schema) => Some(schema)
              None => s.draft.openspec_schema
            },
          )
        None =>
          (
            s.draft.factory_agents,
            s.draft.factory_profile,
            s.draft.openspec_schema,
          )
      }
      self.setup_page(
        screen,
        s.restore_step(screen, {
          ..seeded,
          role: self.home_persona,
          path: s.draft.path,
          factory_agents,
          factory_profile,
          openspec_schema,
          update_gitattributes: s.draft.update_gitattributes,
          run_openspec_init: s.draft.run_openspec_init,
        }),
      )
    }
    Phase(phase) =>
      self.setup_page(s.screen.unwrap_or(Profile), { ..s.draft, phase, })
    New(kind) =>
      self.setup_page(s.screen.unwrap_or(People), {
        ..s.draft,
        phase: Create,
        kind,
        name: "",
        identifier: "",
        selected: None,
        toggled: [],
      })
    Association(event) => self.association_event(event)
    ViewRecord(p) | Choose(p) =>
      self.setup_page(
        if event is ViewRecord(_) {
          People
        } else {
          s.screen.unwrap_or(People)
        },
        {
          ..s.draft,
          phase: Inspect,
          kind: p.kind,
          selected: Some(p),
          toggled: [],
        },
      )
    Toggle(link) => {
      let old = s.draft.toggled
      let toggled = if old.contains(link) {
        old.filter(l => l != link)
      } else {
        ReadOnlyArray::from_array([..old, link])
      }
      ({ ..self, setup: { ..s, draft: { ..s.draft, toggled, }, }, }, [])
    }
    Edit(change) =>
      ({ ..self, setup: { ..s, draft: s.draft.edit(change), }, }, [])
    Submit(step, destination) => {
      if step is Catalog {
        return (self, [])
      }
      if step is Profile {
        return self.submit_github()
      }
      guard !s.pending && s.screen == Some(step) && s.report is Some(report) else {
        return (self, [])
      }
      let d = s.draft
      if step is Repository && self.products_authoring.draft is Some(_) {
        return (
          {
            ..self,
            setup: {
              ..s,
              problem: Some(
                "Save or close your open Studio draft before changing repositories.",
              ),
            },
          },
          [],
        )
      }
      if step is People && d.phase is Create {
        if report.data.has_party(d.person()) {
          return (
            {
              ..self,
              setup: {
                ..s,
                problem: Some(
                  "Choose the existing record or enter a distinct identifier.",
                ),
              },
            },
            [],
          )
        }
        return self.setup_page(step, { ..d, phase: Configure, })
      }
      if !(d.phase is (Confirm | Own)) && (step is People || step is Teams) {
        if step is People &&
          d.selected is None &&
          report.data.has_party(d.person()) {
          return (
            {
              ..self,
              setup: {
                ..s,
                problem: Some(
                  "This record exists. Choose it in the directory or enter a different identifier.",
                ),
              },
            },
            [],
          )
        }
        return self.setup_page(step, { ..d, phase: Confirm, })
      }
      let action = d.submission(step, report)
      self.request_setup(
        action,
        match action {
          PreviewFactorySetup(_) | ApplyFactorySetup(_) | Directory(_) =>
            Some(step)
          _ if s.account_view => Some(Profile)
          ChooseIndividual(_) => Some(step)
          _ => destination
        },
      )
    }
    Close => self.leave_setup()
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
                match s.destination {
                  Outside | Overview => None
                  AtStep(page) => Some(page)
                  NextIncomplete => Some(Profile)
                }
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
      let auto = report.first_use &&
        s.epoch == 1 &&
        self.strip is Home &&
        self.home_view is Today &&
        self.open_id() is None &&
        s.destination is Outside &&
        action is Status
      let place = setup_report_place(report)
      let current = if action is Register(_) {
        s.forget_step(Repository)
      } else {
        s
      }
      let bound = current.change_place(place)
      let setup = {
        ..s,
        place,
        buffers: bound.buffers,
        edits: bound.edits.map(entry => {
          let (page, edit) = entry
          if page is Catalog {
            (page, { ..edit, association: edit.association.refreshed(report), })
          } else {
            entry
          }
        }),
        pending: false,
        report: Some(report),
        staged: bound.staged.filter(row => row.problem(report) is None),
        screen: if auto {
          Some(Profile)
        } else {
          match s.destination {
            Outside | Overview => None
            AtStep(page) => Some(page)
            NextIncomplete =>
              Some(Setup::next_step({ ..s, report: Some(report), }))
          }
        },
        problem: if s.draft.github is Retry {
          Some(github_retry)
        } else {
          None
        },
      }
      let home_persona = setup.persona().unwrap_or(self.home_persona)
      let base = if s.draft.github is Retry {
        { ..s.draft, github: Methods, }
      } else if s.place != place && !s.account_view {
        Setup::initial().draft
      } else {
        s.draft
      }
      let seeded_agents = match (action, report.repo_setup) {
        (Status | Register(_) | ApplyFactorySetup(_), Some(rs)) if !rs.agents.is_empty() =>
          rs.agents
        _ => base.factory_agents
      }
      let seeded_profile = match (action, report.repo_setup) {
        (Status | Register(_) | ApplyFactorySetup(_), Some(rs)) if rs.profile
          is Some(p) => p
        _ => base.factory_profile
      }
      let seeded_schema = match (action, report.repo_setup) {
        (Status | Register(_) | ApplyFactorySetup(_), Some(rs)) if rs.openspec_schema
          is Some(s) => Some(s)
        _ => base.openspec_schema
      }
      let draft = {
        ..base,
        role: home_persona,
        path: report.workspace
        .map(ws => ws.path)
        .unwrap_or(report.project.map(p => p.path).unwrap_or("")),
        factory_agents: seeded_agents,
        factory_profile: seeded_profile,
        openspec_schema: seeded_schema,
        phase: match action {
          PreviewCreation(_) | PreviewFactorySetup(_) => Confirm
          Product(_)
          | CreateReviewed(_)
          | ApplyFactorySetup(_)
          | Directory(_) => Saved
          ChooseIndividual(_) if !s.account_view => Saved
          _ => Start
        },
        selected: match action {
          Directory(edit) => Some(edit.party)
          ChooseIndividual(choice) if !s.account_view => Some(choice.person)
          _ if setup.screen is Some(Teams) => report.data.person()
          _ => None
        },
        toggled: [],
      }
      let screen = match (action, setup.screen) {
        (Persona(_) | Skip({ step: "persona", .. }), Some(Teams)) if report.data.person()
          is None =>
          if report.project is Some(_) {
            if setup.saved(Factory) is None && !setup.skipped(Factory) {
              Some(SetupStep::Factory)
            } else {
              Some(SetupStep::Catalog)
            }
          } else {
            Some(Repository)
          }
        (Skip({ step: "teams", .. }), Some(Repository)) if report.project
          is Some(_) =>
          if setup.saved(Factory) is None && !setup.skipped(Factory) {
            Some(SetupStep::Factory)
          } else {
            Some(SetupStep::Catalog)
          }
        (Persona(_) | Skip({ step: "persona", .. }), Some(Repository)) if report.project
          is Some(_) => Some(setup.next_step())
        (Register(_), Some(SetupStep::Factory)) if setup.saved(Factory)
          is Some(_) =>
          if report.project_complete() {
            Some(setup.next_step())
          } else {
            Some(SetupStep::Catalog)
          }
        (Register(_), Some(SetupStep::Catalog)) if report.project_complete() =>
          Some(setup.next_step())
        _ => setup.screen
      }
      let setup = match action {
        Skip({ step: "finished", .. }) => setup.end_assist()
        Skip({ step: "later", .. }) => setup
        Persona(_) => setup.forget_step(Role)
        Product(_) | CreateReviewed(_) | ConfirmLinks(_) =>
          setup.forget_step(Catalog)
        ApplyFactorySetup(_) => setup.forget_step(Factory)
        Directory(_) => setup.forget_step(s.screen.unwrap_or(People))
        ChooseIndividual(_) => setup.forget_step(People)
        Skip(_) => setup.forget_step(s.screen.unwrap_or(ReviewSetup))
        _ => setup
      }
      let draft = match (screen, action) {
        (Some(Catalog), PreviewCreation(_)) if report.creation is Some(review) =>
          {
            ..draft,
            association: { ..draft.association, page: ReviewFiles(review), },
          }
        (Some(Catalog), CreateFiles(review)) =>
          draft.after_creation(report, review)
        (Some(Catalog), ConfirmLinks(_)) =>
          { ..draft, association: AssociationDraft::saved(report), }
        (Some(Catalog), Status) if s.screen is Some(Catalog) &&
          s.place == place &&
          !(s.draft.association.page is SavedLinks) =>
          { ..draft, association: draft.association.refreshed(report), }
        (Some(page), _) if screen != s.screen || action is Status =>
          setup.restore_step(page, draft)
        _ => draft
      }
      let setup = { ..setup, draft, screen, }
      let setup = if action is CreateFiles(_) {
        setup.remember_step()
      } else {
        setup
      }
      let mut next = {
        ..self,
        home_persona,
        setup,
        home_view: if auto {
          Setup
        } else {
          self.home_view
        },
      }
      let effects : Array[Effect] = []
      if report.project is Some(p) &&
        (
          action is Register(_) ||
          (self.open_id() is None && self.strip is Home && s.place is NoRoute)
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
          next = {
            ..next.reset_workspace_config_state(),
            open_place: place,
            history,
            products_authoring: next.products_authoring.reset_for_workspace_switch(),
          }
          let (updated, calls) = next.ensure_workspaces(p.id)
          next = updated
          effects.append(calls)
        }
      }
      if next.strip is Home &&
        next.home_view is Setup &&
        next.repository is None {
        if screen is Some(_) {
          effects.push(Focus(LiveItemTrigger("mc-setup-heading")))
          effects.push(ShowElement("mc-setup-heading"))
        } else if s.destination is Outside &&
          action is Skip({ step: "later" | "finished", .. }) {
          let (back, fx) = next.leave_setup()
          return (back, [..effects, ..fx])
        }
      }
      (next, effects)
    }
  }
}

///|
/// The two replies can arrive in either order. Never start authoring with
/// a fallback workspace or after the user left the source.
fn Model::resume_setup_studio(self : Model) -> (Model, Array[Effect]) {
  guard self.setup.studio is Some(source) else { return (self, []) }
  let cleared = { ..self, setup: { ..self.setup, studio: None, }, }
  guard self.strip is Products &&
    self.open_id() == Some(source.target.project) &&
    self.active_workspace_id() == Some(source.target.workspace) &&
    self.products_authoring.draft is None else {
    return (cleared, [])
  }
  if self.open_workspaces() is Some(Failed(_)) ||
    self.active_products_load() is Failed(_) {
    return (cleared, [])
  }
  guard self.active_workspace_ref() == Some(source.target) &&
    self.active_products_load() is Ready(_) else {
    return (self, [])
  }
  let component = self
    .active_products_report()
    .bind(report => {
      find_component_in_report(report, source.bundle, source.document)
    })
    is Some(_)
  step_products_msg(
    cleared,
    if component {
      StartEditComponent(
        bundle_label=source.bundle,
        document_path=source.document,
        focus_charter=false,
      )
    } else {
      StartEditProduct(
        bundle_label=source.bundle,
        document_path=source.document,
        focus_charter=false,
      )
    },
  )
}

///|
fn Model::setup_page(
  self : Model,
  screen : SetupStep,
  draft : SetupDraft,
) -> (Model, Array[Effect]) {
  let selected = if screen is Teams {
    self.setup.report.bind(r => r.data.person())
  } else {
    draft.selected
  }
  (
    {
      ..self,
      home_view: if self.strip is Home {
        Setup
      } else {
        self.home_view
      },
      setup: {
        ..self.setup,
        account_view: self.setup.account_view &&
        !(screen is Repository ||
        screen is Factory ||
        screen is ReviewSetup ||
        screen is Catalog),
        screen: Some(screen),
        problem: None,
        draft: { ..draft, selected, },
      },
    },
    if screen is ReviewSetup && self.setup.screen is Some(Catalog) {
      let row = "mc-setup-row-" + SetupStep::Catalog.key()
      [Focus(LiveItemTrigger(row)), ShowElement(row)]
    } else {
      [Focus(LiveItemTrigger("mc-setup-heading"))]
    },
  )
}
