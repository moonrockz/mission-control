///|
/// Frozen checksums of the consumer fixtures made with npm, jar, zip and tar.
pub let governance_id = "moonrockz/governance@2.0.0"

///|
/// Snapshot digest shared by all the sample packages.
pub let governance_digest = "c31b11ca767e47f85a9b1373500c9fa915b52c9498c96b82c4e54072635d710e"

///|
/// Checksum of the complete rules.jar fixture.
pub let jar_digest = "ae159c1258f1b777047c46afd074a243b9d1c762924b16fcb2bdac073e735263"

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
