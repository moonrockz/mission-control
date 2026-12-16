///|
/// A review belongs to one local snapshot. A changed input retires its rows.
#derive(Eq, Debug)
pub struct SetupReview {
  offer : @app.SetupAssistOffer
  input : @app.SetupAssistSelection
  rows : ReadOnlyArray[@app.SetupAdvice]
  prior : ReadOnlyArray[@app.SetupAdvice]
}

///|
/// A pending request has no transition to a save or to a checkout write.
#derive(Eq, Debug)
pub(all) enum SetupPanel {
  Closed
  Inspecting
  Unavailable
  Sources(SetupReview)
  Asking(SetupReview)
  Suggestions(SetupReview)
  Preview(SetupReview)
  Checking(SetupReview)
  Applied(SetupReview)
  Manual(SetupReview)
}

///|
/// The manual wizard stays mounted in state when the panel takes its place.
pub fn SetupPanel::visible(self : SetupPanel) -> Bool {
  !(self is (Closed | Manual(_)))
}

///|
/// An action on the assisted path. Inputs change one field at a time.
#derive(Eq, Debug)
pub(all) enum SetupAssistEvent {
  Open
  Source(String)
  Provider(String)
  Work(String)
  Title(String)
  Ask
  ShowSources
  Include(Int32)
  Change(Int32, @app.SetupChoice)
  Dismiss(Int32)
  ReviewDraft
  Apply
  Back
  Continue
  Editor(SetupStep)
  Reply(Int32, Result[@app.SetupAssistOffer, String])
}

///|
/// Resolve a checked recommendation to an existing editor.
pub fn advice_step(advice : @app.SetupAdvice) -> SetupStep {
  match advice.choice {
    Link(_, _) | DraftProduct(_, _) => Catalog
    Owner(_, _) => People
    Repository(_) => Repository
    DefaultPersona(_) => Role
    Factory(_) => Factory
    VerifiedProfile(_) => Profile
    Teams(_) => Teams
  }
}

///|
/// Manual entries, including clears, take precedence over the entire proposal
/// for that editor. For example, a component cannot move to a different product.
fn Setup::has_edits(self : Setup, page : SetupStep) -> Bool {
  self.edits.iter().any(entry => entry.0 == page)
}

///|
fn Setup::remember_step(self : Setup) -> Setup {
  guard self.screen is Some(page) &&
    !(page is (Profile | ReviewSetup)) &&
    !self.account_view else {
    return self
  }
  let edits = self.edits.filter(entry => entry.0 != page)
  {
    ..self,
    edits: ReadOnlyArray::from_array([..edits, (page, self.draft)]),
    staged: self.staged.filter(row => advice_step(row) != page),
    panel: Closed,
  }
}

///|
/// Do not restore any preview approval after changing steps. Always make a
/// fresh preview from the current inputs before a save that can write files.
fn Setup::restore_step(
  self : Setup,
  page : SetupStep,
  base : SetupDraft,
) -> SetupDraft {
  if self.edits.iter().find_first(entry => entry.0 == page) is Some((_, draft)) {
    return draft
  }
  guard self.report is Some(report) else { return base }
  let mut draft = base
  for row in self.staged {
    guard advice_step(row) == page else { continue }
    match row.choice {
      Link(product, component) =>
        draft = {
          ..draft,
          existing: Some(product),
          component_mode: component is Some(_),
          component: component.unwrap_or(""),
          phase: Configure,
        }
      DraftProduct(product, component) =>
        draft = {
          ..draft,
          existing: None,
          product,
          component_mode: component is Some(_),
          component: component.unwrap_or(""),
          phase: Create,
        }
      Owner(Some(kind), name) => {
        let matches = row.matching_parties(report)
        draft = match matches.length() {
          0 => { ..draft, name, kind, phase: Create, }
          1 =>
            {
              ..draft,
              kind: matches[0].kind,
              selected: Some(matches[0]),
              phase: Inspect,
            }
          _ => { ..draft, search: name, phase: Find, }
        }
      }
      DefaultPersona(key) =>
        if HomePersona::all().iter().find_first(p => p.key() == key)
          is Some(role) {
          draft = { ..draft, role, }
        }
      Repository(path) => draft = { ..draft, path, }
      Factory(agent) => draft = { ..draft, factory_agents: [agent], }
      // Profile and My teams focus a review. They never verify or toggle.
      Teams(_) | VerifiedProfile(_) | Owner(None, _) => ()
    }
  }
  draft
}

///|
fn Setup::forget_step(self : Setup, page : SetupStep) -> Setup {
  {
    ..self,
    panel: Closed,
    edits: self.edits.filter(entry => entry.0 != page),
    staged: self.staged.filter(row => advice_step(row) != page),
  }
}

///|
fn Setup::end_assist(self : Setup) -> Setup {
  { ..self, panel: Closed, edits: [], staged: [], }
}

///|
fn Model::setup_panel(
  self : Model,
  panel : SetupPanel,
  problem? : String,
  focus~ : Bool = true,
) -> (Model, Array[Effect]) {
  (
    { ..self, setup: { ..self.setup, panel, problem, }, },
    if focus {
      [Focus(LiveItemTrigger("mc-setup-heading"))]
    } else {
      []
    },
  )
}

///|
fn Model::ask_setup(
  self : Model,
  panel : SetupPanel,
  action : @app.SetupAssistAction,
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard s.report is Some(report) else { return (self, []) }
  let epoch = s.epoch + 1
  (
    { ..self, setup: { ..s, epoch, panel, problem: None, }, },
    [
      Call(
        AssistSetup(epoch, {
          project: report.project.map(p => p.id),
          workspace: report.workspace.map(w => w.id),
          action,
        }),
      ),
      Focus(LiveItemTrigger("mc-setup-heading")),
    ],
  )
}

