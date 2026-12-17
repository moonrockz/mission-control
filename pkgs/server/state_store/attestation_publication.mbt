// Pure four-target attestation publication planner (`ATT-1`, `STORE-2`):
// - Deterministic UTC year extraction (`attest/<YYYY>`)
// - PrivatePath scrubbing and idempotent exclusion of already-published records
// - SHA-256 `selection_digest` binding preview to confirm
// - Deterministic `eventing-git` batch construction and stream decoding

///|
/// Pure UTC calendar year extracted from Unix epoch milliseconds using Howard
/// Hinnant's civil-from-days algorithm (zero ambient clock, 4-target identical).
pub fn utc_year_from_unix_ms(unix_ms : Int64) -> Int32 {
  let ms_per_day = 86400000L
  let days = if unix_ms >= 0L {
    unix_ms / ms_per_day
  } else {
    (unix_ms - ms_per_day + 1L) / ms_per_day
  }
  let z = days + 719468L
  let era = if z >= 0L { z / 146097L } else { (z - 146096L) / 146097L }
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let year = if m <= 2L { y + 1L } else { y }
  year.to_int()
}

///|
/// Deterministic `attest/<YYYY>` stream identifier for an attestation.
pub fn attestation_stream_id(
  att : Attestation,
) -> StateStreamId raise StateStoreError {
  let year = utc_year_from_unix_ms(att.body().issued_at_ms())
  StateStreamId::attest_year(year)
}

///|
/// Why a local attestation was excluded from a publication preview.
#derive(Eq, Debug)
pub(all) enum AttestationPublishExclusionReason {
  PrivatePath(field~ : String, detail~ : String)
  AlreadyPublished
  UnsignedDraft
}

///|
/// One attestation excluded from a publication preview.
#derive(Eq, Debug)
pub(all) struct AttestationPublishExclusion {
  id : AttestationId
  reason : AttestationPublishExclusionReason
}

///|
/// Digest-bound preview of attestations ready to publish to `attest/<YYYY>` on
/// the consolidated state store branch.
#derive(Eq, Debug)
pub(all) struct AttestationPublishPreview {
  branch : String
  eligible : ReadOnlyArray[Attestation]
  excluded : ReadOnlyArray[AttestationPublishExclusion]
  target_streams : ReadOnlyArray[StateStreamId]
  selection_digest : Sha256Digest
}

///|
/// Computes the deterministic SHA-256 confirmation digest binding an
/// attestation publication preview to its exact branch, eligible IDs/digests,
/// and observed stream versions.
pub fn compute_attestation_selection_digest(
  branch : String,
  eligible : ReadOnlyArray[Attestation],
  observed_stream_versions : Map[String, Int64],
) -> Sha256Digest raise AttestationError {
  let items : Array[Json] = []
  for att in eligible {
    items.push(
      Json::object({
        "canonical_digest": Json::string(att.canonical_digest().as_str()),
        "id": Json::string(att.id().as_str()),
      }),
    )
  }
  let obs_obj : Map[String, Json] = Map([])
  for k, v in observed_stream_versions {
    obs_obj[k] = Json::string(v.to_string())
  }
  let payload = Json::object({
    "branch": Json::string(branch),
    "eligible": Json::array(items),
    "observed_streams": Json::object(obs_obj),
  })
  let canonical = canonical_json_stringify(payload) catch {
    err => raise CanonicalSerializationFailed(detail=err.message())
  }
  Sha256Digest::of_bytes(@utf8.encode("mc-attest-publish-v1\n" + canonical))
}

///|
/// Plans a digest-bound publication preview from local attestations against
/// already-published attestation IDs, excluding any record with host-local
/// `PrivatePath` references, `Unsigned` drafts (unless `allow_unsigned=true`),
/// or IDs already present in the published journal.
pub fn plan_attestation_publication(
  branch~ : String,
  local_attestations~ : ReadOnlyArray[Attestation],
  published_ids~ : Map[AttestationId, Sha256Digest],
  observed_stream_versions~ : Map[String, Int64],
  selected_ids~ : ReadOnlyArray[AttestationId]? = None,
  allow_unsigned~ : Bool = false,
) -> AttestationPublishPreview raise AttestationError {
  let selected_set : Map[AttestationId, Bool] = Map([])
  let filter_active = match selected_ids {
    Some(ids) => {
      for id in ids {
        selected_set[id] = true
      }
      true
    }
    None => false
  }
  let eligible_arr : Array[Attestation] = []
  let excluded_arr : Array[AttestationPublishExclusion] = []
  let stream_set : Map[String, StateStreamId] = Map([])
  for att in local_attestations {
    if filter_active && !selected_set.contains(att.id()) {
      continue
    }
    if published_ids.contains(att.id()) {
      excluded_arr.push({ id: att.id(), reason: AlreadyPublished, })
      continue
    }
    let violations = private_path_violations(att)
    if violations.length() > 0 {
      let first = violations[0]
      excluded_arr.push({
        id: att.id(),
        reason: PrivatePath(field=first.field, detail=first.reason),
      })
      continue
    }
    if !allow_unsigned && att.signature() is Unsigned {
      excluded_arr.push({ id: att.id(), reason: UnsignedDraft, })
      continue
    }
    let stream = attestation_stream_id(att) catch {
      err => raise CanonicalSerializationFailed(detail=err.message())
    }
    stream_set[stream.as_str()] = stream
    eligible_arr.push(att)
  }
  eligible_arr.sort_by(fn(a, b) {
    let t = a.body().issued_at_ms().compare(b.body().issued_at_ms())
    if t != 0 {
      t
    } else {
      a.id().compare(b.id())
    }
  })
  let stream_keys : Array[String] = []
  for k, _ in stream_set {
    stream_keys.push(k)
  }
  stream_keys.sort_by(compare_utf16_code_units)
  let target_streams : Array[StateStreamId] = []
  for k in stream_keys {
    if stream_set.get(k) is Some(s) {
      target_streams.push(s)
    }
  }
  let eligible = ReadOnlyArray::from_array(eligible_arr)
  let selection_digest = compute_attestation_selection_digest(
    branch, eligible, observed_stream_versions,
  )
  {
    branch,
    eligible,
    excluded: ReadOnlyArray::from_array(excluded_arr),
    target_streams: ReadOnlyArray::from_array(target_streams),
    selection_digest,
  }
}

///|
/// Event type tag used inside `attest/<YYYY>` journal streams.
pub let attestation_journal_event_type : String = "mission-control.attestation.recorded.v1"

///|
pub extend AttestationPublishExclusionReason with Eq::{equal, not_equal}

///|
pub extend AttestationPublishExclusionReason with @debug.Debug::{to_repr}

///|
pub extend AttestationPublishExclusion with Eq::{equal, not_equal}

///|
pub extend AttestationPublishExclusion with @debug.Debug::{to_repr}

///|
pub extend AttestationPublishPreview with Eq::{equal, not_equal}

///|
pub extend AttestationPublishPreview with @debug.Debug::{to_repr}
