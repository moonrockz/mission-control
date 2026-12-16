// Pure four-target release channel ledger (`release/ledger`), dynamic effective
// runtime channel lookup for `Version::current()`, and read-path attestation
// verification (Wave 3 Task 4.1, `CHAN-1`, `CHAN-2`, `SEC-1`, P1-1, P1-4).
//
// Zero I/O, zero ambient clocks; runs identically on `wasm`, `wasm-gc`, `js`,
// and `native`.

///|
/// Outcome recorded for asynchronous post-release verification.
#derive(Eq, Debug)
pub(all) enum VerificationOutcome {
  Pending
  Passed
  Failed(detail~ : String)
}

///|
/// Append-only domain event in `release/ledger`.
#derive(Eq, Debug)
pub(all) enum ReleaseLedgerEvent {
  ChannelReleasePublished(
    version~ : @contracts.Version,
    channel~ : @contracts.Channel,
    commit_sha~ : GitCommitId,
    artifact_digest~ : Sha256Digest,
    mooncakes_published~ : Bool,
    published_at_ms~ : Int64,
  )
  PostReleaseVerificationRecorded(
    version~ : @contracts.Version,
    platform~ : SmokePlatform,
    outcome~ : VerificationOutcome,
    attestation_id~ : AttestationId,
    recorded_at_ms~ : Int64,
  )
  ReleasePromoted(
    version~ : @contracts.Version,
    from~ : @contracts.Channel,
    to~ : @contracts.Channel,
    attestation_id~ : AttestationId,
    mooncakes_published~ : Bool,
    promoted_at_ms~ : Int64,
  )
}

///|
/// Verified platform verification record folded from `release/ledger` + `attest/<YYYY>`.
#derive(Eq, Debug)
pub(all) struct PlatformVerificationRecord {
  platform : SmokePlatform
  outcome : VerificationOutcome
  attestation_id : AttestationId
  recorded_at_ms : Int64
}

///|
/// Read-verified projection of a single released version.
#derive(Eq, Debug)
pub(all) struct ReleaseVersionProjection {
  version : @contracts.Version
  initial_channel : @contracts.Channel
  effective_channel : @contracts.Channel
  effective_grade : @contracts.ChannelGrade
  commit_sha : GitCommitId
  artifact_digest : Sha256Digest
  mooncakes_published : Bool
  verifications : Map[SmokePlatform, PlatformVerificationRecord]
  promotion_attestation_ids : ReadOnlyArray[AttestationId]
}

///|
/// Full folded snapshot of `release/ledger` with integrity warnings for any
/// unverified or forged events ignored on read (P1-1).
#derive(Eq, Debug)
pub(all) struct ReleaseLedgerProjection {
  versions : Map[@contracts.Version, ReleaseVersionProjection]
  ignored_warnings : ReadOnlyArray[String]
}

///|
/// Failure returned when evaluating promotion eligibility.
#derive(Eq, Debug)
pub(all) enum PromotionRefusalReason {
  ReleaseNotFound(version~ : @contracts.Version)
  AlreadyInTargetChannel(channel~ : @contracts.Channel)
  InvalidPromotionTarget(from~ : @contracts.Channel, to~ : @contracts.Channel)
  PromotionAttestationMissing(attestation_id~ : AttestationId)
  PromotionAttestationRejected(
    attestation_id~ : AttestationId,
    status~ : AttestationStatus,
  )
  MissingPlatformVerification(platform~ : SmokePlatform)
}

///|
/// Converts a `WireReleaseLedgerEvent` to its domain counterpart.
pub fn domain_release_ledger_event(
  wire : @app.WireReleaseLedgerEvent,
) -> ReleaseLedgerEvent raise AttestationError {
  match wire {
    ChannelReleasePublished(
      version~,
      channel~,
      commit_sha~,
      artifact_digest~,
      mooncakes_published~,
      published_at_ms~,
    ) =>
      ChannelReleasePublished(
        version~,
        channel~,
        commit_sha=GitCommitId(commit_sha.to_string()),
        artifact_digest=Sha256Digest(artifact_digest.to_string()),
        mooncakes_published~,
        published_at_ms=published_at_ms.to_int64(),
      )
    PostReleaseVerificationRecorded(
      version~,
      platform~,
      outcome~,
      attestation_id~,
      recorded_at_ms~,
    ) =>
      PostReleaseVerificationRecorded(
        version~,
        platform=domain_smoke_platform(platform),
        outcome=match outcome {
          Pending => Pending
          Passed => Passed
          Failed(detail~) => Failed(detail~)
        },
        attestation_id=AttestationId(attestation_id.to_string()),
        recorded_at_ms=recorded_at_ms.to_int64(),
      )
    ReleasePromoted(
      version~,
      from~,
      to~,
      attestation_id~,
      mooncakes_published~,
      promoted_at_ms~,
    ) =>
      ReleasePromoted(
        version~,
        from~,
        to~,
        attestation_id=AttestationId(attestation_id.to_string()),
        mooncakes_published~,
        promoted_at_ms=promoted_at_ms.to_int64(),
      )
  }
}

