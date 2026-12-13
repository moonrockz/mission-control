// Pure session provenance and reasoning-free review evidence packet (`GOV-1`).
//
// Guarantees:
// - `FreshContext` requires an explicit validated non-empty `ContextProofRef`
//   (a different `SessionId` alone never constructs `FreshContext`).
// - `AgentReviewEvidence` and its JSON encoding carry ZERO fields for
//   `ReasoningChunkRecorded` private reasoning text.

///|
/// Validated non-empty isolation / fresh-context proof reference.
#derive(Compare, Eq, Hash, Debug)
pub struct ContextProofRef {
  priv value : String
}

///|
/// Parses a `ContextProofRef`, rejecting empty, surrounding-whitespace,
/// control-character, or overly long strings.
pub fn ContextProofRef::ContextProofRef(
  input : String,
) -> ContextProofRef raise IdentifierError {
  if input.is_empty() {
    raise Empty(field="proof_ref")
  }
  if input.trim().length() != input.length() {
    raise SurroundingWhitespace(field="proof_ref", input~)
  }
  if has_control_char(input) {
    raise ControlCharacter(field="proof_ref", input~)
  }
  if input.length() > 256 {
    raise TooLong(
      field="proof_ref",
      max_length=256,
      actual_length=input.length(),
    )
  }
  { value: input, }
}

///|
/// Returns the canonical proof reference string.
pub fn ContextProofRef::as_string(self : ContextProofRef) -> String {
  self.value
}

///|
/// How an agent session's context was prepared before a review or turn.
#derive(Eq, Debug)
pub(all) enum ContextPreparation {
  FreshContext(proof_ref~ : ContextProofRef)
  InheritedContext(parent_session~ : SessionId?)
  UnknownContext
}

///|
/// Immutable provenance facts recorded for one agent session.
#derive(Eq, Debug)
pub struct SessionProvenance {
  priv session_id : SessionId
  priv provider_id : ProviderId
  priv model : ModelDescriptor?
  priv context_preparation : ContextPreparation
  priv supervisor : String?
  priv authored_revisions : ReadOnlyArray[String]
  priv restricted_evidence_refs : ReadOnlyArray[String]
}

///|
/// Constructs an immutable `SessionProvenance` record.
pub fn SessionProvenance::SessionProvenance(
  session_id~ : SessionId,
  provider_id~ : ProviderId,
  model? : ModelDescriptor,
  context_preparation~ : ContextPreparation,
  supervisor? : String,
  authored_revisions~ : ReadOnlyArray[String] = [],
  restricted_evidence_refs~ : ReadOnlyArray[String] = [],
) -> SessionProvenance {
  {
    session_id,
    provider_id,
    model,
    context_preparation,
    supervisor,
    authored_revisions,
    restricted_evidence_refs,
  }
}

///|
pub fn SessionProvenance::session_id(self : SessionProvenance) -> SessionId {
  self.session_id
}

///|
pub fn SessionProvenance::provider_id(self : SessionProvenance) -> ProviderId {
  self.provider_id
}

///|
pub fn SessionProvenance::model(self : SessionProvenance) -> ModelDescriptor? {
  self.model
}

///|
pub fn SessionProvenance::context_preparation(
  self : SessionProvenance,
) -> ContextPreparation {
  self.context_preparation
}

///|
pub fn SessionProvenance::supervisor(self : SessionProvenance) -> String? {
  self.supervisor
}

///|
pub fn SessionProvenance::authored_revisions(
  self : SessionProvenance,
) -> ReadOnlyArray[String] {
  self.authored_revisions
}

///|
pub fn SessionProvenance::restricted_evidence_refs(
  self : SessionProvenance,
) -> ReadOnlyArray[String] {
  self.restricted_evidence_refs
}

///|
/// Reasoning-free evidence packet projected from an `AgentSession` for review
/// independence evaluation. Deliberately excludes `ReasoningChunkRecorded`
/// content and raw prompts.
#derive(Eq, Debug)
pub struct AgentReviewEvidence {
  priv session_id : SessionId
  priv provider_id : ProviderId
  priv model : ModelDescriptor?
  priv context_preparation : ContextPreparation
  priv supervisor : String?
  priv authored_revisions : ReadOnlyArray[String]
  priv restricted_evidence_refs : ReadOnlyArray[String]
  priv settled_turn_count : Int32
}

