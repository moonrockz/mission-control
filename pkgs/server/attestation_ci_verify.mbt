// Online GitHub Actions `CiRunJobRef` verification port (`specs/app/attestations/spec.md`).

///|
/// Errors raised when fetching live GitHub Actions run/job metadata for a
/// `CiRunJobRef` attestation.
#derive(Eq, Debug)
pub suberror CiRunJobFetchError {
  Unavailable(detail~ : String)
  RemoteNotGitHub(detail~ : String)
  ApiFailed(detail~ : String)
}

///|
pub fn CiRunJobFetchError::message(self : CiRunJobFetchError) -> String {
  match self {
    Unavailable(detail~) => detail
    RemoteNotGitHub(detail~) => detail
    ApiFailed(detail~) => detail
  }
}

///|
/// Imperative shell port for fetching GitHub Actions run and jobs JSON for
/// online `CiRunJobRef` verification on the server read path.
pub(open) trait CiRunJobVerifier {
  async fn fetch_run_and_jobs(
    Self,
    repo_dir~ : @core.FolderPath,
    workflow_run_id~ : String,
  ) -> (String, String, String?) raise CiRunJobFetchError
}

///|
/// Fail-closed stub verifier for runtimes without host process / GitHub API access.
pub struct StubCiRunJobVerifier {}

///|
pub fn StubCiRunJobVerifier::StubCiRunJobVerifier() -> StubCiRunJobVerifier {
  StubCiRunJobVerifier::{ }
}

///|
pub impl CiRunJobVerifier for StubCiRunJobVerifier with fn fetch_run_and_jobs(
  _self,
  repo_dir~ : @core.FolderPath,
  workflow_run_id~ : String,
) {
  ignore(repo_dir)
  ignore(workflow_run_id)
  raise Unavailable(
    detail="CiRunJobRef online verification is unavailable in this runtime",
  )
}
