// Pure four-target Feature Flag domain model, read-path attestation
// verification, dynamic effective runtime channel override precedence,
// immediate kill-switch handling, and fail-closed offline fallback
// (Wave 4 Task 5.1, `FLAG-1`, `FLAG-2`, `SEC-1`, P1-1, P1-4).
//
// Zero I/O, zero ambient clocks; runs identically on `wasm`, `wasm-gc`, `js`,
// and `native`.

///|
/// Target build/runtime platform for feature flag evaluation (`FLAG-1`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum TargetPlatform {
  LinuxX64
  LinuxArm64
  DarwinArm64
  DarwinX64
  WindowsX64
  WindowsArm64
}

///|
/// Maps a `TargetPlatform` to the corresponding `SmokePlatform` checked in
/// `release/ledger` post-release verification records.
pub fn TargetPlatform::smoke_platform(self : TargetPlatform) -> SmokePlatform {
  match self {
    LinuxX64 => Linux
    LinuxArm64 => LinuxArm64
    DarwinArm64 => Macos
    DarwinX64 => DarwinX64
    WindowsX64 => Windows
    WindowsArm64 => WindowsArm64
  }
}

///|
/// Feature flag rule stored in `flags/ledger` (`FLAG-1`).
#derive(Eq, Debug)
pub(all) enum FlagRule {
  Disabled(reason~ : NonEmptyText)
  EnabledForAll
  Scoped(
    channels~ : ReadOnlyArray[@contracts.Channel],
    platforms~ : ReadOnlyArray[TargetPlatform]?,
    min_version~ : @contracts.Version?,
    require_verified_release~ : Bool,
  )
}

///|
/// Returns true if `self` can enable a capability on any `Production` channel
/// (`Stable`).
pub fn FlagRule::affects_production(self : FlagRule) -> Bool {
  match self {
    Disabled(..) => false
    EnabledForAll => true
    Scoped(channels~, ..) =>
      channels.iter().any(c => c.grade() == @contracts.ChannelGrade::Production)
  }
}

///|
/// Append-only domain event stored in `flags/ledger`.
#derive(Eq, Debug)
pub(all) enum FlagLedgerEvent {
  FlagRuleUpdated(
    key~ : FlagKey,
    rule~ : FlagRule,
    attestation_id~ : AttestationId?,
    updated_at_ms~ : Int64,
  )
}

///|
/// Verified feature flag state entry.
#derive(Eq, Debug)
pub(all) struct FeatureFlagState {
  key : FlagKey
  rule : FlagRule
  attestation_id : AttestationId?
  updated_at_ms : Int64
}

///|
/// Folded read-verified projection of `flags/ledger`, plus integrity warnings
/// for any forged/unsigned events ignored on read (P1-1).
#derive(Eq, Debug)
pub(all) struct FlagLedgerProjection {
  flags : Map[FlagKey, FeatureFlagState]
  ignored_warnings : ReadOnlyArray[String]
}

///|
/// Health of the cached `__mission-control__` snapshot during evaluation.
#derive(Eq, Debug)
pub(all) enum StateStoreHealth {
  Healthy
  Unavailable(reason~ : String)
  HistoryReplaced
  Corrupted(detail~ : String)
}

///|
/// Deterministic feature flag evaluation outcome (`FLAG-2`).
#derive(Eq, Debug)
pub(all) enum FlagEvaluation {
  Enabled(
    key~ : FlagKey,
    effective_channel~ : @contracts.Channel,
    effective_grade~ : @contracts.ChannelGrade,
    source~ : String,
  )
  Disabled(
    key~ : FlagKey,
    effective_channel~ : @contracts.Channel,
    effective_grade~ : @contracts.ChannelGrade,
    reason~ : String,
    source~ : String,
  )
}

///|
pub fn domain_target_platform(p : @app.WireTargetPlatform) -> TargetPlatform {
  match p {
    LinuxX64 => LinuxX64
    LinuxArm64 => LinuxArm64
    DarwinArm64 => DarwinArm64
    DarwinX64 => DarwinX64
    WindowsX64 => WindowsX64
    WindowsArm64 => WindowsArm64
  }
}

