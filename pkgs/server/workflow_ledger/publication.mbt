// Pure four-target publication domain core for `add-workflow-ledger` Group 3
// (`PUB-1`): allowlist export projection, private-path and local-draft
// exclusion, digest-bound selection preview, deterministic export IDs,
// local-to-export receipt reconciliation, and domain replay conflict rules.
//
// Zero I/O, zero ambient clocks, runs identically on wasm, wasm-gc, js, and
// native.

///|
/// Schema version of exported shareable fact envelopes written into the Git
/// journal.
pub let workflow_ledger_export_schema_version : Int32 = 1

///|
/// Dedicated Git journal branch name (`1..128` ASCII `[A-Za-z0-9_-]`, starting
/// with an ASCII letter or `'_'`, never `"factory-ledger"` or a primary branch).
#derive(Eq, Hash, Debug)
pub struct JournalBranchName {
  priv text : String
}

///|
/// Parses a `JournalBranchName`.
pub fn JournalBranchName::JournalBranchName(
  text : String,
) -> JournalBranchName raise WorkflowLedgerError {
  let wire = @app.WireJournalBranchName(text) catch {
    err => raise InvalidJournalBranchName(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
/// Legacy default opt-in workflow ledger branch (`"workflow-ledger"`).
pub fn JournalBranchName::default_branch() -> JournalBranchName {
  { text: @app.default_workflow_ledger_branch, }
}

///|
/// Default consolidated state store branch (`"__mission-control__"`).
pub fn JournalBranchName::default_state_store_branch() -> JournalBranchName {
  { text: @app.default_state_store_branch, }
}

///|
pub fn JournalBranchName::as_str(self : JournalBranchName) -> String {
  self.text
}

///|
pub impl Show for JournalBranchName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Stable export batch identifier mapped directly to `@journal.BatchId`.
#derive(Eq, Compare, Hash, Debug)
pub struct ExportId {
  priv text : String
}

///|
/// Parses an `ExportId`.
pub fn ExportId::ExportId(text : String) -> ExportId raise WorkflowLedgerError {
  let wire = @app.WireExportId(text) catch {
    err => raise InvalidExportId(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn ExportId::as_str(self : ExportId) -> String {
  self.text
}

///|
pub fn ExportId::to_batch_id(
  self : ExportId,
) -> @journal.BatchId raise WorkflowLedgerError {
  @journal.BatchId(self.text) catch {
    err => raise InvalidExportId(input=self.text, rule=@debug.to_string(err))
  }
}

///|
pub impl Show for ExportId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// SHA-256 confirmation digest binding a publication preview to its exact
/// selection, destination, observed stream prefixes, and permission scope.
#derive(Eq, Compare, Hash, Debug)
pub struct PreviewDigest {
  priv text : String
}

///|
/// Parses a `PreviewDigest` (`sha256:<64 lowercase hex>`).
pub fn PreviewDigest::PreviewDigest(
  text : String,
) -> PreviewDigest raise WorkflowLedgerError {
  let wire = @app.WirePreviewDigest(text) catch {
    err => raise InvalidPreviewDigest(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn PreviewDigest::as_str(self : PreviewDigest) -> String {
  self.text
}

///|
pub impl Show for PreviewDigest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Explicit selection filter controlling which local workflow ledger facts
/// are considered for publication.
#derive(Eq, Debug)
pub(all) enum PublicationSelection {
  AllEligible
  Discoveries(ReadOnlyArray[DiscoveryId])
  LinksOnly
  Facts(ReadOnlyArray[FactId])
}

///|
/// Converts a wire selection filter to its domain representation.
pub fn domain_publication_selection(
  sel : @app.WirePublicationSelection,
) -> PublicationSelection raise WorkflowLedgerError {
  match sel {
    AllEligible => AllEligible
    LinksOnly => LinksOnly
    Discoveries(discovery_ids~) => {
      let out : Array[DiscoveryId] = []
      for d in discovery_ids.items() {
        out.push(DiscoveryId(d.to_string()))
      }
      Discoveries(ReadOnlyArray::from_array(out))
    }
    Facts(fact_ids~) => {
      let out : Array[FactId] = []
      for f in fact_ids.items() {
        out.push(FactId(f.to_string()))
      }
      Facts(ReadOnlyArray::from_array(out))
    }
  }
}

///|
/// Converts a domain selection filter back to its wire representation.
pub fn wire_publication_selection(
  sel : PublicationSelection,
) -> @app.WirePublicationSelection raise @app.WorkflowLedgerWireError {
  match sel {
    AllEligible => AllEligible
    LinksOnly => LinksOnly
    Discoveries(ids) => {
      let out : Array[@app.WireDiscoveryId] = []
      for id in ids {
        out.push(@app.WireDiscoveryId(id.as_str()))
      }
      Discoveries(discovery_ids=@app.WireNonEmptyDiscoveryIds(out[:]))
    }
    Facts(ids) => {
      let out : Array[@app.WireFactId] = []
      for id in ids {
        out.push(@app.WireFactId(id.as_str()))
      }
      Facts(fact_ids=@app.WireNonEmptyFactIds(out[:]))
    }
  }
}

///|
/// Reason a local ledger fact was excluded from publication.
#derive(Eq, Debug)
pub(all) enum ExclusionReason {
  LocalDraft
  PrivatePath
  AlreadyPublished
  AlreadyQueued
  NotSelected
  StreamConflicted
}

///|
fn exclusion_reason_label(reason : ExclusionReason) -> String {
  match reason {
    LocalDraft => "LocalDraft"
    PrivatePath => "PrivatePath"
    AlreadyPublished => "AlreadyPublished"
    AlreadyQueued => "AlreadyQueued"
    NotSelected => "NotSelected"
    StreamConflicted => "StreamConflicted"
  }
}

///|
fn wire_exclusion_reason(reason : ExclusionReason) -> @app.WireExclusionReason {
  match reason {
    LocalDraft => LocalDraft
    PrivatePath => PrivatePath
    AlreadyPublished => AlreadyPublished
    AlreadyQueued => AlreadyQueued
    NotSelected => NotSelected
    StreamConflicted => StreamConflicted
  }
}

///|
fn is_ascii_letter_u16(c : UInt16) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn is_word_or_scheme_u16(c : UInt16) -> Bool {
  is_ascii_letter_u16(c) ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '-' ||
  c == '.'
}

///|
fn is_token_boundary_u16(c : UInt16) -> Bool {
  c == ' ' ||
  c == '\t' ||
  c == '\n' ||
  c == '\r' ||
  c == ':' ||
  c == '=' ||
  c == '"' ||
  c == '\'' ||
  c == '(' ||
  c == '[' ||
  c == ',' ||
  c == ';'
}

///|
fn has_windows_drive_pattern(norm : String) -> Bool {
  let len = norm.length()
  let mut i = 0
  while i + 1 < len {
    let c0 = norm[i]
    let c1 = norm[i + 1]
    if is_ascii_letter_u16(c0) && c1 == ':' {
      let at_start_or_delim = i == 0 || is_token_boundary_u16(norm[i - 1])
      if at_start_or_delim {
        // Drive-anchored `C:/...`, `C:\...` (normalized to `/`), or drive-relative
        // `C:secret.md` where a non-empty path token immediately follows `:`.
        if i + 2 < len {
          let c2 = norm[i + 2]
          if c2 == '/' || !is_token_boundary_u16(c2) {
            return true
          }
        }
      }
    }
    i += 1
  }
  false
}

///|
fn has_tilde_home_pattern(norm : String) -> Bool {
  let len = norm.length()
  let mut i = 0
  while i < len {
    if norm[i] == '~' {
      let at_start_or_delim = i == 0 || is_token_boundary_u16(norm[i - 1])
      if at_start_or_delim {
        if i + 1 == len {
          return true
        }
        let next = norm[i + 1]
        if next == '/' || is_token_boundary_u16(next) {
          return true
        }
        // `~user/...`
        let mut j = i + 1
        while j < len && is_word_or_scheme_u16(norm[j]) {
          j += 1
        }
        if j < len && norm[j] == '/' {
          return true
        }
      }
    }
    i += 1
  }
  false
}

///|
fn has_colon_single_slash(norm : String) -> Bool {
  let len = norm.length()
  let mut i = 0
  while i + 1 < len {
    if norm[i] == ':' && norm[i + 1] == '/' {
      // Allow URI schemes with `://` (e.g. `mc-intent://`, `https://`), but
      // block prefixed local absolute paths such as `ev:/etc/passwd` or
      // `path:/Users/alice/notes.md`.
      let is_scheme = i + 2 < len && norm[i + 2] == '/'
      if !is_scheme {
        return true
      }
    }
    i += 1
  }
  false
}

///|
/// Returns true when `text` contains or looks like an absolute, home-relative,
/// UNC, `file:` URI, Windows drive-anchored/drive-relative, or parent-traversing
/// local filesystem path that must never be exported into a shared Git journal
/// (`PUB-1`).
pub fn is_private_local_path(text : String) -> Bool {
  let trimmed = text.trim()
  if trimmed.is_empty() {
    return false
  }
  let s = trimmed.to_owned()
  if s.contains("\\\\") {
    return true
  }
  let norm = s.replace_all(old="\\", new="/")
  let lower = norm.to_lower()
  if norm.has_prefix("/") || lower.contains("file:") {
    return true
  }
  if has_windows_drive_pattern(norm) ||
    has_tilde_home_pattern(norm) ||
    has_colon_single_slash(norm) {
    return true
  }
  // Parent traversal segments (handles mixed `/` and `\` via `norm`).
  if norm == ".." ||
    norm.has_prefix("../") ||
    norm.contains("/../") ||
    norm.has_suffix("/..") {
    return true
  }
  // Well-known private OS roots embedded anywhere in text.
  if lower.contains("/users/") ||
    lower.contains("/home/") ||
    lower.contains("/private/tmp/") ||
    lower.contains("/private/var/") ||
    lower.contains("/var/folders/") ||
    lower.contains("/var/tmp/") ||
    lower.contains("/tmp/") ||
    lower.contains("/etc/") ||
    lower.contains("/root/") {
    return true
  }
  false
}

///|
/// Explicit allowlisted shareable fact payload (`PUB-1`). Local drafts,
/// raw live-run execution events, prompts, environment variables, private
/// filesystem paths, and unrestricted diagnostics are structurally absent.
#derive(Eq, Debug)
pub(all) enum ShareableFactPayload {
  DiscoveryPublished(
    fact_id~ : FactId,
    project~ : @app.ProjectId,
    discovery_id~ : DiscoveryId,
    title~ : DiscoveryTitle,
    producer~ : ProducerRef,
    source_ref~ : SourceRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  ReadyRevisionPublished(
    fact_id~ : FactId,
    revision~ : RevisionNumber,
    supersedes~ : RevisionNumber?,
    intent_uri~ : @intent.PortableIntentUri?,
    source_ref~ : SourceRef,
    source_digest~ : SourceDigest,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  DiscoveryDeferredPublished(
    fact_id~ : FactId,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  DiscoveryWithdrawnPublished(
    fact_id~ : FactId,
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  IntentHandoffPublished(
    fact_id~ : FactId,
    revision~ : RevisionNumber,
    intent_uri~ : @intent.PortableIntentUri,
    source_digest~ : SourceDigest,
    workflow~ : @app.WireWorkflowName,
    workflow_digest~ : @app.WorkflowDigest,
    gate~ : GateName,
    evidence_refs~ : ReadOnlyArray[EvidenceRef],
    producer~ : ProducerRef,
    rationale~ : Rationale,
    recorded_at~ : @app.UnixMillis,
  )
  EffortPublished(
    fact_id~ : FactId,
    project~ : @app.ProjectId,
    effort_id~ : EffortId,
    kind~ : EffortKind,
    title~ : DiscoveryTitle,
    provenance~ : ObservationProvenance,
  )
  LinkAddedPublished(
    fact_id~ : FactId,
    link_id~ : LinkId,
    from_ref~ : LedgerEntityRef,
    to_ref~ : LedgerEntityRef,
    relation~ : LinkRelation,
    provenance~ : ObservationProvenance,
  )
  LinkRemovedPublished(
    fact_id~ : FactId,
    link_id~ : LinkId,
    provenance~ : ObservationProvenance,
  )
  ObservationPublished(
    fact_id~ : FactId,
    observation~ : LedgerObservationPayload,
    provenance~ : ObservationProvenance,
  )
  FactCorrectedPublished(
    fact_id~ : FactId,
    corrects_fact~ : FactId,
    resolution~ : CorrectionResolution,
    provenance~ : ObservationProvenance,
  )
}

///|
/// Returns the local `FactId` carried by a `ShareableFactPayload`.
pub fn ShareableFactPayload::fact_id(self : ShareableFactPayload) -> FactId {
  match self {
    DiscoveryPublished(fact_id~, ..)
    | ReadyRevisionPublished(fact_id~, ..)
    | DiscoveryDeferredPublished(fact_id~, ..)
    | DiscoveryWithdrawnPublished(fact_id~, ..)
    | IntentHandoffPublished(fact_id~, ..)
    | EffortPublished(fact_id~, ..)
    | LinkAddedPublished(fact_id~, ..)
    | LinkRemovedPublished(fact_id~, ..)
    | ObservationPublished(fact_id~, ..)
    | FactCorrectedPublished(fact_id~, ..) => fact_id
  }
}

///|
/// Returns the exact constructor name of a `ShareableFactPayload`.
pub fn ShareableFactPayload::kind_name(self : ShareableFactPayload) -> String {
  match self {
    DiscoveryPublished(..) => "DiscoveryPublished"
    ReadyRevisionPublished(..) => "ReadyRevisionPublished"
    DiscoveryDeferredPublished(..) => "DiscoveryDeferredPublished"
    DiscoveryWithdrawnPublished(..) => "DiscoveryWithdrawnPublished"
    IntentHandoffPublished(..) => "IntentHandoffPublished"
    EffortPublished(..) => "EffortPublished"
    LinkAddedPublished(..) => "LinkAddedPublished"
    LinkRemovedPublished(..) => "LinkRemovedPublished"
    ObservationPublished(..) => "ObservationPublished"
    FactCorrectedPublished(..) => "FactCorrectedPublished"
  }
}

///|
fn shareable_fact_summary_text(payload : ShareableFactPayload) -> String {
  match payload {
    DiscoveryPublished(discovery_id~, title~, ..) =>
      "discovery \{discovery_id.as_str()} (\{title.as_str()})"
    ReadyRevisionPublished(revision~, source_ref~, ..) =>
      "ready revision r\{revision.to_int()} (\{source_ref.as_str()})"
    DiscoveryDeferredPublished(producer~, ..) =>
      "deferred by \{producer.as_str()}"
    DiscoveryWithdrawnPublished(producer~, ..) =>
      "withdrawn by \{producer.as_str()}"
    IntentHandoffPublished(revision~, workflow~, gate~, ..) =>
      "handoff r\{revision.to_int()} via \{workflow.to_string()} gate=\{gate.as_str()}"
    EffortPublished(effort_id~, kind~, ..) =>
      "effort \{effort_id.as_str()} (\{kind.label()})"
    LinkAddedPublished(link_id~, relation~, ..) =>
      "link \{link_id.as_str()} (\{relation_label(relation)})"
    LinkRemovedPublished(link_id~, ..) => "unlink \{link_id.as_str()}"
    ObservationPublished(observation~, ..) =>
      match observation {
        PullRequestStateObserved(pr~, state~, ..) =>
          "pr \{pr.to_entity_ref().display()} \{pr_state_label(state)}"
        RunOutcomeObserved(run~, outcome~) =>
          "run \{run.run_id().to_string()} \{run_outcome_label(outcome)}"
        ReleasePublished(release~, ..) =>
          "release \{release.to_entity_ref().display()}"
        OutcomeAssessed(subject~, status~, ..) =>
          "outcome \{subject.display()} \{goal_outcome_label(status)}"
        ReleaseFeedbackRecorded(release~, followup_discovery~, ..) =>
          "feedback \{release.to_entity_ref().display()} -> \{followup_discovery.as_str()}"
      }
    FactCorrectedPublished(corrects_fact~, ..) =>
      "corrects \{corrects_fact.as_str()}"
  }
}

///|
/// Canonical portable published stream ID for one discovery (`wf/d/<id>`).
/// Independent of machine-local checkout paths so two isolated clones of the
/// same repository share and reconcile the exact same stream.
pub fn published_discovery_stream_id(
  discovery_id : DiscoveryId,
) -> @eventing.StreamId {
  let raw = "wf/d/\{discovery_id.as_str()}"
  @eventing.StreamId(raw) catch {
    _ => abort("published discovery StreamId must be valid")
  }
}

///|
/// Canonical portable published stream ID for the repository's shared links
/// stream (`wf/links`).
pub fn published_links_stream_id() -> @eventing.StreamId {
  @eventing.StreamId("wf/links") catch {
    _ => abort("published links StreamId must be valid")
  }
}

///|
/// Returns true when `stream_id` is a published discovery stream.
pub fn is_published_discovery_stream(stream_id : @eventing.StreamId) -> Bool {
  stream_id.as_string().has_prefix("wf/d/")
}

///|
/// Returns true when `stream_id` is a published project links stream.
pub fn is_published_links_stream(stream_id : @eventing.StreamId) -> Bool {
  stream_id.as_string() == "wf/links"
}

///|
/// Deterministic, content-addressed export `@eventing.EventId` derived from the
/// target published stream, local `FactId`, and canonical exported payload bytes.
/// Scoping to `(stream_id, fact_id, sha256(payload_bytes))` guarantees that
/// independent clones generating identical local timestamp/counter `FactId`s
/// for distinct facts never collide on global journal idempotency keys while
/// preserving exact idempotency when the same clone retries publication.
pub fn export_event_id_for_payload(
  stream_id : @eventing.StreamId,
  fact_id : FactId,
  payload_bytes : Bytes,
) -> @eventing.EventId {
  let buf = StringBuilder()
  buf.write_string("exp-v1\n")
  buf.write_string(stream_id.as_string())
  buf.write_char('\n')
  buf.write_string(fact_id.as_str())
  buf.write_char('\n')
  buf.write_string(@digest.sha256_hex(payload_bytes))
  let hash = @digest.sha256_hex(@utf8.encode(buf.to_string()))
  let raw = "exp:" + hash[0:32].to_owned()
  @eventing.EventId(raw) catch {
    _ => abort("content-addressed export EventId must be valid")
  }
}

///|
/// Legacy helper for single-fact unit fixtures; production planning uses
/// `export_event_id_for_payload`.
pub fn export_event_id_for_fact(fact_id : FactId) -> @eventing.EventId {
  let raw = "exp:\{fact_id.as_str()}"
  @eventing.EventId(raw) catch {
    _ => abort("export EventId derived from valid FactId must be valid")
  }
}

///|
/// Encodes a `ShareableFactPayload` into canonical UTF-8 JSON bytes using
/// constructor-wrapper union encoding (`schema_version: 1`).
pub fn encode_shareable_fact_bytes(payload : ShareableFactPayload) -> Bytes {
  let inner : Json = match payload {
    DiscoveryPublished(
      fact_id~,
      project~,
      discovery_id~,
      title~,
      producer~,
      source_ref~,
      rationale~,
      recorded_at~,
    ) =>
      Json::object({
        "DiscoveryPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "project": project.to_json(),
          "discovery_id": Json::string(discovery_id.as_str()),
          "title": Json::string(title.as_str()),
          "producer": Json::string(producer.as_str()),
          "source_ref": Json::string(source_ref.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": recorded_at.to_json(),
        }),
      })
    ReadyRevisionPublished(
      fact_id~,
      revision~,
      supersedes~,
      intent_uri~,
      source_ref~,
      source_digest~,
      producer~,
      rationale~,
      recorded_at~,
    ) => {
      let obj : Map[String, Json] = Map([
        ("fact_id", Json::string(fact_id.as_str())),
        ("revision", @json.to_json(revision.to_int())),
        ("source_ref", Json::string(source_ref.as_str())),
        ("source_digest", Json::string(source_digest.as_str())),
        ("producer", Json::string(producer.as_str())),
        ("rationale", Json::string(rationale.as_str())),
        ("recorded_at", recorded_at.to_json()),
      ])
      if supersedes is Some(prev) {
        obj["supersedes"] = @json.to_json(prev.to_int())
      }
      if intent_uri is Some(uri) {
        obj["intent_uri"] = Json::string(uri.as_str())
      }
      Json::object({ "ReadyRevisionPublished": Json::object(obj) })
    }
    DiscoveryDeferredPublished(fact_id~, producer~, rationale~, recorded_at~) =>
      Json::object({
        "DiscoveryDeferredPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": recorded_at.to_json(),
        }),
      })
    DiscoveryWithdrawnPublished(fact_id~, producer~, rationale~, recorded_at~) =>
      Json::object({
        "DiscoveryWithdrawnPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": recorded_at.to_json(),
        }),
      })
    IntentHandoffPublished(
      fact_id~,
      revision~,
      intent_uri~,
      source_digest~,
      workflow~,
      workflow_digest~,
      gate~,
      evidence_refs~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      Json::object({
        "IntentHandoffPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "revision": @json.to_json(revision.to_int()),
          "intent_uri": Json::string(intent_uri.as_str()),
          "source_digest": Json::string(source_digest.as_str()),
          "workflow": workflow.to_json(),
          "workflow_digest": workflow_digest.to_json(),
          "gate": Json::string(gate.as_str()),
          "evidence_refs": Json::array(
            evidence_refs.iter().map(e => Json::string(e.as_str())).collect(),
          ),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": recorded_at.to_json(),
        }),
      })
    EffortPublished(fact_id~, project~, effort_id~, kind~, title~, provenance~) =>
      Json::object({
        "EffortPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "project": project.to_json(),
          "effort_id": Json::string(effort_id.as_str()),
          "effort_kind": effort_kind_json(kind),
          "title": Json::string(title.as_str()),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    LinkAddedPublished(
      fact_id~,
      link_id~,
      from_ref~,
      to_ref~,
      relation~,
      provenance~,
    ) =>
      Json::object({
        "LinkAddedPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "link_id": Json::string(link_id.as_str()),
          "from_ref": encode_entity_ref_json(from_ref),
          "to_ref": encode_entity_ref_json(to_ref),
          "relation": Json::string(relation_label(relation)),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    LinkRemovedPublished(fact_id~, link_id~, provenance~) =>
      Json::object({
        "LinkRemovedPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "link_id": Json::string(link_id.as_str()),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    ObservationPublished(fact_id~, observation~, provenance~) =>
      Json::object({
        "ObservationPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "observation": encode_observation_json(observation),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    FactCorrectedPublished(fact_id~, corrects_fact~, resolution~, provenance~) =>
      Json::object({
        "FactCorrectedPublished": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "corrects_fact": Json::string(corrects_fact.as_str()),
          "resolution": encode_resolution_json(resolution),
          "provenance": encode_provenance_json(provenance),
        }),
      })
  }
  let envelope = Json::object({
    "schema_version": @json.to_json(workflow_ledger_export_schema_version),
    "fact": inner,
  })
  @utf8.encode(envelope.stringify())
}

///|
/// Decodes canonical UTF-8 JSON bytes into a `ShareableFactPayload`.
pub fn decode_shareable_fact_bytes(
  bytes : Bytes,
) -> ShareableFactPayload raise LedgerCodecError {
  let text = @utf8.decode(bytes) catch {
    _ =>
      raise MalformedEnvelope(reason="exported fact payload is not valid UTF-8")
  }
  let json = @json.parse(text) catch {
    err =>
      raise MalformedEnvelope(
        reason="exported fact payload is not valid JSON: \{err}",
      )
  }
  guard json is Object(root) else {
    raise MalformedEnvelope(
      reason="exported fact envelope must be a JSON object",
    )
  }
  let schema_v : Int32 = match root.get("schema_version") {
    Some(v) =>
      @json.from_json(v) catch {
        _ =>
          raise MalformedEnvelope(
            reason="exported fact schema_version must be an integer",
          )
      }
    None =>
      raise MalformedEnvelope(reason="missing exported fact schema_version")
  }
  check_schema_version(schema_v, workflow_ledger_export_schema_version)
  guard root.get("fact") is Some(fact_json) else {
    raise MalformedEnvelope(reason="missing exported fact")
  }
  let (ctor, p) = expect_known_wrapper(fact_json, "exported fact", [
    "DiscoveryPublished", "ReadyRevisionPublished", "DiscoveryDeferredPublished",
    "DiscoveryWithdrawnPublished", "IntentHandoffPublished", "EffortPublished", "LinkAddedPublished",
    "LinkRemovedPublished", "ObservationPublished", "FactCorrectedPublished",
  ])
  match ctor {
    "DiscoveryPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let project : @app.ProjectId = match p.get("project") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing project")
      }
      let discovery_id = req_str_ledger(p, "discovery_id", s => DiscoveryId(s))
      let title = req_str_ledger(p, "title", s => DiscoveryTitle(s))
      let producer = req_str_ledger(p, "producer", s => ProducerRef(s))
      let source_ref = req_str_ledger(p, "source_ref", s => SourceRef(s))
      let rationale = req_str_ledger(p, "rationale", s => Rationale(s))
      let recorded_at : @app.UnixMillis = match p.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      DiscoveryPublished(
        fact_id~,
        project~,
        discovery_id~,
        title~,
        producer~,
        source_ref~,
        rationale~,
        recorded_at~,
      )
    }
    "ReadyRevisionPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let rev_raw = req_int32(p, "revision")
      let revision = RevisionNumber(rev_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let supersedes : RevisionNumber? = match p.get("supersedes") {
        None | Some(Null) => None
        Some(v) => {
          let n : Int32 = @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
          Some(
            RevisionNumber(n) catch {
              err => raise MalformedEnvelope(reason=err.message())
            },
          )
        }
      }
      let intent_uri : @intent.PortableIntentUri? = match p.get("intent_uri") {
        None | Some(Null) => None
        Some(String(raw)) =>
          Some(
            @intent.PortableIntentUri(raw) catch {
              err => raise MalformedEnvelope(reason=@debug.to_string(err))
            },
          )
        Some(_) => raise MalformedEnvelope(reason="intent_uri must be a string")
      }
      let source_ref = req_str_ledger(p, "source_ref", s => SourceRef(s))
      let source_digest = req_str_ledger(p, "source_digest", s => {
        SourceDigest(s)
      })
      let producer = req_str_ledger(p, "producer", s => ProducerRef(s))
      let rationale = req_str_ledger(p, "rationale", s => Rationale(s))
      let recorded_at : @app.UnixMillis = match p.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      ReadyRevisionPublished(
        fact_id~,
        revision~,
        supersedes~,
        intent_uri~,
        source_ref~,
        source_digest~,
        producer~,
        rationale~,
        recorded_at~,
      )
    }
    "DiscoveryDeferredPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let producer = req_str_ledger(p, "producer", s => ProducerRef(s))
      let rationale = req_str_ledger(p, "rationale", s => Rationale(s))
      let recorded_at : @app.UnixMillis = match p.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      DiscoveryDeferredPublished(fact_id~, producer~, rationale~, recorded_at~)
    }
    "DiscoveryWithdrawnPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let producer = req_str_ledger(p, "producer", s => ProducerRef(s))
      let rationale = req_str_ledger(p, "rationale", s => Rationale(s))
      let recorded_at : @app.UnixMillis = match p.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      DiscoveryWithdrawnPublished(fact_id~, producer~, rationale~, recorded_at~)
    }
    "IntentHandoffPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let rev_raw = req_int32(p, "revision")
      let revision = RevisionNumber(rev_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let uri_raw = req_str(p, "intent_uri")
      let intent_uri = @intent.PortableIntentUri(uri_raw) catch {
        err => raise MalformedEnvelope(reason=@debug.to_string(err))
      }
      let source_digest = req_str_ledger(p, "source_digest", s => {
        SourceDigest(s)
      })
      let workflow : @app.WireWorkflowName = match p.get("workflow") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing workflow")
      }
      let workflow_digest : @app.WorkflowDigest = match
        p.get("workflow_digest") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing workflow_digest")
      }
      let gate = req_str_ledger(p, "gate", s => GateName(s))
      let ev_arr : Array[EvidenceRef] = []
      match p.get("evidence_refs") {
        Some(Array(items)) =>
          for item in items {
            guard item is String(s) else {
              raise MalformedEnvelope(
                reason="evidence_refs entry must be string",
              )
            }
            let ev = EvidenceRef(s) catch {
              err => raise MalformedEnvelope(reason=err.message())
            }
            ev_arr.push(ev)
          }
        _ => raise MalformedEnvelope(reason="missing evidence_refs array")
      }
      let producer = req_str_ledger(p, "producer", s => ProducerRef(s))
      let rationale = req_str_ledger(p, "rationale", s => Rationale(s))
      let recorded_at : @app.UnixMillis = match p.get("recorded_at") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing recorded_at")
      }
      IntentHandoffPublished(
        fact_id~,
        revision~,
        intent_uri~,
        source_digest~,
        workflow~,
        workflow_digest~,
        gate~,
        evidence_refs=ReadOnlyArray::from_array(ev_arr),
        producer~,
        rationale~,
        recorded_at~,
      )
    }
    "EffortPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let project : @app.ProjectId = match p.get("project") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedEnvelope(reason=@debug.to_string(err))
          }
        None => raise MalformedEnvelope(reason="missing project")
      }
      let effort_id = req_str_ledger(p, "effort_id", s => EffortId(s))
      let kind = req_effort_kind(p)
      let title = req_str_ledger(p, "title", s => DiscoveryTitle(s))
      let provenance = match p.get("provenance") {
        Some(v) => decode_provenance_json(v)
        None => raise MalformedEnvelope(reason="missing provenance")
      }
      EffortPublished(
        fact_id~,
        project~,
        effort_id~,
        kind~,
        title~,
        provenance~,
      )
    }
    "LinkAddedPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let link_id = req_str_ledger(p, "link_id", s => LinkId(s))
      let from_ref = match p.get("from_ref") {
        Some(v) => decode_entity_ref_json(v)
        None => raise MalformedEnvelope(reason="missing from_ref")
      }
      let to_ref = match p.get("to_ref") {
        Some(v) => decode_entity_ref_json(v)
        None => raise MalformedEnvelope(reason="missing to_ref")
      }
      let relation = parse_relation_label(req_str(p, "relation"))
      let provenance = match p.get("provenance") {
        Some(v) => decode_provenance_json(v)
        None => raise MalformedEnvelope(reason="missing provenance")
      }
      LinkAddedPublished(
        fact_id~,
        link_id~,
        from_ref~,
        to_ref~,
        relation~,
        provenance~,
      )
    }
    "LinkRemovedPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let link_id = req_str_ledger(p, "link_id", s => LinkId(s))
      let provenance = match p.get("provenance") {
        Some(v) => decode_provenance_json(v)
        None => raise MalformedEnvelope(reason="missing provenance")
      }
      LinkRemovedPublished(fact_id~, link_id~, provenance~)
    }
    "ObservationPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let observation = match p.get("observation") {
        Some(v) => decode_observation_json(v)
        None => raise MalformedEnvelope(reason="missing observation")
      }
      let provenance = match p.get("provenance") {
        Some(v) => decode_provenance_json(v)
        None => raise MalformedEnvelope(reason="missing provenance")
      }
      ObservationPublished(fact_id~, observation~, provenance~)
    }
    "FactCorrectedPublished" => {
      let fact_id = req_str_ledger(p, "fact_id", s => FactId(s))
      let corrects_fact = req_str_ledger(p, "corrects_fact", s => FactId(s))
      let resolution = match p.get("resolution") {
        Some(v) => decode_resolution_json(v)
        None => raise MalformedEnvelope(reason="missing resolution")
      }
      let provenance = match p.get("provenance") {
        Some(v) => decode_provenance_json(v)
        None => raise MalformedEnvelope(reason="missing provenance")
      }
      FactCorrectedPublished(fact_id~, corrects_fact~, resolution~, provenance~)
    }
    other => raise unknown_name("exported fact", other)
  }
}

