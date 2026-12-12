///|
/// Keep the complete local rules in the same committed record as the run ID.
/// The digest covers their order and membership, independently of stage drift.
fn encode_trigger_snapshot(rules : ReadOnlyArray[@workflows.Trigger]) -> Json {
  let definitions = Json::array(
    [
      for rule in rules => Json::string(rule.canonical())
    ],
  )
  Json::object({
    "version": Json::number(1),
    "definitions": definitions,
    "sha256": Json::string(sha256_hex(@utf8.encode(definitions.stringify()))),
  })
}

///|
/// Only absence means a legacy run or an empty set. Never recover a missing
/// definition from a workspace that may now contain different rules.
fn decode_trigger_snapshot(
  stream : String,
  sequence : Int64,
  snapshot : Json?,
) -> ReadOnlyArray[@workflows.Trigger] raise LiveRunCodecError {
  guard snapshot is Some(value) else { return [] }
  let invalid : LiveRunCodecError = MalformedEvent(
    stream~,
    sequence~,
    reason="Invalid RunStarted.trigger_snapshot",
  )
  guard value is Object(fields) &&
    fields.length() == 3 &&
    fields.get("version") is Some(Number(version, ..)) &&
    version == 1.0 &&
    fields.get("definitions") is Some(Array(definitions)) &&
    !definitions.is_empty() &&
    fields.get("sha256") is Some(String(digest)) else {
    raise invalid
  }
  if sha256_hex(@utf8.encode(Json::array(definitions).stringify())) != digest {
    raise invalid
  }
  let rules : Array[@workflows.Trigger] = []
  let ids : Map[String, Unit] = Map([])
  for definition in definitions {
    guard definition is String(text) else { raise invalid }
    let rule = @workflows.Trigger::parse(text) catch { _ => raise invalid }
    let id = rule.id.to_string()
    if ids.contains(id) || rule.canonical() != text {
      raise invalid
    }
    ids[id] = ()
    rules.push(rule)
  }
  ReadOnlyArray::from_array(rules)
}