///|
/// Converts a domain `ReleaseLedgerEvent` to its wire DTO.
pub fn wire_release_ledger_event(
  ev : ReleaseLedgerEvent,
) -> @app.WireReleaseLedgerEvent {
  match ev {
    ChannelReleasePublished(
      version~,
      channel~,
      commit_sha~,
      artifact_digest~,
      mooncakes_published~,
      published_at_ms~,
    ) =>
      ChannelReleasePublished(
        version~,
        channel~,
        commit_sha=@app.WireGitCommitId(commit_sha.as_str()) catch {
          _ => abort("validated GitCommitId")
        },
        artifact_digest=@app.WireSha256Digest(artifact_digest.as_str()) catch {
          _ => abort("validated Sha256Digest")
        },
        mooncakes_published~,
        published_at_ms=@app.UnixMillis(published_at_ms) catch {
          _ => @app.UnixMillis::zero()
        },
      )
    PostReleaseVerificationRecorded(
      version~,
      platform~,
      outcome~,
      attestation_id~,
      recorded_at_ms~,
    ) =>
      PostReleaseVerificationRecorded(
        version~,
        platform=wire_smoke_platform(platform),
        outcome=match outcome {
          Pending => Pending
          Passed => Passed
          Failed(detail~) => Failed(detail~)
        },
        attestation_id=@app.WireAttestationId(attestation_id.as_str()) catch {
          _ => abort("validated AttestationId")
        },
        recorded_at_ms=@app.UnixMillis(recorded_at_ms) catch {
          _ => @app.UnixMillis::zero()
        },
      )
    ReleasePromoted(
      version~,
      from~,
      to~,
      attestation_id~,
      mooncakes_published~,
      promoted_at_ms~,
    ) =>
      ReleasePromoted(
        version~,
        from~,
        to~,
        attestation_id=@app.WireAttestationId(attestation_id.as_str()) catch {
          _ => abort("validated AttestationId")
        },
        mooncakes_published~,
        promoted_at_ms=@app.UnixMillis(promoted_at_ms) catch {
          _ => @app.UnixMillis::zero()
        },
      )
  }
}

///|
/// Verifies on read whether an attestation in `attestations` authorizes a
/// `PostReleaseVerificationRecorded` event for `(version, commit_sha, artifact_digest, platform)`.
fn verify_platform_verification_attestation(
  attestations : ReadOnlyArray[Attestation],
  statuses : Map[AttestationId, AttestationStatus],
  attestation_id : AttestationId,
  version : @contracts.Version,
  commit_sha : GitCommitId,
  artifact_digest : Sha256Digest,
  platform : SmokePlatform,
  outcome : VerificationOutcome,
) -> Bool {
  let mut found : Attestation? = None
  for att in attestations {
    if att.id() == attestation_id {
      found = Some(att)
      break
    }
  }
  guard found is Some(att) else { return false }
  guard statuses.get(attestation_id) is Some(Active) else { return false }
  if att.body().scope() != SmokePlatform(platform~) {
    return false
  }
  let disposition_ok = match (outcome, att.body().disposition()) {
    (Passed, Verified | Waived) => true
    (Failed(..), Failed) => true
    (Pending, Verified | Waived | Failed) => true
    _ => false
  }
  if !disposition_ok {
    return false
  }
  match att.body().target() {
    Release(version=v, commit_sha=sha, artifact_digest=dig) =>
      v == version && sha == commit_sha && dig == artifact_digest
    Commit(commit_sha=sha, version=opt_v) =>
      sha == commit_sha &&
      (match opt_v {
        Some(v) => v == version
        None => true
      })
    Artifact(..) => false
  }
}

