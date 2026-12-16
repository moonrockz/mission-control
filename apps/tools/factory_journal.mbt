///|
/// Pure cross-target (`wasm+native`) consolidated state store journal core for
/// `mission-control-tools factory --storage journal` and `factory migrate`
/// (Wave 5, `STORE-1`, `STORE-2`, Tasks `6.1` and `6.2`).
///
/// Maps factory change events into quarterly `factory/<YYYY>-q<1..4>` streams
/// on `__mission-control__`, enforces the consolidated state store reserved
/// governance quota (`<= 960` non-governance files, `<= 28 MiB` non-governance
/// bytes, `<= 8 MiB` single blob, `<= 1024` total files, `<= 32 MiB` total tree),
/// and assigns deterministic `EventId`s for idempotent verified migration from
/// legacy `factory-ledger`.

///|
/// Hard `moonrockz/eventing-git` branch limits and consolidated state store
/// non-governance caps (`STORE-2`).
pub let factory_journal_max_total_files : Int32 = 1024

///|
pub let factory_journal_max_blob_bytes : Int32 = 8388608

///|
pub let factory_journal_max_total_bytes : Int32 = 33554432

///|
pub let factory_journal_reserved_gov_files : Int32 = 64

///|
pub let factory_journal_reserved_gov_bytes : Int32 = 4194304

///|
pub let factory_journal_max_non_gov_files : Int32 = 960

///|
pub let factory_journal_max_non_gov_bytes : Int32 = 29360128

///|
/// Typed error for `--storage journal` and `factory migrate`.
#derive(Eq, @debug.Debug)
pub(all) suberror FactoryJournalError {
  AdapterUnavailable(detail~ : String)
  InvalidBranch(detail~ : String)
  QuotaExceeded(detail~ : String)
  JournalFailure(detail~ : String)
  MigrationMismatch(detail~ : String)
}

///|
/// Human-readable diagnostic for `FactoryJournalError`.
pub fn FactoryJournalError::message(self : FactoryJournalError) -> String {
  match self {
    AdapterUnavailable(detail~) => "AdapterUnavailable: \{detail}"
    InvalidBranch(detail~) => "InvalidBranch: \{detail}"
    QuotaExceeded(detail~) => "QuotaExceeded: \{detail}"
    JournalFailure(detail~) => "JournalFailure: \{detail}"
    MigrationMismatch(detail~) => "MigrationMismatch: \{detail}"
  }
}

///|
/// Validates a consolidated state store journal branch name (permits leading `_`
/// such as `__mission-control__`, refuses leading `-`, reserved code branches,
/// legacy `factory-ledger`, and non-portable characters).
pub fn validate_factory_journal_branch(
  name : String,
) -> Unit raise FactoryJournalError {
  guard name.length() >= 1 && name.length() <= 128 else {
    raise InvalidBranch(
      detail="journal branch name '\{name}' must be 1..128 ASCII characters",
    )
  }
  let first = name[0]
  guard first is ('a'..<='z' | 'A'..<='Z' | '_') else {
    raise InvalidBranch(
      detail="journal branch name '\{name}' must start with an ASCII letter or '_'",
    )
  }
  let mut has_alnum = false
  for c in name {
    guard c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_') else {
      raise InvalidBranch(
        detail="journal branch name '\{name}' contains unsupported character '\{c}'",
      )
    }
    if c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9') {
      has_alnum = true
    }
  }
  guard has_alnum else {
    raise InvalidBranch(
      detail="journal branch name '\{name}' must include at least one letter or digit",
    )
  }
  let lower = name.to_lower()
  match lower {
    "main" | "master" | "head" | "develop" | "trunk" | "factory-ledger" =>
      raise InvalidBranch(
        detail="journal branch name '\{name}' is reserved and cannot be used for consolidated journal storage",
      )
    _ => ()
  }
}

///|
/// Computes the UTC quarterly stream name `factory/<YYYY>-q<1..4>` for a Unix
/// millisecond timestamp using Howard Hinnant's civil-from-days algorithm.
pub fn factory_quarter_stream_name(timestamp_ms : Int64) -> String {
  let clamped = if timestamp_ms < 0L { 0L } else { timestamp_ms }
  let days = clamped / 86400000L
  let z = days + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let month = mp + (if mp < 10L { 3L } else { -9L })
  let year = y + (if month <= 2L { 1L } else { 0L })
  let quarter = (month - 1L) / 3L + 1L
  "factory/\{year}-q\{quarter}"
}

