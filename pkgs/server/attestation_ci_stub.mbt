// Wasm stub for `CiRunJobVerifier`.

///|
/// Default `CiRunJobVerifier` on non-native (`wasm`) targets: fails closed.
pub fn default_ci_run_job_verifier() -> &CiRunJobVerifier {
  StubCiRunJobVerifier()
}