///|
/// Verifies on read whether an attestation in `attestations` authorizes a
/// `ReleasePromoted(version, from -> to)` event bound to exact
/// `Release(version, commit_sha, artifact_digest)`.
fn verify_promotion_attestation(
  attestations : ReadOnlyArray[Attestation],
  statuses : Map[AttestationId, AttestationStatus],
  attestation_id : AttestationId,
  version : @contracts.Version,
  commit_sha : GitCommitId,
  artifact_digest : Sha256Digest,
  from : @contracts.Channel,
  to : @contracts.Channel,
) -> AttestationStatus? {
  let mut found : Attestation? = None
  for att in attestations {
    if att.id() == attestation_id {
      found = Some(att)
      break
    }
  }
  guard found is Some(att) else { return None }
  let base = statuses
    .get(attestation_id)
    .unwrap_or(Rejected(reason=CanonicalDigestTampered))
  if base != Active {
    return Some(base)
  }
  let expected_target = AttestationTarget::Release(
    version~,
    commit_sha~,
    artifact_digest~,
  )
  if att.body().target() != expected_target {
    return Some(Rejected(reason=TargetMismatch))
  }
  if att.body().scope() != ChannelPromotion(from~, to~) {
    return Some(Rejected(reason=ScopeMismatch))
  }
  if att.body().disposition() != Approved {
    return Some(Rejected(reason=DispositionMismatch))
  }
  let role_ok = match att.body().authority_role() {
    RepoAdmin | ReleaseManager => true
    _ => false
  }
  if !role_ok {
    return Some(
      Rejected(
        reason=AuthorityInsufficient(
          required=RepoAdmin,
          actual=att.body().authority_role(),
        ),
      ),
    )
  }
  Some(Active)
}

///|
/// Folds `release/ledger` events while verifying EVERY decision-bearing event
/// (`PostReleaseVerificationRecorded` and `ReleasePromoted`) on read against
/// `attestations` (`SEC-1`, P1-1).
///
/// Forged or unsigned events lacking a verified `Active` attestation in
/// `attest/<YYYY>` are ignored on read and reported in `ignored_warnings`.
pub fn fold_release_ledger(
  events : ReadOnlyArray[ReleaseLedgerEvent],
  attestations : ReadOnlyArray[Attestation],
  now_ms~ : Int64,
  verify_proof~ : (Attestation) -> AttestationRejectionReason?,
) -> ReleaseLedgerProjection {
  let statuses = evaluate_attestation_log(attestations, now_ms~, verify_proof~)
  let att_by_id : Map[AttestationId, Attestation] = Map([])
  for att in attestations {
    if !att_by_id.contains(att.id()) {
      att_by_id[att.id()] = att
    }
  }
  let versions : Map[@contracts.Version, ReleaseVersionProjection] = Map([])
  let active_verif_issued : Map[(@contracts.Version, SmokePlatform), Int64] = Map([],
  )
  let consumed_verif : Map[
    (@contracts.Version, SmokePlatform, AttestationId),
    Bool,
  ] = Map([])
  let warnings : Array[String] = []
  for ev in events {
    match ev {
      ChannelReleasePublished(
        version~,
        channel~,
        commit_sha~,
        artifact_digest~,
        mooncakes_published~,
        ..
      ) =>
        if !versions.contains(version) {
          versions[version] = {
            version,
            initial_channel: channel,
            effective_channel: channel,
            effective_grade: channel.grade(),
            commit_sha,
            artifact_digest,
            mooncakes_published,
            verifications: Map([]),
            promotion_attestation_ids: [],
          }
        }
      PostReleaseVerificationRecorded(
        version~,
        platform~,
        outcome~,
        attestation_id~,
        recorded_at_ms~,
      ) =>
        match versions.get(version) {
          None =>
            warnings.push(
              "ignored PostReleaseVerificationRecorded for unknown release \{version.to_string()}",
            )
          Some(rel) =>
            if verify_platform_verification_attestation(
                attestations,
                statuses,
                attestation_id,
                version,
                rel.commit_sha,
                rel.artifact_digest,
                platform,
                outcome,
              ) {
              guard att_by_id.get(attestation_id) is Some(att) else { continue }
              let att_issued = att.body().issued_at_ms()
              if consumed_verif.contains((version, platform, attestation_id)) {
                let is_same_active = match rel.verifications.get(platform) {
                  Some(cur) =>
                    cur.attestation_id == attestation_id &&
                    cur.outcome == outcome
                  None => false
                }
                if !is_same_active {
                  warnings.push(
                    "ignored replayed PostReleaseVerificationRecorded for \{version.to_string()} (\{@debug.to_string(platform)}): attestation '\{attestation_id.as_str()}' was already superseded",
                  )
                  continue
                }
              }
              if active_verif_issued.get((version, platform))
                is Some(prev_issued) &&
                att_issued < prev_issued {
                warnings.push(
                  "ignored stale PostReleaseVerificationRecorded for \{version.to_string()} (\{@debug.to_string(platform)}): attestation '\{attestation_id.as_str()}' predates active verification",
                )
                continue
              }
              consumed_verif[(version, platform, attestation_id)] = true
              active_verif_issued[(version, platform)] = att_issued
              rel.verifications[platform] = {
                platform,
                outcome,
                attestation_id,
                recorded_at_ms,
              }
            } else {
              warnings.push(
                "ignored unverified PostReleaseVerificationRecorded for \{version.to_string()} (\{@debug.to_string(platform)}) referencing '\{attestation_id.as_str()}'",
              )
            }
        }
      ReleasePromoted(
        version~,
        from~,
        to~,
        attestation_id~,
        mooncakes_published~,
        ..
      ) =>
        match versions.get(version) {
          None =>
            warnings.push(
              "ignored ReleasePromoted for unknown release \{version.to_string()}",
            )
          Some(rel) =>
            if rel.effective_channel != from {
              warnings.push(
                "ignored ReleasePromoted for \{version.to_string()}: channel mismatch (\{rel.effective_channel.name()} != \{from.name()})",
              )
            } else if verify_promotion_attestation(
                attestations,
                statuses,
                attestation_id,
                version,
                rel.commit_sha,
                rel.artifact_digest,
                from,
                to,
              )
              is Some(Active) {
              let promos = rel.promotion_attestation_ids.iter().collect()
              promos.push(attestation_id)
              versions[version] = {
                ..rel,
                effective_channel: to,
                effective_grade: to.grade(),
                mooncakes_published: rel.mooncakes_published ||
                mooncakes_published,
                promotion_attestation_ids: ReadOnlyArray::from_array(promos),
              }
            } else {
              warnings.push(
                "ignored unverified ReleasePromoted for \{version.to_string()} (\{from.name()} -> \{to.name()}) referencing '\{attestation_id.as_str()}'",
              )
            }
        }
    }
  }
  { versions, ignored_warnings: ReadOnlyArray::from_array(warnings), }
}

