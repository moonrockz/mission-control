// Pure GitHub Actions `CiRunJobRef` verification logic (all 4 targets).
//
// Validates fetched GitHub Actions run + jobs JSON payloads against an
// `Attestation`'s target commit SHA, repository origin (anti-fork), trusted
// workflow path, per-job ID and name, `completed`/`success` conclusion, and
// platform token match (`specs/app/attestations/spec.md`, `ATT-3`, `SEC-1`).

///|
/// Default trusted GitHub Actions workflow paths permitted to produce
/// `CiRunJobRef` post-release verification attestations.
pub let default_ci_verification_workflows : ReadOnlyArray[String] = [
  ".github/workflows/post-release-verify.yml", ".github/workflows/release.yml",
]

///|
/// Parses a GitHub `owner/repo` slug from a Git `origin` remote URL
/// (`https://github.com/owner/repo(.git)`, `git@github.com:owner/repo(.git)`,
/// or `ssh://git@github.com/owner/repo(.git)`).
pub fn parse_github_repo_slug_from_remote_url(url : String) -> String? {
  let trimmed = url.trim().to_owned()
  if trimmed.length() == 0 {
    return None
  }
  let tail : String? = if trimmed.has_prefix("https://github.com/") {
    Some(trimmed[19:].to_owned())
  } else if trimmed.has_prefix("http://github.com/") {
    Some(trimmed[18:].to_owned())
  } else if trimmed.has_prefix("git@github.com:") {
    Some(trimmed[15:].to_owned())
  } else if trimmed.has_prefix("ssh://git@github.com/") {
    Some(trimmed[21:].to_owned())
  } else {
    None
  }
  guard tail is Some(raw) else { return None }
  let cleaned = if raw.has_suffix(".git") {
    raw[:raw.length() - 4].to_owned()
  } else if raw.has_suffix("/") {
    raw[:raw.length() - 1].to_owned()
  } else {
    raw
  }
  let parts : Array[String] = []
  for seg in cleaned.split("/") {
    let s = seg.trim().to_owned()
    if s.length() > 0 {
      parts.push(s)
    }
  }
  if parts.length() != 2 {
    return None
  }
  for part in parts {
    for ch in part {
      let ok = (ch >= 'a' && ch <= 'z') ||
        (ch >= 'A' && ch <= 'Z') ||
        (ch >= '0' && ch <= '9') ||
        ch == '-' ||
        ch == '_' ||
        ch == '.'
      if !ok {
        return None
      }
    }
  }
  Some("\{parts[0]}/\{parts[1]}")
}

///|
/// Returns true when `raw` is a positive ASCII integer string (1..=20 digits, no leading zero).
pub fn is_positive_numeric_id(raw : String) -> Bool {
  let len = raw.length()
  if len == 0 || len > 20 {
    return false
  }
  for i, ch in raw {
    if ch < '0' || ch > '9' {
      return false
    }
    if i == 0 && ch == '0' {
      return false
    }
  }
  true
}

///|
/// Default trusted GitHub Actions workflow path permitted to produce
/// `CiRunJobRef` initial release channel publication attestations.
pub let channel_publish_workflow_path : String = ".github/workflows/release.yml"

///|
/// Expected exact GitHub Actions `release` job display name in `release.yml`
/// that authenticates an initial `ChannelReleasePublished` record for
/// `(version, channel, artifact_digest)`.
pub fn expected_channel_publish_job_name(
  version : @contracts.Version,
  channel : @contracts.Channel,
  artifact_digest : Sha256Digest,
) -> String {
  let raw = artifact_digest.as_str()
  let hex_prefix = if raw.has_prefix("sha256:") && raw.length() >= 31 {
    raw[7:31].to_owned()
  } else {
    raw
  }
  "GitHub release (v\{version.to_string()}, \{channel.name()}, \{hex_prefix})"
}

///|
/// Maps exact trusted workflow job display names from `post-release-verify.yml`
/// and `release.yml` to their exact `SmokePlatform` (preventing sibling
/// architecture jobs such as `Smoke (windows-arm64)` from matching `Windows`).
pub fn trusted_ci_job_platform(job_name : String) -> SmokePlatform? {
  match job_name {
    "Verify macOS (darwin-arm64)" => Some(Macos)
    "Smoke (darwin-x64)" => Some(DarwinX64)
    "Verify Windows (windows-x64)" => Some(Windows)
    "Smoke (windows-arm64)" => Some(WindowsArm64)
    "Smoke (linux-x64)"
    | "Smoke (linux-x64-musl)"
    | "Smoke desktop app (linux-x64)" => Some(Linux)
    "Smoke (linux-arm64)" => Some(LinuxArm64)
    _ => None
  }
}