///|
pub fn wire_target_platform(p : TargetPlatform) -> @app.WireTargetPlatform {
  match p {
    LinuxX64 => LinuxX64
    LinuxArm64 => LinuxArm64
    DarwinArm64 => DarwinArm64
    DarwinX64 => DarwinX64
    WindowsX64 => WindowsX64
    WindowsArm64 => WindowsArm64
  }
}

///|
pub fn domain_flag_rule(
  wire : @app.WireFlagRule,
) -> FlagRule raise AttestationError {
  match wire {
    Disabled(reason~) =>
      Disabled(reason=NonEmptyText(reason.to_string(), field="reason"))
    EnabledForAll => EnabledForAll
    Scoped(channels~, platforms~, min_version~, require_verified_release~) =>
      Scoped(
        channels~,
        platforms=platforms.map(ps => {
          ReadOnlyArray::from_array(
            ps.iter().map(domain_target_platform).collect(),
          )
        }),
        min_version~,
        require_verified_release~,
      )
  }
}

///|
pub fn wire_flag_rule(rule : FlagRule) -> @app.WireFlagRule {
  match rule {
    Disabled(reason~) =>
      Disabled(
        reason=@app.WireAttestationText(reason.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
      )
    EnabledForAll => EnabledForAll
    Scoped(channels~, platforms~, min_version~, require_verified_release~) =>
      Scoped(
        channels~,
        platforms=platforms.map(ps => {
          ReadOnlyArray::from_array(
            ps.iter().map(wire_target_platform).collect(),
          )
        }),
        min_version~,
        require_verified_release~,
      )
  }
}

///|
pub fn domain_flag_ledger_event(
  wire : @app.WireFlagLedgerEvent,
) -> FlagLedgerEvent raise AttestationError {
  match wire {
    FlagRuleUpdated(key~, rule~, attestation_id~, updated_at_ms~) => {
      let att_id = match attestation_id {
        Some(a) => Some(AttestationId(a.to_string()))
        None => None
      }
      FlagRuleUpdated(
        key=FlagKey(key.to_string()),
        rule=domain_flag_rule(rule),
        attestation_id=att_id,
        updated_at_ms=updated_at_ms.to_int64(),
      )
    }
  }
}

///|
pub fn wire_flag_ledger_event(ev : FlagLedgerEvent) -> @app.WireFlagLedgerEvent {
  match ev {
    FlagRuleUpdated(key~, rule~, attestation_id~, updated_at_ms~) =>
      FlagRuleUpdated(
        key=@app.WireFlagKey(key.as_str()) catch {
          _ => abort("validated FlagKey")
        },
        rule=wire_flag_rule(rule),
        attestation_id=attestation_id.map(a => {
          @app.WireAttestationId(a.as_str()) catch {
            _ => abort("validated AttestationId")
          }
        }),
        updated_at_ms=@app.UnixMillis(updated_at_ms) catch {
          _ => @app.UnixMillis::zero()
        },
      )
  }
}

///|
/// Computes the deterministic SHA-256 commitment (`mc-flag-rule-v1`) binding a
/// `FeatureFlag` attestation to the exact `(key, rule)` payload.
pub fn flag_rule_digest(key : FlagKey, rule : FlagRule) -> Sha256Digest {
  let wire_key = @app.WireFlagKey(key.as_str()) catch {
    _ => abort("validated FlagKey")
  }
  let digest = @app.wire_flag_rule_digest(wire_key, wire_flag_rule(rule))
  Sha256Digest(digest.to_string()) catch {
    _ => abort("validated WireSha256Digest")
  }
}

///|
/// Verifies on read whether `attestation_id` is an `Active`, authorized
/// `FeatureFlag(flag_key=key, rule_digest=Some(flag_rule_digest(key, rule)))`
/// attestation in `attestations` (`SEC-1`, `FLAG-1`).
pub fn verify_flag_attestation(
  attestations : ReadOnlyArray[Attestation],
  statuses : Map[AttestationId, AttestationStatus],
  attestation_id : AttestationId,
  key : FlagKey,
  rule : FlagRule,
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
  let expected_digest = flag_rule_digest(key, rule)
  if att.body().scope() !=
    FeatureFlag(flag_key=key, rule_digest=Some(expected_digest)) {
    return false
  }
  let disp_ok = match att.body().disposition() {
    Approved | Verified => true
    _ => false
  }
  if !disp_ok {
    return false
  }
  match att.body().authority_role() {
    RepoAdmin | ReleaseManager | SecurityOfficer => true
    CiVerifier => false
  }
}

///|
/// Folds `flags/ledger` events while verifying EVERY decision-bearing event on
/// read against `attestations` (`SEC-1`, `FLAG-1`, P1-1):
/// - Any `FlagRuleUpdated` MUST carry a verified `Active`
///   `FeatureFlag(flag_key=key, rule_digest=Some(flag_rule_digest(key, rule)))`
///   attestation in `attest/<YYYY>` bound to the exact `(key, rule)` payload.
/// - Replaying a superseded or older-issued attestation after a newer rule
///   change (such as a kill switch) is rejected on read.
/// - Forged or unsigned events pushed directly to `flags/ledger` are ignored
///   on read, surfaced in `ignored_warnings`, and NEVER yield `Enabled`.
pub fn fold_flag_ledger(
  events : ReadOnlyArray[FlagLedgerEvent],
  attestations : ReadOnlyArray[Attestation],
  now_ms~ : Int64,
  verify_proof~ : (Attestation) -> AttestationRejectionReason?,
) -> FlagLedgerProjection {
  let statuses = evaluate_attestation_log(attestations, now_ms~, verify_proof~)
  let by_id : Map[AttestationId, Attestation] = Map([])
  for att in attestations {
    if !by_id.contains(att.id()) {
      by_id[att.id()] = att
    }
  }
  let flags : Map[FlagKey, FeatureFlagState] = Map([])
  let active_issued_at : Map[FlagKey, Int64] = Map([])
  let consumed : Map[(FlagKey, AttestationId), Bool] = Map([])
  let warnings : Array[String] = []
  for ev in events {
    match ev {
      FlagRuleUpdated(key~, rule~, attestation_id~, updated_at_ms~) => {
        guard attestation_id is Some(att_id) else {
          warnings.push(
            "ignored unverified FlagRuleUpdated for '\{key.as_str()}': missing FeatureFlag attestation",
          )
          continue
        }
        if !verify_flag_attestation(attestations, statuses, att_id, key, rule) {
          warnings.push(
            "ignored unverified FlagRuleUpdated for '\{key.as_str()}': attestation '\{att_id.as_str()}' is missing, unverified, or not bound to exact rule digest",
          )
          continue
        }
        guard by_id.get(att_id) is Some(att) else { continue }
        let att_issued = att.body().issued_at_ms()
        if consumed.contains((key, att_id)) {
          let is_same_active = match flags.get(key) {
            Some(cur) => cur.attestation_id == Some(att_id) && cur.rule == rule
            None => false
          }
          if !is_same_active {
            warnings.push(
              "ignored replayed FlagRuleUpdated for '\{key.as_str()}': attestation '\{att_id.as_str()}' was already superseded",
            )
            continue
          }
        }
        if active_issued_at.get(key) is Some(prev_issued) &&
          att_issued < prev_issued {
          warnings.push(
            "ignored stale FlagRuleUpdated for '\{key.as_str()}': attestation '\{att_id.as_str()}' predates active authorization",
          )
          continue
        }
        consumed[(key, att_id)] = true
        active_issued_at[key] = att_issued
        flags[key] = { key, rule, attestation_id, updated_at_ms, }
      }
    }
  }
  { flags, ignored_warnings: ReadOnlyArray::from_array(warnings), }
}

///|
/// Checks whether `version` has a read-verified `Passed` verification record
/// for the exact `platform` in `release_projection`, OR an active verified
/// `FeatureFlag(flag_key=key, rule_digest=Some(flag_rule_digest(key, rule)))`
/// attestation explicitly bound to `version` and `rule`.
fn release_verified_for_flag(
  release_projection : ReleaseLedgerProjection,
  attestations : ReadOnlyArray[Attestation],
  att_statuses : Map[AttestationId, AttestationStatus],
  key : FlagKey,
  rule : FlagRule,
  version : @contracts.Version,
  platform : TargetPlatform,
) -> Bool {
  if release_projection.versions.get(version) is Some(rel) {
    let smoke_p = platform.smoke_platform()
    if rel.verifications.get(smoke_p) is Some(rec) && rec.outcome is Passed {
      return true
    }
  }
  // Or an active verified owner `flag:<key>:<rule_digest>` attestation explicitly targeting this version.
  for att in attestations {
    if verify_flag_attestation(attestations, att_statuses, att.id(), key, rule) {
      let version_matches = match att.body().target() {
        Release(version=v, ..) => v == version
        Commit(version=Some(v), ..) => v == version
        _ => false
      }
      if version_matches {
        return true
      }
    }
  }
  false
}

///|
/// Evaluates feature flag `key` with deterministic precedence (`FLAG-2`, P1-1, P1-4):
/// 1. Local override in `mission-control.local.toml` — honored ONLY when the
///    dynamically resolved effective channel is `NonProduction` OR
///    `allow_local_overrides == true`. Ignored by default on `Production`.
/// 2. Fail-closed compiled-in safe default (`Disabled`) when `store_health` is
///    `Unavailable`, `HistoryReplaced`, or `Corrupted`.
/// 3. Verified `flags/ledger` rule joined against read-verified `release/ledger`
///    and `attest/<YYYY>`.
/// 4. Compiled-in safe default (`Disabled`) when no verified rule exists.
pub fn evaluate_feature_flag(
  key~ : FlagKey,
  version~ : @contracts.Version,
  platform~ : TargetPlatform,
  release_projection~ : ReleaseLedgerProjection,
  flag_projection~ : FlagLedgerProjection,
  attestations~ : ReadOnlyArray[Attestation],
  store_health~ : StateStoreHealth = Healthy,
  local_overrides~ : Map[FlagKey, Bool] = Map([]),
  allow_local_overrides~ : Bool = false,
  fallback_channel~ : @contracts.Channel = @contracts.Channel::current(),
  now_ms~ : Int64,
  verify_proof~ : (Attestation) -> AttestationRejectionReason?,
) -> FlagEvaluation {
  let (effective_channel, effective_grade) = resolve_effective_channel(
    release_projection,
    version~,
    fallback=fallback_channel,
  )
  // 1. Local override precedence (NonProduction or explicit opt-in only).
  if local_overrides.get(key) is Some(override_val) {
    if effective_grade == @contracts.ChannelGrade::NonProduction ||
      allow_local_overrides {
      if override_val {
        return Enabled(
          key~,
          effective_channel~,
          effective_grade~,
          source="local-override",
        )
      } else {
        return Disabled(
          key~,
          effective_channel~,
          effective_grade~,
          reason="disabled by mission-control.local.toml override",
          source="local-override",
        )
      }
    }
  }
  // 2. Fail-closed offline / corruption / HistoryReplaced fallback.
  match store_health {
    Healthy => ()
    Unavailable(reason~) =>
      return Disabled(
        key~,
        effective_channel~,
        effective_grade~,
        reason="state store unavailable (fail-closed default): \{reason}",
        source="compiled-default",
      )
    HistoryReplaced =>
      return Disabled(
        key~,
        effective_channel~,
        effective_grade~,
        reason="state store history replaced (fail-closed default)",
        source="compiled-default",
      )
    Corrupted(detail~) =>
      return Disabled(
        key~,
        effective_channel~,
        effective_grade~,
        reason="state store corrupted (fail-closed default): \{detail}",
        source="compiled-default",
      )
  }
  // 3. Verified flags/ledger rule.
  guard flag_projection.flags.get(key) is Some(entry) else {
    return Disabled(
      key~,
      effective_channel~,
      effective_grade~,
      reason="no verified flag rule recorded (fail-closed default)",
      source="compiled-default",
    )
  }
  match entry.rule {
    Disabled(reason~) =>
      Disabled(
        key~,
        effective_channel~,
        effective_grade~,
        reason=reason.as_str(),
        source="flags-ledger-kill-switch",
      )
    EnabledForAll =>
      Enabled(key~, effective_channel~, effective_grade~, source="flags-ledger")
    Scoped(channels~, platforms~, min_version~, require_verified_release~) => {
      if !channels.iter().any(c => c == effective_channel) {
        return Disabled(
          key~,
          effective_channel~,
          effective_grade~,
          reason="effective channel '\{effective_channel.name()}' is not in scoped channels",
          source="flags-ledger",
        )
      }
      if platforms is Some(ps) && !ps.iter().any(p => p == platform) {
        return Disabled(
          key~,
          effective_channel~,
          effective_grade~,
          reason="platform \{@debug.to_string(platform)} is not in scoped platforms",
          source="flags-ledger",
        )
      }
      if min_version is Some(min_v) && version < min_v {
        return Disabled(
          key~,
          effective_channel~,
          effective_grade~,
          reason="version \{version.to_string()} is below min_version \{min_v.to_string()}",
          source="flags-ledger",
        )
      }
      if require_verified_release {
        let att_statuses = evaluate_attestation_log(
          attestations,
          now_ms~,
          verify_proof~,
        )
        if !release_verified_for_flag(
            release_projection,
            attestations,
            att_statuses,
            key,
            entry.rule,
            version,
            platform,
          ) {
          return Disabled(
            key~,
            effective_channel~,
            effective_grade~,
            reason="awaiting read-verified post-release smoke for \{version.to_string()} on \{@debug.to_string(platform)}",
            source="flags-ledger",
          )
        }
      }
      Enabled(key~, effective_channel~, effective_grade~, source="flags-ledger")
    }
  }
}

///|
pub fn FeatureFlagState::to_wire(
  self : FeatureFlagState,
) -> @app.WireFeatureFlagEntry {
  {
    key: @app.WireFlagKey(self.key.as_str()) catch {
      _ => abort("validated FlagKey")
    },
    rule: wire_flag_rule(self.rule),
    attestation_id: self.attestation_id.map(a => {
      @app.WireAttestationId(a.as_str()) catch {
        _ => abort("validated AttestationId")
      }
    }),
    updated_at_ms: @app.UnixMillis(self.updated_at_ms) catch {
      _ => @app.UnixMillis::zero()
    },
  }
}

///|
pub fn FlagEvaluation::to_wire(
  self : FlagEvaluation,
) -> @app.WireFlagEvaluation {
  match self {
    Enabled(key~, effective_channel~, effective_grade~, source~) =>
      Enabled(
        key=@app.WireFlagKey(key.as_str()) catch {
          _ => abort("validated FlagKey")
        },
        effective_channel~,
        effective_grade~,
        source~,
      )
    Disabled(key~, effective_channel~, effective_grade~, reason~, source~) =>
      Disabled(
        key=@app.WireFlagKey(key.as_str()) catch {
          _ => abort("validated FlagKey")
        },
        effective_channel~,
        effective_grade~,
        reason~,
        source~,
      )
  }
}

///|
pub extend TargetPlatform with Eq::{equal, not_equal}

///|
pub extend TargetPlatform with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend TargetPlatform with Hash::{hash, hash_combine}

///|
pub extend TargetPlatform with @debug.Debug::{to_repr}

///|
pub extend FlagRule with Eq::{equal, not_equal}

///|
pub extend FlagRule with @debug.Debug::{to_repr}

///|
pub extend FlagLedgerEvent with Eq::{equal, not_equal}

///|
pub extend FlagLedgerEvent with @debug.Debug::{to_repr}

///|
pub extend FeatureFlagState with Eq::{equal, not_equal}

///|
pub extend FeatureFlagState with @debug.Debug::{to_repr}

///|
pub extend FlagLedgerProjection with Eq::{equal, not_equal}

///|
pub extend FlagLedgerProjection with @debug.Debug::{to_repr}

///|
pub extend StateStoreHealth with Eq::{equal, not_equal}

///|
pub extend StateStoreHealth with @debug.Debug::{to_repr}

///|
pub extend FlagEvaluation with Eq::{equal, not_equal}

///|
pub extend FlagEvaluation with @debug.Debug::{to_repr}