///|
pub fn AgentReviewEvidence::session_id(self : AgentReviewEvidence) -> SessionId {
  self.session_id
}

///|
pub fn AgentReviewEvidence::provider_id(
  self : AgentReviewEvidence,
) -> ProviderId {
  self.provider_id
}

///|
pub fn AgentReviewEvidence::model(
  self : AgentReviewEvidence,
) -> ModelDescriptor? {
  self.model
}

///|
pub fn AgentReviewEvidence::context_preparation(
  self : AgentReviewEvidence,
) -> ContextPreparation {
  self.context_preparation
}

///|
pub fn AgentReviewEvidence::supervisor(self : AgentReviewEvidence) -> String? {
  self.supervisor
}

///|
pub fn AgentReviewEvidence::authored_revisions(
  self : AgentReviewEvidence,
) -> ReadOnlyArray[String] {
  self.authored_revisions
}

///|
pub fn AgentReviewEvidence::restricted_evidence_refs(
  self : AgentReviewEvidence,
) -> ReadOnlyArray[String] {
  self.restricted_evidence_refs
}

///|
pub fn AgentReviewEvidence::settled_turn_count(
  self : AgentReviewEvidence,
) -> Int32 {
  self.settled_turn_count
}

///|
fn encode_context_preparation(ctx : ContextPreparation) -> @json.Json {
  match ctx {
    FreshContext(proof_ref~) =>
      {
        "FreshContext": {
          "proof_ref": @json.Json::string(proof_ref.as_string()),
        },
      }
    InheritedContext(parent_session~) =>
      {
        "InheritedContext": {
          "parent_session": match parent_session {
            Some(s) => @json.Json::string(s.as_string())
            None => @json.Json::null()
          },
        },
      }
    UnknownContext => @json.Json::string("UnknownContext")
  }
}

///|
fn encode_model_descriptor_opt(model : ModelDescriptor?) -> @json.Json {
  match model {
    None => @json.Json::null()
    Some(m) =>
      {
        "provider": @json.Json::string(m.provider().as_string()),
        "id": @json.Json::string(m.id().as_string()),
        "family": match m.family() {
          Some(f) => @json.Json::string(f.as_string())
          None => @json.Json::null()
        },
        "version": match m.version() {
          Some(v) => @json.Json::string(v.as_string())
          None => @json.Json::null()
        },
      }
  }
}

///|
fn encode_session_provenance(prov : SessionProvenance) -> @json.Json {
  {
    "session_id": @json.Json::string(prov.session_id.as_string()),
    "provider_id": @json.Json::string(prov.provider_id.as_string()),
    "model": encode_model_descriptor_opt(prov.model),
    "context_preparation": encode_context_preparation(prov.context_preparation),
    "supervisor": match prov.supervisor {
      Some(s) => @json.Json::string(s)
      None => @json.Json::null()
    },
    "authored_revisions": @json.Json::array(
      prov.authored_revisions.iter().map(@json.Json::string).collect(),
    ),
    "restricted_evidence_refs": @json.Json::array(
      prov.restricted_evidence_refs.iter().map(@json.Json::string).collect(),
    ),
  }
}

///|
/// Serializes `AgentReviewEvidence` as deterministic JSON strictly free of any
/// private reasoning text.
pub fn AgentReviewEvidence::to_json(self : AgentReviewEvidence) -> @json.Json {
  {
    "session_id": @json.Json::string(self.session_id.as_string()),
    "provider_id": @json.Json::string(self.provider_id.as_string()),
    "model": encode_model_descriptor_opt(self.model),
    "context_preparation": encode_context_preparation(self.context_preparation),
    "supervisor": match self.supervisor {
      Some(s) => @json.Json::string(s)
      None => @json.Json::null()
    },
    "authored_revisions": @json.Json::array(
      self.authored_revisions.iter().map(@json.Json::string).collect(),
    ),
    "restricted_evidence_refs": @json.Json::array(
      self.restricted_evidence_refs.iter().map(@json.Json::string).collect(),
    ),
    "settled_turn_count": @json.Json::number(
      self.settled_turn_count.to_double(),
    ),
  }
}