///|
/// Returns `true` iff `name` matches the disjoint quarterly factory stream
/// namespace `factory/<YYYY>-q<1..4>`.
pub fn is_factory_quarter_stream(name : String) -> Bool {
  if !name.has_prefix("factory/") {
    return false
  }
  let suffix = name[8:].to_owned()
  if suffix.length() != 7 {
    return false
  }
  for i in 0..<4 {
    let cu = suffix.code_unit_at(i)
    if cu < '0'.to_int().to_uint16() || cu > '9'.to_int().to_uint16() {
      return false
    }
  }
  if suffix.code_unit_at(4) != '-'.to_int().to_uint16() ||
    suffix.code_unit_at(5) != 'q'.to_int().to_uint16() {
    return false
  }
  let q = suffix.code_unit_at(6)
  q >= '1'.to_int().to_uint16() && q <= '4'.to_int().to_uint16()
}

///|
fn is_governance_stream_name(name : String) -> Bool {
  name.has_prefix("attest/") ||
  name == "flags/ledger" ||
  name == "release/ledger"
}

///|
fn sha256_hex_lowercase(data : Bytes) -> String {
  let digest = @crypto.sha256(data)
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for b in digest {
    let v = b.to_int()
    sb.write_char(hex.code_unit_at((v >> 4) & 0x0f).to_int().unsafe_to_char())
    sb.write_char(hex.code_unit_at(v & 0x0f).to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Encodes one factory change event into a quarterly `factory/<YYYY>-q<1..4>`
/// journal event payload preserving `change_id`, per-change `version`,
/// `timestamp_ms`, `event_type`, `schema_version`, and JSON payload.
pub fn encode_factory_journal_envelope(
  change_id~ : @factory.ChangeId,
  version~ : Int64,
  timestamp_ms~ : Int64,
  event~ : @factory.FactoryEvent,
) -> Bytes raise FactoryJournalError {
  let codec = @factory.factory_event_codec()
  let encoded = codec.encode(event) catch {
    err =>
      raise JournalFailure(
        detail="failed encoding factory event: " + @debug.to_string(err),
      )
  }
  let payload_json : Json = match encoded.payload() {
    Json(j) => j
    _ =>
      raise JournalFailure(
        detail="expected JSON payload from factory event codec",
      )
  }
  let envelope : Json = {
    "schema_version": Json::number(1.0),
    "change_id": Json::string(change_id.as_string()),
    "version": Json::string(version.to_string()),
    "timestamp_ms": Json::string(timestamp_ms.to_string()),
    "event_type": Json::string(encoded.event_type().as_string()),
    "event_schema_version": Json::number(
      encoded.schema_version().to_int().to_double(),
    ),
    "payload": payload_json,
  }
  @utf8.encode(envelope.stringify())
}

///|
/// One decoded event from a quarterly `factory/<YYYY>-q<1..4>` journal stream.
pub struct DecodedJournalFactoryEvent {
  change_id : @factory.ChangeId
  version : Int64
  timestamp_ms : Int64
  identified : @factory.IdentifiedEvent
}

///|
/// Decodes one `eventing-git` `factory/<YYYY>-q<1..4>` event payload.
pub fn decode_factory_journal_envelope(
  event_id : @eventing.EventId,
  payload : Bytes,
) -> DecodedJournalFactoryEvent raise FactoryJournalError {
  let text = @utf8.decode(payload) catch {
    err =>
      raise JournalFailure(
        detail="invalid UTF-8 in factory journal: " + @debug.to_string(err),
      )
  }
  let parsed = @json.parse(text, reject_duplicate_keys=true) catch {
    err =>
      raise JournalFailure(detail="invalid JSON in factory journal: \{err}")
  }
  guard parsed
    is {
      "schema_version": Number(sv, ..),
      "change_id": String(cid_raw),
      "version": String(ver_raw),
      "timestamp_ms": String(ts_raw),
      "event_type": String(et_raw),
      "payload": payload_json,
      ..
    } &&
    sv.to_int() == 1 else {
    raise JournalFailure(
      detail="invalid factory journal envelope for event '\{event_id}'",
    )
  }
  let change_id = @factory.ChangeId(cid_raw) catch {
    err =>
      raise JournalFailure(
        detail="invalid change_id '\{cid_raw}' in factory journal: \{err}",
      )
  }
  let version = @string.parse_int64(ver_raw) catch {
    _ =>
      raise JournalFailure(
        detail="invalid version '\{ver_raw}' in factory journal",
      )
  }
  let timestamp_ms = @string.parse_int64(ts_raw) catch {
    _ =>
      raise JournalFailure(
        detail="invalid timestamp_ms '\{ts_raw}' in factory journal",
      )
  }
  let event_type = @eventing.EventType(et_raw) catch {
    err =>
      raise JournalFailure(
        detail="invalid event_type '\{et_raw}' in factory journal: " +
          @debug.to_string(err),
      )
  }
  let codec = @factory.factory_event_codec()
  let ev = codec.decode(event_type, @eventing.Payload::Json(payload_json)) catch {
    err =>
      raise JournalFailure(
        detail="failed decoding factory event '\{event_id}': " +
          @debug.to_string(err),
      )
  }
  {
    change_id,
    version,
    timestamp_ms,
    identified: @factory.IdentifiedEvent(event_id~, event=ev),
  }
}

///|
/// Decodes all quarterly `factory/<YYYY>-q<1..4>` streams in `history`, grouping
/// events by `change_id`, deduplicating by `EventId`, sorting by per-change
/// `version`, and verifying contiguous versions (`1..N`).
pub fn decode_factory_journal_history(
  history : @journal.History,
) -> Map[String, ReadOnlyArray[@factory.IdentifiedEvent]] raise FactoryJournalError {
  let by_change : Map[String, Array[DecodedJournalFactoryEvent]] = Map([])
  let seen_ids : Map[String, Bool] = Map([])
  for sid in history.streams() {
    let sname = sid.as_string()
    if !is_factory_quarter_stream(sname) {
      continue
    }
    for entry in history.read(sid) {
      for ev in entry.batch.events {
        let id_str = ev.id.as_string()
        if seen_ids.contains(id_str) {
          continue
        }
        seen_ids[id_str] = true
        let decoded = decode_factory_journal_envelope(ev.id, ev.payload)
        let key = decoded.change_id.as_string()
        match by_change.get(key) {
          Some(list) => list.push(decoded)
          None => by_change[key] = [decoded]
        }
      }
    }
  }
  let out : Map[String, ReadOnlyArray[@factory.IdentifiedEvent]] = Map([])
  for cid, items in by_change {
    items.sort_by((a, b) => {
      if a.version < b.version {
        -1
      } else if a.version > b.version {
        1
      } else {
        Compare::compare(a.identified.event_id(), b.identified.event_id())
      }
    })
    let mut expected_ver : Int64 = 1L
    let ordered : Array[@factory.IdentifiedEvent] = []
    for item in items {
      if item.version != expected_ver {
        raise JournalFailure(
          detail="noncontiguous stream version in factory journal for '\{cid}': expected \{expected_ver}, found \{item.version}",
        )
      }
      expected_ver += 1L
      ordered.push(item.identified)
    }
    out[cid] = ReadOnlyArray::from_array(ordered)
  }
  out
}

///|
/// Enforces consolidated state store limits and the reserved governance quota
/// (`64` files / `4 MiB` reserved for `attest/`, `flags/`, `release/`;
/// `960` files / `28 MiB` cap for non-governance `wf/` + `factory/`) BEFORE
/// appending a `factory/<YYYY>-q<1..4>` batch (`STORE-2`).
pub fn check_factory_journal_non_governance_quota(
  history~ : @journal.History,
  target_stream~ : @eventing.StreamId,
  delta_bytes~ : Int32,
) -> Unit raise FactoryJournalError {
  let target_name = target_stream.as_string()
  guard is_factory_quarter_stream(target_name) else {
    raise JournalFailure(
      detail="factory journal may only write quarterly factory/<YYYY>-q<1..4> streams, got '\{target_name}'",
    )
  }
  let mut ng_files : Int64 = 0L
  let mut ng_bytes : Int64 = 0L
  let mut gov_files : Int64 = 0L
  let mut gov_bytes : Int64 = 0L
  let mut existing_target_bytes : Int64 = 0L
  let mut target_exists = false
  for sid in history.streams() {
    let sname = sid.as_string()
    let entries = history.read(sid)
    let batches = entries.iter().map(e => e.batch).collect()
    let encoded_len = @utf8.encode(@journal.encode(batches)).length().to_int64()
    if sid == target_stream {
      target_exists = true
      existing_target_bytes = encoded_len
    }
    if is_governance_stream_name(sname) {
      gov_files += 1L
      gov_bytes += encoded_len
    } else {
      ng_files += 1L
      ng_bytes += encoded_len
    }
  }
  // Account for base64 + JSON framing overhead (~4/3 + 256 bytes per batch)
  // conservatively so writes cannot slip past the hard 8 MiB / 28 MiB caps.
  let framed_delta : Int64 = (delta_bytes.to_int64() * 4L + 2L) / 3L + 256L
  let projected_blob = existing_target_bytes + framed_delta
  let next_ng_files = ng_files + (if target_exists { 0L } else { 1L })
  let next_ng_bytes = ng_bytes + framed_delta
  let next_total_files = next_ng_files + gov_files + 1L // +1 for manifest.json
  let next_total_bytes = next_ng_bytes + gov_bytes
  if projected_blob > factory_journal_max_blob_bytes.to_int64() {
    raise QuotaExceeded(
      detail="stream '\{target_name}' projected blob (\{projected_blob} bytes) exceeds 8 MiB limit",
    )
  }
  if next_ng_files > factory_journal_max_non_gov_files.to_int64() {
    raise QuotaExceeded(
      detail="non-governance file count (\{next_ng_files}) exceeds 960-file cap (64 files reserved for governance)",
    )
  }
  if next_ng_bytes > factory_journal_max_non_gov_bytes.to_int64() {
    raise QuotaExceeded(
      detail="non-governance size (\{next_ng_bytes} bytes) exceeds 28 MiB cap (4 MiB reserved for governance)",
    )
  }
  if next_total_files > factory_journal_max_total_files.to_int64() {
    raise QuotaExceeded(
      detail="total tree entries (\{next_total_files}) exceeds 1024-file eventing-git limit",
    )
  }
  if next_total_bytes > factory_journal_max_total_bytes.to_int64() {
    raise QuotaExceeded(
      detail="total tree size (\{next_total_bytes} bytes) exceeds 32 MiB eventing-git limit",
    )
  }
}

///|
/// Assigns a deterministic, portable `@eventing.EventId` for migrating one
/// legacy `factory-ledger` event into `factory/<YYYY>-q<1..4>` on
/// `__mission-control__`. Re-running `factory migrate` computes the exact same
/// `EventId` so already-migrated events are skipped idempotently.
pub fn deterministic_migration_event_id(
  change_id~ : @factory.ChangeId,
  source_event_id~ : @eventing.EventId,
  version~ : Int64,
  payload_bytes~ : Bytes,
) -> @eventing.EventId {
  let preimage = "mc-factory-migrate-v1\n\{change_id.as_string()}\n\{source_event_id.as_string()}\n\{version}\n"
  let combined = Bytes::from_array(
    @utf8.encode(preimage).to_array() + payload_bytes.to_array(),
  )
  let hex = sha256_hex_lowercase(combined)
  let raw = "mig-v\{version}-\{hex[:20]}"
  @eventing.EventId(raw) catch {
    _ => abort("deterministic migration EventId must always be valid")
  }
}

///|
/// Deterministic `@journal.BatchId` derived from target stream and event IDs.
pub fn deterministic_journal_batch_id(
  prefix~ : String,
  stream_name~ : String,
  event_ids~ : Array[String],
) -> @journal.BatchId {
  let preimage = "\{prefix}\n\{stream_name}\n" + event_ids.join("\n")
  let hex = sha256_hex_lowercase(@utf8.encode(preimage))
  let raw = "\{prefix}-\{hex[:20]}"
  @journal.BatchId(raw) catch {
    _ => abort("deterministic BatchId must always be valid")
  }
}

///|
/// Decodes legacy `events.jsonl` bytes into `(IdentifiedEvent, timestamp_ms)`
/// pairs while enforcing the exact same stream-identity and contiguous-version
/// invariants as `decode_jsonl_bytes_to_identified`.
pub fn decode_jsonl_bytes_with_timestamps(
  expected_change_id : @factory.ChangeId,
  raw_bytes : Bytes,
) -> Result[ReadOnlyArray[(@factory.IdentifiedEvent, Int64)], String] {
  let identified = match
    decode_jsonl_bytes_to_identified(expected_change_id, raw_bytes) {
    Ok(items) => items
    Err(msg) => return Err(msg)
  }
  if raw_bytes.is_empty() {
    return Ok([])
  }
  let scan = @jsonl_core.scan_log_bytes(raw_bytes[:])
  let records = match scan {
    Complete(records~, ..) => records
    TornTail(reason~, ..) => return Err("torn tail in events.jsonl: \{reason}")
    MidFileCorruption(line_number~, reason~, ..) =>
      return Err("corrupt events.jsonl at line \{line_number}: \{reason}")
  }
  if records.length() != identified.length() {
    return Err("decoded record count mismatch in events.jsonl")
  }
  let out : Array[(@factory.IdentifiedEvent, Int64)] = []
  for i in 0..<identified.length() {
    let ts_ms = records[i].event().recorded_at().epoch_millis()
    out.push((identified[i], ts_ms))
  }
  Ok(ReadOnlyArray::from_array(out))
}

///|
/// Structured result returned by `factory sync --storage journal`.
pub(all) struct JournalSyncSummary {
  branch : String
  remote : String
  outcome : String
  pending_batches : Int32
  commit_id : String?
}

///|
pub fn JournalSyncSummary::to_outcome(
  self : JournalSyncSummary,
  format : Format,
) -> Outcome {
  match format {
    Text => {
      let tip = self.commit_id.unwrap_or("none")
      {
        stdout: [
          "factory sync (journal): branch=\{self.branch} remote=\{self.remote} outcome=\{self.outcome} pending=\{self.pending_batches} commit=\{tip}",
        ],
        stderr: [],
        exit_code: if self.outcome == "Conflicted" {
          Failure
        } else {
          Success
        },
      }
    }
    JsonReport => {
      let json : Json = {
        "storage": "journal",
        "branch": self.branch,
        "remote": self.remote,
        "outcome": self.outcome,
        "pending_batches": self.pending_batches.to_double(),
        "commit_id": match self.commit_id {
          Some(c) => Json::string(c)
          None => Json::null()
        },
      }
      {
        stdout: [json.stringify()],
        stderr: [],
        exit_code: if self.outcome == "Conflicted" {
          Failure
        } else {
          Success
        },
      }
    }
  }
}

///|
/// Structured result returned by `factory migrate`.
pub struct MigrationSummary {
  from_branch : String
  to_branch : String
  changes_verified : Int32
  events_migrated : Int32
  events_skipped : Int32
  target_streams : ReadOnlyArray[String]
  synced_to_origin : Bool
  legacy_branch_unchanged : Bool
}

///|
pub fn MigrationSummary::to_outcome(
  self : MigrationSummary,
  format : Format,
) -> Outcome {
  match format {
    Text =>
      {
        stdout: [
          "factory migrate: from=\{self.from_branch} to=\{self.to_branch} changes=\{self.changes_verified} migrated=\{self.events_migrated} skipped=\{self.events_skipped} streams=\{self.target_streams.length()} synced=\{self.synced_to_origin} legacy_unchanged=\{self.legacy_branch_unchanged}",
        ],
        stderr: [],
        exit_code: Success,
      }
    JsonReport => {
      let json : Json = {
        "from_branch": self.from_branch,
        "to_branch": self.to_branch,
        "changes_verified": self.changes_verified.to_double(),
        "events_migrated": self.events_migrated.to_double(),
        "events_skipped": self.events_skipped.to_double(),
        "target_streams": Json::array(
          self.target_streams.iter().map(Json::string).collect(),
        ),
        "synced_to_origin": self.synced_to_origin,
        "legacy_branch_unchanged": self.legacy_branch_unchanged,
        "projections_verified": true,
      }
      { stdout: [json.stringify()], stderr: [], exit_code: Success, }
    }
  }
}