///|
fn discovery_event_fact_id(event : WorkflowLedgerEvent) -> FactId? {
  match event {
    DiscoveryRecorded(fact_id~, ..)
    | RevisionRecorded(fact_id~, ..)
    | DiscoveryDeferred(fact_id~, ..)
    | DiscoveryWithdrawn(fact_id~, ..)
    | IntentHandoffRecorded(fact_id~, ..) => Some(fact_id)
    RecordSetAside(..) => None
  }
}

///|
fn link_event_fact_id(event : LedgerLinkEvent) -> FactId? {
  match event {
    EffortRegistered(fact_id~, ..)
    | LinkAdded(fact_id~, ..)
    | LinkRemoved(fact_id~, ..)
    | ObservationRecorded(fact_id~, ..)
    | FactCorrected(fact_id~, ..) => Some(fact_id)
    RecordSetAside(..) => None
  }
}

///|
/// Whether the IRI, the label or another text of a kind has a local path. The
/// IRI of a declared kind can be a `file:` IRI.
fn effort_kind_has_private_path(kind : EffortKind) -> Bool {
  kind.to_wire().free_texts().iter().any(is_private_local_path)
}

///|
fn entity_has_private_path(entity : LedgerEntityRef) -> Bool {
  match entity {
    Effort(kind~, ..) => effort_kind_has_private_path(kind)
    Artifact(source~, source_ref~, ..) =>
      is_private_local_path(source.as_str()) ||
      is_private_local_path(source_ref.as_str())
    _ => false
  }
}