///|
fn json_numeric_id_string(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int64().to_string())
    Some(String(s)) => Some(s.trim().to_owned())
    _ => None
  }
}

///|
fn extract_run_repo_full_name(run_obj : Map[String, Json]) -> String? {
  match run_obj.get("head_repository") {
    Some(Object(head_repo)) =>
      match head_repo.get("full_name") {
        Some(String(s)) => return Some(s)
        _ => ()
      }
    _ => ()
  }
  match run_obj.get("repository") {
    Some(Object(repo)) =>
      match repo.get("full_name") {
        Some(String(s)) => Some(s)
        _ => None
      }
    _ => None
  }
}

///|
fn is_leap_year(year : Int64) -> Bool {
  (year % 4L == 0L && year % 100L != 0L) || year % 400L == 0L
}

///|
fn days_in_month(year : Int64, month : Int64) -> Int64 {
  match month {
    1L | 3L | 5L | 7L | 8L | 10L | 12L => 31L
    4L | 6L | 9L | 11L => 30L
    2L => if is_leap_year(year) { 29L } else { 28L }
    _ => 0L
  }
}

///|
fn days_from_civil(year : Int64, month : Int64, day : Int64) -> Int64 {
  let y = if month <= 2L { year - 1L } else { year }
  let era = (if y >= 0L { y } else { y - 399L }) / 400L
  let yoe = y - era * 400L
  let m_adj = month + (if month > 2L { -3L } else { 9L })
  let doy = (153L * m_adj + 2L) / 5L + day - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
fn parse_ascii_digits_range(s : String, start : Int32, len : Int32) -> Int64? {
  if start < 0 || len <= 0 || start + len > s.length() {
    return None
  }
  let mut acc = 0L
  for i in start..<(start + len) {
    let cu = s.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return None
    }
    acc = acc * 10L + (cu - 48).to_int64()
  }
  Some(acc)
}

///|
/// Parses an RFC 3339 / ISO-8601 UTC timestamp (such as GitHub Actions
/// `completed_at`: `"2026-04-12T10:15:30Z"`, optional fractional seconds, or
/// `±HH:MM` offset) into Unix epoch milliseconds. Returns `None` on any
/// malformed timestamp.
pub fn parse_iso8601_utc_millis(raw : String) -> Int64? {
  let s = raw.trim().to_owned()
  if s.length() < 20 {
    return None
  }
  // YYYY-MM-DDTHH:MM:SS...
  if s.code_unit_at(4) != 45 ||
    s.code_unit_at(7) != 45 ||
    (s.code_unit_at(10) != 84 && s.code_unit_at(10) != 116) ||
    s.code_unit_at(13) != 58 ||
    s.code_unit_at(16) != 58 {
    return None
  }
  guard parse_ascii_digits_range(s, 0, 4) is Some(year) && year >= 1970L else {
    return None
  }
  guard parse_ascii_digits_range(s, 5, 2) is Some(month) &&
    month >= 1L &&
    month <= 12L else {
    return None
  }
  guard parse_ascii_digits_range(s, 8, 2) is Some(day) &&
    day >= 1L &&
    day <= days_in_month(year, month) else {
    return None
  }
  guard parse_ascii_digits_range(s, 11, 2) is Some(hour) && hour <= 23L else {
    return None
  }
  guard parse_ascii_digits_range(s, 14, 2) is Some(minute) && minute <= 59L else {
    return None
  }
  guard parse_ascii_digits_range(s, 17, 2) is Some(second) && second <= 59L else {
    return None
  }
  let mut idx = 19
  let mut millis = 0L
  if idx < s.length() && s.code_unit_at(idx) == 46 {
    idx += 1
    let frac_start = idx
    let mut scale = 100L
    while idx < s.length() {
      let cu = s.code_unit_at(idx).to_int()
      if cu < 48 || cu > 57 {
        break
      }
      if scale > 0L {
        millis += (cu - 48).to_int64() * scale
        scale /= 10L
      }
      idx += 1
    }
    if idx == frac_start {
      return None
    }
  }
  let offset_ms : Int64 = if idx == s.length() - 1 &&
    (s.code_unit_at(idx) == 90 || s.code_unit_at(idx) == 122) {
    0L
  } else if idx + 6 == s.length() &&
    (s.code_unit_at(idx) == 43 || s.code_unit_at(idx) == 45) &&
    s.code_unit_at(idx + 3) == 58 {
    let sign = if s.code_unit_at(idx) == 43 { 1L } else { -1L }
    guard parse_ascii_digits_range(s, idx + 1, 2) is Some(oh) && oh <= 23L else {
      return None
    }
    guard parse_ascii_digits_range(s, idx + 4, 2) is Some(om) && om <= 59L else {
      return None
    }
    sign * (oh * 3_600_000L + om * 60_000L)
  } else {
    return None
  }
  let days = days_from_civil(year, month, day)
  let total_ms = days * 86_400_000L +
    hour * 3_600_000L +
    minute * 60_000L +
    second * 1_000L +
    millis -
    offset_ms
  if total_ms < 0L {
    None
  } else {
    Some(total_ms)
  }
}

