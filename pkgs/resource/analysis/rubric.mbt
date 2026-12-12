///|
#derive(FromJson)
priv struct RubricWire {
  version : String
  body : Int32
  signature : Int32
  visibility : Int32
  dependency : Int32
  targets : Int32
  compatible : Int32
  debit : Int32
  require_references : Bool
}

///|
priv struct Rubric {
  version : String
  body : Int32
  signature : Int32
  visibility : Int32
  dependency : Int32
  targets : Int32
  compatible : Int32
  debit : Int32
  require_references : Bool
}

///|
fn rubric(input : RubricWire?) -> Rubric raise Problem {
  let r = input.unwrap_or({
    version: "dry-trial/1",
    body: 60,
    signature: 20,
    visibility: 30,
    dependency: 30,
    targets: 20,
    compatible: 12,
    debit: 10,
    require_references: false,
  })
  for
    n in [
      r.body,
      r.signature,
      r.visibility,
      r.dependency,
      r.targets,
      r.compatible,
      r.debit,
    ] {
    guard n >= 0 && n <= 100 else { raise Invalid("weight outside 0 to 100") }
  }
  guard r.body + r.signature <= 100 &&
    r.visibility + r.dependency + r.targets + r.compatible <= 100 else {
    raise Invalid("confidence weights exceed 100")
  }
  {
    version: label(r.version),
    body: r.body,
    signature: r.signature,
    visibility: r.visibility,
    dependency: r.dependency,
    targets: r.targets,
    compatible: r.compatible,
    debit: r.debit,
    require_references: r.require_references,
  }
}
