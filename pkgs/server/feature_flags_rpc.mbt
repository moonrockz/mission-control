// Private outside-Git local JSONL storage, `flags/ledger` publication, and
// unified server RPC handlers for Out-of-Band Feature Flags
// (Wave 4 Task 5.2, `FLAG-1`, `FLAG-2`, `SEC-1`, P1-1, P1-4).

///|
/// Private outside-Git append-only JSONL store for feature flag events under
/// `<instance>/feature-flags/<project_short_id>/flags-ledger.jsonl`.
pub struct JsonlFeatureFlagStore {
  priv root_dir : @core.FolderPath
}

///|
pub fn JsonlFeatureFlagStore::JsonlFeatureFlagStore(
  root_dir : @core.FolderPath,
) -> JsonlFeatureFlagStore {
  { root_dir, }
}

///|
fn JsonlFeatureFlagStore::project_dir(
  self : JsonlFeatureFlagStore,
  project : @app.ProjectId,
) -> @core.FolderPath {
  self.root_dir.child(project.short_id())
}

///|
fn JsonlFeatureFlagStore::file_path(
  self : JsonlFeatureFlagStore,
  project : @app.ProjectId,
) -> String {
  self.project_dir(project).child("flags-ledger.jsonl").to_string()
}

///|
pub async fn JsonlFeatureFlagStore::read_all(
  self : JsonlFeatureFlagStore,
  project : @app.ProjectId,
) -> ReadOnlyArray[@state_store.FlagLedgerEvent] raise Refusal {
  let path = self.file_path(project)
  let exists = @fs.exists(path) catch {
    err => raise Refusal("feature flag read failed: \{@debug.to_string(err)}")
  }
  if !exists {
    return []
  }
  let raw = @fs.read_file(path).text() catch {
    err => raise Refusal("feature flag read failed: \{@debug.to_string(err)}")
  }
  let out : Array[@state_store.FlagLedgerEvent] = []
  for raw_line in raw.split("\n") {
    let trimmed = raw_line.trim()
    if trimmed.length() == 0 {
      continue
    }
    let json = @json.parse(trimmed) catch {
      err => raise Refusal("malformed flags JSONL: \{@debug.to_string(err)}")
    }
    let wire : @app.WireFlagLedgerEvent = @json.from_json(json) catch {
      err =>
        raise Refusal("malformed flag ledger event: \{@debug.to_string(err)}")
    }
    let ev = @state_store.domain_flag_ledger_event(wire) catch {
      err => raise Refusal(err.message())
    }
    out.push(ev)
  }
  ReadOnlyArray::from_array(out)
}

///|
pub async fn[T] JsonlFeatureFlagStore::with_project_lock(
  self : JsonlFeatureFlagStore,
  project : @app.ProjectId,
  body : async () -> T raise Refusal,
) -> T raise Refusal {
  with_local_jsonl_lock(
    self.root_dir.to_string(),
    self.project_dir(project).to_string(),
    body,
  )
}

///|
async fn JsonlFeatureFlagStore::append_unlocked(
  self : JsonlFeatureFlagStore,
  project : @app.ProjectId,
  ev : @state_store.FlagLedgerEvent,
) -> Unit raise Refusal {
  let dir = self.project_dir(project).to_string()
  make_private_folder(self.root_dir.to_string()) catch {
    err => raise Refusal("feature flag write failed: \{@debug.to_string(err)}")
  }
  make_private_folder(dir) catch {
    err => raise Refusal("feature flag write failed: \{@debug.to_string(err)}")
  }
  let path = self.file_path(project)
  let exists = @fs.exists(path) catch {
    err => raise Refusal("feature flag write failed: \{@debug.to_string(err)}")
  }
  let prev = if exists {
    @fs.read_file(path).text() catch {
      err =>
        raise Refusal("feature flag write failed: \{@debug.to_string(err)}")
    }
  } else {
    ""
  }
  let line = @state_store.wire_flag_ledger_event(ev).to_json().stringify() +
    "\n"
  // A reader does not take this lock, so it must never see half of the file.
  write_private(path, prev + line) catch {
    err => raise Refusal("feature flag write failed: \{@debug.to_string(err)}")
  }
}