///|
/// Purely verifies a `CiRunJobRef` attestation against GitHub Actions run and
/// jobs JSON responses and returns the authenticated job completion timestamp
/// (`completed_at` in Unix epoch milliseconds) on success, or
/// `Err(CiJobNotSucceeded(..))` (fail closed) on any mismatch or malformed JSON.
pub fn verify_ci_run_job_response_with_timestamp(
  run_json_text : String,
  jobs_json_text : String,
  att~ : Attestation,
  expected_repo~ : String?,
  allowed_workflows~ : ReadOnlyArray[String] = default_ci_verification_workflows,
) -> Result[Int64, AttestationRejectionReason] {
  guard att.signature()
    is CiRunJobRef(
      workflow_run_id~,
      job_id~,
      job_name~,
      workflow_ref~,
      expected_platform~,
    ) else {
    return Err(
      SignatureVerificationFailed(
        detail="expected CiRunJobRef signature for CI job verification",
      ),
    )
  }
  let run_id_str = workflow_run_id.as_str()
  let job_id_str = job_id.as_str()
  let job_name_str = job_name.as_str()
  let wf_ref_str = workflow_ref.as_str()
  if !is_positive_numeric_id(run_id_str) {
    return Err(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="invalid workflow_run_id `\{run_id_str}`",
      ),
    )
  }
  if !is_positive_numeric_id(job_id_str) {
    return Err(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="invalid job_id `\{job_id_str}`",
      ),
    )
  }
  let (expected_commit_sha, is_channel_publish, expected_publish_job_name) : (
    String,
    Bool,
    String?,
  ) = match att.body().scope() {
    SmokePlatform(platform~) => {
      if platform != expected_platform {
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="CiRunJobRef expected_platform does not match attestation scope platform",
          ),
        )
      }
      let sha = match att.body().target() {
        Commit(commit_sha~, ..) => commit_sha.as_str()
        Release(commit_sha~, ..) => commit_sha.as_str()
        Artifact(..) =>
          return Err(
            CiJobNotSucceeded(
              job_name=job_name_str,
              detail="CiRunJobRef requires a Commit or Release target bound to a commit SHA",
            ),
          )
      }
      (sha, false, None)
    }
    ChannelPublish(channel~) => {
      if expected_platform != Linux {
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="ChannelPublish CiRunJobRef requires Linux expected_platform",
          ),
        )
      }
      guard att.body().target()
        is Release(version~, commit_sha~, artifact_digest~) else {
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="ChannelPublish CiRunJobRef requires a Release target bound to version, commit_sha, and artifact_digest",
          ),
        )
      }
      let want_job = expected_channel_publish_job_name(
        version, channel, artifact_digest,
      )
      (commit_sha.as_str(), true, Some(want_job))
    }
    _ =>
      return Err(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="CiRunJobRef is valid only for SmokePlatform or ChannelPublish attestations",
        ),
      )
  }
  let run_json = @json.parse(run_json_text) catch {
    _ =>
      return Err(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions run JSON is invalid",
        ),
      )
  }
  guard run_json is Object(run_obj) else {
    return Err(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="GitHub Actions run JSON must be an object",
      ),
    )
  }
  match json_numeric_id_string(run_obj, "id") {
    Some(actual_run_id) =>
      if actual_run_id != run_id_str {
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="run id `\{actual_run_id}` does not match attested workflow_run_id `\{run_id_str}`",
          ),
        )
      }
    None => ()
  }
  let head_sha = match run_obj.get("head_sha") {
    Some(String(s)) => s
    _ =>
      return Err(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions run JSON missing head_sha",
        ),
      )
  }
  if head_sha != expected_commit_sha {
    return Err(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="run head_sha `\{head_sha}` does not match expected commit `\{expected_commit_sha}`",
      ),
    )
  }
  if expected_repo is Some(want_repo) {
    match extract_run_repo_full_name(run_obj) {
      Some(actual_repo) =>
        if actual_repo.to_lower() != want_repo.to_lower() {
          return Err(
            CiJobNotSucceeded(
              job_name=job_name_str,
              detail="run originated from `\{actual_repo}`, expected `\{want_repo}`",
            ),
          )
        }
      None =>
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="run JSON missing repository full_name to confirm non-fork origin",
          ),
        )
    }
  }
  let wf_path = match run_obj.get("path") {
    Some(String(s)) => s
    _ =>
      return Err(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions run JSON missing workflow path",
        ),
      )
  }
  if wf_path != wf_ref_str {
    return Err(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="run workflow path `\{wf_path}` does not match attested workflow_ref `\{wf_ref_str}`",
      ),
    )
  }
  let mut wf_allowed = false
  for allowed in allowed_workflows {
    if allowed == wf_path {
      wf_allowed = true
      break
    }
  }
  if !wf_allowed {
    return Err(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="workflow path `\{wf_path}` is not an allowed verification workflow",
      ),
    )
  }
  if is_channel_publish && wf_path != channel_publish_workflow_path {
    return Err(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="ChannelPublish CiRunJobRef requires workflow `\{channel_publish_workflow_path}`, got `\{wf_path}`",
      ),
    )
  }
  let jobs_json = @json.parse(jobs_json_text) catch {
    _ =>
      return Err(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions jobs JSON is invalid",
        ),
      )
  }
  let jobs_arr = match jobs_json {
    { "jobs": Array(arr), .. } => arr
    Array(arr) => arr
    _ =>
      return Err(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions jobs JSON missing jobs array",
        ),
      )
  }
  match expected_publish_job_name {
    Some(want_job_name) =>
      if job_name_str != want_job_name {
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="job name `\{job_name_str}` does not match expected ChannelPublish job `\{want_job_name}`",
          ),
        )
      }
    None =>
      if trusted_ci_job_platform(job_name_str) != Some(expected_platform) {
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="job name `\{job_name_str}` does not match exact trusted job for platform \{@debug.to_string(expected_platform)}",
          ),
        )
      }
  }
  for item in jobs_arr {
    guard item is Object(job) else { continue }
    let actual_jid = json_numeric_id_string(job, "id").unwrap_or("")
    if actual_jid != job_id_str {
      continue
    }
    match json_numeric_id_string(job, "run_id") {
      Some(job_run_id) if job_run_id != run_id_str =>
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="job `\{job_id_str}` belongs to run `\{job_run_id}`, expected `\{run_id_str}`",
          ),
        )
      _ => ()
    }
    let name = match job.get("name") {
      Some(String(s)) => s
      _ => ""
    }
    if name != job_name_str {
      return Err(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="job `\{job_id_str}` has name `\{name}`, expected `\{job_name_str}`",
        ),
      )
    }
    let status = match job.get("status") {
      Some(String(s)) => s
      _ => ""
    }
    let conclusion = match job.get("conclusion") {
      Some(String(s)) => s
      _ => ""
    }
    match att.body().disposition() {
      Verified =>
        if status != "completed" || conclusion != "success" {
          return Err(
            CiJobNotSucceeded(
              job_name=job_name_str,
              detail="job `\{job_name_str}` status=`\{status}` conclusion=`\{conclusion}` (expected completed/success)",
            ),
          )
        }
      Failed =>
        if is_channel_publish {
          return Err(DispositionMismatch)
        } else if status != "completed" ||
          conclusion == "" ||
          conclusion == "success" {
          return Err(
            CiJobNotSucceeded(
              job_name=job_name_str,
              detail="failed-smoke attestation requires completed non-success job, got status=`\{status}` conclusion=`\{conclusion}`",
            ),
          )
        }
      Waived | Approved | Revoked(..) => return Err(DispositionMismatch)
    }
    let completed_at_ms = match job.get("completed_at") {
      Some(String(ts_str)) =>
        match parse_iso8601_utc_millis(ts_str) {
          Some(ms) => ms
          None =>
            return Err(
              CiJobNotSucceeded(
                job_name=job_name_str,
                detail="job `\{job_id_str}` has invalid completed_at timestamp `\{ts_str}`",
              ),
            )
        }
      _ =>
        return Err(
          CiJobNotSucceeded(
            job_name=job_name_str,
            detail="job `\{job_id_str}` missing authenticated completed_at timestamp",
          ),
        )
    }
    return Ok(completed_at_ms)
  }
  Err(
    CiJobNotSucceeded(
      job_name=job_name_str,
      detail="job id `\{job_id_str}` (`\{job_name_str}`) not found in workflow run `\{run_id_str}`",
    ),
  )
}

