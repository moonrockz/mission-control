///|
/// Frozen checksums of the consumer fixtures made with npm, jar, zip and tar.
pub let governance_id = "moonrockz/governance@0.2.0"

///|
/// Snapshot digest shared by all the sample packages.
pub let governance_digest = "a6b4577bc8e9497e858684056b19771177899e36e924cd81b8a7b5933ca4631d"

///|
/// Checksum of the complete rules.jar fixture.
pub let jar_digest = "2c6592eeee9a92b299b73c0211845545c75378461afe457478a222fec28f3a37"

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