///|
pub async fn JsonlFeatureFlagStore::append(
  self : JsonlFeatureFlagStore,
  project : @app.ProjectId,
  ev : @state_store.FlagLedgerEvent,
) -> Unit raise Refusal {
  self.with_project_lock(project, () => self.append_unlocked(project, ev))
}

///|
fn App::feature_flag_store(self : App) -> JsonlFeatureFlagStore {
  JsonlFeatureFlagStore(self.folder.feature_flags_dir())
}

///|
/// Decodes published `flags/ledger` events from an `eventing-git` `History`.
pub fn decode_flag_events_from_journal_history(
  history : @journal.History,
) -> (ReadOnlyArray[@state_store.FlagLedgerEvent], ReadOnlyArray[String]) {
  let out : Array[@state_store.FlagLedgerEvent] = []
  let warnings : Array[String] = []
  for stream in history.streams() {
    if stream.as_string() != "flags/ledger" {
      continue
    }
    for entry in history.read(stream) {
      for ev in entry.batch.events {
        let text = @utf8.decode(ev.payload) catch {
          _ => {
            warnings.push("invalid UTF-8 flags/ledger event")
            continue
          }
        }
        let json = @json.parse(text) catch {
          _ => {
            warnings.push("invalid JSON flags/ledger event")
            continue
          }
        }
        let wire : @app.WireFlagLedgerEvent = @json.from_json(json) catch {
          err => {
            warnings.push(
              "invalid WireFlagLedgerEvent: \{@debug.to_string(err)}",
            )
            continue
          }
        }
        let dom = @state_store.domain_flag_ledger_event(wire) catch {
          err => {
            warnings.push("rejected flags/ledger event: \{err.message()}")
            continue
          }
        }
        out.push(dom)
      }
    }
  }
  (ReadOnlyArray::from_array(out), ReadOnlyArray::from_array(warnings))
}

///|
async fn App::load_flag_projection(
  self : App,
  project : @app.ProjectId,
) -> (
  @state_store.FlagLedgerProjection,
  @state_store.ReleaseLedgerProjection,
  ReadOnlyArray[@state_store.Attestation],
  Map[@state_store.AttestationId, @state_store.AttestationRejectionReason?],
  @state_store.StateStoreHealth,
  ReadOnlyArray[String],
) raise Refusal {
  // The fold of the flags uses these proofs too, so none can be absent.
  let (load, rel_proj, rel_warnings) = self.load_release_projection(
    project,
    verify=EveryProof,
  )
  let { atts, proofs, .. } = load
  let events : Array[@state_store.FlagLedgerEvent] = []
  let published_counts : Map[String, Int32] = Map([])
  let warnings = rel_warnings
  let mut health : @state_store.StateStoreHealth = Healthy
  match self.resolve_ledger_workspace(project, None) {
    Ok(ws) =>
      match self.resolve_state_store_branch(ws.root) {
        Ok(branch) => {
          let journal = self.workflow_ledger.git_journal()
          if journal.adapter_available() is Ok(_) {
            match
              (Ok(journal.published(repo_dir=ws.root, branch~)) catch {
                err => Err(err)
              }) {
              Ok(snap) => {
                let (pub_evs, pub_w) = decode_flag_events_from_journal_history(
                  snap.history,
                )
                for e in pub_evs {
                  events.push(e)
                  let key = @state_store.wire_flag_ledger_event(e)
                    .to_json()
                    .stringify()
                  published_counts[key] = published_counts.get(key).unwrap_or(0) +
                    1
                }
                for w in pub_w {
                  warnings.push(w)
                }
              }
              Err(JournalHistoryReplaced) => {
                health = HistoryReplaced
                warnings.push("flags/ledger history replaced non-fast-forward")
              }
              Err(JournalInvalidObject(detail~)) => {
                health = Corrupted(detail~)
                warnings.push("flags/ledger object corrupt: \{detail}")
              }
              Err(err) => {
                health = Unavailable(reason=err.message())
                warnings.push(err.message())
              }
            }
          }
        }
        Err(_) => ()
      }
    Err(_) => ()
  }
  let local_evs = self.feature_flag_store().read_all(project)
  for e in local_evs {
    let key = @state_store.wire_flag_ledger_event(e).to_json().stringify()
    let seen = published_counts.get(key).unwrap_or(0)
    if seen > 0 {
      published_counts[key] = seen - 1
    } else {
      events.push(e)
    }
  }
  let now_ms = (self.now)().to_int64()
  let flag_proj = @state_store.fold_flag_ledger(
    ReadOnlyArray::from_array(events),
    atts,
    now_ms~,
    verify_proof=att => {
      proofs.get(att.id()).unwrap_or(missing_proof_rejection())
    },
  )
  for w in flag_proj.ignored_warnings {
    warnings.push(w)
  }
  (
    flag_proj,
    rel_proj,
    atts,
    proofs,
    health,
    ReadOnlyArray::from_array(warnings),
  )
}