///|
/// Purely verifies a `CiRunJobRef` attestation against GitHub Actions run and
/// jobs JSON responses. Returns `None` when the evidence is valid, or
/// `Some(CiJobNotSucceeded(..))` (fail closed) on any mismatch or malformed JSON.
pub fn verify_ci_run_job_response(
  run_json_text : String,
  jobs_json_text : String,
  att~ : Attestation,
  expected_repo~ : String?,
  allowed_workflows~ : ReadOnlyArray[String] = default_ci_verification_workflows,
) -> AttestationRejectionReason? {
  match
    verify_ci_run_job_response_with_timestamp(
      run_json_text,
      jobs_json_text,
      att~,
      expected_repo~,
      allowed_workflows~,
    ) {
    Ok(_) => None
    Err(reason) => Some(reason)
  }
}

///|
/// Validates a lowercase GitHub username (`1..=39` ASCII `[a-z0-9-]`, no
/// leading/trailing hyphen, no consecutive hyphens) to prevent URL path
/// injection when querying collaborator permissions.
pub fn is_valid_github_login(login : String) -> Bool {
  let len = login.length()
  if len == 0 || len > 39 {
    return false
  }
  let mut prev_hyphen = false
  for i, ch in login {
    let is_alnum = (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')
    if is_alnum {
      prev_hyphen = false
    } else if ch == '-' {
      if i == 0 || i == len - 1 || prev_hyphen {
        return false
      }
      prev_hyphen = true
    } else {
      return false
    }
  }
  true
}

///|
/// Extracts the validated lowercase GitHub username from a normalized
/// `ActorIdentity` (`github:<login>`). Returns `None` for non-GitHub providers
/// or invalid logins.
pub fn github_login_from_actor(actor : ActorIdentity) -> String? {
  let raw = actor.as_str()
  if !raw.has_prefix("github:") {
    return None
  }
  let login = raw[7:].to_owned()
  if is_valid_github_login(login) {
    Some(login)
  } else {
    None
  }
}

///|
/// Purely verifies a GitHub `/repos/{owner}/{repo}/collaborators/{login}/permission`
/// JSON response against an SSH-backed attestation's actor and claimed
/// `AuthorityRole`. Fails closed on invalid JSON, non-GitHub principals,
/// non-admin roles (`CiVerifier`), mismatched `user.login`, or any permission
/// other than live `"admin"`.
pub fn verify_github_actor_authority_response(
  permission_json_text : String,
  actor~ : ActorIdentity,
  claimed_role~ : AuthorityRole,
) -> AttestationRejectionReason? {
  guard github_login_from_actor(actor) is Some(expected_login) else {
    return Some(
      SignatureVerificationFailed(
        detail="live authority verification requires a valid github:<login> principal, got `\{actor.as_str()}`",
      ),
    )
  }
  match claimed_role {
    RepoAdmin | ReleaseManager | SecurityOfficer => ()
    CiVerifier =>
      return Some(AuthorityInsufficient(required=RepoAdmin, actual=CiVerifier))
  }
  let parsed = @json.parse(permission_json_text) catch {
    _ =>
      return Some(
        SignatureVerificationFailed(
          detail="GitHub collaborator permission JSON is invalid",
        ),
      )
  }
  guard parsed is Object(obj) else {
    return Some(
      SignatureVerificationFailed(
        detail="GitHub collaborator permission JSON must be an object",
      ),
    )
  }
  match obj.get("user") {
    Some(Object(user_obj)) =>
      match user_obj.get("login") {
        Some(String(actual_login)) => {
          let norm = actual_login.trim().to_lower().to_owned()
          if norm != expected_login {
            return Some(
              PrincipalMismatch(
                actor=actor.as_str(),
                principal="github:\{norm}",
              ),
            )
          }
        }
        _ => ()
      }
    _ => ()
  }
  let perm = match obj.get("permission") {
    Some(String(p)) => p.trim().to_lower().to_owned()
    _ =>
      return Some(
        SignatureVerificationFailed(
          detail="GitHub collaborator permission JSON missing `permission` string",
        ),
      )
  }
  if perm == "admin" {
    None
  } else {
    Some(UntrustedSigner(principal=actor.as_str()))
  }
}
