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
pub impl CiRunJobVerifier for NativeCiRunJobVerifier with fn fetch_run_and_jobs(
  _self,
  repo_dir~ : @core.FolderPath,
  workflow_run_id~ : String,
) {
  if !@state_store.is_positive_numeric_id(workflow_run_id) {
    raise ApiFailed(detail="invalid workflow_run_id `\{workflow_run_id}`")
  }
  let tmp = @fs.tmpdir(prefix="mc-ci-verify-") catch {
    err => raise ApiFailed(detail="tmpdir failed: \{@debug.to_string(err)}")
  }
  defer (@async.protect_from_cancel(async fn() {
    @fs.rmdir(tmp, recursive=true) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let tmp_folder = @core.FolderPath(tmp, machine_platform()) catch {
    err => raise ApiFailed(detail=@debug.to_string(err))
  }
  let empty_cfg = tmp_folder.child("empty-gitconfig").to_string()
  let (remote_code, remote_out, remote_err) = @process.collect_output(
    "git",
    isolated_git_args(repo_dir, ["remote", "get-url", "origin"]),
    extra_env=clean_git_env(empty_cfg),
    no_console_window=true,
  ) catch {
    err =>
      raise Unavailable(
        detail="git remote lookup unavailable: \{@debug.to_string(err)}",
      )
  }
  if remote_code != 0 {
    let err_txt = data_text_lossy(remote_err).trim().to_owned()
    raise RemoteNotGitHub(
      detail="cannot resolve origin remote URL for CiRunJobRef verification: \{err_txt}",
    )
  }
  let remote_url = data_text_lossy(remote_out).trim().to_owned()
  let repo_slug = match
    @state_store.parse_github_repo_slug_from_remote_url(remote_url) {
    Some(slug) => slug
    None =>
      raise RemoteNotGitHub(
        detail="origin remote `\{remote_url}` is not a recognized github.com repository URL",
      )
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
