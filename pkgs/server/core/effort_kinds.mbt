// The kinds of effort that the RDF files of a workspace declare below
// `mc:Effort` (`honor-declared-subtypes`, design LED-3). The analysis worker
// answers for the main folder of a project, and the workflow ledger decides.

///|
/// The largest number of declared kinds in one answer.
let max_listed_effort_kinds : Int32 = 20

///|
/// The question which kind of effort each name gives.
#derive(Eq, Debug, ToJson)
pub(all) struct ResolveEffortKindsRequest {
  workspace : @app.WorkspaceRef
  names : ReadOnlyArray[String]
}

///|
/// What one name gives: a kind, or the reason why its class is not a kind that
/// the ledger can record.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct EffortKindAnswer {
  name : String
  kind : @app.WireEffortKind?
  reason : String?
}

///|
/// The answers for the names that the workspace knows, and the labels of the
/// declared kinds for a message.
#derive(Eq, Debug, ToJson)
pub(all) struct ResolvedEffortKinds {
  answers : ReadOnlyArray[EffortKindAnswer]
  declared : ReadOnlyArray[String]
  more_declared : Int32
}

///|
/// Reads the field of a message between the server and its worker.
fn[T : @json.FromJson] effort_kind_field(
  json : Json,
  path : @json.DecodeContext,
  name : String,
) -> T raise @json.JsonDecodeError {
  guard json is Object(fields) && fields.get(name) is Some(value) else {
    raise path.error("missing field \{name}")
  }
  @json.from_json(value, path=path.add_key(name))
}

///|
pub impl @json.FromJson for ResolveEffortKindsRequest with fn from_json(
  json,
  path,
) {
  let names : Array[String] = effort_kind_field(json, path, "names")
  {
    workspace: effort_kind_field(json, path, "workspace"),
    names: ReadOnlyArray::from_array(names),
  }
}

///|
pub impl @json.FromJson for ResolvedEffortKinds with fn from_json(json, path) {
  let answers : Array[EffortKindAnswer] = effort_kind_field(
    json, path, "answers",
  )
  let declared : Array[String] = effort_kind_field(json, path, "declared")
  {
    answers: ReadOnlyArray::from_array(answers),
    declared: ReadOnlyArray::from_array(declared),
    more_declared: effort_kind_field(json, path, "more_declared"),
  }
}

///|
/// The built-in kind of a class of the intrinsic vocabulary.
fn builtin_effort_kind(iri : String) -> @app.WireEffortKind? {
  match iri.strip_prefix(intrinsic_vocab_ns) {
    Some(name) => @app.WireEffortKind::builtin(name.to_owned())
    None => None
  }
}

///|
/// The built-in kind that a person writes as its name, its IRI or the label of
/// its class, without regard to case.
fn builtin_effort_kind_of_name(name : String) -> @app.WireEffortKind? {
  if builtin_effort_kind(name) is Some(kind) {
    return Some(kind)
  }
  match name.to_lower() {
    "feature push" | "feature-push" | "feature_push" => Some(FeaturePush)
    lower =>
      @app.WireEffortKind::builtins()
      .iter()
      .find_first(kind => kind.label().to_lower() == lower)
  }
}

///|
/// The record of a declared kind.
fn declared_effort_kind(
  declared : @types.DeclaredType,
) -> @app.WireEffortKind raise @app.WorkflowLedgerWireError {
  let ancestor : @app.EffortKindAncestor = match
    builtin_effort_kind(declared.ancestor()) {
    Some(Epic) => Epic
    Some(Sprint) => Sprint
    Some(Spree) => Spree
    Some(FeaturePush) => FeaturePush
    Some(Campaign) => Campaign
    Some(Workstream) => Workstream
    _ => Effort
  }
  Declared(
    @app.DeclaredEffortKind(
      iri=declared.iri(),
      label=declared.label(),
      ancestor~,
    ),
  )
}

///|
/// Finds the kind that each name gives: a built-in kind, or a class that the
/// workspace declares below `mc:Effort`, by its IRI or its label. A name of
/// another class has no answer. When a source cannot be read, the answer of a
/// name that is not known gives the first such problem as the reason.
pub fn resolve_effort_kinds(
  types : @types.TypeIndex,
  names : ReadOnlyArray[String],
) -> ResolvedEffortKinds {
  let kinds = types.below(effort_class_iri)
  let unread = types
    .problems()
    .iter()
    .find_first(problem => problem is Unread(..))
  let answers : Array[EffortKindAnswer] = []
  for name in names {
    if builtin_effort_kind_of_name(name.trim().to_owned()) is Some(kind) {
      answers.push({ name, kind: Some(kind), reason: None, })
      continue
    }
    guard types.resolve(name) is Some(found) && kinds.contains(found) else {
      if unread is Some(problem) {
        answers.push({
          name,
          kind: None,
          reason: Some("\{problem.message()}."),
        })
      }
      continue
    }
    answers.push(
      try declared_effort_kind(found) catch {
        err => { name, kind: None, reason: Some(err.message()), }
      } noraise {
        kind => { name, kind: Some(kind), reason: None, }
      },
    )
  }
  {
    answers: ReadOnlyArray::from_array(answers),
    declared: ReadOnlyArray::from_iter(
      kinds.iter().map(kind => kind.label()).take(max_listed_effort_kinds),
    ),
    more_declared: @cmp.maximum(0, kinds.length() - max_listed_effort_kinds),
  }
}