///|
/// Validates and appends a `FlagRuleUpdated` event, refusing unauthorized
/// changes with `UnauthorizedFlagChange` (`specs/app/feature-flags/spec.md`).
async fn App::record_flag_rule_update(
  self : App,
  project : @app.ProjectId,
  key : @app.WireFlagKey,
  rule : @app.WireFlagRule,
  attestation_id : @app.WireAttestationId?,
) -> @app.WireFlagShowReply raise Refusal {
  self.require_attestation_project(project)
  let dom_key = @state_store.FlagKey(key.to_string()) catch {
    err => raise Refusal(err.message())
  }
  let dom_rule = @state_store.domain_flag_rule(rule) catch {
    err => raise Refusal(err.message())
  }
  let dom_att_id = match attestation_id {
    None =>
      raise Refusal(
        "UnauthorizedFlagChange: feature flag '\{dom_key.as_str()}' requires a verified signed flag:\{dom_key.as_str()} attestation",
      )
    Some(id) =>
      @state_store.AttestationId(id.to_string()) catch {
        err => raise Refusal(err.message())
      }
  }
  let store = self.feature_flag_store()
  store.with_project_lock(project, () => {
    let (atts, _, _) = self.load_project_attestations(
      project,
      include_published=true,
    )
    // Only this attestation and the revocations of it decide about the change.
    // The log stays complete, and each other record counts as not verified.
    let proofs = self.verify_attestation_proofs(
      project,
      attestations_with_revocations(atts, att => att.id() == dom_att_id),
    )
    let now_ms = (self.now)().to_int64()
    let statuses = @state_store.evaluate_attestation_log(atts, now_ms~, verify_proof=att => {
      proofs.get(att.id()).unwrap_or(missing_proof_rejection())
    })
    if !@state_store.verify_flag_attestation(
        atts, statuses, dom_att_id, dom_key, dom_rule,
      ) {
      raise Refusal(
        "UnauthorizedFlagChange: attestation '\{dom_att_id.as_str()}' is missing, unverified, revoked, expired, or not bound to the exact rule digest for flag:\{dom_key.as_str()}",
      )
    }
    let ev : @state_store.FlagLedgerEvent = FlagRuleUpdated(
      key=dom_key,
      rule=dom_rule,
      attestation_id=Some(dom_att_id),
      updated_at_ms=now_ms,
    )
    store.append_unlocked(project, ev)
    let state : @state_store.FeatureFlagState = {
      key: dom_key,
      rule: dom_rule,
      attestation_id: Some(dom_att_id),
      updated_at_ms: now_ms,
    }
    { project, entry: state.to_wire(), }
  })
}

///|
async fn App::flag_list(
  self : App,
  req : @app.WireFlagListRequest,
) -> @app.WireFlagListReply raise Refusal {
  self.require_attestation_project(req.project)
  let (flag_proj, _, _, _, _, warnings) = self.load_flag_projection(req.project)
  let keys = flag_proj.flags.keys().collect()
  keys.sort()
  let out : Array[@app.WireFeatureFlagEntry] = []
  for k in keys {
    if flag_proj.flags.get(k) is Some(st) {
      out.push(st.to_wire())
    }
  }
  { project: req.project, flags: ReadOnlyArray::from_array(out), warnings, }
}

