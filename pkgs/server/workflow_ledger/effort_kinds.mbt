// The kinds of effort that a project accepts, and the kind that a new record
// stores for an effort (`honor-declared-subtypes`, design LED-2 and LED-4).
//
// Zero I/O. The server reads the dictionary before the decision and gives the
// answers as an `EffortKinds` value.

///|
/// The largest number of declared kinds in one message.
let max_named_effort_kinds : Int32 = 20

///|
/// What the dictionary of a project says about the names of one command.
#derive(Eq, Debug)
pub struct EffortKinds {
  /// The kind, or the reason why the name gives no kind, for each given name.
  priv answers : Map[String, Result[EffortKind, String]]
  /// The labels of the declared kinds, for the message of a refusal.
  priv declared : ReadOnlyArray[String]
  /// The number of the declared kinds that `declared` does not have.
  priv more_declared : Int32
  /// The reason why the declarations are not known.
  priv unavailable : String?
}

///|
/// The answers of a dictionary. Only a command that gives a name other than a
/// built-in kind needs them.
pub fn EffortKinds::EffortKinds(
  answers~ : Map[String, Result[EffortKind, String]] = Map([]),
  declared~ : ReadOnlyArray[String] = [],
  more_declared~ : Int32 = 0,
  unavailable? : String,
) -> EffortKinds {
  { answers, declared, more_declared, unavailable, }
}

///|
/// The text of a kind that the dictionary of the project must resolve. A
/// built-in kind needs no dictionary, and a constructor of a later version has
/// no name.
pub fn EffortKind::name_to_resolve(self : EffortKind) -> String? {
  match self {
    Epic | Sprint | Spree | FeaturePush | Campaign | Workstream => None
    Declared(kind) => Some(kind.iri())
    Unknown(kind) => if kind.is_text() { Some(kind.text()) } else { None }
  }
}

///|
/// The kind that a new record can store: a built-in kind, or a kind that the
/// dictionary of the project declares. The label and the ancestor come from the
/// dictionary and not from the command.
fn EffortKinds::accept(
  self : EffortKinds,
  given : EffortKind,
) -> Result[EffortKind, LedgerLinkRejection] {
  if given is (Epic | Sprint | Spree | FeaturePush | Campaign | Workstream) {
    return Ok(given)
  }
  let mut reason = self.unavailable.map(text => {
    "The ledger cannot read the declared kinds: \{text}"
  })
  if given.name_to_resolve() is Some(name) {
    match self.answers.get(name) {
      Some(Ok(kind)) => return Ok(kind)
      Some(Err(text)) => reason = Some(text)
      None => ()
    }
  }
  Err(
    UnknownEffortKind(
      name=given.label(),
      accepted=self.accepted_names(),
      reason~,
    ),
  )
}

///|
/// The names of the accepted kinds for a message.
fn EffortKinds::accepted_names(self : EffortKinds) -> ReadOnlyArray[String] {
  let names = @app.WireEffortKind::builtins()
    .iter()
    .filter(kind => !(kind is FeaturePush))
    .map(kind => kind.label())
    .collect()
  names.append(self.declared.iter().take(max_named_effort_kinds).collect())
  let more = self.more_declared +
    @cmp.maximum(0, self.declared.length() - max_named_effort_kinds)
  if more > 0 {
    names.push("\{more} more")
  }
  ReadOnlyArray::from_array(names)
}

///|
/// Whether the given kind names the registered kind: the same kind, the IRI or
/// the recorded label, or a name that the dictionary resolves to it.
fn EffortKinds::names_registered(
  self : EffortKinds,
  registered : EffortKind,
  given : EffortKind,
) -> Bool {
  if given == registered {
    return true
  }
  if given.name_to_resolve() is Some(name) {
    let name = name.trim().to_owned()
    if registered is Declared(kind) && kind.iri() == name {
      return true
    }
    if registered.label().to_lower() == name.to_lower() {
      return true
    }
  }
  self.accept(given) is Ok(kind) && kind == registered
}

///|
/// Whether an earlier record names this effort with this kind: the
/// registration, a link or an outcome.
fn LedgerLinkState::has_effort_of_kind(
  self : LedgerLinkState,
  effort_id : EffortId,
  kind : EffortKind,
) -> Bool {
  let names_it = (entity : LedgerEntityRef) => {
    entity is Effort(effort_id=known, kind=known_kind, ..) &&
    known == effort_id &&
    known_kind == kind
  }
  self.efforts.iter().any(effort => names_it(effort.entity_ref())) ||
  self.links
  .iter()
  .any(link => names_it(link.from_ref) || names_it(link.to_ref)) ||
  self.observations
  .iter()
  .any(record => {
    record.observation is OutcomeAssessed(subject~, ..) && names_it(subject)
  })
}

