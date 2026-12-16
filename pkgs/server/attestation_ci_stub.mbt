// Wasm stub for `CiRunJobVerifier` and `ActorAuthorityVerifier`.

///|
/// Default `CiRunJobVerifier` on non-native (`wasm`) targets: fails closed.
pub fn default_ci_run_job_verifier() -> &CiRunJobVerifier {
  StubCiRunJobVerifier()
}

///|
/// Default `ActorAuthorityVerifier` on non-native (`wasm`) targets: fails closed.
pub fn default_actor_authority_verifier() -> &ActorAuthorityVerifier {
  StubActorAuthorityVerifier()
}