///|
async fn App::flag_show(
  self : App,
  req : @app.WireFlagShowRequest,
) -> @app.WireFlagShowReply raise Refusal {
  self.require_attestation_project(req.project)
  let key = @state_store.FlagKey(req.key.to_string()) catch {
    err => raise Refusal(err.message())
  }
  let (flag_proj, _, _, _, _, _) = self.load_flag_projection(req.project)
  guard flag_proj.flags.get(key) is Some(st) else {
    raise Refusal(
      "Feature flag '\{req.key.to_string()}' not found in project '\{req.project.to_string()}'.",
    )
  }
  { project: req.project, entry: st.to_wire(), }
}

///|

///|
/// Parses `[feature_flags]` boolean overrides from `mission-control.local.toml`
/// for `FLAG-2` local override precedence (P1-5).
fn parse_local_feature_flag_overrides(
  toml_text : String,
) -> Map[@state_store.FlagKey, Bool] {
  let out : Map[@state_store.FlagKey, Bool] = Map([])
  let mut in_flags = false
  for raw in toml_text.split("\n") {
    let line = match raw.find("#") {
      Some(idx) => raw[:idx].trim()
      None => raw.trim()
    }
    if line.is_empty() {
      continue
    }
    if line.has_prefix("[") && line.has_suffix("]") {
      in_flags = line == "[feature_flags]"
      continue
    }
    if !in_flags {
      continue
    }
    guard line.find("=") is Some(eq) else { continue }
    let raw_key = line[:eq].trim()
    let key_str = if raw_key.length() >= 2 &&
      (
        (raw_key.has_prefix("\"") && raw_key.has_suffix("\"")) ||
        (raw_key.has_prefix("'") && raw_key.has_suffix("'"))
      ) {
      raw_key[1:raw_key.length() - 1].to_owned()
    } else {
      raw_key.to_owned()
    }
    let val_str = line[eq + 1:].trim().to_lower()
    let bool_val = match val_str {
      "true" => true
      "false" => false
      _ => continue
    }
    let key = @state_store.FlagKey(key_str) catch { _ => continue }
    out[key] = bool_val
  }
  out
}

///|
async fn App::read_local_feature_flag_overrides(
  self : App,
  project : @app.ProjectId,
) -> Map[@state_store.FlagKey, Bool] noraise {
  match self.resolve_ledger_workspace(project, None) {
    Err(_) => Map([])
    Ok(ws) => {
      let local_path = ws.root.child("mission-control.local.toml")
      match self.machine.read_file(local_path, @core.ReadLimit::standard()) {
        Found(text) => parse_local_feature_flag_overrides(text)
        _ => Map([])
      }
    }
  }
}

///|
async fn App::flag_evaluate(
  self : App,
  req : @app.WireFlagEvaluateRequest,
) -> @app.WireFlagEvaluateReply raise Refusal {
  self.require_attestation_project(req.project)
  let key = @state_store.FlagKey(req.key.to_string()) catch {
    err => raise Refusal(err.message())
  }
  let (flag_proj, rel_proj, atts, proofs, health, warnings) = self.load_flag_projection(
    req.project,
  )
  let local_overrides = self.read_local_feature_flag_overrides(req.project)
  let now_ms = (self.now)().to_int64()
  let version = req.version.unwrap_or(self.version)
  let platform = @state_store.domain_target_platform(req.platform)
  let eval = @state_store.evaluate_feature_flag(
    key~,
    version~,
    platform~,
    release_projection=rel_proj,
    flag_projection=flag_proj,
    attestations=atts,
    store_health=health,
    local_overrides~,
    allow_local_overrides=req.allow_local_overrides.unwrap_or(false),
    now_ms~,
    verify_proof=att => {
      proofs.get(att.id()).unwrap_or(missing_proof_rejection())
    },
  )
  { project: req.project, evaluation: eval.to_wire(), warnings, }
}