///|
/// Dynamically resolves the effective runtime channel and grade for `version`
/// from the read-verified `release/ledger` projection, falling back to
/// `fallback` (default `@contracts.Channel::current()`) when no release record
/// exists for `version` (`CHAN-1`, P1-4).
pub fn resolve_effective_channel(
  projection : ReleaseLedgerProjection,
  version~ : @contracts.Version,
  fallback~ : @contracts.Channel = @contracts.Channel::current(),
) -> (@contracts.Channel, @contracts.ChannelGrade) {
  match projection.versions.get(version) {
    Some(rel) => (rel.effective_channel, rel.effective_grade)
    None => (fallback, fallback.grade())
  }
}

///|
/// Evaluates whether `version` is eligible for no-rebuild promotion to
/// `to_channel` under `attestation_id`, checking:
/// 1. Release exists and is not already in `to_channel`.
/// 2. `attestation_id` verifies as `Active` for exact `Release(version, commit_sha, artifact_digest)` + `ChannelPromotion(from, to)`.
/// 3. Every platform in `required_platforms` has a read-verified `Passed`
///    `PostReleaseVerificationRecorded` entry (or under `Pre1_0`, an active
///    verified `Waived` attestation for that platform).
pub fn evaluate_promotion_eligibility(
  projection : ReleaseLedgerProjection,
  attestations : ReadOnlyArray[Attestation],
  version~ : @contracts.Version,
  to_channel~ : @contracts.Channel,
  attestation_id~ : AttestationId,
  required_platforms~ : ReadOnlyArray[SmokePlatform] = [Macos, Windows],
  allow_pre1_0_waivers~ : Bool = true,
  now_ms~ : Int64,
  verify_proof~ : (Attestation) -> AttestationRejectionReason?,
) -> Result[ReleaseVersionProjection, PromotionRefusalReason] {
  guard projection.versions.get(version) is Some(rel) else {
    return Err(ReleaseNotFound(version~))
  }
  if rel.effective_channel == to_channel {
    return Err(AlreadyInTargetChannel(channel=to_channel))
  }
  if rel.effective_grade == Production || to_channel != Stable {
    return Err(
      InvalidPromotionTarget(from=rel.effective_channel, to=to_channel),
    )
  }
  let statuses = evaluate_attestation_log(attestations, now_ms~, verify_proof~)
  match
    verify_promotion_attestation(
      attestations,
      statuses,
      attestation_id,
      version,
      rel.commit_sha,
      rel.artifact_digest,
      rel.effective_channel,
      to_channel,
    ) {
    None => return Err(PromotionAttestationMissing(attestation_id~))
    Some(Active) => ()
    Some(other) =>
      return Err(PromotionAttestationRejected(attestation_id~, status=other))
  }
  for platform in required_platforms {
    let passed = match rel.verifications.get(platform) {
      Some(rec) => rec.outcome is Passed
      None => false
    }
    if passed {
      continue
    }
    let mut waived = false
    if allow_pre1_0_waivers {
      for att in attestations {
        if att.body().policy_context() == Pre1_0 &&
          att.body().disposition() == Waived &&
          verify_platform_verification_attestation(
            attestations,
            statuses,
            att.id(),
            version,
            rel.commit_sha,
            rel.artifact_digest,
            platform,
            Passed,
          ) {
          waived = true
          break
        }
      }
    }
    if !waived {
      return Err(MissingPlatformVerification(platform~))
    }
  }
  Ok(rel)
}

