// Private outside-Git local JSONL storage, `release/ledger` journal decoding,
// and unified server RPC handlers for Channel Grades and Release Promotion
// (Wave 3 Task 4.2, `CHAN-1`, `CHAN-2`, `SEC-1`, P1-1, P1-4).

///|
/// Private outside-Git append-only JSONL store for release channel events under
/// `<instance>/release-channels/<project_short_id>/release-ledger.jsonl`.
pub struct JsonlReleaseLedgerStore {
  priv root_dir : @core.FolderPath
}

///|
pub fn JsonlReleaseLedgerStore::JsonlReleaseLedgerStore(
  root_dir : @core.FolderPath,
) -> JsonlReleaseLedgerStore {
  { root_dir, }
}

///|
fn JsonlReleaseLedgerStore::project_dir(
  self : JsonlReleaseLedgerStore,
  project : @app.ProjectId,
) -> @core.FolderPath {
  self.root_dir.child(project.short_id())
}

///|
fn JsonlReleaseLedgerStore::file_path(
  self : JsonlReleaseLedgerStore,
  project : @app.ProjectId,
) -> String {
  self.project_dir(project).child("release-ledger.jsonl").to_string()
}

///|
pub async fn JsonlReleaseLedgerStore::read_all(
  self : JsonlReleaseLedgerStore,
  project : @app.ProjectId,
) -> ReadOnlyArray[@state_store.ReleaseLedgerEvent] raise Refusal {
  let path = self.file_path(project)
  let exists = @fs.exists(path) catch {
    err => raise Refusal("release ledger read failed: \{@debug.to_string(err)}")
  }
  if !exists {
    return []
  }
  let raw = @fs.read_file(path).text() catch {
    err => raise Refusal("release ledger read failed: \{@debug.to_string(err)}")
  }
  let out : Array[@state_store.ReleaseLedgerEvent] = []
  for raw_line in raw.split("\n") {
    let trimmed = raw_line.trim()
    if trimmed.length() == 0 {
      continue
    }
    let json = @json.parse(trimmed) catch {
      err =>
        raise Refusal(
          "malformed release ledger JSONL: \{@debug.to_string(err)}",
        )
    }
    let wire : @app.WireReleaseLedgerEvent = @json.from_json(json) catch {
      err =>
        raise Refusal(
          "malformed release ledger event: \{@debug.to_string(err)}",
        )
    }
    let ev = @state_store.domain_release_ledger_event(wire) catch {
      err => raise Refusal(err.message())
    }
    out.push(ev)
  }
  ReadOnlyArray::from_array(out)
}

