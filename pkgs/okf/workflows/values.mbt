///|
/// Why a text or a number is not a value of a workflow pack.
#derive(Eq, Debug)
pub(all) suberror WorkflowValueError {
  /// The text is not 1 through 64 characters of `a`-`z`, digits and hyphens
  /// that start with a letter.
  InvalidWorkflowName(String)
  /// The text is not 1 through 64 characters of `a`-`z`, digits and hyphens
  /// that start with a letter.
  InvalidStageId(String)
  /// The text is not 1 through 64 characters of `a`-`z`, digits and hyphens
  /// that start with a letter.
  InvalidStepId(String)
  /// The text is not 1 through 64 characters of `a`-`z`, digits and hyphens
  /// that start with a letter.
  InvalidGateId(String)
  /// The text is not an absolute IRI and is not a local name of lower-case
  /// letters, digits and hyphens.
  InvalidArtifactKind(String)
  /// The text is not an absolute IRI and is not a local name of lower-case
  /// letters, digits and hyphens.
  InvalidRole(String)
  /// The text is not a valid OKF actor: `<scheme>:<id>` or
  /// `<producer>/<version>`.
  InvalidProducer(String)
  /// The number is not from 0 through 100.
  InvalidScoreFloor(Int32)
  /// The path of a pack file is blank.
  BlankPackPath
}

///|
/// The rule of a workflow name and of a stage identifier: 1 through 64
/// characters, only `a`-`z`, digits and hyphens, and a letter first.
fn is_pack_name(text : String) -> Bool {
  let chars = text.to_array()
  if chars.length() < 1 || chars.length() > 64 {
    return false
  }
  for i, c in chars {
    let letter = c >= 'a' && c <= 'z'
    let rest = (c >= '0' && c <= '9') || c == '-'
    if !(letter || (i > 0 && rest)) {
      return false
    }
  }
  true
}

///|
/// The name of a workflow, such as `openspec-sdlc-v1`.
#derive(Eq, Hash, Compare, Debug)
struct WorkflowName {
  text : String
}

///|
/// Makes a workflow name. Raises `InvalidWorkflowName` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn WorkflowName::WorkflowName(
  text : String,
) -> WorkflowName raise WorkflowValueError {
  guard is_pack_name(text) else { raise InvalidWorkflowName(text) }
  { text, }
}

///|
/// The text of the name.
pub fn WorkflowName::to_string(self : WorkflowName) -> String {
  self.text
}

///|
pub impl Show for WorkflowName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The identifier of a stage of a workflow, such as `propose`.
#derive(Eq, Hash, Compare, Debug)
struct StageId {
  text : String
}

///|
/// Makes a stage identifier. Raises `InvalidStageId` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn StageId::StageId(text : String) -> StageId raise WorkflowValueError {
  guard is_pack_name(text) else { raise InvalidStageId(text) }
  { text, }
}

///|
/// The text of the identifier.
pub fn StageId::to_string(self : StageId) -> String {
  self.text
}

///|
pub impl Show for StageId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The identifier of a step of a stage, such as `adversarial-review`.
#derive(Eq, Hash, Compare, Debug)
struct StepId {
  text : String
}

///|
/// Makes a step identifier. Raises `InvalidStepId` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn StepId::StepId(text : String) -> StepId raise WorkflowValueError {
  guard is_pack_name(text) else { raise InvalidStepId(text) }
  { text, }
}

///|
/// The text of the step identifier.
pub fn StepId::to_string(self : StepId) -> String {
  self.text
}

///|
pub impl Show for StepId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The identifier of a transition exit gate, such as `ready`.
#derive(Eq, Hash, Compare, Debug)
struct GateId {
  text : String
}

///|
/// Makes a gate identifier. Raises `InvalidGateId` when the text is not 1
/// through 64 characters of `a`-`z`, digits and hyphens that start with a
/// letter.
pub fn GateId::GateId(text : String) -> GateId raise WorkflowValueError {
  guard is_pack_name(text) else { raise InvalidGateId(text) }
  { text, }
}