///|
fn Model::setup_assist_reply(
  self : Model,
  epoch : Int32,
  reply : Result[@app.SetupAssistOffer, String],
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard epoch == s.epoch &&
    s.panel is (Inspecting | Asking(_) | Checking(_)) &&
    self.strip is Home &&
    self.home_view is Today &&
    s.screen is Some(_) &&
    s.report is Some(report) else {
    return (self, [])
  }
  guard reply is Ok(offer) else {
    let message = match reply {
      Err(reason) => reason
      _ => ""
    }
    return self.setup_panel(Unavailable, problem=message)
  }
  let current = offer.report
  if current.project.map(p => p.id) != report.project.map(p => p.id) ||
    current.workspace.map(w => w.id) != report.workspace.map(w => w.id) ||
    current.data != report.data ||
    current.catalog != report.catalog ||
    current.overviews != report.overviews ||
    current.repo_setup != report.repo_setup {
    return self.setup_panel(
      Unavailable,
      problem="Setup changed. Reopen setup to check your answers.",
    )
  }
  match s.panel {
    Inspecting =>
      self.setup_panel(
        Sources({
          offer,
          input: offer.initial_selection(),
          rows: [],
          prior: s.staged,
        }),
      )
    Asking(review) | Checking(review) => {
      if review.input.stamp != offer.stamp {
        return self.setup_panel(
          Unavailable,
          problem="The sources changed. Check them again.",
        )
      }
      if s.panel is Asking(_) {
        let rows = offer
          .review(review.input)
          .filter(row => {
            !s.has_edits(advice_step(row)) &&
            !review.prior.iter().any(old => old.step() == row.step())
          })
        return self.setup_panel(
          Suggestions({
            ..review,
            offer,
            rows: ReadOnlyArray::from_array(rows),
          }),
        )
      }
      guard @app.review_setup_advice(report, review.rows) is Ok(staged) &&
        !staged.iter().any(row => s.has_edits(advice_step(row))) else {
        return self.setup_panel(
          Suggestions(review),
          problem="Check your choices again.",
        )
      }
      let next = {
        ..self,
        setup: {
          ..s,
          staged: ReadOnlyArray::from_array([..staged, ..review.prior]),
        },
      }
      next.setup_panel(Applied(review))
    }
    _ => (self, [])
  }
}

///|
fn Model::assist_event(
  self : Model,
  event : SetupAssistEvent,
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard !s.pending &&
    !s.account_view &&
    !s.draft.github.active() &&
    s.screen is Some(_) &&
    s.report is Some(report) else {
    return (self, [])
  }
  match (s.panel, event) {
    (_, Reply(epoch, reply)) => self.setup_assist_reply(epoch, reply)
    (Closed | Unavailable | Manual(_), Open) =>
      self.ask_setup(Inspecting, Inspect)
    (Sources(review), Source(_) | Work(_) | Title(_) | Provider(_)) => {
      let input = review.input
      let input = match event {
        Source(id) => input.toggle(id)
        Work(work) => { ..input, work, }
        Title(title) => { ..input, title, }
        Provider(provider) => { ..input, provider, }
        _ => input
      }
      self.setup_panel(Sources({ ..review, input, rows: [], }), focus=false)
    }
    (Sources(review), Ask) if review.input.problem(review.offer) is None =>
      self.ask_setup(Asking(review), Suggest(review.input))
    (Suggestions(review), ShowSources) => self.setup_panel(Sources(review))
    (Suggestions(review), Include(index) | Change(index, _) | Dismiss(index)) => {
      guard review.rows.get(index) is Some(row) else { return (self, []) }
      let rows = review.rows.iter().to_array()
      match event {
        Dismiss(_) => ignore(rows.remove(index))
        Include(_) => rows[index] = { ..row, selected: !row.selected, }
        Change(_, choice) => rows[index] = row.edit(choice)
        _ => ()
      }
      self.setup_panel(
        Suggestions({ ..review, rows: ReadOnlyArray::from_array(rows), }),
        focus=event is Dismiss(_),
      )
    }
    (Suggestions(review), ReviewDraft) if @app.review_setup_advice(
        report,
        review.rows,
      )
      is Ok(_) => self.setup_panel(Preview(review))
    (Preview(review), Apply) if @app.review_setup_advice(report, review.rows)
      is Ok(_) => self.ask_setup(Checking(review), Recheck(review.offer.stamp))
    (Preview(review) | Manual(review) | Applied(review), Back) =>
      self.setup_panel(Suggestions(review))
    (Checking(review), Back) => self.setup_panel(Preview(review))
    (Asking(_), Back) =>
      self.setup_panel(
        Unavailable,
        problem="Request cancelled. Check the sources before trying again.",
      )
    (Sources(review), Continue) if !review.rows.is_empty() =>
      self.setup_panel(Manual(review))
    (Sources(review), Back) if !review.rows.is_empty() =>
      self.setup_panel(Suggestions(review))
    (Suggestions(review), Continue | Back) => self.setup_panel(Manual(review))
    (Applied(_), Editor(page)) if s.staged
      .iter()
      .any(row => advice_step(row) == page) =>
      { ..self, setup: { ..s, panel: Closed, }, }.setup_event(Go(page))
    (Applied(_), Continue) if s.staged.get(0) is Some(row) =>
      self.assist_event(Editor(advice_step(row)))
    (Sources(_) | Inspecting | Unavailable, Continue | Back) =>
      self.setup_panel(Closed)
    _ => (self, [])
  }
}