///|
fn provenance_has_private_path(p : ObservationProvenance) -> Bool {
  is_private_local_path(p.producer().as_str()) ||
  is_private_local_path(p.source().as_str()) ||
  is_private_local_path(p.source_revision().as_str()) ||
  is_private_local_path(p.rationale().as_str())
}

///|
/// Allowlist projection from one local `WorkflowLedgerEvent` to either an
/// exportable `ShareableFactPayload` or an explicit `ExclusionReason` + detail.
pub fn project_discovery_event_for_export(
  event : WorkflowLedgerEvent,
) -> Result[ShareableFactPayload, (ExclusionReason, String)] {
  match event {
    DiscoveryRecorded(
      fact_id~,
      project~,
      discovery_id~,
      title~,
      producer~,
      source_ref~,
      rationale~,
      recorded_at~,
    ) =>
      if is_private_local_path(source_ref.as_str()) ||
        is_private_local_path(title.as_str()) ||
        is_private_local_path(producer.as_str()) ||
        is_private_local_path(rationale.as_str()) {
        Err(
          (
            PrivatePath,
            "Discovery fact references a local private filesystem path and cannot be exported.",
          ),
        )
      } else {
        Ok(
          DiscoveryPublished(
            fact_id~,
            project~,
            discovery_id~,
            title~,
            producer~,
            source_ref~,
            rationale~,
            recorded_at~,
          ),
        )
      }
    RevisionRecorded(
      fact_id~,
      revision~,
      supersedes~,
      intent_uri~,
      source_ref~,
      source_digest~,
      status~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      match status {
        Draft =>
          Err(
            (
              LocalDraft,
              "Draft revision r\{revision.to_int()} stays private until marked Ready.",
            ),
          )
        Ready =>
          if is_private_local_path(source_ref.as_str()) ||
            is_private_local_path(producer.as_str()) ||
            is_private_local_path(rationale.as_str()) {
            Err(
              (
                PrivatePath,
                "Revision r\{revision.to_int()} references a local private filesystem path and cannot be exported.",
              ),
            )
          } else {
            Ok(
              ReadyRevisionPublished(
                fact_id~,
                revision~,
                supersedes~,
                intent_uri~,
                source_ref~,
                source_digest~,
                producer~,
                rationale~,
                recorded_at~,
              ),
            )
          }
      }
    DiscoveryDeferred(fact_id~, producer~, rationale~, recorded_at~) =>
      if is_private_local_path(producer.as_str()) ||
        is_private_local_path(rationale.as_str()) {
        Err(
          (
            PrivatePath,
            "Deferral fact references a local private filesystem path and cannot be exported.",
          ),
        )
      } else {
        Ok(
          DiscoveryDeferredPublished(
            fact_id~,
            producer~,
            rationale~,
            recorded_at~,
          ),
        )
      }
    DiscoveryWithdrawn(fact_id~, producer~, rationale~, recorded_at~) =>
      if is_private_local_path(producer.as_str()) ||
        is_private_local_path(rationale.as_str()) {
        Err(
          (
            PrivatePath,
            "Withdrawal fact references a local private filesystem path and cannot be exported.",
          ),
        )
      } else {
        Ok(
          DiscoveryWithdrawnPublished(
            fact_id~,
            producer~,
            rationale~,
            recorded_at~,
          ),
        )
      }
    IntentHandoffRecorded(
      workspace=_,
      fact_id~,
      revision~,
      intent_uri~,
      source_digest~,
      workflow~,
      workflow_digest~,
      gate~,
      evidence_refs~,
      producer~,
      rationale~,
      recorded_at~,
    ) => {
      if is_private_local_path(producer.as_str()) ||
        is_private_local_path(rationale.as_str()) {
        return Err(
          (
            PrivatePath,
            "Handoff r\{revision.to_int()} references a local private filesystem path and cannot be exported.",
          ),
        )
      }
      for ev in evidence_refs {
        if is_private_local_path(ev.as_str()) {
          return Err(
            (
              PrivatePath,
              "Handoff r\{revision.to_int()} cites a local private filesystem path in gate evidence and cannot be exported.",
            ),
          )
        }
      }
      Ok(
        IntentHandoffPublished(
          fact_id~,
          revision~,
          intent_uri~,
          source_digest~,
          workflow~,
          workflow_digest~,
          gate~,
          evidence_refs~,
          producer~,
          rationale~,
          recorded_at~,
        ),
      )
    }
    RecordSetAside(..) =>
      Err(
        (PrivatePath, "Set-aside marker stays private and is never exported."),
      )
  }
}

///|
/// Allowlist projection from one local `LedgerLinkEvent` to either an
/// exportable `ShareableFactPayload` or an explicit `ExclusionReason` + detail.
pub fn project_link_event_for_export(
  event : LedgerLinkEvent,
) -> Result[ShareableFactPayload, (ExclusionReason, String)] {
  match event {
    EffortRegistered(fact_id~, project~, effort_id~, kind~, title~, provenance~) =>
      if is_private_local_path(title.as_str()) ||
        effort_kind_has_private_path(kind) ||
        provenance_has_private_path(provenance) {
        Err(
          (
            PrivatePath,
            "Effort '\{effort_id.as_str()}' references a local private filesystem path and cannot be exported.",
          ),
        )
      } else {
        Ok(
          EffortPublished(
            fact_id~,
            project~,
            effort_id~,
            kind~,
            title~,
            provenance~,
          ),
        )
      }
    LinkAdded(fact_id~, link_id~, from_ref~, to_ref~, relation~, provenance~) =>
      if entity_has_private_path(from_ref) ||
        entity_has_private_path(to_ref) ||
        provenance_has_private_path(provenance) {
        Err(
          (
            PrivatePath,
            "Link '\{link_id.as_str()}' references a local private filesystem path and cannot be exported.",
          ),
        )
      } else {
        Ok(
          LinkAddedPublished(
            fact_id~,
            link_id~,
            from_ref~,
            to_ref~,
            relation~,
            provenance~,
          ),
        )
      }
    LinkRemoved(fact_id~, link_id~, provenance~) =>
      if provenance_has_private_path(provenance) {
        Err(
          (
            PrivatePath,
            "Link removal '\{link_id.as_str()}' references a local private filesystem path and cannot be exported.",
          ),
        )
      } else {
        Ok(LinkRemovedPublished(fact_id~, link_id~, provenance~))
      }
    ObservationRecorded(fact_id~, observation~, provenance~) => {
      if provenance_has_private_path(provenance) {
        return Err(
          (
            PrivatePath,
            "Observation provenance references a local private filesystem path and cannot be exported.",
          ),
        )
      }
      match observation {
        OutcomeAssessed(subject~, summary~, ..) =>
          if entity_has_private_path(subject) ||
            is_private_local_path(summary.as_str()) {
            return Err(
              (
                PrivatePath,
                "Outcome assessment references a local private filesystem path and cannot be exported.",
              ),
            )
          }
        ReleaseFeedbackRecorded(summary~, ..) =>
          if is_private_local_path(summary.as_str()) {
            return Err(
              (
                PrivatePath,
                "Release feedback references a local private filesystem path and cannot be exported.",
              ),
            )
          }
        _ => ()
      }
      Ok(ObservationPublished(fact_id~, observation~, provenance~))
    }
    FactCorrected(fact_id~, corrects_fact~, resolution~, provenance~) =>
      if provenance_has_private_path(provenance) {
        Err(
          (
            PrivatePath,
            "Fact correction references a local private filesystem path and cannot be exported.",
          ),
        )
      } else {
        Ok(
          FactCorrectedPublished(
            fact_id~,
            corrects_fact~,
            resolution~,
            provenance~,
          ),
        )
      }
    RecordSetAside(..) =>
      Err(
        (PrivatePath, "Set-aside marker stays private and is never exported."),
      )
  }
}

///|
/// One local source fact planned for export in a publication batch.
#derive(Eq, Debug)
pub struct PlannedExportFact {
  priv export_event_id : @eventing.EventId
  priv local_fact_id : FactId
  priv local_stream : String
  priv local_sequence : Int64
  priv payload : ShareableFactPayload
  priv payload_bytes : Bytes
}

///|
pub fn PlannedExportFact::export_event_id(
  self : PlannedExportFact,
) -> @eventing.EventId {
  self.export_event_id
}

///|
pub fn PlannedExportFact::local_fact_id(self : PlannedExportFact) -> FactId {
  self.local_fact_id
}

///|
pub fn PlannedExportFact::local_stream(self : PlannedExportFact) -> String {
  self.local_stream
}

///|
pub fn PlannedExportFact::local_sequence(self : PlannedExportFact) -> Int64 {
  self.local_sequence
}

///|
pub fn PlannedExportFact::payload(
  self : PlannedExportFact,
) -> ShareableFactPayload {
  self.payload
}

///|
pub fn PlannedExportFact::payload_bytes(self : PlannedExportFact) -> Bytes {
  self.payload_bytes
}

///|
/// One self-contained export batch targeting one published Git journal stream.
#derive(Eq, Debug)
pub struct PlannedExportBatch {
  priv export_id : ExportId
  priv stream_id : @eventing.StreamId
  priv batch : @journal.Batch
  priv facts : ReadOnlyArray[PlannedExportFact]
  priv payload_bytes : Int32
}

///|
pub fn PlannedExportBatch::export_id(self : PlannedExportBatch) -> ExportId {
  self.export_id
}

///|
pub fn PlannedExportBatch::stream_id(
  self : PlannedExportBatch,
) -> @eventing.StreamId {
  self.stream_id
}

///|
pub fn PlannedExportBatch::batch(self : PlannedExportBatch) -> @journal.Batch {
  self.batch
}

///|
pub fn PlannedExportBatch::facts(
  self : PlannedExportBatch,
) -> ReadOnlyArray[PlannedExportFact] {
  self.facts
}

///|
pub fn PlannedExportBatch::payload_bytes(self : PlannedExportBatch) -> Int32 {
  self.payload_bytes
}

///|
/// One local fact excluded from publication with its explicit reason.
#derive(Eq, Debug)
pub struct ExcludedFactNotice {
  priv local_stream : String
  priv local_sequence : Int64
  priv fact_id : FactId
  priv reason : ExclusionReason
  priv detail : String
}

///|
pub fn ExcludedFactNotice::local_stream(self : ExcludedFactNotice) -> String {
  self.local_stream
}

///|
pub fn ExcludedFactNotice::local_sequence(self : ExcludedFactNotice) -> Int64 {
  self.local_sequence
}

///|
pub fn ExcludedFactNotice::fact_id(self : ExcludedFactNotice) -> FactId {
  self.fact_id
}

///|
pub fn ExcludedFactNotice::reason(self : ExcludedFactNotice) -> ExclusionReason {
  self.reason
}

///|
pub fn ExcludedFactNotice::detail(self : ExcludedFactNotice) -> String {
  self.detail
}

///|
/// Complete pure plan produced by `plan_publication`, carrying the exact
/// confirmation digest, self-contained `@journal.Batch` payloads, and exclusion
/// notices.
#derive(Eq, Debug)
pub struct PublicationPlan {
  priv project : @app.ProjectId
  priv workspace : @app.WorkspaceId
  priv branch : JournalBranchName
  priv selection : PublicationSelection
  priv selection_digest : PreviewDigest
  priv batches : ReadOnlyArray[PlannedExportBatch]
  priv excluded : ReadOnlyArray[ExcludedFactNotice]
  priv already_published_count : Int32
  priv already_pending_count : Int32
}

///|
pub fn PublicationPlan::project(self : PublicationPlan) -> @app.ProjectId {
  self.project
}

///|
pub fn PublicationPlan::workspace(self : PublicationPlan) -> @app.WorkspaceId {
  self.workspace
}

///|
pub fn PublicationPlan::branch(self : PublicationPlan) -> JournalBranchName {
  self.branch
}

///|
pub fn PublicationPlan::selection(
  self : PublicationPlan,
) -> PublicationSelection {
  self.selection
}

///|
pub fn PublicationPlan::selection_digest(
  self : PublicationPlan,
) -> PreviewDigest {
  self.selection_digest
}

///|
pub fn PublicationPlan::batches(
  self : PublicationPlan,
) -> ReadOnlyArray[PlannedExportBatch] {
  self.batches
}

///|
pub fn PublicationPlan::excluded(
  self : PublicationPlan,
) -> ReadOnlyArray[ExcludedFactNotice] {
  self.excluded
}

///|
pub fn PublicationPlan::already_published_count(
  self : PublicationPlan,
) -> Int32 {
  self.already_published_count
}

///|
pub fn PublicationPlan::already_pending_count(self : PublicationPlan) -> Int32 {
  self.already_pending_count
}

///|
fn selection_matches_discovery(
  selection : PublicationSelection,
  discovery_id : DiscoveryId,
  fact_id : FactId,
) -> Bool {
  match selection {
    AllEligible => true
    LinksOnly => false
    Discoveries(ids) => ids.contains(discovery_id)
    Facts(ids) => ids.contains(fact_id)
  }
}

///|
fn selection_matches_link(
  selection : PublicationSelection,
  fact_id : FactId,
) -> Bool {
  match selection {
    AllEligible => true
    LinksOnly => true
    Discoveries(_) => false
    Facts(ids) => ids.contains(fact_id)
  }
}

///|
fn prefix_version_opt(prefix : @journal.Prefix) -> Int64? {
  prefix.version.map(v => v.to_int64())
}

///|
/// Returns the next appendable `@journal.Prefix` for `stream_id`, or `None` if
/// `stream_id` is currently blocked by a conflicted pending batch so callers do
/// not plan an un-appendable batch.
fn stream_effective_base_opt(
  stream_id : @eventing.StreamId,
  published_history : @journal.History,
  pending_batches : ArrayView[@journal.Batch],
) -> @journal.Prefix? {
  let stream_pending : Array[@journal.Batch] = []
  for b in pending_batches {
    if b.stream == stream_id {
      stream_pending.push(b)
    }
  }
  if stream_pending.is_empty() {
    return Some(published_history.tail(stream_id))
  }
  let planned : @journal.Plan? = Some(published_history.plan(stream_pending[:])) catch {
    _ => None
  }
  match planned {
    Some(p) if p.conflicts.is_empty() => Some(p.history.tail(stream_id))
    _ => None
  }
}

///|
fn deterministic_export_id(
  stream_id : @eventing.StreamId,
  base : @journal.Prefix,
  facts : ArrayView[PlannedExportFact],
) -> ExportId {
  let buf = StringBuilder()
  buf.write_string("v1\n")
  buf.write_string(stream_id.as_string())
  buf.write_char('\n')
  buf.write_string(
    match base.version {
      Some(v) => v.to_int64().to_string()
      None => "0"
    },
  )
  buf.write_char(':')
  buf.write_string(base.digest)
  buf.write_char('\n')
  for f in facts {
    buf.write_string(f.export_event_id.as_string())
    buf.write_char('=')
    buf.write_string(@digest.sha256_hex(f.payload_bytes))
    buf.write_char('\n')
  }
  let hash = @digest.sha256_hex(@utf8.encode(buf.to_string()))
  let short = hash[0:24].to_owned()
  ExportId("exp-\{short}") catch {
    _ => abort("deterministic sha256 ExportId must be valid")
  }
}

///|
fn compute_preview_digest(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  branch : JournalBranchName,
  selection : PublicationSelection,
  local_heads : Array[(String, Int64)],
  published_history : @journal.History,
  pending_batches : ArrayView[@journal.Batch],
  batches : Array[PlannedExportBatch],
  excluded : Array[ExcludedFactNotice],
) -> PreviewDigest {
  let buf = StringBuilder()
  buf.write_string("workflow-ledger-preview-v1\n")
  buf.write_string("project=")
  buf.write_string(project.to_string())
  buf.write_string("\nworkspace=")
  buf.write_string(workspace.to_string())
  buf.write_string("\nbranch=")
  buf.write_string(branch.as_str())
  buf.write_string("\nselection=")
  match selection {
    AllEligible => buf.write_string("AllEligible")
    LinksOnly => buf.write_string("LinksOnly")
    Discoveries(ids) => {
      buf.write_string("Discoveries:")
      let sorted = ids.iter().map(d => d.as_str()).collect()
      sorted.sort()
      buf.write_string(sorted.join(","))
    }
    Facts(ids) => {
      buf.write_string("Facts:")
      let sorted = ids.iter().map(f => f.as_str()).collect()
      sorted.sort()
      buf.write_string(sorted.join(","))
    }
  }
  buf.write_string("\nlocal_heads:\n")
  for pair in local_heads {
    buf.write_string(pair.0)
    buf.write_char('=')
    buf.write_string(pair.1.to_string())
    buf.write_char('\n')
  }
  buf.write_string("published_streams:\n")
  let pub_streams = published_history.streams().iter().collect()
  pub_streams.sort_by((a, b) => a.as_string().compare(b.as_string()))
  for sid in pub_streams {
    let tail = published_history.tail(sid)
    buf.write_string(sid.as_string())
    buf.write_char('=')
    buf.write_string(
      match tail.version {
        Some(v) => v.to_int64().to_string()
        None => "0"
      },
    )
    buf.write_char(':')
    buf.write_string(tail.digest)
    buf.write_char('\n')
  }
  buf.write_string("pending:\n")
  for pb in pending_batches {
    buf.write_string(pb.id.as_string())
    buf.write_char('@')
    buf.write_string(pb.stream.as_string())
    buf.write_char('\n')
  }
  buf.write_string("batches:\n")
  for b in batches {
    buf.write_string(b.export_id.as_str())
    buf.write_char('|')
    buf.write_string(b.stream_id.as_string())
    buf.write_char('|')
    buf.write_string(b.batch.base.digest)
    buf.write_char('\n')
    for f in b.facts {
      buf.write_string("  ")
      buf.write_string(f.export_event_id.as_string())
      buf.write_char('|')
      buf.write_string(f.local_stream)
      buf.write_char('#')
      buf.write_string(f.local_sequence.to_string())
      buf.write_char('=')
      buf.write_string(@digest.sha256_hex(f.payload_bytes))
      buf.write_char('\n')
    }
  }
  buf.write_string("excluded:\n")
  for ex in excluded {
    buf.write_string(ex.local_stream)
    buf.write_char('#')
    buf.write_string(ex.local_sequence.to_string())
    buf.write_char('|')
    buf.write_string(ex.fact_id.as_str())
    buf.write_char('|')
    buf.write_string(exclusion_reason_label(ex.reason))
    buf.write_char('\n')
  }
  let digest = "sha256:" + @digest.sha256_hex(@utf8.encode(buf.to_string()))
  PreviewDigest(digest) catch {
    _ => abort("sha256 PreviewDigest must be valid")
  }
}

///|
/// Computes a deterministic, read-only `PublicationPlan` over a project's local
/// discovery and link streams against the currently observed published history
/// and local pending queue (`PUB-1`).
pub fn plan_publication(
  project~ : @app.ProjectId,
  workspace~ : @app.WorkspaceId,
  branch~ : JournalBranchName,
  selection~ : PublicationSelection,
  discoveries~ : ArrayView[(DiscoveryId, ReadOnlyArray[StoredLedgerEvent])],
  links~ : ArrayView[StoredLinkEvent],
  published_history~ : @journal.History,
  pending_batches~ : ArrayView[@journal.Batch],
) -> PublicationPlan raise @journal.JournalError {
  // Index already-published and already-queued export event IDs.
  let published_events : Map[@eventing.EventId, Bool] = Map([])
  for sid in published_history.streams() {
    for entry in published_history.read(sid) {
      for ev in entry.batch.events {
        published_events[ev.id] = true
      }
    }
  }
  let pending_events : Map[@eventing.EventId, Bool] = Map([])
  for pb in pending_batches {
    for ev in pb.events {
      pending_events[ev.id] = true
    }
  }

  let batches : Array[PlannedExportBatch] = []
  let excluded : Array[ExcludedFactNotice] = []
  let local_heads : Array[(String, Int64)] = []
  let mut already_published_count : Int32 = 0
  let mut already_pending_count : Int32 = 0

  // Process discovery streams in deterministic DiscoveryId order.
  let sorted_disc = discoveries.iter().collect()
  sorted_disc.sort_by((a, b) => a.0.as_str().compare(b.0.as_str()))
  for pair in sorted_disc {
    let (disc_id, stored_events) = pair
    let local_stream = discovery_stream_name(disc_id)
    let pub_sid = published_discovery_stream_id(disc_id)
    let last_seq : Int64 = if stored_events.is_empty() {
      0L
    } else {
      stored_events[stored_events.length() - 1].sequence()
    }
    local_heads.push((local_stream, last_seq))
    let planned_facts : Array[PlannedExportFact] = []
    for stored in stored_events {
      guard discovery_event_fact_id(stored.event()) is Some(fid) else {
        continue
      }
      let (payload, payload_bytes) = match
        project_discovery_event_for_export(stored.event()) {
        Err((reason, detail)) => {
          excluded.push({
            local_stream,
            local_sequence: stored.sequence(),
            fact_id: fid,
            reason,
            detail,
          })
          continue
        }
        Ok(p) => (p, encode_shareable_fact_bytes(p))
      }
      let export_eid = export_event_id_for_payload(pub_sid, fid, payload_bytes)
      if published_events.contains(export_eid) {
        already_published_count += 1
        excluded.push({
          local_stream,
          local_sequence: stored.sequence(),
          fact_id: fid,
          reason: AlreadyPublished,
          detail: "Fact '\{fid.as_str()}' is already published on branch '\{branch.as_str()}'.",
        })
        continue
      }
      if pending_events.contains(export_eid) {
        already_pending_count += 1
        excluded.push({
          local_stream,
          local_sequence: stored.sequence(),
          fact_id: fid,
          reason: AlreadyQueued,
          detail: "Fact '\{fid.as_str()}' is already queued in the local publication journal.",
        })
        continue
      }
      if !selection_matches_discovery(selection, disc_id, fid) {
        excluded.push({
          local_stream,
          local_sequence: stored.sequence(),
          fact_id: fid,
          reason: NotSelected,
          detail: "Fact '\{fid.as_str()}' was not included in the requested publication selection.",
        })
        continue
      }
      planned_facts.push({
        export_event_id: export_eid,
        local_fact_id: fid,
        local_stream,
        local_sequence: stored.sequence(),
        payload,
        payload_bytes,
      })
    }
    if !planned_facts.is_empty() {
      match
        stream_effective_base_opt(pub_sid, published_history, pending_batches) {
        None =>
          for pf in planned_facts {
            excluded.push({
              local_stream: pf.local_stream,
              local_sequence: pf.local_sequence,
              fact_id: pf.local_fact_id,
              reason: StreamConflicted,
              detail: "Published stream '\{pub_sid.as_string()}' has a conflicted pending batch and cannot accept new exports until resolved.",
            })
          }
        Some(base) => {
          let export_id = deterministic_export_id(
            pub_sid,
            base,
            planned_facts[:],
          )
          let batch_id = export_id.to_batch_id() catch {
            _ => abort("deterministic ExportId converts to valid BatchId")
          }
          let journal_events : Array[@journal.Event] = []
          let mut total_bytes : Int32 = 0
          for pf in planned_facts {
            journal_events.push(
              @journal.Event(pf.export_event_id, pf.payload_bytes),
            )
            total_bytes += pf.payload_bytes.length()
          }
          let batch = @journal.Batch(batch_id, pub_sid, base, journal_events[:])
          batches.push({
            export_id,
            stream_id: pub_sid,
            batch,
            facts: ReadOnlyArray::from_array(planned_facts),
            payload_bytes: total_bytes,
          })
        }
      }
    }
  }

  // Process the single owning project links stream (`g_links`).
  let links_pub_sid = published_links_stream_id()
  let links_last_seq : Int64 = if links.is_empty() {
    0L
  } else {
    links[links.length() - 1].sequence()
  }
  local_heads.push((project_links_stream_name, links_last_seq))
  let planned_link_facts : Array[PlannedExportFact] = []
  for stored in links {
    guard link_event_fact_id(stored.event()) is Some(fid) else { continue }
    let (payload, payload_bytes) = match
      project_link_event_for_export(stored.event()) {
      Err((reason, detail)) => {
        excluded.push({
          local_stream: project_links_stream_name,
          local_sequence: stored.sequence(),
          fact_id: fid,
          reason,
          detail,
        })
        continue
      }
      Ok(p) => (p, encode_shareable_fact_bytes(p))
    }
    let export_eid = export_event_id_for_payload(
      links_pub_sid, fid, payload_bytes,
    )
    if published_events.contains(export_eid) {
      already_published_count += 1
      excluded.push({
        local_stream: project_links_stream_name,
        local_sequence: stored.sequence(),
        fact_id: fid,
        reason: AlreadyPublished,
        detail: "Fact '\{fid.as_str()}' is already published on branch '\{branch.as_str()}'.",
      })
      continue
    }
    if pending_events.contains(export_eid) {
      already_pending_count += 1
      excluded.push({
        local_stream: project_links_stream_name,
        local_sequence: stored.sequence(),
        fact_id: fid,
        reason: AlreadyQueued,
        detail: "Fact '\{fid.as_str()}' is already queued in the local publication journal.",
      })
      continue
    }
    if !selection_matches_link(selection, fid) {
      excluded.push({
        local_stream: project_links_stream_name,
        local_sequence: stored.sequence(),
        fact_id: fid,
        reason: NotSelected,
        detail: "Fact '\{fid.as_str()}' was not included in the requested publication selection.",
      })
      continue
    }
    planned_link_facts.push({
      export_event_id: export_eid,
      local_fact_id: fid,
      local_stream: project_links_stream_name,
      local_sequence: stored.sequence(),
      payload,
      payload_bytes,
    })
  }
  if !planned_link_facts.is_empty() {
    let pub_sid = links_pub_sid
    match
      stream_effective_base_opt(pub_sid, published_history, pending_batches) {
      None =>
        for pf in planned_link_facts {
          excluded.push({
            local_stream: pf.local_stream,
            local_sequence: pf.local_sequence,
            fact_id: pf.local_fact_id,
            reason: StreamConflicted,
            detail: "Published stream '\{pub_sid.as_string()}' has a conflicted pending batch and cannot accept new exports until resolved.",
          })
        }
      Some(base) => {
        let export_id = deterministic_export_id(
          pub_sid,
          base,
          planned_link_facts[:],
        )
        let batch_id = export_id.to_batch_id() catch {
          _ => abort("deterministic ExportId converts to valid BatchId")
        }
        let journal_events : Array[@journal.Event] = []
        let mut total_bytes : Int32 = 0
        for pf in planned_link_facts {
          journal_events.push(
            @journal.Event(pf.export_event_id, pf.payload_bytes),
          )
          total_bytes += pf.payload_bytes.length()
        }
        let batch = @journal.Batch(batch_id, pub_sid, base, journal_events[:])
        batches.push({
          export_id,
          stream_id: pub_sid,
          batch,
          facts: ReadOnlyArray::from_array(planned_link_facts),
          payload_bytes: total_bytes,
        })
      }
    }
  }

  let selection_digest = compute_preview_digest(
    project, workspace, branch, selection, local_heads, published_history, pending_batches,
    batches, excluded,
  )
  {
    project,
    workspace,
    branch,
    selection,
    selection_digest,
    batches: ReadOnlyArray::from_array(batches),
    excluded: ReadOnlyArray::from_array(excluded),
    already_published_count,
    already_pending_count,
  }
}

///|
/// Projects a `PublicationPlan` into its wire `WirePublicationPreview` DTO.
pub fn publication_plan_to_wire(
  plan : PublicationPlan,
  verified_at~ : @app.UnixMillis,
) -> @app.WirePublicationPreview raise @app.WorkflowLedgerWireError {
  let wire_batches : Array[@app.WireExportBatchPreview] = []
  for b in plan.batches {
    let wire_facts : Array[@app.WireShareableFactSummary] = []
    for f in b.facts {
      wire_facts.push({
        export_event_id: f.export_event_id.as_string(),
        local_fact_id: @app.WireFactId(f.local_fact_id.as_str()),
        local_stream: f.local_stream,
        local_sequence: f.local_sequence,
        fact_kind: f.payload.kind_name(),
        summary: shareable_fact_summary_text(f.payload),
      })
    }
    wire_batches.push({
      export_id: @app.WireExportId(b.export_id.as_str()),
      stream_id: b.stream_id.as_string(),
      base_version: prefix_version_opt(b.batch.base),
      base_digest: b.batch.base.digest,
      facts: ReadOnlyArray::from_array(wire_facts),
      payload_bytes: b.payload_bytes,
    })
  }
  let wire_excluded : Array[@app.WireExcludedFactNotice] = []
  for ex in plan.excluded {
    wire_excluded.push({
      local_stream: ex.local_stream,
      local_sequence: ex.local_sequence,
      fact_id: @app.WireFactId(ex.fact_id.as_str()),
      reason: wire_exclusion_reason(ex.reason),
      detail: ex.detail,
    })
  }
  {
    project: plan.project,
    branch: @app.WireJournalBranchName(plan.branch.as_str()),
    workspace: plan.workspace,
    selection: wire_publication_selection(plan.selection),
    selection_digest: @app.WirePreviewDigest(plan.selection_digest.as_str()),
    batches: ReadOnlyArray::from_array(wire_batches),
    excluded: ReadOnlyArray::from_array(wire_excluded),
    already_published_count: plan.already_published_count,
    already_pending_count: plan.already_pending_count,
    verified_at,
  }
}

///|
/// Pure domain replay policy passed to `eventing-git` during synchronization
/// (`PUB-1`):
/// - Same-stream conflicts on discovery streams (decisions, dispositions,
///   handoffs) ALWAYS return `RejectReplay`, keeping both histories recoverable
///   and the rejected decision out of shared reports.
/// - On the project links stream, ONLY independent observations with satisfied
///   references and no conflicting authoritative state may replay automatically.
pub fn evaluate_publication_replay(
  proposal : @journal.Batch,
  observed_entries : ReadOnlyArray[@journal.Entry],
) -> @journal.Decision {
  // Discovery streams carry lifecycle/readiness decisions: never auto-replay.
  if is_published_discovery_stream(proposal.stream) ||
    !is_published_links_stream(proposal.stream) {
    return RejectReplay
  }
  // Decode observed history of the links stream in two passes so retracted,
  // superseded, or disputed facts are excluded from active authority.
  let decoded_observed : Array[ShareableFactPayload] = []
  let observed_fact_ids : Map[FactId, Bool] = Map([])
  let invalidated_facts : Map[FactId, Bool] = Map([])
  for entry in observed_entries {
    for ev in entry.batch.events {
      let decoded : ShareableFactPayload = decode_shareable_fact_bytes(
        ev.payload,
      ) catch {
        _ => return RejectReplay
      }
      observed_fact_ids[decoded.fact_id()] = true
      decoded_observed.push(decoded)
      if decoded is FactCorrectedPublished(corrects_fact~, ..) {
        invalidated_facts[corrects_fact] = true
      }
    }
  }
  // Key all cross-clone comparisons by portable identity (never machine-local
  // ProjectId) so conflicts between isolated clones are detected accurately.
  let observed_efforts : Map[EffortId, Bool] = Map([])
  let observed_releases : Map[String, String?] = Map([])
  let authoritative_pr_states : Map[String, PullRequestObservedState] = Map([])
  let observed_run_outcomes : Map[@app.LiveRunId, RunObservedOutcome] = Map([])
  let observed_outcomes : Map[String, GoalOutcomeStatus] = Map([])
  for decoded in decoded_observed {
    if invalidated_facts.contains(decoded.fact_id()) {
      continue
    }
    match decoded {
      EffortPublished(effort_id~, ..) => observed_efforts[effort_id] = true
      ObservationPublished(observation~, ..) =>
        match observation {
          PullRequestStateObserved(pr~, state~, authoritative=true) =>
            authoritative_pr_states[pr.to_entity_ref().display()] = state
          ReleasePublished(release~, delivered_revision~) =>
            observed_releases[release.to_entity_ref().display()] = delivered_revision.map(dr => {
                dr.to_entity_ref().display()
              },
            )
          RunOutcomeObserved(run~, outcome~) =>
            observed_run_outcomes[run.run_id()] = outcome
          OutcomeAssessed(subject~, status~, ..) =>
            observed_outcomes[subject.display()] = status
          _ => ()
        }
      _ => ()
    }
  }
  // Verify every event in the proposed batch is an independent observation
  // with satisfied references and no authoritative or intra-batch conflict.
  let proposed_fact_ids : Map[FactId, Bool] = Map([])
  let proposed_pr_states : Map[String, PullRequestObservedState] = Map([])
  for ev in proposal.events {
    let decoded : ShareableFactPayload = decode_shareable_fact_bytes(ev.payload) catch {
      _ => return RejectReplay
    }
    let fid = decoded.fact_id()
    if observed_fact_ids.contains(fid) || proposed_fact_ids.contains(fid) {
      return RejectReplay
    }
    proposed_fact_ids[fid] = true
    match decoded {
      ObservationPublished(observation~, ..) =>
        match observation {
          OutcomeAssessed(subject~, status~, ..) => {
            match subject {
              Effort(effort_id~, ..) =>
                if !observed_efforts.contains(effort_id) {
                  return RejectReplay
                }
              Release(..) =>
                if !observed_releases.contains(subject.display()) {
                  return RejectReplay
                }
              // Discovery revisions live on separate streams and cannot be
              // verified as satisfied from `wf/links` history alone.
              DiscoveryRevision(..) => return RejectReplay
              _ => ()
            }
            let skey = subject.display()
            match observed_outcomes.get(skey) {
              Some(prev) if prev != status => return RejectReplay
              _ => observed_outcomes[skey] = status
            }
          }
          PullRequestStateObserved(pr~, state~, authoritative~) => {
            let pkey = pr.to_entity_ref().display()
            match authoritative_pr_states.get(pkey) {
              Some(auth_state) if auth_state != state => return RejectReplay
              _ => ()
            }
            match proposed_pr_states.get(pkey) {
              Some(prev_state) if prev_state != state => return RejectReplay
              _ => proposed_pr_states[pkey] = state
            }
            if authoritative {
              authoritative_pr_states[pkey] = state
            }
          }
          ReleasePublished(release~, delivered_revision~) => {
            let rkey = release.to_entity_ref().display()
            let rev_key = delivered_revision.map(dr => {
              dr.to_entity_ref().display()
            })
            match observed_releases.get(rkey) {
              Some(prev_rev) if prev_rev != rev_key => return RejectReplay
              _ => observed_releases[rkey] = rev_key
            }
          }
          ReleaseFeedbackRecorded(release~, ..) => {
            let rkey = release.to_entity_ref().display()
            if !observed_releases.contains(rkey) {
              return RejectReplay
            }
          }
          RunOutcomeObserved(run~, outcome~) => {
            let rid = run.run_id()
            match observed_run_outcomes.get(rid) {
              Some(prev) if prev != outcome => return RejectReplay
              _ => observed_run_outcomes[rid] = outcome
            }
          }
        }
      // Structural links, efforts, or corrections require a domain decision.
      _ => return RejectReplay
    }
  }
  AcceptReplay
}

///|
/// Persisted local-to-export receipt entry stored privately outside Git so
/// retries after interrupted acknowledgements reconcile idempotently by
/// `export_id` (`PUB-1`).
#derive(Eq, Debug)
pub struct ExportMappingEntry {
  priv export_event_id : String
  priv local_stream : String
  priv local_sequence : Int64
  priv local_fact_id : FactId
}

///|
pub fn ExportMappingEntry::ExportMappingEntry(
  export_event_id~ : String,
  local_stream~ : String,
  local_sequence~ : Int64,
  local_fact_id~ : FactId,
) -> ExportMappingEntry raise WorkflowLedgerError {
  guard local_sequence >= 1L else {
    raise InvalidSequence(input=local_sequence, rule="must be at least 1")
  }
  { export_event_id, local_stream, local_sequence, local_fact_id, }
}

///|
pub fn ExportMappingEntry::export_event_id(self : ExportMappingEntry) -> String {
  self.export_event_id
}

///|
pub fn ExportMappingEntry::local_stream(self : ExportMappingEntry) -> String {
  self.local_stream
}

///|
pub fn ExportMappingEntry::local_sequence(self : ExportMappingEntry) -> Int64 {
  self.local_sequence
}

///|
pub fn ExportMappingEntry::local_fact_id(self : ExportMappingEntry) -> FactId {
  self.local_fact_id
}

///|
/// Receipt state of one tracked export batch.
#derive(Eq, Debug)
pub(all) enum ExportReceiptState {
  Queued
  Published(
    commit_id~ : @app.WireGitCommitId?,
    tail_version~ : Int64,
    tail_digest~ : String,
  )
  Conflicted(reason~ : String)
}

///|
/// Tracked export batch receipt mapping `export_id` to its local source facts.
#derive(Eq, Debug)
pub struct ExportReceiptRecord {
  priv export_id : ExportId
  priv stream_id : String
  priv branch : JournalBranchName
  priv selection_digest : PreviewDigest
  priv entries : ReadOnlyArray[ExportMappingEntry]
  priv state : ExportReceiptState
}

///|
pub fn ExportReceiptRecord::ExportReceiptRecord(
  export_id~ : ExportId,
  stream_id~ : String,
  branch~ : JournalBranchName,
  selection_digest~ : PreviewDigest,
  entries~ : ReadOnlyArray[ExportMappingEntry],
  state~ : ExportReceiptState,
) -> ExportReceiptRecord {
  { export_id, stream_id, branch, selection_digest, entries, state, }
}

///|
pub fn ExportReceiptRecord::export_id(self : ExportReceiptRecord) -> ExportId {
  self.export_id
}

///|
pub fn ExportReceiptRecord::stream_id(self : ExportReceiptRecord) -> String {
  self.stream_id
}

///|
pub fn ExportReceiptRecord::branch(
  self : ExportReceiptRecord,
) -> JournalBranchName {
  self.branch
}

///|
pub fn ExportReceiptRecord::selection_digest(
  self : ExportReceiptRecord,
) -> PreviewDigest {
  self.selection_digest
}

///|
pub fn ExportReceiptRecord::entries(
  self : ExportReceiptRecord,
) -> ReadOnlyArray[ExportMappingEntry] {
  self.entries
}

///|
pub fn ExportReceiptRecord::state(
  self : ExportReceiptRecord,
) -> ExportReceiptState {
  self.state
}

///|
/// Builds an initial `ExportReceiptRecord` from a `PlannedExportBatch` and its
/// journal receipt (`Queued` or already `Published`).
pub fn receipt_record_for_planned_batch(
  planned : PlannedExportBatch,
  branch~ : JournalBranchName,
  selection_digest~ : PreviewDigest,
  state~ : ExportReceiptState,
) -> ExportReceiptRecord {
  let entries : Array[ExportMappingEntry] = []
  for f in planned.facts {
    entries.push({
      export_event_id: f.export_event_id.as_string(),
      local_stream: f.local_stream,
      local_sequence: f.local_sequence,
      local_fact_id: f.local_fact_id,
    })
  }
  {
    export_id: planned.export_id,
    stream_id: planned.stream_id.as_string(),
    branch,
    selection_digest,
    entries: ReadOnlyArray::from_array(entries),
    state,
  }
}

///|
fn conflict_reason_summary(reason : @journal.Block) -> String {
  match reason {
    Incompatible => "incompatible same-stream update requires a domain decision"
    Capacity => "published stream or tree capacity limit exceeded"
    Identity(key) => "identity conflict on '\{key}'"
    Dependency(bid) =>
      "blocked by earlier conflicting export batch '\{bid.as_string()}'"
  }
}

///|
/// Filters export receipts to those targeting `branch`.
pub fn filter_receipts_for_branch(
  receipts : ArrayView[ExportReceiptRecord],
  branch : JournalBranchName,
) -> ReadOnlyArray[ExportReceiptRecord] {
  let out : Array[ExportReceiptRecord] = []
  for r in receipts {
    if r.branch == branch {
      out.push(r)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Indexes all exportable local facts in a project by their deterministic
/// content-addressed `@eventing.EventId` so missing receipt mappings (for
/// example after a crash or I/O error between `journal.append` and
/// `save_export_receipts`) can be reconstructed cleanly during reconciliation
/// without synthesizing receipts for batches authored by other clones.
pub fn build_local_export_mapping_index(
  discoveries~ : ArrayView[(DiscoveryId, ReadOnlyArray[StoredLedgerEvent])],
  links~ : ArrayView[StoredLinkEvent],
) -> Map[@eventing.EventId, ExportMappingEntry] {
  let index : Map[@eventing.EventId, ExportMappingEntry] = Map([])
  for pair in discoveries {
    let (disc_id, stored_events) = pair
    let local_stream = discovery_stream_name(disc_id)
    let pub_sid = published_discovery_stream_id(disc_id)
    for stored in stored_events {
      guard discovery_event_fact_id(stored.event()) is Some(fid) else {
        continue
      }
      match project_discovery_event_for_export(stored.event()) {
        Ok(payload) => {
          let payload_bytes = encode_shareable_fact_bytes(payload)
          let export_eid = export_event_id_for_payload(
            pub_sid, fid, payload_bytes,
          )
          index[export_eid] = {
            export_event_id: export_eid.as_string(),
            local_stream,
            local_sequence: stored.sequence(),
            local_fact_id: fid,
          }
        }
        Err(_) => ()
      }
    }
  }
  let links_pub_sid = published_links_stream_id()
  for stored in links {
    guard link_event_fact_id(stored.event()) is Some(fid) else { continue }
    match project_link_event_for_export(stored.event()) {
      Ok(payload) => {
        let payload_bytes = encode_shareable_fact_bytes(payload)
        let export_eid = export_event_id_for_payload(
          links_pub_sid, fid, payload_bytes,
        )
        index[export_eid] = {
          export_event_id: export_eid.as_string(),
          local_stream: project_links_stream_name,
          local_sequence: stored.sequence(),
          local_fact_id: fid,
        }
      }
      Err(_) => ()
    }
  }
  index
}

///|
fn recovered_selection_digest(
  branch : JournalBranchName,
  export_id : ExportId,
) -> PreviewDigest {
  let raw = "recovered-receipt-v1\n\{branch.as_str()}\n\{export_id.as_str()}"
  let hex = @digest.sha256_hex(@utf8.encode(raw))
  PreviewDigest("sha256:\{hex}") catch {
    _ => abort("deterministic sha256 PreviewDigest must be valid")
  }
}

///|
fn reconstruct_entries_for_batch(
  batch : @journal.Batch,
  local_fact_index : Map[@eventing.EventId, ExportMappingEntry],
) -> ReadOnlyArray[ExportMappingEntry] {
  let matched : Array[ExportMappingEntry] = []
  for ev in batch.events {
    if local_fact_index.get(ev.id) is Some(entry) {
      matched.push(entry)
    }
  }
  ReadOnlyArray::from_array(matched)
}

///|
/// Reconciles local export receipts for `branch` against the latest observed
/// published history, pending queue, and sync conflicts, guaranteeing one
/// unique receipt per `export_id` while preserving receipts belonging to other
/// branches untouched (`PUB-1`). When `local_fact_index` is supplied, any batch
/// present in `published_history` or `pending_batches` whose events belong to
/// this local project but whose receipt was lost after `journal.append` is
/// automatically reconstructed.
pub fn reconcile_export_receipts(
  existing : ArrayView[ExportReceiptRecord],
  branch~ : JournalBranchName,
  published_commit_id~ : @app.WireGitCommitId?,
  published_history~ : @journal.History,
  pending_batches~ : ArrayView[@journal.Batch],
  conflicts~ : ArrayView[@journal.Conflict],
  local_fact_index~ : Map[@eventing.EventId, ExportMappingEntry] = Map([]),
) -> ReadOnlyArray[ExportReceiptRecord] {
  // Index published batches by BatchId -> Entry.
  let pub_by_id : Map[String, @journal.Entry] = Map([])
  for sid in published_history.streams() {
    for entry in published_history.read(sid) {
      pub_by_id[entry.batch.id.as_string()] = entry
    }
  }
  let conflict_by_id : Map[String, @journal.Conflict] = Map([])
  for c in conflicts {
    conflict_by_id[c.proposal.id.as_string()] = c
  }
  let pending_by_id : Map[String, Bool] = Map([])
  for pb in pending_batches {
    pending_by_id[pb.id.as_string()] = true
  }

  let out : Array[ExportReceiptRecord] = []
  let seen : Map[String, Int32] = Map([])
  for rec in existing {
    let key = "\{rec.branch.as_str()}::\{rec.export_id.as_str()}"
    let updated : ExportReceiptRecord = if rec.branch != branch {
      rec
    } else {
      let eid = rec.export_id.as_str()
      let updated_state : ExportReceiptState = match pub_by_id.get(eid) {
        Some(entry) => {
          let ver = entry.tail.version.map(v => v.to_int64()).unwrap_or(1L)
          let kept_commit = match rec.state {
            Published(commit_id=Some(old_cid), ..) => Some(old_cid)
            _ => published_commit_id
          }
          Published(
            commit_id=kept_commit,
            tail_version=ver,
            tail_digest=entry.tail.digest,
          )
        }
        None =>
          match conflict_by_id.get(eid) {
            Some(c) => Conflicted(reason=conflict_reason_summary(c.reason))
            None =>
              if pending_by_id.contains(eid) {
                match rec.state {
                  Conflicted(_) => rec.state
                  _ => Queued
                }
              } else {
                rec.state
              }
          }
      }
      { ..rec, state: updated_state, }
    }
    match seen.get(key) {
      Some(idx) => out[idx] = updated
      None => {
        seen[key] = out.length()
        out.push(updated)
      }
    }
  }
  // Reconstruct missing receipts for batches authored by this clone that exist
  // in `published_history` or `pending_batches` (e.g. crash or I/O failure
  // between `journal.append` and `save_export_receipts`).
  if !local_fact_index.is_empty() {
    let pub_streams = published_history.streams().iter().collect()
    pub_streams.sort_by((a, b) => a.as_string().compare(b.as_string()))
    for sid in pub_streams {
      for entry in published_history.read(sid) {
        let raw_id = entry.batch.id.as_string()
        let key = "\{branch.as_str()}::\{raw_id}"
        if seen.contains(key) {
          continue
        }
        let entries = reconstruct_entries_for_batch(
          entry.batch,
          local_fact_index,
        )
        if entries.is_empty() {
          continue
        }
        let export_id = ExportId(raw_id) catch { _ => continue }
        let ver = entry.tail.version.map(v => v.to_int64()).unwrap_or(1L)
        let rec : ExportReceiptRecord = {
          export_id,
          stream_id: entry.batch.stream.as_string(),
          branch,
          selection_digest: recovered_selection_digest(branch, export_id),
          entries,
          state: Published(
            commit_id=published_commit_id,
            tail_version=ver,
            tail_digest=entry.tail.digest,
          ),
        }
        seen[key] = out.length()
        out.push(rec)
      }
    }
    for pb in pending_batches {
      let raw_id = pb.id.as_string()
      let key = "\{branch.as_str()}::\{raw_id}"
      if seen.contains(key) {
        continue
      }
      let entries = reconstruct_entries_for_batch(pb, local_fact_index)
      if entries.is_empty() {
        continue
      }
      let export_id = ExportId(raw_id) catch { _ => continue }
      let state : ExportReceiptState = match conflict_by_id.get(raw_id) {
        Some(c) => Conflicted(reason=conflict_reason_summary(c.reason))
        None => Queued
      }
      let rec : ExportReceiptRecord = {
        export_id,
        stream_id: pb.stream.as_string(),
        branch,
        selection_digest: recovered_selection_digest(branch, export_id),
        entries,
        state,
      }
      seen[key] = out.length()
      out.push(rec)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Merges newly queued/published receipt records into `existing`, deduplicating
/// by `(branch, export_id)`.
pub fn upsert_export_receipts(
  existing : ArrayView[ExportReceiptRecord],
  additions : ArrayView[ExportReceiptRecord],
) -> ReadOnlyArray[ExportReceiptRecord] {
  let out : Array[ExportReceiptRecord] = existing.iter().collect()
  let index : Map[String, Int32] = Map([])
  for i, rec in out {
    index["\{rec.branch.as_str()}::\{rec.export_id.as_str()}"] = i
  }
  for rec in additions {
    let key = "\{rec.branch.as_str()}::\{rec.export_id.as_str()}"
    match index.get(key) {
      Some(idx) => out[idx] = rec
      None => {
        index[key] = out.length()
        out.push(rec)
      }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Computes the aggregate project-level `WirePublicationState` from configured
/// journal state, published history, pending queue, and active conflicts.
/// Retain this for project-level status views; per-discovery and per-links
/// queries MUST use `compute_stream_publication_state`.
pub fn compute_publication_state(
  journal_configured~ : Bool,
  published_history~ : @journal.History,
  pending_batches~ : ArrayView[@journal.Batch],
  conflicts~ : ArrayView[@journal.Conflict],
  receipts~ : ArrayView[ExportReceiptRecord],
) -> @app.WirePublicationState {
  if !conflicts.is_empty() {
    return Conflict
  }
  for r in receipts {
    if r.state is Conflicted(_) {
      // Only treat as active conflict if still pending.
      for pb in pending_batches {
        if pb.id.as_string() == r.export_id.as_str() {
          return Conflict
        }
      }
    }
  }
  if !pending_batches.is_empty() {
    return Pending
  }
  if journal_configured && !published_history.streams().is_empty() {
    return Published
  }
  LocalOnly
}

///|
/// Computes the `WirePublicationState` scoped strictly to one published stream
/// (such as `wf/d/<discovery_id>` or `wf/links`), so unrelated published,
/// pending, or conflicted streams never mislabel a local-only discovery.
pub fn compute_stream_publication_state(
  stream_id~ : @eventing.StreamId,
  journal_configured~ : Bool,
  published_history~ : @journal.History,
  pending_batches~ : ArrayView[@journal.Batch],
  conflicts~ : ArrayView[@journal.Conflict],
  receipts~ : ArrayView[ExportReceiptRecord],
) -> @app.WirePublicationState {
  let sid_str = stream_id.as_string()
  for c in conflicts {
    if c.proposal.stream == stream_id {
      return Conflict
    }
  }
  let stream_pending : Array[@journal.Batch] = []
  for pb in pending_batches {
    if pb.stream == stream_id {
      stream_pending.push(pb)
    }
  }
  for r in receipts {
    if r.stream_id == sid_str && r.state is Conflicted(_) {
      for pb in stream_pending {
        if pb.id.as_string() == r.export_id.as_str() {
          return Conflict
        }
      }
    }
  }
  if !stream_pending.is_empty() {
    return Pending
  }
  if journal_configured && !published_history.read(stream_id).is_empty() {
    return Published
  }
  LocalOnly
}

///|
/// Converts a `@journal.Conflict` into its wire DTO.
pub fn journal_conflict_to_wire(
  conflict : @journal.Conflict,
) -> @app.WirePublicationConflict raise @app.WorkflowLedgerWireError {
  let reason : @app.WirePublicationConflictReason = match conflict.reason {
    Incompatible => Incompatible
    Capacity => Capacity
    Identity(key) => Identity(key~)
    Dependency(bid) => Dependency(export_id=@app.WireExportId(bid.as_string()))
  }
  let local_fids : Array[@app.WireFactId] = []
  for ev in conflict.proposal.events {
    let fid_str = match
      (Some(decode_shareable_fact_bytes(ev.payload)) catch { _ => None }) {
      Some(decoded) => decoded.fact_id().as_str()
      None =>
        if ev.id.as_string().has_prefix("exp:") {
          ev.id.as_string()[4:].to_owned()
        } else {
          ev.id.as_string()
        }
    }
    let wf : @app.WireFactId? = Some(@app.WireFactId(fid_str)) catch {
      _ => None
    }
    if wf is Some(v) {
      local_fids.push(v)
    }
  }
  {
    export_id: @app.WireExportId(conflict.proposal.id.as_string()),
    stream_id: conflict.proposal.stream.as_string(),
    observed_version: prefix_version_opt(conflict.observed),
    observed_digest: conflict.observed.digest,
    reason,
    local_fact_ids: ReadOnlyArray::from_array(local_fids),
  }
}

///|
/// Converts a domain `ExportReceiptRecord` into its wire DTO.
pub fn export_receipt_to_wire(
  rec : ExportReceiptRecord,
) -> @app.WirePublicationReceipt raise @app.WorkflowLedgerWireError {
  let state : @app.WireExportReceiptState = match rec.state {
    Queued => Queued
    Published(commit_id~, tail_version~, tail_digest~) =>
      Published(commit_id~, tail_version~, tail_digest~)
    Conflicted(reason~) => Conflicted(reason~)
  }
  let fids : Array[@app.WireFactId] = []
  for e in rec.entries {
    fids.push(@app.WireFactId(e.local_fact_id.as_str()))
  }
  {
    export_id: @app.WireExportId(rec.export_id.as_str()),
    stream_id: rec.stream_id,
    state,
    local_fact_ids: ReadOnlyArray::from_array(fids),
  }
}

///|
/// Counts total published events across all streams in `published_history`.
pub fn count_published_facts(published_history : @journal.History) -> Int32 {
  let mut total = 0
  for sid in published_history.streams() {
    for entry in published_history.read(sid) {
      total += entry.batch.events.length()
    }
  }
  total
}

///|
/// Encodes a list of `ExportReceiptRecord`s to JSON for private outside-Git
/// persistence.
pub fn encode_export_receipts_json(
  records : ArrayView[ExportReceiptRecord],
) -> Json {
  let arr : Array[Json] = []
  for r in records {
    let entries : Array[Json] = []
    for e in r.entries {
      entries.push(
        Json::object({
          "export_event_id": Json::string(e.export_event_id),
          "local_stream": Json::string(e.local_stream),
          "local_sequence": @json.to_json(e.local_sequence),
          "local_fact_id": Json::string(e.local_fact_id.as_str()),
        }),
      )
    }
    let state_json : Json = match r.state {
      Queued => Json::string("Queued")
      Published(commit_id~, tail_version~, tail_digest~) => {
        let obj : Map[String, Json] = Map([
          ("tail_version", @json.to_json(tail_version)),
          ("tail_digest", Json::string(tail_digest)),
        ])
        if commit_id is Some(cid) {
          obj["commit_id"] = cid.to_json()
        }
        Json::object({ "Published": Json::object(obj) })
      }
      Conflicted(reason~) =>
        Json::object({
          "Conflicted": Json::object({ "reason": Json::string(reason) }),
        })
    }
    arr.push(
      Json::object({
        "export_id": Json::string(r.export_id.as_str()),
        "stream_id": Json::string(r.stream_id),
        "branch": Json::string(r.branch.as_str()),
        "selection_digest": Json::string(r.selection_digest.as_str()),
        "entries": Json::array(entries),
        "state": state_json,
      }),
    )
  }
  Json::object({
    "schema_version": @json.to_json(workflow_ledger_export_schema_version),
    "receipts": Json::array(arr),
  })
}

///|
/// Decodes privately persisted `ExportReceiptRecord`s from JSON.
pub fn decode_export_receipts_json(
  json : Json,
) -> ReadOnlyArray[ExportReceiptRecord] raise LedgerCodecError {
  guard json is Object(root) else {
    raise MalformedEnvelope(reason="export receipts file must be a JSON object")
  }
  let schema_v : Int32 = match root.get("schema_version") {
    Some(v) =>
      @json.from_json(v) catch {
        _ =>
          raise MalformedEnvelope(
            reason="export receipts schema_version must be an integer",
          )
      }
    None =>
      raise MalformedEnvelope(reason="missing export receipts schema_version")
  }
  check_schema_version(schema_v, workflow_ledger_export_schema_version)
  guard root.get("receipts") is Some(Array(items)) else {
    raise MalformedEnvelope(reason="missing receipts array")
  }
  let out : Array[ExportReceiptRecord] = []
  for item in items {
    guard item is Object(obj) else {
      raise MalformedEnvelope(
        reason="export receipt entry must be a JSON object",
      )
    }
    let export_id = req_str_ledger(obj, "export_id", s => ExportId(s))
    let stream_id = req_str(obj, "stream_id")
    let branch = req_str_ledger(obj, "branch", s => JournalBranchName(s))
    let selection_digest = req_str_ledger(obj, "selection_digest", s => {
      PreviewDigest(s)
    })
    let entries : Array[ExportMappingEntry] = []
    match obj.get("entries") {
      Some(Array(earr)) =>
        for ej in earr {
          guard ej is Object(eo) else {
            raise MalformedEnvelope(
              reason="export mapping entry must be a JSON object",
            )
          }
          let export_event_id = req_str(eo, "export_event_id")
          let local_stream = req_str(eo, "local_stream")
          let local_sequence : Int64 = match eo.get("local_sequence") {
            Some(v) =>
              @json.from_json(v) catch {
                _ =>
                  raise MalformedEnvelope(
                    reason="local_sequence must be an integer",
                  )
              }
            None => raise MalformedEnvelope(reason="missing local_sequence")
          }
          let local_fact_id = req_str_ledger(eo, "local_fact_id", s => FactId(s))
          let entry = ExportMappingEntry(
            export_event_id~,
            local_stream~,
            local_sequence~,
            local_fact_id~,
          ) catch {
            err => raise MalformedEnvelope(reason=err.message())
          }
          entries.push(entry)
        }
      _ => raise MalformedEnvelope(reason="missing entries array")
    }
    let state : ExportReceiptState = match obj.get("state") {
      Some(String("Queued")) => Queued
      Some(Object(so)) => {
        let skeys = so.keys().collect()
        guard skeys.length() == 1 else {
          raise MalformedEnvelope(
            reason="receipt state object must have one constructor key",
          )
        }
        match skeys[0] {
          "Published" =>
            match so.get("Published") {
              Some(Object(po)) => {
                let commit_id : @app.WireGitCommitId? = match
                  po.get("commit_id") {
                  None | Some(Null) => None
                  Some(String(s)) => {
                    let parsed = @app.WireGitCommitId(s) catch {
                      err => raise MalformedEnvelope(reason=err.message())
                    }
                    Some(parsed)
                  }
                  Some(_) =>
                    raise MalformedEnvelope(reason="commit_id must be a string")
                }
                let tail_version : Int64 = match po.get("tail_version") {
                  Some(v) =>
                    @json.from_json(v) catch {
                      _ =>
                        raise MalformedEnvelope(
                          reason="tail_version must be an integer",
                        )
                    }
                  None => raise MalformedEnvelope(reason="missing tail_version")
                }
                guard tail_version >= 1L else {
                  raise MalformedEnvelope(
                    reason="tail_version must be at least 1",
                  )
                }
                let tail_digest = req_str(po, "tail_digest")
                guard !tail_digest.trim().is_empty() else {
                  raise MalformedEnvelope(
                    reason="tail_digest must not be empty",
                  )
                }
                Published(commit_id~, tail_version~, tail_digest~)
              }
              _ =>
                raise MalformedEnvelope(
                  reason="Published state must be a JSON object",
                )
            }
          "Conflicted" =>
            match so.get("Conflicted") {
              Some(Object(co)) => Conflicted(reason=req_str(co, "reason"))
              _ =>
                raise MalformedEnvelope(
                  reason="Conflicted state must be a JSON object",
                )
            }
          other =>
            raise MalformedEnvelope(
              reason="unknown export receipt state '\{other}'",
            )
        }
      }
      _ => raise MalformedEnvelope(reason="invalid export receipt state")
    }
    out.push({
      export_id,
      stream_id,
      branch,
      selection_digest,
      entries: ReadOnlyArray::from_array(entries),
      state,
    })
  }
  ReadOnlyArray::from_array(out)
}