///|
/// The kind of an effort with no registration. A feature push of an earlier
/// version stays in use, and the ledger accepts no new one (design LED-4).
fn LedgerLinkState::accept_kind(
  self : LedgerLinkState,
  effort_id : EffortId,
  given : EffortKind,
  kinds : EffortKinds,
) -> Result[EffortKind, LedgerLinkRejection] {
  match kinds.accept(given) {
    Ok(FeaturePush) if !self.has_effort_of_kind(effort_id, FeaturePush) =>
      Err(NoNewFeaturePush(effort_id~, accepted=kinds.accepted_names()))
    answer => answer
  }
}

///|
/// The reference that a new record stores. A registered effort has the kind of
/// its registration. Another effort needs an accepted kind.
fn LedgerLinkState::with_known_kind(
  self : LedgerLinkState,
  entity : LedgerEntityRef,
  kinds : EffortKinds,
) -> Result[LedgerEntityRef, LedgerLinkRejection] {
  guard entity is Effort(project~, effort_id~, kind=given) else {
    return Ok(entity)
  }
  match self.find_effort(effort_id) {
    Some(effort) =>
      if kinds.names_registered(effort.kind, given) {
        Ok(effort.entity_ref())
      } else {
        Err(EffortKindMismatch(effort_id~, registered=effort.kind, given~))
      }
    None =>
      self
      .accept_kind(effort_id, given, kinds)
      .map(kind => Effort(project~, effort_id~, kind~))
  }
}

///|
/// The command with the kind that the ledger stores for each effort. The
/// decision after this step compares only kinds that the ledger knows.
fn LedgerLinkState::with_known_kinds(
  self : LedgerLinkState,
  command : LedgerLinkCommand,
  kinds : EffortKinds,
) -> Result[LedgerLinkCommand, LedgerLinkRejection] {
  match command {
    RegisterEffort(fact_id~, project~, effort_id~, kind~, title~, provenance~) => {
      let kind = match self.find_effort(effort_id) {
        // A repeated registration stays accepted when the declaration is gone.
        Some(effort) =>
          if kinds.names_registered(effort.kind, kind) {
            effort.kind
          } else {
            return Err(EffortAlreadyExists(effort_id~))
          }
        None =>
          match self.accept_kind(effort_id, kind, kinds) {
            Ok(kind) => kind
            Err(rejection) => return Err(rejection)
          }
      }
      Ok(
        RegisterEffort(
          fact_id~,
          project~,
          effort_id~,
          kind~,
          title~,
          provenance~,
        ),
      )
    }
    AddLink(fact_id~, link_id~, from_ref~, to_ref~, relation~, provenance~) =>
      match
        (
          self.with_known_kind(from_ref, kinds),
          self.with_known_kind(to_ref, kinds),
        ) {
        (Ok(from_ref), Ok(to_ref)) =>
          Ok(
            AddLink(
              fact_id~,
              link_id~,
              from_ref~,
              to_ref~,
              relation~,
              provenance~,
            ),
          )
        (Err(rejection), _) | (_, Err(rejection)) => Err(rejection)
      }
    RecordObservation(
      fact_id~,
      observation=OutcomeAssessed(subject~, status~, summary~),
      provenance~,
    ) =>
      self
      .with_known_kind(subject, kinds)
      .map(subject => {
        RecordObservation(
          fact_id~,
          observation=OutcomeAssessed(subject~, status~, summary~),
          provenance~,
        )
      })
    RecordObservation(..) | RemoveLink(..) | CorrectFact(..) => Ok(command)
  }
}

///|
/// The names of the kinds in the command that the dictionary of the project
/// must resolve, each one time.
pub fn LedgerLinkCommand::effort_kind_names(
  self : LedgerLinkCommand,
) -> ReadOnlyArray[String] {
  let names : Array[String] = []
  fn add(kind : EffortKind) {
    if kind.name_to_resolve() is Some(name) && !names.contains(name) {
      names.push(name)
    }
  }
  fn add_entity(entity : LedgerEntityRef) {
    if entity is Effort(kind~, ..) {
      add(kind)
    }
  }
  match self {
    RegisterEffort(kind~, ..) => add(kind)
    AddLink(from_ref~, to_ref~, ..) => {
      add_entity(from_ref)
      add_entity(to_ref)
    }
    RecordObservation(observation=OutcomeAssessed(subject~, ..), ..) =>
      add_entity(subject)
    RecordObservation(..) | RemoveLink(..) | CorrectFact(..) => ()
  }
  ReadOnlyArray::from_array(names)
}