///|
async fn App::flag_set(
  self : App,
  req : @app.WireFlagSetRequest,
) -> @app.WireFlagShowReply raise Refusal {
  self.record_flag_rule_update(
    req.project,
    req.key,
    req.rule,
    req.attestation_id,
  )
}

///|
async fn App::flag_enable(
  self : App,
  req : @app.WireFlagEnableRequest,
) -> @app.WireFlagShowReply raise Refusal {
  let rule : @app.WireFlagRule = Scoped(
    channels=req.channels,
    platforms=req.platforms,
    min_version=req.min_version,
    require_verified_release=req.require_verified_release,
  )
  self.record_flag_rule_update(req.project, req.key, rule, req.attestation_id)
}

///|
async fn App::flag_disable(
  self : App,
  req : @app.WireFlagDisableRequest,
) -> @app.WireFlagShowReply raise Refusal {
  let rule : @app.WireFlagRule = Disabled(reason=req.reason)
  self.record_flag_rule_update(req.project, req.key, rule, req.attestation_id)
}

///|
fn compute_flags_selection_digest(
  branch : String,
  observed_stream_version : Int64,
  events : ReadOnlyArray[@state_store.FlagLedgerEvent],
) -> @app.WireSha256Digest raise Refusal {
  let arr : Array[Json] = []
  for ev in events {
    arr.push(@state_store.wire_flag_ledger_event(ev).to_json())
  }
  let canonical = @state_store.canonical_json_stringify(
    Json::object({
      "branch": Json::string(branch),
      "events": Json::array(arr),
      "observed_stream_version": Json::string(
        observed_stream_version.to_string(),
      ),
    }),
  ) catch {
    err => raise Refusal(err.message())
  }
  let digest = @state_store.Sha256Digest::of_bytes(
    @utf8.encode("mc-flags-publish-v1\n" + canonical),
  )
  @app.WireSha256Digest(digest.as_str()) catch {
    _ => abort("validated sha256")
  }
}

