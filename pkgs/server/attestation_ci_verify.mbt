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

///|
/// Errors raised when checking live GitHub repository collaborator permissions
/// for an SSH-signed attestation principal.
#derive(Eq, Debug)
pub suberror ActorAuthorityFetchError {
  Unavailable(detail~ : String)
  RemoteNotGitHub(detail~ : String)
  ApiFailed(detail~ : String)
}

///|
pub fn ActorAuthorityFetchError::message(
  self : ActorAuthorityFetchError,
) -> String {
  match self {
    Unavailable(detail~) => detail
    RemoteNotGitHub(detail~) => detail
    ApiFailed(detail~) => detail
  }
}

///|
/// Imperative shell port for querying live GitHub collaborator permission JSON
/// (`repos/{owner}/{repo}/collaborators/{login}/permission`) to confirm an
/// SSH-signed attestation principal still holds live repository authority.
pub(open) trait ActorAuthorityVerifier {
  async fn fetch_collaborator_permission(
    Self,
    repo_dir~ : @core.FolderPath,
    github_login~ : String,
  ) -> String raise ActorAuthorityFetchError
}

///|
/// Fail-closed stub verifier for runtimes without host process / GitHub API access.
pub struct StubActorAuthorityVerifier {}

///|
pub fn StubActorAuthorityVerifier::StubActorAuthorityVerifier() -> StubActorAuthorityVerifier {
  StubActorAuthorityVerifier::{ }
}

///|
pub impl ActorAuthorityVerifier for StubActorAuthorityVerifier with fn fetch_collaborator_permission(
  _self,
  repo_dir~ : @core.FolderPath,
  github_login~ : String,
) {
  ignore(repo_dir)
  ignore(github_login)
  raise Unavailable(
    detail="live actor authority verification is unavailable in this runtime",
  )
}