///|
/// The text of the gate identifier.
pub fn GateId::to_string(self : GateId) -> String {
  self.text
}

///|
pub impl Show for GateId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The namespace of the artifact kinds of the project data dictionary. A pack
/// names a kind of this namespace by its local name.
pub let artifact_kind_namespace : String = "https://mission-control.local/ns/artifact-kind#"

///|
/// The kind of an artifact. It is an IRI, and by default a SKOS concept of
/// `artifact_kind_namespace`. Two kinds are the same only when their IRIs are
/// equal.
#derive(Eq, Hash, Compare, Debug)
struct ArtifactKind {
  iri : @rdf.Iri
}

///|
fn is_kind_local_name(text : String) -> Bool {
  text.length() > 0 &&
  text
  .iter()
  .all(c => (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')
}

///|
/// Makes a kind from the text of a pack. A local name of lower-case letters,
/// digits and hyphens resolves in `artifact_kind_namespace`. Each other text
/// must be an absolute IRI. Raises `InvalidArtifactKind` for a different text.
pub fn ArtifactKind::ArtifactKind(
  text : String,
) -> ArtifactKind raise WorkflowValueError {
  let full = if is_kind_local_name(text) {
    artifact_kind_namespace + text
  } else {
    text
  }
  let iri = @rdf.Iri::Iri(full) catch { _ => raise InvalidArtifactKind(text) }
  { iri, }
}

///|
/// The kind with this IRI.
pub fn ArtifactKind::of_iri(iri : @rdf.Iri) -> ArtifactKind {
  { iri, }
}

///|
/// The IRI of the kind.
pub fn ArtifactKind::iri(self : ArtifactKind) -> @rdf.Iri {
  self.iri
}

///|
/// The text of the IRI of the kind.
pub fn ArtifactKind::to_string(self : ArtifactKind) -> String {
  self.iri.as_str()
}

///|
pub impl Show for ArtifactKind with fn output(self, logger) {
  logger.write_string(self.iri.as_str())
}

///|
/// The text that a pack uses for the kind: the local name for a kind of
/// `artifact_kind_namespace`, and the IRI for each other kind.
pub fn ArtifactKind::pack_text(self : ArtifactKind) -> String {
  let text = self.iri.as_str()
  if text.has_prefix(artifact_kind_namespace) {
    let name = text[artifact_kind_namespace.length():].to_owned()
    if is_kind_local_name(name) {
      return name
    }
  }
  text
}

///|
fn default_iri_label(iri : @rdf.Iri) -> String {
  let chars = iri.as_str().to_array()
  let mut start = 0
  for i, c in chars {
    if (c == '#' || c == '/') && i + 1 < chars.length() {
      start = i + 1
    }
  }
  let out = StringBuilder()
  for i in start..<chars.length() {
    let c = chars[i]
    if c == '-' {
      out.write_char(' ')
    } else if i == start && c >= 'a' && c <= 'z' {
      out.write_char((c.to_int() - 32).unsafe_to_char())
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// A label for a kind that no dictionary defines: the part of the IRI after
/// the last `#` or `/`, with a space for each hyphen and with its first letter
/// in upper case. `task-list` gives `Task list`.
pub fn ArtifactKind::default_label(self : ArtifactKind) -> String {
  default_iri_label(self.iri)
}

///|
/// The namespace of the roles of the project data dictionary. A pack names a
/// role of this namespace by its local name.
pub let role_namespace : String = "https://mission-control.local/ns/role#"

///|
/// A participant role attached to a workflow stage or step. It is an IRI, and
/// by default a SKOS concept of `role_namespace`. It is distinct from
/// `Producer`, which identifies an OKF actor who owes an artifact.
#derive(Eq, Hash, Compare, Debug)
struct Role {
  iri : @rdf.Iri
}

///|
/// Makes a role from the text of a pack. A local name of lower-case letters,
/// digits and hyphens resolves in `role_namespace`. Each other text must be an
/// absolute IRI. Raises `InvalidRole` for a different text.
pub fn Role::Role(text : String) -> Role raise WorkflowValueError {
  let full = if is_kind_local_name(text) { role_namespace + text } else { text }
  let iri = @rdf.Iri::Iri(full) catch { _ => raise InvalidRole(text) }
  { iri, }
}

///|
/// The role with this IRI.
pub fn Role::of_iri(iri : @rdf.Iri) -> Role {
  { iri, }
}

///|
/// The IRI of the role.
pub fn Role::iri(self : Role) -> @rdf.Iri {
  self.iri
}

///|
/// The text of the IRI of the role.
pub fn Role::to_string(self : Role) -> String {
  self.iri.as_str()
}

///|
pub impl Show for Role with fn output(self, logger) {
  logger.write_string(self.iri.as_str())
}

///|
/// The text that a pack uses for the role: the local name for a role of
/// `role_namespace`, and the IRI for each other role.
pub fn Role::pack_text(self : Role) -> String {
  let text = self.iri.as_str()
  if text.has_prefix(role_namespace) {
    let name = text[role_namespace.length():].to_owned()
    if is_kind_local_name(name) {
      return name
    }
  }
  text
}

///|
/// A label for a role that no dictionary defines: the part of the IRI after
/// the last `#` or `/`, with a space for each hyphen and with its first letter
/// in upper case. `product-owner` gives `Product owner`.
pub fn Role::default_label(self : Role) -> String {
  default_iri_label(self.iri)
}

///|
/// Who makes an artifact: a valid OKF actor, such as `team:security` or
/// `review-agent/2`. Two producers are the same when their actors are equal.
#derive(Eq, Debug)
struct Producer {
  actor : @okf.Actor
  text : String
}

///|
/// Makes a producer from the text of an OKF actor. Raises `InvalidProducer`
/// when the text is blank or is not of the form `<scheme>:<id>` or
/// `<producer>/<version>`.
pub fn Producer::Producer(text : String) -> Producer raise WorkflowValueError {
  match @okf.Actor::parse(text) {
    Some(actor) if actor.is_valid() =>
      { actor, text: text.trim(chars=" \t").to_owned(), }
    _ => raise InvalidProducer(text)
  }
}

///|
/// The OKF actor of the producer.
pub fn Producer::actor(self : Producer) -> @okf.Actor {
  self.actor
}

///|
/// The text of the producer, such as `team:security`.
pub fn Producer::to_string(self : Producer) -> String {
  self.text
}

///|
pub impl Show for Producer with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// A score floor: a whole number from 0 through 100.
#derive(Eq, Compare, Debug)
struct ScoreFloor {
  value : Int32
}

///|
/// Makes a score floor. Raises `InvalidScoreFloor` when the number is not from
/// 0 through 100.
pub fn ScoreFloor::ScoreFloor(
  value : Int32,
) -> ScoreFloor raise WorkflowValueError {
  guard value >= 0 && value <= 100 else { raise InvalidScoreFloor(value) }
  { value, }
}

///|
/// The score floor 85, which a definition without the key `score-floor` has.
pub fn ScoreFloor::default() -> ScoreFloor {
  { value: 85, }
}

///|
/// The number of the score floor.
pub fn ScoreFloor::to_int(self : ScoreFloor) -> Int32 {
  self.value
}

///|
/// The path of a pack file, as the caller names it, such as
/// `.mission-control/workflows/team.yaml`. It is not blank.
#derive(Eq, Hash, Compare, Debug)
struct PackPath {
  text : String
}

///|
/// Makes the path of a pack file. Raises `BlankPackPath` for a blank text.
pub fn PackPath::PackPath(text : String) -> PackPath raise WorkflowValueError {
  guard text.trim(chars=" \t").length() > 0 else { raise BlankPackPath }
  { text, }
}

///|
/// The text of the path.
pub fn PackPath::to_string(self : PackPath) -> String {
  self.text
}

///|
pub impl Show for PackPath with fn output(self, logger) {
  logger.write_string(self.text)
}