///|
async fn App::flag_publish(
  self : App,
  req : @app.WireFlagPublishRequest,
) -> @app.WireFlagPublishReply raise Refusal {
  self.require_attestation_project(req.project)
  let ws = match self.resolve_ledger_workspace(req.project, None) {
    Ok(w) => w
    Err(reason) => raise Refusal(reason)
  }
  let branch = match self.resolve_state_store_branch(ws.root) {
    Ok(b) => b
    Err(reason) => raise Refusal(reason)
  }
  let journal = self.workflow_ledger.git_journal()
  if journal.adapter_available() is Err(reason) {
    raise Refusal(reason)
  }
  let local_evs = self.feature_flag_store().read_all(req.project)
  let snap = journal.published(repo_dir=ws.root, branch~) catch {
    err => raise Refusal(err.message())
  }
  let (pub_evs, _) = decode_flag_events_from_journal_history(snap.history)
  let pub_set : Map[String, Bool] = Map([])
  for ev in pub_evs {
    pub_set[@state_store.wire_flag_ledger_event(ev).to_json().stringify()] = true
  }
  let pending_evs : Array[@state_store.FlagLedgerEvent] = []
  let keys : Array[@app.WireFlagKey] = []
  for ev in local_evs {
    let serialized = @state_store.wire_flag_ledger_event(ev)
      .to_json()
      .stringify()
    if !pub_set.contains(serialized) {
      pending_evs.push(ev)
      match ev {
        FlagRuleUpdated(key~, ..) =>
          keys.push(
            @app.WireFlagKey(key.as_str()) catch {
              _ => abort("validated FlagKey")
            },
          )
      }
    }
  }
  let pending_ro = ReadOnlyArray::from_array(pending_evs)
  let flags_stream = @eventing.StreamId("flags/ledger") catch {
    err => raise Refusal(@debug.to_string(err))
  }
  let observed_stream_version = match snap.history.tail(flags_stream).version {
    Some(v) => v.to_int64()
    None => 0L
  }
  let sel_digest = compute_flags_selection_digest(
    branch.as_str(),
    observed_stream_version,
    pending_ro,
  )
  match req.action {
    Preview =>
      {
        project: req.project,
        action: "preview",
        branch: branch.as_str(),
        eligible_keys: ReadOnlyArray::from_array(keys),
        selection_digest: Some(sel_digest),
        published_count: pub_evs.length(),
        pending_batches: 0,
        outcome: "PreviewReady",
      }
    Confirm(selection_digest~) => {
      if selection_digest != sel_digest {
        raise Refusal(
          "selection_digest mismatch: expected '\{sel_digest.to_string()}', got '\{selection_digest.to_string()}'",
        )
      }
      if pending_ro.length() == 0 {
        raise Refusal("no eligible feature flag events to publish")
      }
      let stream = flags_stream
      let j_events : Array[@journal.Event] = []
      for idx, ev in pending_ro {
        let payload = @utf8.encode(
          @state_store.wire_flag_ledger_event(ev).to_json().stringify(),
        )
        let ev_digest = @state_store.Sha256Digest::of_bytes(payload).as_str()[7:23].to_owned()
        let ev_id = @eventing.EventId("flag:\{idx}:\{ev_digest}") catch {
          err => raise Refusal(@debug.to_string(err))
        }
        j_events.push(@journal.Event(ev_id, payload))
      }
      let batch_hex = sel_digest.to_string()[7:23].to_owned()
      let batch_id = @journal.BatchId("flags-pub-\{batch_hex}") catch {
        err => raise Refusal(@debug.to_string(err))
      }
      let batch = @journal.Batch(
        batch_id,
        stream,
        snap.history.tail(stream),
        j_events[:],
      ) catch {
        err => raise Refusal(journal_core_error_to_wire(err).1)
      }
      let existing_pending = journal.pending(repo_dir=ws.root, branch~) catch {
        err => raise Refusal(err.message())
      }
      let (usage, batches_by_stream) = effective_journal_usage_with_pending(
        snap,
        existing_pending,
        branch=branch.as_str(),
      )
      let _ = admit_encoded_journal_batch(
        usage,
        snap.history,
        batches_by_stream,
        batch,
      ) catch {
        err => raise Refusal(err.message())
      }
      let receipt = journal.append(repo_dir=ws.root, branch~, batch~) catch {
        err => raise Refusal(err.message())
      }
      let pending_after = match receipt {
        Queued(_) =>
          (journal.pending(repo_dir=ws.root, branch~) catch { _ => [] }).length()
        Published(_) => 0
      }
      {
        project: req.project,
        action: "confirm",
        branch: branch.as_str(),
        eligible_keys: ReadOnlyArray::from_array(keys),
        selection_digest: Some(sel_digest),
        published_count: pending_ro.length(),
        pending_batches: pending_after,
        outcome: "Confirmed",
      }
    }
    Sync(attempts~) => {
      let synced = journal.sync(
        repo_dir=ws.root,
        branch~,
        attempts=attempts.unwrap_or(4),
        replay=evaluate_state_store_replay,
      ) catch {
        err => raise Refusal(err.message())
      }
      let (after_pub, _) = decode_flag_events_from_journal_history(
        synced.revision.history,
      )
      let outcome = match synced.outcome {
        Confirmed => "Confirmed"
        Deferred => "Deferred"
        Conflicted(_) => "Conflicted"
      }
      {
        project: req.project,
        action: "sync",
        branch: branch.as_str(),
        eligible_keys: [],
        selection_digest: None,
        published_count: after_pub.length(),
        pending_batches: synced.pending.length(),
        outcome,
      }
    }
    Status => {
      let pending = journal.pending(repo_dir=ws.root, branch~) catch {
        err => raise Refusal(err.message())
      }
      {
        project: req.project,
        action: "status",
        branch: branch.as_str(),
        eligible_keys: [],
        selection_digest: None,
        published_count: pub_evs.length(),
        pending_batches: pending.length(),
        outcome: "Ready",
      }
    }
  }
}
