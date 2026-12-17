// Native implementation of `CiRunJobVerifier` querying `gh api` for live
// per-job verification of `CiRunJobRef` attestations.

///|
/// Native `CiRunJobVerifier` resolving `origin` via isolated `git` and
/// querying GitHub Actions run and per-job status via `gh api`.
pub struct NativeCiRunJobVerifier {}

///|
pub fn NativeCiRunJobVerifier::NativeCiRunJobVerifier() -> NativeCiRunJobVerifier {
  NativeCiRunJobVerifier::{ }
}

///|
/// Default online `CiRunJobVerifier` on native hosts.
pub fn default_ci_run_job_verifier() -> &CiRunJobVerifier {
  NativeCiRunJobVerifier()
}

///|

///|
/// Resolves `origin` remote URL via isolated `git` and extracts `owner/repo`.
async fn resolve_origin_github_repo_slug(
  repo_dir : @core.FolderPath,
  purpose : String,
) -> Result[String, (String, String)] noraise {
  let tmp = @fs.tmpdir(prefix="mc-gh-verify-") catch {
    err => return Err(("api", "tmpdir failed: \{@debug.to_string(err)}"))
  }
  defer (@async.protect_from_cancel(async fn() {
    @fs.rmdir(tmp, recursive=true) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let tmp_folder = @core.FolderPath(tmp, machine_platform()) catch {
    err => return Err(("api", @debug.to_string(err)))
  }
  let empty_cfg = tmp_folder.child("empty-gitconfig").to_string()
  let (remote_code, remote_out, remote_err) = @process.collect_output(
    "git",
    isolated_git_args(repo_dir, ["remote", "get-url", "origin"]),
    extra_env=clean_git_env(empty_cfg),
    no_console_window=true,
  ) catch {
    err =>
      return Err(
        (
          "unavailable",
          "git remote lookup unavailable for \{purpose}: \{@debug.to_string(err)}",
        ),
      )
  }
  if remote_code != 0 {
    let err_txt = data_text_lossy(remote_err).trim().to_owned()
    return Err(
      ("remote", "cannot resolve origin remote URL for \{purpose}: \{err_txt}"),
    )
  }
  let remote_url = data_text_lossy(remote_out).trim().to_owned()
  match @state_store.parse_github_repo_slug_from_remote_url(remote_url) {
    Some(slug) => Ok(slug)
    None =>
      Err(
        (
          "remote",
          "origin remote `\{remote_url}` is not a recognized github.com repository URL",
        ),
      )
  }
}

///|
pub impl CiRunJobVerifier for NativeCiRunJobVerifier with fn fetch_run_and_jobs(
  _self,
  repo_dir~ : @core.FolderPath,
  workflow_run_id~ : String,
) {
  if !@state_store.is_positive_numeric_id(workflow_run_id) {
    raise ApiFailed(detail="invalid workflow_run_id `\{workflow_run_id}`")
  }
  let repo_slug = match
    resolve_origin_github_repo_slug(repo_dir, "CiRunJobRef verification") {
    Ok(slug) => slug
    Err(("unavailable", detail)) => raise Unavailable(detail~)
    Err(("remote", detail)) => raise RemoteNotGitHub(detail~)
    Err((_, detail)) => raise ApiFailed(detail~)
  }
  let run_ep = "repos/\{repo_slug}/actions/runs/\{workflow_run_id}"
  let (run_code, run_out, run_err) = @process.collect_output(
    "gh",
    ["api", run_ep],
    no_console_window=true,
  ) catch {
    err =>
      raise Unavailable(
        detail="gh CLI unavailable for CiRunJobRef verification: \{@debug.to_string(err)}",
      )
  }
  if run_code != 0 {
    let detail = data_text_lossy(run_err).trim().to_owned()
    raise ApiFailed(detail="gh api \{run_ep} failed: \{detail}")
  }
  let jobs_ep = "repos/\{repo_slug}/actions/runs/\{workflow_run_id}/jobs?per_page=100"
  let (jobs_code, jobs_out, jobs_err) = @process.collect_output(
    "gh",
    ["api", jobs_ep],
    no_console_window=true,
  ) catch {
    err =>
      raise Unavailable(
        detail="gh CLI unavailable for CiRunJobRef jobs lookup: \{@debug.to_string(err)}",
      )
  }
  if jobs_code != 0 {
    let detail = data_text_lossy(jobs_err).trim().to_owned()
    raise ApiFailed(detail="gh api \{jobs_ep} failed: \{detail}")
  }
  (data_text_lossy(run_out), data_text_lossy(jobs_out), Some(repo_slug))
}

///|
/// Native `ActorAuthorityVerifier` resolving `origin` via isolated `git` and
/// querying live GitHub collaborator permission via `gh api`.
pub struct NativeActorAuthorityVerifier {}

///|
pub fn NativeActorAuthorityVerifier::NativeActorAuthorityVerifier() -> NativeActorAuthorityVerifier {
  NativeActorAuthorityVerifier::{ }
}

///|
/// Default live `ActorAuthorityVerifier` on native hosts.
pub fn default_actor_authority_verifier() -> &ActorAuthorityVerifier {
  NativeActorAuthorityVerifier()
}

///|
pub impl ActorAuthorityVerifier for NativeActorAuthorityVerifier with fn fetch_collaborator_permission(
  _self,
  repo_dir~ : @core.FolderPath,
  github_login~ : String,
) {
  let clean_login = github_login.trim().to_lower().to_owned()
  if !@state_store.is_valid_github_login(clean_login) {
    raise ApiFailed(detail="invalid GitHub login `\{github_login}`")
  }
  let repo_slug = match
    resolve_origin_github_repo_slug(repo_dir, "actor authority verification") {
    Ok(slug) => slug
    Err(("unavailable", detail)) => raise Unavailable(detail~)
    Err(("remote", detail)) => raise RemoteNotGitHub(detail~)
    Err((_, detail)) => raise ApiFailed(detail~)
  }
  let perm_ep = "repos/\{repo_slug}/collaborators/\{clean_login}/permission"
  let (perm_code, perm_out, perm_err) = @process.collect_output(
    "gh",
    ["api", perm_ep],
    no_console_window=true,
  ) catch {
    err =>
      raise Unavailable(
        detail="gh CLI unavailable for live actor authority verification: \{@debug.to_string(err)}",
      )
  }
  if perm_code != 0 {
    let detail = data_text_lossy(perm_err).trim().to_owned()
    raise ApiFailed(detail="gh api \{perm_ep} failed: \{detail}")
  }
  data_text_lossy(perm_out)
}