///|
/// Converts a `ReleaseVersionProjection` to its serializable wire DTO.
pub fn ReleaseVersionProjection::to_wire(
  self : ReleaseVersionProjection,
) -> @app.WireReleaseVersionStatus {
  let verifs : Array[@app.WirePlatformVerification] = []
  let platforms : ReadOnlyArray[SmokePlatform] = [
    Linux,
    Macos,
    Windows,
    DarwinX64,
    WindowsArm64,
  ]
  for p in platforms {
    if self.verifications.get(p) is Some(rec) {
      verifs.push({
        platform: wire_smoke_platform(rec.platform),
        outcome: match rec.outcome {
          Pending => Pending
          Passed => Passed
          Failed(detail~) => Failed(detail~)
        },
        attestation_id: @app.WireAttestationId(rec.attestation_id.as_str()) catch {
          _ => abort("validated AttestationId")
        },
        recorded_at_ms: @app.UnixMillis(rec.recorded_at_ms) catch {
          _ => @app.UnixMillis::zero()
        },
      })
    }
  }
  {
    version: self.version,
    initial_channel: self.initial_channel,
    effective_channel: self.effective_channel,
    effective_grade: self.effective_grade,
    commit_sha: @app.WireGitCommitId(self.commit_sha.as_str()) catch {
      _ => abort("validated GitCommitId")
    },
    artifact_digest: @app.WireSha256Digest(self.artifact_digest.as_str()) catch {
      _ => abort("validated Sha256Digest")
    },
    mooncakes_published: self.mooncakes_published,
    verifications: ReadOnlyArray::from_array(verifs),
    promotion_attestation_ids: ReadOnlyArray::from_array(
      self.promotion_attestation_ids
      .iter()
      .map(id => {
        @app.WireAttestationId(id.as_str()) catch {
          _ => abort("validated AttestationId")
        }
      })
      .collect(),
    ),
  }
}

///|
pub extend VerificationOutcome with Eq::{equal, not_equal}

///|
pub extend VerificationOutcome with @debug.Debug::{to_repr}

///|
pub extend ReleaseLedgerEvent with Eq::{equal, not_equal}

///|
pub extend ReleaseLedgerEvent with @debug.Debug::{to_repr}

///|
pub extend PlatformVerificationRecord with Eq::{equal, not_equal}

///|
pub extend PlatformVerificationRecord with @debug.Debug::{to_repr}

///|
pub extend ReleaseVersionProjection with Eq::{equal, not_equal}

///|
pub extend ReleaseVersionProjection with @debug.Debug::{to_repr}

///|
pub extend ReleaseLedgerProjection with Eq::{equal, not_equal}

///|
pub extend ReleaseLedgerProjection with @debug.Debug::{to_repr}

///|
pub extend PromotionRefusalReason with Eq::{equal, not_equal}

///|
pub extend PromotionRefusalReason with @debug.Debug::{to_repr}
