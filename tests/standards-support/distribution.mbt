///|
/// Frozen checksums of the consumer fixtures made with npm, jar, zip and tar.
pub let governance_id = "moonrockz/governance@1.0.0"

///|
/// Snapshot digest shared by all the sample packages.
pub let governance_digest = "c73e2b7b93820b3297f5f7c3fbc8cb9e32c394945d98a4921369727437b558c7"

///|
/// Checksum of the complete rules.jar fixture.
pub let jar_digest = "af6ca79e76386cbe4eb379736c19a75351b0d17e9c06dc5d262b7a4110c77a31"

///|
/// Bundle folder inside the JAR.
pub let jar_root = "META-INF/standards/governance"

///|
/// Source entry for the local JAR fixture.
pub let jar_pin : String =
  $|{"id":"\{governance_id}","directory":"\{jar_root}","sha256":"\{governance_digest}","source":{"Maven":{"location":"rules.jar","sha256":"\{jar_digest}"}}}

///|
/// The first selection has just one release. A later update may add roots.
pub fn governance_selection(pin : String) -> String {
  let selection =
    $|{"format":2,"roots":["\{governance_id}"],"sources":[\{pin}]}
  selection
}
