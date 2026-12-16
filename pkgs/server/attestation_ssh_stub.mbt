// Wasm stub for `SshAttestationSigner` (`Task 3.3`).

///|
/// Default SSH attestation signer on non-native (`wasm`) targets: fails closed
/// with `SshUnavailable` and performs zero side effects.
pub fn default_ssh_attestation_signer() -> &SshAttestationSigner {
  StubSshAttestationSigner()
}