///|
pub async fn[T] JsonlReleaseLedgerStore::with_project_lock(
  self : JsonlReleaseLedgerStore,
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
async fn JsonlReleaseLedgerStore::append_unlocked(
  self : JsonlReleaseLedgerStore,
  project : @app.ProjectId,
  ev : @state_store.ReleaseLedgerEvent,
) -> Unit raise Refusal {
  let dir = self.project_dir(project).to_string()
  make_private_folder(self.root_dir.to_string()) catch {
    err =>
      raise Refusal("release ledger write failed: \{@debug.to_string(err)}")
  }
  make_private_folder(dir) catch {
    err =>
      raise Refusal("release ledger write failed: \{@debug.to_string(err)}")
  }
  let path = self.file_path(project)
  let exists = @fs.exists(path) catch {
    err =>
      raise Refusal("release ledger write failed: \{@debug.to_string(err)}")
  }
  let prev = if exists {
    @fs.read_file(path).text() catch {
      err =>
        raise Refusal("release ledger write failed: \{@debug.to_string(err)}")
    }
  } else {
    ""
  }
  let line = @state_store.wire_release_ledger_event(ev).to_json().stringify() +
    "\n"
  // A reader does not take this lock, so it must never see half of the file.
  write_private(path, prev + line) catch {
    err =>
      raise Refusal("release ledger write failed: \{@debug.to_string(err)}")
  }
}

///|
pub async fn JsonlReleaseLedgerStore::append(
  self : JsonlReleaseLedgerStore,
  project : @app.ProjectId,
  ev : @state_store.ReleaseLedgerEvent,
) -> Unit raise Refusal {
  self.with_project_lock(project, () => self.append_unlocked(project, ev))
}

///|
fn App::release_ledger_store(self : App) -> JsonlReleaseLedgerStore {
  JsonlReleaseLedgerStore(self.folder.release_channels_dir())
}

///|
/// Decodes published `release/ledger` events from an `eventing-git` `History`.
pub fn decode_release_events_from_journal_history(
  history : @journal.History,
) -> (ReadOnlyArray[@state_store.ReleaseLedgerEvent], ReadOnlyArray[String]) {
  let out : Array[@state_store.ReleaseLedgerEvent] = []
  let warnings : Array[String] = []
  for stream in history.streams() {
    if stream.as_string() != "release/ledger" {
      continue
    }
    for entry in history.read(stream) {
      for ev in entry.batch.events {
        let text = @utf8.decode(ev.payload) catch {
          _ => {
            warnings.push("invalid UTF-8 release/ledger event")
            continue
          }
        }
        let json = @json.parse(text) catch {
          _ => {
            warnings.push("invalid JSON release/ledger event")
            continue
          }
        }
        let wire : @app.WireReleaseLedgerEvent = @json.from_json(json) catch {
          err => {
            warnings.push(
              "invalid WireReleaseLedgerEvent: \{@debug.to_string(err)}",
            )
            continue
          }
        }
        let dom = @state_store.domain_release_ledger_event(wire) catch {
          err => {
            warnings.push("rejected release/ledger event: \{err.message()}")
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
/// The attestations whose proofs a load verifies. Each proof starts a process,
/// and an attestation without a proof counts as rejected (`SEC-1`).
priv enum ProofsToVerify {
  /// Every attestation, for a reader that also decides about feature flags.
  EveryProof
  /// Only those that a release decision can use. `also` names one more, so that
  /// a refusal gives the real status of the attestation in the request.
  ReleaseProofs(also~ : @state_store.AttestationId?)
}

///|
/// Keeps the attestations that `is_subject` selects and the revocations of
/// them. A revocation applies also when its own scope is different.
fn attestations_with_revocations(
  atts : ReadOnlyArray[@state_store.Attestation],
  is_subject : (@state_store.Attestation) -> Bool,
) -> ReadOnlyArray[@state_store.Attestation] {
  let subjects : Map[@state_store.AttestationId, Unit] = Map([])
  for att in atts {
    if is_subject(att) {
      subjects[att.id()] = ()
    }
  }
  ReadOnlyArray::from_array(
    atts
    .iter()
    .filter(att => {
      subjects.contains(att.id()) ||
      (
        att.body().disposition() is Revoked(replaces~) &&
        subjects.contains(replaces)
      )
    })
    .collect(),
  )
}

///|
fn ProofsToVerify::select(
  self : ProofsToVerify,
  atts : ReadOnlyArray[@state_store.Attestation],
) -> ReadOnlyArray[@state_store.Attestation] {
  match self {
    EveryProof => atts
    ReleaseProofs(also~) =>
      attestations_with_revocations(atts, att => {
        att.body().scope()
        is (ChannelPublish(..) | ChannelPromotion(..) | SmokePlatform(..)) ||
        also == Some(att.id())
      })
  }
}

///|
/// The release events of a project and the verified proofs to fold them.
priv struct ReleaseLedgerLoad {
  events : ReadOnlyArray[@state_store.ReleaseLedgerEvent]
  atts : ReadOnlyArray[@state_store.Attestation]
  proofs : Map[
    @state_store.AttestationId,
    @state_store.AttestationRejectionReason?,
  ]
  ci_timestamps : Map[@state_store.AttestationId, Int64]
  warnings : ReadOnlyArray[String]
}

///|
/// The verdict for one attestation. One without a proof is rejected.
fn ReleaseLedgerLoad::proof_of(
  self : ReleaseLedgerLoad,
  att : @state_store.Attestation,
) -> @state_store.AttestationRejectionReason? {
  self.proofs.get(att.id()).unwrap_or(missing_proof_rejection())
}

///|
/// Folds the events with the proofs of this load. It starts no process.
fn ReleaseLedgerLoad::project(
  self : ReleaseLedgerLoad,
  now_ms~ : Int64,
) -> @state_store.ReleaseLedgerProjection {
  @state_store.fold_release_ledger(
    self.events,
    self.atts,
    now_ms~,
    verify_proof=att => self.proof_of(att),
    evidence_timestamp_ms=att => self.ci_timestamps.get(att.id()),
  )
}

///|
/// The load after the project saved one more event. Use it only while the lock
/// of the project is held.
fn ReleaseLedgerLoad::with_event(
  self : ReleaseLedgerLoad,
  event : @state_store.ReleaseLedgerEvent,
) -> ReleaseLedgerLoad {
  { ..self, events: ReadOnlyArray::from_array([..self.events, event]), }
}

///|
/// Loads the local and the published `release/ledger` events, and verifies the
/// proofs that `verify` selects (`SEC-1`, P1-1).
async fn App::load_release_ledger(
  self : App,
  project : @app.ProjectId,
  verify~ : ProofsToVerify,
) -> ReleaseLedgerLoad raise Refusal {
  let events : Array[@state_store.ReleaseLedgerEvent] = []
  let warnings : Array[String] = []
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
                let (pub_evs, pub_w) = decode_release_events_from_journal_history(
                  snap.history,
                )
                for e in pub_evs {
                  events.push(e)
                }
                for w in pub_w {
                  warnings.push(w)
                }
              }
              Err(err) => warnings.push(err.message())
            }
          }
        }
        Err(_) => ()
      }
    Err(_) => ()
  }
  let local_evs = self.release_ledger_store().read_all(project)
  for e in local_evs {
    events.push(e)
  }
  let (atts, _, att_warnings) = self.load_project_attestations(
    project,
    include_published=true,
  )
  for w in att_warnings {
    warnings.push(w)
  }
  let (proofs, ci_timestamps) = self.verify_attestation_proofs_with_timestamps(
    project,
    verify.select(atts),
  )
  {
    events: ReadOnlyArray::from_array(events),
    atts,
    proofs,
    ci_timestamps,
    warnings: ReadOnlyArray::from_array(warnings),
  }
}

///|
/// Loads and folds the `release/ledger` events. The warnings are those of the
/// load and then those of the fold.
async fn App::load_release_projection(
  self : App,
  project : @app.ProjectId,
  verify~ : ProofsToVerify,
) -> (ReleaseLedgerLoad, @state_store.ReleaseLedgerProjection, Array[String]) raise Refusal {
  let load = self.load_release_ledger(project, verify~)
  let proj = load.project(now_ms=(self.now)().to_int64())
  let warnings = load.warnings.iter().collect()
  for w in proj.ignored_warnings {
    warnings.push(w)
  }
  (load, proj, warnings)
}

///|
async fn App::release_status(
  self : App,
  req : @app.WireReleaseStatusRequest,
) -> @app.WireReleaseStatusReply raise Refusal {
  self.require_attestation_project(req.project)
  let (_, proj, warnings) = self.load_release_projection(
    req.project,
    verify=ReleaseProofs(also=None),
  )
  let queried = req.version.unwrap_or(self.version)
  let (effective_channel, effective_grade) = @state_store.resolve_effective_channel(
    proj,
    version=queried,
  )
  let releases : Array[@app.WireReleaseVersionStatus] = []
  let keys = proj.versions.keys().collect()
  keys.sort()
  for k in keys {
    if proj.versions.get(k) is Some(rel) {
      releases.push(rel.to_wire())
    }
  }
  {
    project: req.project,
    queried_version: queried,
    effective_channel,
    effective_grade,
    releases: ReadOnlyArray::from_array(releases),
    warnings: ReadOnlyArray::from_array(warnings),
  }
}

///|
fn App::release_channels(
  self : App,
  req : @app.WireReleaseChannelsRequest,
) -> @app.WireReleaseChannelsReply raise Refusal {
  self.require_attestation_project(req.project)
  let all : ReadOnlyArray[@contracts.Channel] = [
    Dev,
    Nightly,
    Insiders,
    Preview,
    Stable,
  ]
  let channels = all
    .iter()
    .map(fn(ch) -> @app.WireChannelInfo {
      let grade = ch.grade()
      {
        channel: ch,
        name: ch.name(),
        grade,
        defers_mooncakes_by_default: grade ==
        @contracts.ChannelGrade::NonProduction,
      }
    })
    .collect()
  { project: req.project, channels: ReadOnlyArray::from_array(channels), }
}

///|
async fn App::release_promote(
  self : App,
  req : @app.WireReleasePromoteRequest,
) -> @app.WireReleaseVersionStatus raise Refusal {
  self.require_attestation_project(req.project)
  let att_id = @state_store.AttestationId(req.attestation_id.to_string()) catch {
    err => raise Refusal(err.message())
  }
  let store = self.release_ledger_store()
  store.with_project_lock(req.project, () => {
    let (load, proj, _) = self.load_release_projection(
      req.project,
      verify=ReleaseProofs(also=Some(att_id)),
    )
    let now_ms = (self.now)().to_int64()
    let eligible = @state_store.evaluate_promotion_eligibility(
      proj,
      load.atts,
      version=req.version,
      to_channel=req.to_channel,
      attestation_id=att_id,
      now_ms~,
      verify_proof=att => load.proof_of(att),
    )
    let current = match eligible {
      Ok(rel) => rel
      Err(reason) =>
        raise Refusal("promotion refused: \{@debug.to_string(reason)}")
    }
    let promo_ev : @state_store.ReleaseLedgerEvent = ReleasePromoted(
      version=req.version,
      from=current.effective_channel,
      to=req.to_channel,
      attestation_id=att_id,
      mooncakes_published=req.mooncakes_published,
      promoted_at_ms=now_ms,
    )
    store.append_unlocked(req.project, promo_ev)
    // The lock is held, so the load has each event that came before this one.
    let updated_proj = load
      .with_event(promo_ev)
      .project(now_ms=(self.now)().to_int64())
    match updated_proj.versions.get(req.version) {
      Some(rel) => rel.to_wire()
      None => raise Refusal("promoted release not found after append")
    }
  })
}

///|
async fn App::release_verify_post_release(
  self : App,
  req : @app.WireReleaseRecordEventRequest,
) -> @app.WireReleaseVersionStatus raise Refusal {
  self.require_attestation_project(req.project)
  let dom_ev = @state_store.domain_release_ledger_event(req.event) catch {
    err => raise Refusal(err.message())
  }
  let store = self.release_ledger_store()
  store.with_project_lock(req.project, () => {
    let (load, before_proj, _) = self.load_release_projection(
      req.project,
      verify=ReleaseProofs(also=None),
    )
    let version = match dom_ev {
      ChannelReleasePublished(
        version~,
        channel~,
        commit_sha~,
        artifact_digest~,
        attestation_id~,
        ..
      ) => {
        let now_ms = (self.now)().to_int64()
        let ok = @state_store.verify_channel_publish_event(
          load.atts,
          attestation_id~,
          version~,
          channel~,
          commit_sha~,
          artifact_digest~,
          now_ms~,
          verify_proof=att => load.proof_of(att),
        )
        if !ok {
          raise Refusal(
            "channel release publication for \{version.to_string()} (\{channel.name()}) refused: attestation '\{attestation_id.as_str()}' is missing or unverified",
          )
        }
        version
      }
      PostReleaseVerificationRecorded(version~, ..) => {
        // Validate release existence BEFORE appending so refused calls never
        // persist orphan verification events (P2-7).
        guard before_proj.versions.get(version) is Some(_) else {
          raise Refusal(
            "release \{version.to_string()} not found in release/ledger",
          )
        }
        version
      }
      ReleasePromoted(..) =>
        raise Refusal("use release_promote to record a ReleasePromoted event")
    }
    store.append_unlocked(req.project, dom_ev)
    // The lock is held, so the load has each event that came before this one.
    let updated_proj = load
      .with_event(dom_ev)
      .project(now_ms=(self.now)().to_int64())
    match updated_proj.versions.get(version) {
      Some(rel) => rel.to_wire()
      None =>
        raise Refusal(
          "release \{version.to_string()} not found in release/ledger",
        )
    }
  })
}
