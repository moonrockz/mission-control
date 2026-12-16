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
    | "Smoke (linux-arm64)"
    | "Smoke desktop app (linux-x64)" => Some(Linux)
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
  guard att.signature()
    is CiRunJobRef(
      workflow_run_id~,
      job_id~,
      job_name~,
      workflow_ref~,
      expected_platform~,
    ) else {
    return Some(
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
    return Some(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="invalid workflow_run_id `\{run_id_str}`",
      ),
    )
  }
  if !is_positive_numeric_id(job_id_str) {
    return Some(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="invalid job_id `\{job_id_str}`",
      ),
    )
  }
  let expected_commit_sha = match att.body().target() {
    Commit(commit_sha~, ..) => commit_sha.as_str()
    Release(commit_sha~, ..) => commit_sha.as_str()
    Artifact(..) =>
      return Some(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="CiRunJobRef requires a Commit or Release target bound to a commit SHA",
        ),
      )
  }
  let scope_platform = match att.body().scope() {
    SmokePlatform(platform~) => platform
    _ =>
      return Some(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="CiRunJobRef is valid only for SmokePlatform attestations",
        ),
      )
  }
  if scope_platform != expected_platform {
    return Some(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="CiRunJobRef expected_platform does not match attestation scope platform",
      ),
    )
  }
  let run_json = @json.parse(run_json_text) catch {
    _ =>
      return Some(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions run JSON is invalid",
        ),
      )
  }
  guard run_json is Object(run_obj) else {
    return Some(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="GitHub Actions run JSON must be an object",
      ),
    )
  }
  match json_numeric_id_string(run_obj, "id") {
    Some(actual_run_id) =>
      if actual_run_id != run_id_str {
        return Some(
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
      return Some(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions run JSON missing head_sha",
        ),
      )
  }
  if head_sha != expected_commit_sha {
    return Some(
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
          return Some(
            CiJobNotSucceeded(
              job_name=job_name_str,
              detail="run originated from `\{actual_repo}`, expected `\{want_repo}`",
            ),
          )
        }
      None =>
        return Some(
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
      return Some(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions run JSON missing workflow path",
        ),
      )
  }
  if wf_path != wf_ref_str {
    return Some(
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
    return Some(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="workflow path `\{wf_path}` is not an allowed verification workflow",
      ),
    )
  }
  let jobs_json = @json.parse(jobs_json_text) catch {
    _ =>
      return Some(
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
      return Some(
        CiJobNotSucceeded(
          job_name=job_name_str,
          detail="GitHub Actions jobs JSON missing jobs array",
        ),
      )
  }
  if trusted_ci_job_platform(job_name_str) != Some(expected_platform) {
    return Some(
      CiJobNotSucceeded(
        job_name=job_name_str,
        detail="job name `\{job_name_str}` does not match exact trusted job for platform \{@debug.to_string(expected_platform)}",
      ),
    )
  }
  for item in jobs_arr {
    guard item is Object(job) else { continue }
    let actual_jid = json_numeric_id_string(job, "id").unwrap_or("")
    if actual_jid != job_id_str {
      continue
    }
    let name = match job.get("name") {
      Some(String(s)) => s
      _ => ""
    }
    if name != job_name_str {
      return Some(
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
          return Some(
            CiJobNotSucceeded(
              job_name=job_name_str,
              detail="job `\{job_name_str}` status=`\{status}` conclusion=`\{conclusion}` (expected completed/success)",
            ),
          )
        }
      Failed =>
        if status != "completed" || conclusion == "" || conclusion == "success" {
          return Some(
            CiJobNotSucceeded(
              job_name=job_name_str,
              detail="failed-smoke attestation requires completed non-success job, got status=`\{status}` conclusion=`\{conclusion}`",
            ),
          )
        }
      Waived | Approved | Revoked(..) => return Some(DispositionMismatch)
    }
    return None
  }
  Some(
    CiJobNotSucceeded(
      job_name=job_name_str,
      detail="job id `\{job_id_str}` (`\{job_name_str}`) not found in workflow run `\{run_id_str}`",
    ),
  )
}
